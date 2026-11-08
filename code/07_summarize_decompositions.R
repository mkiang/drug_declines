## 07_summarize_decompositions.R ----
##
## Summarizes both national-rate and race-specific decomposition simulations
## into analysis-ready contribution data frames using mortality-only component
## for all primary analyses.
##
## Named list elements saved (12 total):
##   state_contributions     — national_rate by state
##   substance_contributions — national_rate by substance
##   fent_nonfent            — national_rate by fentanyl_involved
##   national_total          — national_rate
##   national_sex            — national_rate by sex
##   age_total_big4          — national_rate by age_cat_big4 (4 bins)
##   race_fent               — race_specific by race_eth * fentanyl_involved
##   race_total              — race_specific by race_eth
##   age_race                — race_specific by race_cat * age_cat_big
##   age_race_big4           — race_specific by race_eth * age_cat_big4 (4 bins)
##   race_substance          — race_specific by race_eth * drug category
##   race_sex                — race_specific by race_eth * sex
##
## Inputs:
##   - code/utils.R
##   - data_private/age_standardized_rates.RDS
##   - temp_output/decomposition_sims/national_rate/**/*.parquet
##   - temp_output/decomposition_sims/race_specific/**/*.parquet
##
## Outputs:
##   - data/decomposition_summary.RDS

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)

source(here::here("code", "utils.R"))

## Constants ----
DECLINE_YEARS <- c(2018, 2023, 2024)

## Data ----
temp_x <- readRDS(
    here::here("data_private", "age_standardized_rates.RDS")
) |>
    categorize_race() |>
    categorize_sex() |>
    categorize_death() |>
    categorize_fentanyl_involved()

age_std_df <- temp_x |>
    dplyr::filter(measure == "age_std_rate") |>
    dplyr::rename(std_rate = value) |>
    dplyr::select(-measure)

rm(temp_x)

# National rate ----

## DuckDB connection to national-rate parquets ----
SQL_NATIONAL <- sprintf(
    "read_parquet('%s')",
    here::here(
        "temp_output", "decomposition_sims",
        "national_rate", "**/*.parquet"
    )
)

con_national <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
decomp_sims_national <- dplyr::tbl(con_national, SQL_NATIONAL) |>
    dplyr::filter(decomp_component == "mortality")

## State-level contributions ----
all_state_totals <- dplyr::bind_rows(
    summarize_by_state(decomp_sims_national, age_std_df, 2018),
    summarize_by_state(decomp_sims_national, age_std_df, 2023),
    summarize_by_state(decomp_sims_national, age_std_df, 2024)
) |>
    add_significance() |>
    add_printable_contribution()

## Substance-level contributions ----
substance_national <- dplyr::bind_rows(
    decomp_sims_national |>
        dplyr::ungroup() |>
        summarize_by_substance(age_std_df, year_x = 2018) |>
        dplyr::mutate(state_abb = "US"),
    decomp_sims_national |>
        dplyr::ungroup() |>
        summarize_by_substance(age_std_df, year_x = 2023) |>
        dplyr::mutate(state_abb = "US"),
    decomp_sims_national |>
        dplyr::ungroup() |>
        summarize_by_substance(age_std_df, year_x = 2024) |>
        dplyr::mutate(state_abb = "US")
) |>
    add_significance() |>
    add_printable_contribution()

## Fentanyl vs non-fentanyl with CIs (sim-level aggregation) ----
fent_nonfent_national <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_national |>
            dplyr::filter(year_j == yr) |>
            dplyr::left_join(
                age_std_df |>
                    dplyr::select(
                        death_type,
                        fentanyl_involved,
                        fentanyl_involved_cat
                    ) |>
                    dplyr::distinct(),
                by = "death_type",
                copy = TRUE
            ) |>
            dplyr::group_by(fentanyl_involved, fentanyl_involved_cat) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

# National total with CIs (sim-level aggregation) ----
national_total <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_national |>
            dplyr::filter(year_j == yr) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

## Subgroup (by sex) national contributions ----
national_sex_contributions <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_national |>
            dplyr::filter(year_j == yr) |>
            dplyr::group_by(sex) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

## Subgroup (by age_cat_big4) national contributions ----
age_total_big4 <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_national |>
            dplyr::filter(year_j == yr) |>
            dplyr::mutate(age_cat_big4 = dplyr::case_when(
                age_group_big == 0 ~ "0-19",
                age_group_big %in% c(20, 30, 40) ~ "20-49",
                age_group_big == 50 ~ "50-64",
                age_group_big == 65 ~ "65+"
            )) |>
            dplyr::group_by(age_cat_big4) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    dplyr::mutate(age_cat_big4 = factor(age_cat_big4,
        levels = c("0-19", "20-49", "50-64", "65+"),
        ordered = TRUE
    )) |>
    add_significance()

duckdb::dbDisconnect(con_national, shutdown = TRUE)

# Race-specific decompositions ----

## DuckDB connection to race-specific parquets ----
SQL_RACE <- sprintf(
    "read_parquet('%s')",
    here::here(
        "temp_output", "decomposition_sims",
        "race_specific", "**/*.parquet"
    )
)

con_race <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
decomp_sims_race <- dplyr::tbl(con_race, SQL_RACE) |>
    dplyr::filter(decomp_component == "mortality")

## Race * fentanyl contributions ----
race_fent_contributions <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::left_join(
                age_std_df |>
                    dplyr::select(
                        death_type,
                        fentanyl_involved,
                        fentanyl_involved_cat
                    ) |>
                    dplyr::distinct(),
                by = "death_type",
                copy = TRUE
            ) |>
            dplyr::group_by(race_eth, fentanyl_involved) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

# Race total contributions ----
race_total_contributions <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::group_by(race_eth) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

## Age * race contributions ----
age_race_contributions <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::left_join(
                age_std_df |>
                    dplyr::select(race_eth, race_cat) |>
                    dplyr::distinct(),
                by = "race_eth",
                copy = TRUE
            ) |>
            dplyr::group_by(race_cat, age_cat_big) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_printable_contribution() |>
    add_significance()

## Age (4-bin) * race contributions ----
age_race_big4 <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::mutate(age_cat_big4 = dplyr::case_when(
                age_group_big == 0 ~ "0-19",
                age_group_big %in% c(20, 30, 40) ~ "20-49",
                age_group_big == 50 ~ "50-64",
                age_group_big == 65 ~ "65+"
            )) |>
            dplyr::group_by(race_eth, age_cat_big4) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    dplyr::mutate(age_cat_big4 = factor(age_cat_big4,
        levels = c("0-19", "20-49", "50-64", "65+"),
        ordered = TRUE
    )) |>
    add_significance()

## Race x substance contributions ----
race_substance_contributions <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::left_join(
                age_std_df |>
                    dplyr::select(
                        death_type, death_cat,
                        fentanyl_involved,
                        fentanyl_involved_cat
                    ) |>
                    dplyr::distinct(),
                by = "death_type",
                copy = TRUE
            ) |>
            dplyr::group_by(
                race_eth, death_type, death_cat,
                fentanyl_involved, fentanyl_involved_cat
            ) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance() |>
    add_printable_contribution() |>
    dplyr::left_join(
        race_total_contributions |>
            dplyr::select(race_eth, year_j, total_contribution = contribution),
        by = c("race_eth", "year_j")
    ) |>
    dplyr::mutate(
        pct_of_total = dplyr::if_else(
            total_contribution != 0,
            contribution / total_contribution * 100,
            NA_real_
        )
    )

## Subgroup (by sex) race contributions ----
race_sex_contributions <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::group_by(race_eth, sex) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

duckdb::dbDisconnect(con_race, shutdown = TRUE)

## Save ----
fs::dir_create(here::here("data"))
saveRDS(
    list(
        state_contributions = all_state_totals,
        substance_contributions = substance_national,
        fent_nonfent = fent_nonfent_national,
        national_total = national_total,
        national_sex = national_sex_contributions,
        age_total_big4 = age_total_big4,
        race_fent = race_fent_contributions,
        race_total = race_total_contributions,
        age_race = age_race_contributions,
        age_race_big4 = age_race_big4,
        race_substance = race_substance_contributions,
        race_sex = race_sex_contributions
    ),
    here::here("data", "decomposition_summary.RDS"),
    compress = "xz"
)

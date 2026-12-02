## 98_validate_provisional_decompositions.R ----
##
## Compares the provisional 2023-2024 decomposition with the main analysis,
## one change at a time and by state, and compares WONDER and restricted
## death counts.
##
## Inputs:
##   - code/utils.R
##   - data/decomposition_summary.RDS
##   - data/decomposition_summary_provisional.RDS
##   - data/pop_est_collapsed_long.RDS
##   - data_private/analytic_data.RDS
##   - data_private/mcod_processed/*.parquet
##   - data_private/provisional/wonder_national.RDS
##
## Outputs:
##   - data_private/provisional/validation_provisional.RDS

## Imports ----
library(tidyverse)
library(here)
library(duckdb)

source(here::here("code", "utils.R"))

## Constants ----
YEARS <- c(2023, 2024)

## Helper functions ----
## Point-estimate decomposition of US cells for both targets
decompose_us_cells <- function(cells_df) {
    asmr_df <- cells_df |>
        dplyr::group_by(year, age_group) |>
        dplyr::mutate(pi_national = pop_est / sum(pop_est)) |>
        dplyr::group_by(year, age_group, race_eth) |>
        dplyr::mutate(pi_race = pop_est / sum(pop_est)) |>
        dplyr::ungroup() |>
        tidyr::expand_grid(
            fentanyl_involved = c(
                "fentanyl-involved",
                "non-fentanyl",
                "unspecified"
            )
        ) |>
        dplyr::mutate(
            n_deaths = dplyr::case_when(
                fentanyl_involved == "fentanyl-involved" ~ n_fentanyl,
                fentanyl_involved == "unspecified" ~ n_unspecified,
                .default = n_non_fentanyl
            )
        ) |>
        dplyr::transmute(
            year,
            subpop = paste(sex, race_eth, sep = "-"),
            geography = "US",
            age = age_group,
            cause = fentanyl_involved,
            n_deaths,
            population = pop_est,
            mx = n_deaths / population,
            pi_national,
            pi_race,
            C = unitw
        )

    dplyr::bind_rows(
        asmr_df |>
            dplyr::rename(pi = pi_national) |>
            decompose_rate() |>
            dplyr::mutate(decomp_target = "national_rate"),
        asmr_df |>
            dplyr::rename(pi = pi_race) |>
            decompose_rate() |>
            dplyr::mutate(decomp_target = "race_specific")
    ) |>
        dplyr::filter(component == "mortality") |>
        tidyr::separate(subpop, into = c("sex", "race_eth"), sep = "-") |>
        dplyr::group_by(decomp_target, race_eth, fentanyl_involved = cause) |>
        dplyr::summarize(
            contribution = sum(contribution) * 100000,
            .groups = "drop"
        )
}

## Data ----
paper_df <- readRDS(here::here("data", "decomposition_summary.RDS"))
provisional_df <- readRDS(
    here::here("data", "decomposition_summary_provisional.RDS")
)
std_pop_df <- narcan::std_pops |>
    dplyr::filter(standard == "s204") |>
    dplyr::transmute(age_group = age, unitw = pop_std / sum(pop_std))
pop_df <- readRDS(here::here("data", "pop_est_collapsed_long.RDS")) |>
    dplyr::filter(year %in% YEARS, as.numeric(state_fips) <= 56) |>
    dplyr::group_by(year, sex, race_eth, age_group) |>
    dplyr::summarize(pop_est = sum(pop_est), .groups = "drop") |>
    dplyr::left_join(std_pop_df, by = "age_group")

## Restricted data, collapsed to US cells with the main analysis age bins ----
paper_bins_df <- readRDS(here::here("data_private", "analytic_data.RDS")) |>
    dplyr::filter(
        year %in% YEARS,
        death_type %in% c("all_drugs", "all_fentanyl", "unspecified"),
        sex != "all",
        race_eth != "all"
    ) |>
    dplyr::group_by(year, sex, race_eth, age_group, death_type) |>
    dplyr::summarize(n_deaths = sum(n_deaths), .groups = "drop") |>
    tidyr::pivot_wider(names_from = death_type, values_from = n_deaths) |>
    dplyr::transmute(
        year,
        sex,
        race_eth,
        age_group,
        n_all = all_drugs,
        n_fentanyl = all_fentanyl,
        n_unspecified = unspecified,
        n_non_fentanyl = all_drugs - all_fentanyl - unspecified
    ) |>
    dplyr::left_join(pop_df, by = c("year", "sex", "race_eth", "age_group"))

## Restricted data, collapsed to US cells with standard age bins ----
con <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
standard_bins_df <- dplyr::tbl(
    con,
    "read_parquet('data_private/mcod_processed/*.parquet')"
) |>
    dplyr::filter(
        year %in% YEARS,
        drug_death == 1,
        as.numeric(state_fips) <= 56,
        !is.na(race_eth),
        !is.na(age_years)
    ) |>
    dplyr::mutate(
        age_group = dplyr::if_else(
            age_years >= 85,
            85,
            floor(age_years / 5) * 5
        ),
        n_fentanyl = fentanyl_present,
        n_unspecified = (1 - fentanyl_present) * unspecified_drug_present
    ) |>
    dplyr::group_by(year, sex, race_eth, age_group) |>
    dplyr::summarize(
        n_all = dplyr::n(),
        n_fentanyl = sum(n_fentanyl),
        n_unspecified = sum(n_unspecified),
        .groups = "drop"
    ) |>
    dplyr::collect() |>
    dplyr::mutate(n_non_fentanyl = n_all - n_fentanyl - n_unspecified)
duckdb::dbDisconnect(con)

standard_bins_df <- pop_df |>
    dplyr::left_join(
        standard_bins_df,
        by = c("year", "sex", "race_eth", "age_group")
    ) |>
    dplyr::mutate(dplyr::across(dplyr::starts_with("n_"), \(x) {
        dplyr::coalesce(x, 0)
    }))

## Staged comparison of the 2023-2024 contributions ----
stage_df <- dplyr::bind_rows(
    paper_df$fent_nonfent |>
        dplyr::filter(year_j == 2024) |>
        dplyr::transmute(
            decomp_target = "national_rate",
            race_eth = "all",
            fentanyl_involved,
            contribution
        ),
    paper_df$race_fent |>
        dplyr::filter(year_j == 2024) |>
        dplyr::transmute(
            decomp_target = "race_specific",
            race_eth,
            fentanyl_involved,
            contribution
        )
) |>
    dplyr::mutate(stage = "main_analysis")

stage_df <- dplyr::bind_rows(
    stage_df,
    decompose_us_cells(paper_bins_df) |>
        dplyr::mutate(stage = "us_cells"),
    decompose_us_cells(standard_bins_df) |>
        dplyr::mutate(stage = "standard_age_bins"),
    provisional_df$fent_nonfent |>
        dplyr::filter(comparison == "annual_2023_2024") |>
        dplyr::transmute(
            decomp_target = "national_rate",
            race_eth = "all",
            fentanyl_involved,
            contribution
        ) |>
        dplyr::mutate(stage = "wonder_provisional"),
    provisional_df$race_fent |>
        dplyr::filter(comparison == "annual_2023_2024") |>
        dplyr::transmute(
            decomp_target = "race_specific",
            race_eth,
            fentanyl_involved,
            contribution
        ) |>
        dplyr::mutate(stage = "wonder_provisional")
)

## Collapse the US-cell stages to the national total for the national rate
stage_df <- stage_df |>
    dplyr::mutate(
        race_eth = dplyr::if_else(
            decomp_target == "national_rate",
            "all",
            race_eth
        )
    ) |>
    dplyr::group_by(stage, decomp_target, race_eth, fentanyl_involved) |>
    dplyr::summarize(contribution = sum(contribution), .groups = "drop") |>
    dplyr::mutate(
        stage = factor(
            stage,
            levels = c(
                "main_analysis",
                "us_cells",
                "standard_age_bins",
                "wonder_provisional"
            ),
            ordered = TRUE
        )
    ) |>
    dplyr::arrange(decomp_target, race_eth, fentanyl_involved, stage)

## Death counts, WONDER versus restricted ----
wonder_counts <- readRDS(
    here::here("data_private", "provisional", "wonder_national.RDS")
) |>
    dplyr::filter(
        period %in% YEARS,
        mcd_filter %in% c("all_drugs", "t40_4")
    ) |>
    dplyr::group_by(period, race_eth, mcd_filter) |>
    dplyr::summarize(
        wonder_lower = sum(n_deaths, na.rm = TRUE) + sum(suppressed),
        wonder_upper = sum(n_deaths, na.rm = TRUE) + 9 * sum(suppressed),
        .groups = "drop"
    ) |>
    dplyr::mutate(year = as.numeric(period), .keep = "unused")

count_df <- standard_bins_df |>
    dplyr::group_by(year, race_eth) |>
    dplyr::summarize(
        all_drugs = sum(n_all),
        t40_4 = sum(n_fentanyl),
        .groups = "drop"
    ) |>
    tidyr::pivot_longer(
        cols = c(all_drugs, t40_4),
        names_to = "mcd_filter",
        values_to = "restricted"
    ) |>
    dplyr::left_join(wonder_counts, by = c("year", "race_eth", "mcd_filter"))

## State contributions, provisional versus the main analysis ----
state_df <- dplyr::inner_join(
    paper_df$state_contributions |>
        dplyr::filter(year_j == 2024) |>
        dplyr::select(
            state_abb,
            fentanyl_involved,
            paper = contribution,
            paper_sig = significant
        ),
    provisional_df$state_contributions |>
        dplyr::filter(comparison == "annual_2023_2024") |>
        dplyr::select(
            state_abb,
            fentanyl_involved,
            provisional = contribution,
            provisional_sig = significant,
            contribution_lower,
            contribution_upper
        ),
    by = c("state_abb", "fentanyl_involved")
) |>
    dplyr::group_by(fentanyl_involved) |>
    dplyr::summarize(
        n_states = dplyr::n(),
        correlation = stats::cor(paper, provisional),
        mean_abs_diff = mean(abs(paper - provisional)),
        max_abs_diff = max(abs(paper - provisional)),
        sum_paper = sum(paper),
        sum_provisional = sum(provisional),
        n_within_ui = sum(
            paper >= contribution_lower & paper <= contribution_upper
        ),
        n_same_significance = sum(paper_sig == provisional_sig),
        .groups = "drop"
    )

## Save ----
saveRDS(
    list(stages = stage_df, counts = count_df, states = state_df),
    here::here(
        "data_private",
        "provisional",
        "validation_provisional.RDS"
    ),
    compress = "xz"
)
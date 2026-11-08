## 03_create_analytic_data.R ----
##
## Creates the analytic dataset by merging death and population data. Flags
## mutually exclusive drug categories, adds standard population weights,
## and calculates mortality rates.
##
## We want an analytic dataframe with (at least) the following columns:
##     - year
##     - subpop
##     - geography (in this case, state)
##     - age (five year age bins)
##     - cause (where sum of categories == total deaths of interest)
##     - deaths (int)
##     - population (int)
##
## From that, we can calculate:
##     - mx (mortality rate: deaths / population for each year-age-
##              subpop-geography strata)
##     - pi (proportion of population in each year-age-subpop strata)
##
## Then we need to add some standard population unit weight.
##
## Note that subpop can be across a single covariate (e.g., male/female) or
## a mix of multiple mutually exclusive covariates (e.g., male-nhw, female-nhb).
##
## Inputs:
##   - code/utils.R
##   - data/pop_est_collapsed_long.RDS
##   - data_private/mcod_processed/*.parquet
##
## Outputs:
##   - data_private/analytic_data.RDS

## Imports ----
library(here)
library(tidyverse)
library(duckdb)
source(here::here("code", "utils.R"))

## Data ----
pop_df <- readRDS(here::here("data", "pop_est_collapsed_long.RDS")) |>
    dplyr::filter(
        as.numeric(state_fips) <= 56
    )
std_pop_df <- narcan::std_pops |>
    dplyr::filter(standard == "s204") |>
    dplyr::transmute(
        age_group = age,
        age_cat,
        pop_std,
        unitw = pop_std / sum(pop_std)
    )

## Flagging deaths ----
con <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
sub_df <- dplyr::tbl(con, "read_parquet('data_private/mcod_processed/*.parquet')") |>
    dplyr::select(
        year,
        state_name,
        state_abb,
        state_fips,
        sex,
        race_eth,
        age_group,
        all_deaths,
        n_drugs,
        drug_death,
        opioid_death,
        dplyr::ends_with("_present"),
        f_records_all
    ) |>
    dplyr::filter(
        as.numeric(state_fips) <= 56,
        !is.na(race_eth)
    )

drug_deaths <- sub_df |>
    dplyr::filter(drug_death == 1) |>
    flag_unspecified_death() |>
    flag_fentanyl_death() |>
    flag_benzo_death() |>
    flag_cocaine_death() |>
    flag_heroin_death() |>
    flag_methadone_death() |>
    flag_meth_death() |>
    flag_prescription_death() |>
    flag_fentanyl_benzo_death() |>
    flag_fentanyl_cocaine_death() |>
    flag_fentanyl_heroin_death() |>
    flag_fentanyl_meth_death() |>
    flag_fentanyl_prescription_death() |>
    flag_other_narcotic_death() |>
    dplyr::select(
        year,
        state_fips,
        state_name,
        state_abb,
        sex,
        race_eth,
        age_group,
        drug_death,
        dplyr::ends_with("_present"),
        dplyr::starts_with("flag")
    ) |>
    dplyr::collect() |>
    ## Make n_flags for current flagged deaths
    dplyr::mutate(n_flags = rowSums(dplyr::across(dplyr::starts_with("flag")))) |>
    ## Calculate other fentanyl involved, which is anything that involves
    ## fentanyl but has not already been flagged
    dplyr::mutate(
        flag_fentanyl_involved = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                n_flags == 0 ~ 1,
            .default = 0
        ),
        .after = flag_other_narcotic_alone
    ) |>
    dplyr::mutate(n_flags = rowSums(dplyr::across(dplyr::starts_with("flag")))) |>
    dplyr::mutate(flag_all_drugs = 1, .before = flag_unspecified_alone)

## Check for double counting of deaths, then create "other drug" (split by unspecified)
if (sum(drug_deaths$n_flags > 1) > 0) {
    stop("Deaths are not mutually exclusive")
} else {
    drug_deaths <- drug_deaths |>
        dplyr::mutate(
            flag_other_drug_known = dplyr::if_else(
                n_flags == 0 & unspecified_drug_present == 0, 1, 0
            ),
            flag_other_drug_unspecified = dplyr::if_else(
                n_flags == 0 & unspecified_drug_present == 1, 1, 0
            )
        ) |>
        dplyr::select(-n_flags)
}

## Create extra aggregate groups "all_fentanyl", "non_fentanyl", "unspecified"
## NOTE: These need to be removed before decomposing!
## NOTE: unspecified_alone excluded from non_fentanyl (ambiguous)
drug_deaths <- drug_deaths |>
    dplyr::mutate(flag_all_fentanyl = fentanyl_present) |>
    dplyr::mutate(flag_non_fentanyl = dplyr::if_else(
        flag_unspecified_alone == 1 | flag_other_drug_unspecified == 1,
        0, 1 - fentanyl_present
    )) |>
    dplyr::mutate(flag_unspecified = flag_unspecified_alone + 
                      flag_other_drug_unspecified)

## Remove unnecessary columns
drug_deaths <- drug_deaths |>
    dplyr::select(-drug_death, -dplyr::ends_with("_present"))

drug_deaths <- drug_deaths |>
    dplyr::group_by(
        year,
        state_fips,
        state_name,
        state_abb,
        sex,
        race_eth,
        age_group
    ) |>
    dplyr::summarize(dplyr::across(dplyr::everything(), sum)) |>
    dplyr::ungroup() |>
    tidyr::pivot_longer(
        cols = dplyr::starts_with("flag_"),
        names_to = "death_type",
        values_to = "n_deaths"
    ) |>
    dplyr::filter(n_deaths > 0) |>
    dplyr::mutate(death_type = gsub("flag_", "", death_type, fixed = TRUE))

## Adding nondrug deaths ----
nondrug_deaths <- sub_df |>
    dplyr::filter(drug_death == 0) |>
    dplyr::group_by(
        year,
        state_fips,
        state_name,
        state_abb,
        sex,
        race_eth,
        age_group
    ) |>
    dplyr::summarize(n_deaths = dplyr::n(), .groups = "drop") |>
    dplyr::mutate(death_type = "nondrug", .before = n_deaths) |>
    dplyr::collect()

### Join all categories together ----
summarized_deaths <- dplyr::bind_rows(
    nondrug_deaths,
    drug_deaths
) |>
    dplyr::arrange(death_type, sex, race_eth, state_abb, year, age_group)

### Clean up ----
duckdb::dbDisconnect(con)
rm(con, drug_deaths, nondrug_deaths)

### Add total population ----
summarized_deaths <- dplyr::bind_rows(
    summarized_deaths,
    summarized_deaths |>
        dplyr::mutate(sex = "all") |>
        dplyr::group_by(
            year,
            state_fips,
            state_name,
            state_abb,
            age_group,
            sex,
            race_eth,
            death_type
        ) |>
        dplyr::summarize(
            n_deaths = sum(n_deaths, na.rm = TRUE),
            .groups = "drop"
        )
)

summarized_deaths <- dplyr::bind_rows(
    summarized_deaths,
    summarized_deaths |>
        dplyr::mutate(race_eth = "all") |>
        dplyr::group_by(
            year,
            state_fips,
            state_name,
            state_abb,
            age_group,
            sex,
            race_eth,
            death_type
        ) |>
        dplyr::summarize(
            n_deaths = sum(n_deaths, na.rm = TRUE),
            .groups = "drop"
        )
)

## Population data ----
### Also calculate pi for the national rate (i.e., proportion of population
### in each age-year strata) and for the race-specific rate (i.e., proportion
### of population in each race-age-year strata).
analytic_df <- pop_df |>
    dplyr::group_by(year, age_group) |>
    dplyr::mutate(pop_prop_national = pop_est / sum(pop_est)) |>
    dplyr::group_by(year, age_group, race_eth) |>
    dplyr::mutate(pop_prop_race = pop_est / sum(pop_est)) |>
    dplyr::ungroup()

### Add total sex ----
analytic_df <- dplyr::bind_rows(
    analytic_df,
    analytic_df |>
        dplyr::mutate(sex = "all") |>
        dplyr::group_by(year, state_abb, state_fips, sex, race_eth, age_group) |>
        dplyr::summarize(
            pop_est = sum(pop_est),
            pop_prop_national = sum(pop_prop_national),
            pop_prop_race = sum(pop_prop_race),
            .groups = "drop"
        )
)

### Add total race_eth ----
analytic_df <- dplyr::bind_rows(
    analytic_df,
    analytic_df |>
        dplyr::mutate(race_eth = "all") |>
        dplyr::group_by(year, state_abb, state_fips, sex, race_eth, age_group) |>
        dplyr::summarize(
            pop_est = sum(pop_est),
            pop_prop_national = sum(pop_prop_national),
            pop_prop_race = sum(pop_prop_race),
            .groups = "drop"
        )
)

### Add standard population weights ----
analytic_df <- analytic_df |>
    dplyr::left_join(std_pop_df, by = "age_group")

### Expand to each cause of death ----
analytic_df <- analytic_df |>
    tidyr::expand_grid(death_type = unique(summarized_deaths$death_type)) |>
    dplyr::arrange(death_type, year, state_fips, sex, race_eth, age_group)

### Add state information ----
analytic_df <- analytic_df |>
    dplyr::left_join(
        summarized_deaths |>
            dplyr::select(state_fips, state_name) |>
            dplyr::distinct(),
        by = "state_fips"
    ) |>
    dplyr::relocate(state_name, .after = state_fips)

### Add death information ----
analytic_df <- analytic_df |>
    dplyr::left_join(
        summarized_deaths |>
            dplyr::select(
                year,
                state_fips,
                sex,
                race_eth,
                age_group,
                death_type,
                n_deaths
            ),
        by = c("year", "state_fips", "sex", "race_eth", "age_group", "death_type")
    ) |>
    dplyr::mutate(n_deaths = dplyr::if_else(is.na(n_deaths), 0, n_deaths)) |>
    dplyr::relocate(pop_est,
        pop_prop_national,
        pop_prop_race,
        unitw,
        pop_std,
        .after = n_deaths
    )

## Calculating mx ----
analytic_df <- analytic_df |>
    dplyr::mutate(mortality_rate = n_deaths / pop_est, .before = n_deaths)

## Save ----
saveRDS(analytic_df,
    here::here("data_private", "analytic_data.RDS"),
    compress = "xz"
)

## 94_create_provisional_analytic_data.R ----
##
## Creates the provisional analytic data: death counts for each WONDER cell,
## denominators with population shares and standard weights, and the VSRR
## ratios of delay-adjusted to reported counts.
##
## Inputs:
##   - code/utils_provisional.R
##   - data_private/provisional/wonder_national.RDS
##   - data_private/provisional/wonder_state.RDS
##   - data/pop_est_provisional_long.RDS
##   - data_raw/vsrr/vsrr_provisional_drug_overdose_counts.csv
##
## Outputs:
##   - data_private/provisional/analytic_data_provisional.RDS

## Imports ----
library(tidyverse)
library(here)

source(here::here("code", "utils_provisional.R"))

## Data ----
national_deaths <- readRDS(
    here::here("data_private", "provisional", "wonder_national.RDS")
)
state_deaths <- readRDS(
    here::here("data_private", "provisional", "wonder_state.RDS")
)
pop_df <- readRDS(here::here("data", "pop_est_provisional_long.RDS"))
std_pop_df <- narcan::std_pops |>
    dplyr::filter(standard == "s204") |>
    dplyr::transmute(
        age_group = age,
        pop_std,
        unitw = pop_std / sum(pop_std)
    )
vsrr_df <- readr::read_csv(
    here::here(
        "data_raw",
        "vsrr",
        "vsrr_provisional_drug_overdose_counts.csv"
    ),
    col_types = readr::cols(.default = "c")
)

## Deaths ----
## One column per WONDER multiple-cause filter (NA when suppressed)
national_deaths <- national_deaths |>
    dplyr::select(-suppressed) |>
    tidyr::pivot_wider(
        names_from = mcd_filter,
        names_prefix = "n_",
        values_from = n_deaths
    ) |>
    dplyr::arrange(period, race_eth, sex, age_group, age_wonder)

state_deaths <- state_deaths |>
    dplyr::select(-suppressed) |>
    tidyr::pivot_wider(
        names_from = mcd_filter,
        names_prefix = "n_",
        values_from = n_deaths
    ) |>
    dplyr::arrange(period, state_abb, age_group, age_wonder)

## Population data ----
### National pi by sex-race-ethnicity within age, as in the main analysis
national_pop <- pop_df |>
    dplyr::group_by(period, sex, race_eth, age_group) |>
    dplyr::summarize(pop_est = sum(pop_est), .groups = "drop") |>
    dplyr::group_by(period, age_group) |>
    dplyr::mutate(pop_prop_national = pop_est / sum(pop_est)) |>
    dplyr::group_by(period, age_group, race_eth) |>
    dplyr::mutate(pop_prop_race = pop_est / sum(pop_est)) |>
    dplyr::ungroup() |>
    dplyr::left_join(std_pop_df, by = "age_group")

### State pi within ten-year age groups (0-14, 15-24, ..., 75-84, 85+)
std_pop_ten_df <- std_pop_df |>
    dplyr::mutate(age_group = recode_ten_year_age(age_group)) |>
    dplyr::group_by(age_group) |>
    dplyr::summarize(
        pop_std = sum(pop_std),
        unitw = sum(unitw),
        .groups = "drop"
    )

state_pop <- pop_df |>
    dplyr::mutate(age_group = recode_ten_year_age(age_group)) |>
    dplyr::group_by(period, state_abb, state_fips, age_group) |>
    dplyr::summarize(pop_est = sum(pop_est), .groups = "drop") |>
    dplyr::group_by(period, age_group) |>
    dplyr::mutate(pop_prop_national = pop_est / sum(pop_est)) |>
    dplyr::ungroup() |>
    dplyr::left_join(std_pop_ten_df, by = "age_group")

if (!all(national_deaths$period %in% national_pop$period) ||
    !all(state_deaths$period %in% state_pop$period)) {
    stop("Some death periods have no population estimates")
}

## VSRR delay ratios ----
### Match each window to the VSRR 12 months ending in the same month
window_df <- tibble::tibble(
    period = stringr::str_subset(
        unique(national_deaths$period),
        "^12mo_ending_"
    )
) |>
    dplyr::mutate(
        Year = format(return_window_end(period), "%Y"),
        Month = format(return_window_end(period), "%B")
    )

### New York City is reported separately from the rest of New York
vsrr_ratios <- vsrr_df |>
    dplyr::filter(
        Period == "12 month-ending",
        Indicator %in% c(
            "Number of Drug Overdose Deaths",
            "Synthetic opioids, excl. methadone (T40.4)"
        )
    ) |>
    dplyr::inner_join(window_df, by = c("Year", "Month")) |>
    dplyr::transmute(
        state_abb = dplyr::if_else(State == "YC", "NY", State),
        period,
        indicator = dplyr::if_else(
            Indicator == "Number of Drug Overdose Deaths",
            "all",
            "t40_4"
        ),
        reported = readr::parse_number(`Data Value`),
        predicted = readr::parse_number(`Predicted Value`)
    ) |>
    dplyr::group_by(state_abb, period, indicator) |>
    dplyr::summarize(
        reported = sum(reported),
        predicted = sum(predicted),
        .groups = "drop"
    ) |>
    tidyr::pivot_wider(
        names_from = indicator,
        values_from = c(reported, predicted)
    ) |>
    dplyr::mutate(
        ratio_all = predicted_all / reported_all,
        ratio_t40_4 = dplyr::coalesce(
            predicted_t40_4 / reported_t40_4,
            ratio_all
        ),
        ratio_non_t40_4 = dplyr::coalesce(
            (predicted_all - predicted_t40_4) /
                (reported_all - reported_t40_4),
            ratio_all
        )
    ) |>
    dplyr::select(state_abb, period, dplyr::starts_with("ratio_"))

## Save ----
saveRDS(
    list(
        national_deaths = national_deaths,
        state_deaths = state_deaths,
        national_pop = national_pop,
        state_pop = state_pop,
        vsrr_ratios = vsrr_ratios
    ),
    here::here(
        "data_private",
        "provisional",
        "analytic_data_provisional.RDS"
    ),
    compress = "xz"
)

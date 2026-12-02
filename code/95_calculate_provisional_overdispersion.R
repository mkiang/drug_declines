## 95_calculate_provisional_overdispersion.R ----
##
## Calculates overdispersion parameters (theta) for the national and state
## provisional cells, matched to the variance of the main analysis draws.
##
## Inputs:
##   - code/utils.R
##   - data_private/analytic_data.RDS
##   - data_private/overdispersion_parameters.RDS
##
## Outputs:
##   - data_private/provisional/overdispersion_provisional.RDS

## Imports ----
library(here)
library(tidyverse)

source(here::here("code", "utils.R"))

## Constants ----
THETA_YEARS <- c(2023, 2024)

## Data ----
theta_df <- readRDS(
    here::here("data_private", "overdispersion_parameters.RDS")
) |>
    dplyr::filter(sex != "all", race_eth != "all")

analytic_df <- readRDS(here::here("data_private", "analytic_data.RDS")) |>
    dplyr::filter(
        year %in% THETA_YEARS,
        death_type != "nondrug",
        death_type != "all_drugs",
        death_type != "all_fentanyl",
        death_type != "non_fentanyl",
        death_type != "unspecified",
        sex != "all",
        race_eth != "all"
    ) |>
    dplyr::select(
        year,
        state_abb,
        race_eth,
        sex,
        age_group,
        death_type,
        n_deaths
    ) |>
    dplyr::left_join(
        theta_df |>
            dplyr::select(state_abb, race_eth, sex, age_group, theta),
        by = c("state_abb", "race_eth", "sex", "age_group")
    ) |>
    categorize_fentanyl_involved()

## Implied theta ----
## Moment-match the sum of independent state-by-cause draws in each cell.
## Cells with no deaths get the Poisson fallback used in the main analysis.
theta_national <- analytic_df |>
    dplyr::group_by(year, race_eth, sex, age_group, fentanyl_involved) |>
    dplyr::summarize(
        mu = sum(n_deaths),
        v_extra = sum(n_deaths^2 / theta),
        .groups = "drop"
    ) |>
    dplyr::mutate(
        theta = dplyr::if_else(v_extra > 0, mu^2 / v_extra, 1000000)
    )

theta_state <- analytic_df |>
    dplyr::mutate(
        age_group = dplyr::case_when(
            age_group %in% c(0, 5, 10) ~ 0,
            age_group == 85 ~ 85,
            .default = floor((age_group - 5) / 10) * 10 + 5
        )
    ) |>
    dplyr::group_by(year, state_abb, age_group, fentanyl_involved) |>
    dplyr::summarize(
        mu = sum(n_deaths),
        v_extra = sum(n_deaths^2 / theta),
        .groups = "drop"
    ) |>
    dplyr::mutate(
        theta = dplyr::if_else(v_extra > 0, mu^2 / v_extra, 1000000)
    )

## Save ----
saveRDS(
    list(
        national = theta_national |>
            dplyr::select(-mu, -v_extra),
        state = theta_state |>
            dplyr::select(-mu, -v_extra)
    ),
    here::here(
        "data_private",
        "provisional",
        "overdispersion_provisional.RDS"
    ),
    compress = "xz"
)

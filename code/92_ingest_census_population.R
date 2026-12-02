## 92_ingest_census_population.R ----
##
## Extends the SEER population estimates to 2025 using Census Vintage 2025
## growth and builds the denominators for each provisional period.
##
## Inputs:
##   - code/utils_provisional.R
##   - data/pop_est_collapsed_long.RDS
##   - data_private/provisional/wonder_national.RDS
##   - data_raw/census_v2025/sc-est2025-alldata6.csv
##
## Outputs:
##   - data/pop_est_provisional_long.RDS

## Imports ----
library(tidyverse)
library(here)

source(here::here("code", "utils_provisional.R"))

## Constants ----
## Census estimates refer to July 1
BASE_DATE <- lubridate::ymd("2024-07-01")

## Data ----
seer_df <- readRDS(here::here("data", "pop_est_collapsed_long.RDS")) |>
    dplyr::filter(
        year %in% 2023:2024,
        as.numeric(state_fips) <= 56
    )

window_vec <- readRDS(
    here::here("data_private", "provisional", "wonder_national.RDS")
)$period |>
    unique() |>
    stringr::str_subset("^12mo_ending_")

census_df <- readr::read_csv(
    here::here("data_raw", "census_v2025", "sc-est2025-alldata6.csv"),
    col_types = readr::cols(.default = "c")
)

## Clean up Census data ----
census_df <- census_df |>
    dplyr::filter(
        SUMLEV == "040",
        SEX %in% c("1", "2"),
        ORIGIN %in% c("1", "2")
    ) |>
    dplyr::transmute(
        state_fips = STATE,
        sex = dplyr::case_when(
            SEX == "1" ~ "male",
            SEX == "2" ~ "female",
            .default = NA_character_
        ),
        race_eth = dplyr::case_when(
            ORIGIN == "2" ~ "hispanic",
            ORIGIN == "1" & RACE == "1" ~ "nhw",
            ORIGIN == "1" & RACE == "2" ~ "nhb",
            ORIGIN == "1" & RACE == "3" ~ "nhaian",
            ORIGIN == "1" & RACE %in% c("4", "5") ~ "nhapi",
            .default = "unknown"
        ),
        age_group = pmin(floor(as.numeric(AGE) / 5) * 5, 85),
        pop_2024 = as.numeric(POPESTIMATE2024),
        pop_2025 = as.numeric(POPESTIMATE2025)
    ) |>
    dplyr::filter(race_eth != "unknown")

## Growth from 2024 to 2025 by state-sex-race-ethnicity-age
growth_df <- census_df |>
    dplyr::group_by(state_fips, sex, race_eth, age_group) |>
    dplyr::summarize(
        pop_2024 = sum(pop_2024),
        pop_2025 = sum(pop_2025),
        .groups = "drop"
    ) |>
    dplyr::mutate(
        growth = dplyr::if_else(pop_2024 > 0, pop_2025 / pop_2024, 1)
    ) |>
    dplyr::select(state_fips, sex, race_eth, age_group, growth)

## Build period denominators ----
seer_wide <- seer_df |>
    dplyr::mutate(year = sprintf("pop_%i", year)) |>
    tidyr::pivot_wider(names_from = year, values_from = pop_est) |>
    dplyr::left_join(
        growth_df,
        by = c("state_fips", "sex", "race_eth", "age_group")
    ) |>
    dplyr::mutate(pop_2025 = pop_2024 * growth)

## Each window gets the population at its midpoint, interpolated between
## (or extrapolated from) the July 1, 2024 and July 1, 2025 estimates
window_df <- tibble::tibble(period = window_vec) |>
    dplyr::mutate(
        t_years = lubridate::time_length(
            lubridate::interval(BASE_DATE, return_window_midpoint(period)),
            "month"
        ) / 12
    )

pop_provisional_long <- dplyr::bind_rows(
    seer_wide |>
        dplyr::select(-growth) |>
        tidyr::pivot_longer(
            cols = dplyr::starts_with("pop_"),
            names_to = "period",
            names_prefix = "pop_",
            values_to = "pop_est"
        ),
    seer_wide |>
        tidyr::expand_grid(window_df) |>
        dplyr::mutate(pop_est = pop_2024 + t_years * (pop_2025 - pop_2024))
) |>
    dplyr::select(
        period,
        state_abb,
        state_fips,
        sex,
        race_eth,
        age_group,
        pop_est
    ) |>
    dplyr::arrange(period, state_fips, sex, race_eth, age_group)

## Save ----
saveRDS(
    pop_provisional_long,
    here::here("data", "pop_est_provisional_long.RDS"),
    compress = "xz"
)

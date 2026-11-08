## 02_ingest_population_data.R ----
##
## Reads SEER bridged-race population estimates, recodes race/ethnicity,
## sex, and age, then saves collapsed long-format population data.
## See ./data_raw/README.md for notes on source and access dates.
##
## Inputs:
##   - data_raw/us.1990_2024.20ages.adjusted.txt.gz
##
## Outputs:
##   - data/pop_est_collapsed_long.RDS

## Imports ----
library(tidyverse)
library(here)

## Read in raw data ----
pop_1999_2024_df <- readr::read_fwf(
    here::here("data_raw", "us.1990_2024.20ages.adjusted.txt.gz"),
    col_positions = readr::fwf_widths(
        c(4, 2, 2, 3, 2, 1, 1, 1, 2, 8),
        c(
            "year", "state_abb", "state_fips",
            "county_fips", "drop", "race_big",
            "hispanic", "sex_orig", "age_orig",
            "pop_est"
        )
    ),
    col_types = "ncccnnnnnn"
)

## Clean up 1999-2024 data ----
## Remove rows and columns
pop_1999_2024_df <- pop_1999_2024_df |>
    dplyr::filter(
        year >= 1999,
        state_abb != "KR"
    ) |>
    dplyr::select(-drop, -county_fips)

## Reorganize age
pop_1999_2024_df <- pop_1999_2024_df |>
    dplyr::mutate(age_group = dplyr::case_when(
        age_orig %in% 0:1 ~ 0,
        age_orig %in% 2:17 ~ (age_orig - 1) * 5,
        age_orig %in% 18:19 ~ 85,
        .default = NA_real_
    ))

## Relabel sex
pop_1999_2024_df <- pop_1999_2024_df |>
    dplyr::mutate(sex = dplyr::case_when(
        sex_orig == 1 ~ "male",
        sex_orig == 2 ~ "female",
        .default = NA_character_
    ))

## Create bigger race-ethnicity categories
pop_1999_2024_df <- pop_1999_2024_df |>
    dplyr::mutate(race_eth = dplyr::case_when(
        hispanic == 1 ~ "hispanic",
        hispanic == 0 & race_big == 1 ~ "nhw",
        hispanic == 0 & race_big == 2 ~ "nhb",
        hispanic == 0 & race_big == 3 ~ "nhaian",
        hispanic == 0 & race_big == 4 ~ "nhapi",
        .default = "unknown"
    ))

## Aggregate by year-state-race-ethnicity-sex-age
pop_1999_2024_df <- pop_1999_2024_df |>
    dplyr::group_by(year,
                    state_abb,
                    state_fips, 
                    sex, 
                    race_eth,
                    age_group) |>
    dplyr::summarize(pop_est = sum(pop_est), 
                     .groups = "drop")

## Expand out to get all combinations of year-state-sex-race-ethnicity-age
pops_1999_2024_long <- pop_1999_2024_df |>
    tidyr::expand(year, 
                  tidyr::nesting(state_abb, state_fips), 
                  sex, 
                  race_eth,
                  age_group) |>
    dplyr::left_join(pop_1999_2024_df,
        by = c("year", 
               "state_abb",
               "state_fips",
               "sex", 
               "race_eth",
               "age_group")
    )

pops_1999_2024_long <- pops_1999_2024_long |>
    dplyr::mutate(pop_est = dplyr::if_else(is.na(pop_est), 0, pop_est))

## Save ----
saveRDS(
    pops_1999_2024_long |>
        dplyr::filter(race_eth != "unknown"),
    here::here("data", "pop_est_collapsed_long.RDS"),
    compress = "xz"
)

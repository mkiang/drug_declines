## 04_calculate_overdispersion_parameter.R ----
##
## Calculates overdispersion parameter (theta) for negative binomial draws
## by state, race, sex, and age group for Monte Carlo simulations.
##
## Inputs:
##   - data_private/analytic_data.RDS
##
## Outputs:
##   - data_private/overdispersion_parameters.RDS

## Imports ----
library(here)
library(tidyverse)

## Save ----
analytic_df <- readRDS(here::here("data_private", "analytic_data.RDS"))

theta_df <- analytic_df |>
    dplyr::filter(death_type %in% c("all_drugs", "nondrug")) |>
    dplyr::group_by(year,
                    state_abb,
                    state_fips, 
                    state_name, 
                    race_eth, 
                    sex, 
                    age_group) |>
    dplyr::summarize(n_deaths = sum(n_deaths)) |>
    dplyr::group_by(state_abb, 
                    state_fips,
                    state_name,
                    race_eth, 
                    sex, 
                    age_group) |>
    dplyr::summarize(
        mu = mean(n_deaths),
        var = stats::var(n_deaths),
        .groups = "drop"
    ) |>
    dplyr::mutate(theta = (mu^2) / (var - mu)) |>
    ## We want to take the most conservative approach so if there is
    ## *under*dispersion, assume Poisson variance, else assume negbin. Under-
    ## dispersion is likely just due to very small sample size (so we want
    ## more uncertainty).
    dplyr::mutate(theta = dplyr::if_else(theta <= 0 | is.na(theta), 1000000, theta))

### Save ----
saveRDS(theta_df,
    here::here("data_private", "overdispersion_parameters.RDS"),
    compress = "xz"
)

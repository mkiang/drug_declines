## 05_calculate_and_simulate_rates.R ----
##
## Calculates age-standardized rates and simulates Monte Carlo uncertainty
## intervals via negative binomial draws. Uses matrix operations for speed.
## I verified the output between the two versions of the files are the same.
##
## Inputs:
##   - code/utils.R
##   - data_private/analytic_data.RDS
##   - data_private/overdispersion_parameters.RDS
##
## Outputs:
##   - temp_output/age_std_rates/simulated_rates_*.RDS
##   - data_private/age_standardized_rates.RDS

## Imports ----
library(here)
library(tidyverse)
library(fs)
library(mirai)
library(matrixStats)
source(here::here("code", "utils.R"))

## Options ----
RNGkind("L'Ecuyer-CMRG")

## CONSTANTS ----
N_SIM <- 10000
N_CORE <- 14
set.seed(94304)

## Data ----
analytic_df <- readRDS(here::here("data_private", "analytic_data.RDS"))
theta_df <- readRDS(here::here("data_private", "overdispersion_parameters.RDS"))

## Age-specific rates, adding a national estimate
age_specific_df <- dplyr::bind_rows(
    analytic_df,
    analytic_df |>
        dplyr::mutate(
            state_fips = "99",
            state_name = "Whole US",
            state_abb = "US"
        ) |>
        dplyr::group_by(
            year,
            state_fips,
            sex,
            race_eth,
            age_group,
            age_cat,
            death_type,
            state_name,
            state_abb
        ) |>
        dplyr::summarize(
            n_deaths = sum(n_deaths, na.rm = TRUE),
            pop_est = sum(pop_est, na.rm = TRUE),
            pop_std = mean(pop_std),
            unitw = mean(unitw),
            .groups = "drop"
        ) |>
        dplyr::mutate(
            mortality_rate = n_deaths / pop_est,
            .before = n_deaths
        )
) |>
    dplyr::arrange(
        race_eth,
        sex,
        death_type,
        state_fips,
        year,
        age_cat
    )

rm(analytic_df)

### Impute areas with zero population ----
age_specific_df <- age_specific_df |>
    dplyr::mutate(mortality_rate = dplyr::if_else(!is.finite(mortality_rate),
        0,
        mortality_rate
    ))

age_specific_df <- age_specific_df |>
    dplyr::left_join(
        theta_df |>
            dplyr::select(-mu, -var, -state_name, -state_fips),
        by = c("state_abb", "sex", "race_eth", "age_group")
    )

## Calculate age-standardized rates ----
age_std_df <- age_specific_df |>
    dplyr::group_by(
        year,
        state_fips,
        sex,
        race_eth,
        death_type,
        state_name,
        state_abb
    ) |>
    dplyr::summarize(
        n_deaths = sum(n_deaths, na.rm = TRUE),
        std_rate = stats::weighted.mean(mortality_rate, w = unitw),
        population = sum(pop_est)
    ) |>
    dplyr::ungroup() |>
    dplyr::arrange(
        race_eth,
        sex,
        death_type,
        state_fips,
        year
    )

## Grid for monte carlo simulations ----
param_grid <- age_std_df |>
    dplyr::select(death_type, sex, race_eth) |>
    dplyr::distinct() |>
    dplyr::arrange(sex, race_eth, death_type)

## One L'Ecuyer stream per grid row. The daemons do not inherit the main
## process seed, so each task carries its own. Streams follow grid position,
## which the arrange() above fixes, so a task draws the same numbers whether or
## not the other tasks run.
task_seeds <- vector("list", NROW(param_grid))
stream <- .Random.seed
for (i in seq_len(NROW(param_grid))) {
    task_seeds[[i]] <- stream
    stream <- parallel::nextRNGStream(stream)
}

mirai::daemons(n = N_CORE)
on.exit(mirai::daemons(n = 0), add = TRUE)

holder <- vector("list", NROW(param_grid))
for (i in seq_len(NROW(param_grid))) {
    death_x <- param_grid$death_type[i]
    sex_x <- param_grid$sex[i]
    race_x <- param_grid$race_eth[i]

    f_path <- here::here(
        "temp_output",
        "age_std_rates",
        sprintf(
            "simulated_rates_%s_%s_%s.RDS",
            death_x,
            sex_x,
            race_x
        )
    )

    ## Skip if we've made this file already
    if (fs::file_exists(f_path)) {
        next
    }

    ## Filter on main process — only the small sub_df goes to worker
    sub_df <- age_specific_df |>
        dplyr::filter(state_abb != "US") |>
        dplyr::filter(
            death_type == death_x,
            sex == sex_x,
            race_eth == race_x
        ) |>
        dplyr::select(
            year,
            state_abb,
            age_group,
            n_deaths,
            pop_est,
            unitw,
            theta
        )

    holder[[i]] <- mirai::mirai(
        {
            assign(".Random.seed", task_seed, envir = globalenv())
            result <- sim_fn(sub_df, n_sims = n_sim) |>
                dplyr::mutate(
                    sex = sex_val,
                    death_type = death_val,
                    race_eth = race_val,
                    .before = 1
                )
            fs::dir_create(dirname(save_path))
            saveRDS(result, save_path, compress = "xz")
        },
        sim_fn = return_simulated_std_rate_optimized,
        sub_df = sub_df,
        n_sim = N_SIM,
        task_seed = task_seeds[[i]],
        sex_val = sex_x,
        death_val = death_x,
        race_val = race_x,
        save_path = f_path
    )
}

## Wait for all tasks to complete ----
for (i in seq_along(holder)) {
    if (!is.null(holder[[i]])) holder[[i]][]
}

## Clean up ----
mirai::daemons(n = 0)

### Read simulation results back in ----
sims_df <- purrr::map(
    .x = fs::dir_ls(here::here("temp_output", "age_std_rates"),
        type = "file",
        glob = "*.RDS",
        recurse = FALSE
    ),
    .f = readRDS
) |>
    dplyr::bind_rows()

### Reshape age-standardized results to match the simulation output
age_std_long <- dplyr::bind_rows(
    age_std_df |>
        dplyr::mutate(measure = "age_std_rate", .before = 1) |>
        dplyr::rename(value = std_rate),
    age_std_df |>
        dplyr::mutate(measure = "delta_rate", .before = 1) |>
        dplyr::group_by(measure, state_fips, sex, race_eth, death_type) |>
        dplyr::arrange(measure, sex, race_eth, death_type, state_fips, year) |>
        dplyr::mutate(value = std_rate - dplyr::lag(std_rate)) |>
        dplyr::filter(year > min(year)) |>
        dplyr::ungroup() |>
        dplyr::select(-std_rate),
    age_std_df |>
        dplyr::mutate(measure = "cume_delta", .before = 1) |>
        dplyr::group_by(measure, state_fips, sex, race_eth, death_type) |>
        dplyr::arrange(measure, sex, race_eth, death_type, state_fips, year) |>
        dplyr::mutate(value = std_rate - dplyr::lag(std_rate)) |>
        dplyr::mutate(value = dplyr::if_else(is.na(value), 0, value)) |>
        dplyr::mutate(value = cumsum(value)) |>
        dplyr::filter(year > min(year)) |>
        dplyr::ungroup() |>
        dplyr::select(-std_rate)
) |>
    dplyr::left_join(sims_df,
        by = c("measure", "year", "state_abb", "sex", "death_type", "race_eth")
    )

## Save ----
saveRDS(age_std_long,
    here::here("data_private", "age_standardized_rates.RDS"),
    compress = "xz"
)

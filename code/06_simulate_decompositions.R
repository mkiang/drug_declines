## 06_simulate_decompositions.R ----
##
## Runs Monte Carlo simulations of Kitagawa decompositions for
## national-rate and race-specific targets across decline periods. Saves
## each batch as a parquet file.
##
## Inputs:
##   - code/utils.R
##   - data_private/analytic_data.RDS
##   - data_private/overdispersion_parameters.RDS
##
## Outputs:
##   - temp_output/decomposition_sims/national_rate/{year}/*.parquet
##   - temp_output/decomposition_sims/race_specific/{year}/*.parquet

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(arrow)
library(doParallel)
library(doRNG)
library(foreach)
source(here::here("code", "utils.R"))

## CONSTANTS ----
YEARS <- c(2018, 2023, 2024)
RR_YEARS <- c(2017, 2022) # Additional years for getting RR's (race-only)
FORCE_REFRESH <- TRUE
NCORES <- 14
BATCH_SIZE <- 50
N_BATCH <- 200
set.seed(94304)

## Data ----
analytic_df_full <- readRDS(here::here("data_private", "analytic_data.RDS"))
theta_df <- readRDS(here::here("data_private", "overdispersion_parameters.RDS"))
analytic_df <- analytic_df_full |>
    dplyr::filter(
        death_type != "nondrug",
        death_type != "all_drugs",
        death_type != "all_fentanyl",
        death_type != "non_fentanyl",
        death_type != "unspecified",
        sex != "all",
        race_eth != "all"
    ) |>
    dplyr::filter(year %in% c(YEARS, YEARS - 1, RR_YEARS, RR_YEARS - 1)) |>
    dplyr::left_join(
        theta_df |>
            dplyr::select(-mu, -var),
        by = c("state_abb",
               "state_fips",
               "state_name",
               "race_eth", 
               "sex",
               "age_group")
    )

## Clean up
rm(analytic_df_full, theta_df)
gc()

## Run decomposition on a bunch of simulated deaths ----
decomp_grid <- tidyr::expand_grid(
    batch = 1:N_BATCH,
    year = YEARS,
    decomp_target = c("national_rate", "race_specific")
) |>
    dplyr::bind_rows(
        tidyr::expand_grid(
            batch = 1:N_BATCH,
            year = RR_YEARS,
            decomp_target = c("race_specific")
        )
    ) |>
    dplyr::mutate(f_path = here::here(
        "temp_output",
        "decomposition_sims",
        decomp_target,
        year,
        sprintf(
            "%s_y%04d_decomp_sim_batch%03d.parquet",
            decomp_target,
            year,
            batch
        )
    )) |>
    dplyr::sample_frac()

## Set up parallelization
## NOTE: Keep preschedule = FALSE here so that each worker offloads the
## aggregated file before continuing the next batch. Else memory usage 
## accumulates very quickly. 
doParallel::registerDoParallel(cores = NCORES)

foreach::foreach(i = 1:NROW(decomp_grid),
                 .options.multicore = list(preschedule = FALSE)) %dorng% {
    f_path <- decomp_grid$f_path[i]
    batch_x <- decomp_grid$batch[i]
    end_year <- decomp_grid$year[i]
    start_year <- end_year - 1
    decomp_target <- decomp_grid$decomp_target[i]

    if (!fs::file_exists(f_path) || FORCE_REFRESH) {
        ## Subset rows
        temp_df <- analytic_df |>
            dplyr::filter(year %in% start_year:end_year) |>
            dplyr::filter(sex %in% c("male", "female")) |>
            dplyr::filter(race_eth %in% c(
                "hispanic",
                "nhaian",
                "nhapi",
                "nhb",
                "nhw"
            ))

        ## Create a subpopulation identifier
        temp_df <- temp_df |>
            tidyr::unite(
                col = subpop,
                sex,
                race_eth,
                sep = "-",
                remove = FALSE
            )

        ## Subset and rename columns
        ### Decomposition target column
        if (decomp_target == "national_rate") {
            temp_df <- temp_df |>
                dplyr::rename(pi = pop_prop_national)
        } else if (decomp_target == "race_specific") {
            temp_df <- temp_df |>
                dplyr::rename(pi = pop_prop_race)
        }

        temp_holder <- vector("list", BATCH_SIZE)

        for (j in 1:BATCH_SIZE) {
            ## Simulate a draw for n_deaths, reshape for decompose_rate()
            temp_x <- temp_df |>
                dplyr::mutate(
                    n_deaths = purrr::map2_int(
                        n_deaths,
                        theta,
                        ~ suppressWarnings(stats::rnbinom(1, size = .y, mu = .x))
                    )
                ) |>
                dplyr::transmute(
                    year = year,
                    subpop,
                    geography = state_name,
                    age = age_group,
                    cause = death_type,
                    n_deaths,
                    population = pop_est,
                    mx = n_deaths / population,
                    pi,
                    C = unitw
                )

            ## Run decomp
            temp_result <- decompose_rate(temp_x)

            ## Rename columns back and add back in age/state columns
            temp_holder[[j]] <- temp_result |>
                tidyr::separate(subpop,
                    into = c("sex", "race_eth"),
                    sep = "-"
                ) |>
                dplyr::left_join(
                    temp_df |>
                        dplyr::select(
                            state_name,
                            state_abb,
                            state_fips,
                            age_group,
                            age_cat
                        ) |>
                        dplyr::distinct(),
                    by = c(
                        "geography" = "state_name",
                        "age" = "age_group"
                    )
                ) |>
                dplyr::transmute(
                    batch_id = batch_x,
                    sim_id = j,
                    decomp_target = decomp_target,
                    year_i = start_year,
                    year_j = end_year,
                    state_fips,
                    state_name = geography,
                    state_abb,
                    sex,
                    race_eth,
                    age_group = age,
                    age_cat,
                    death_type = cause,
                    decomp_component = component,
                    contribution
                )
        }

        ## Fill in NA's (which are areas with no population or no deaths)
        temp_holder <- temp_holder |>
            dplyr::bind_rows() |>
            dplyr::mutate(contribution = dplyr::if_else(is.na(contribution), 0, contribution))

        ## Collapse the age groups a bit to save space (we don't use 5-year
        ## bins anyways)
        temp_holder <- temp_holder |>
            aggregate_age_groups() |>
            dplyr::group_by(
                batch_id,
                sim_id,
                decomp_target,
                year_i,
                year_j,
                state_fips,
                state_name,
                state_abb,
                sex,
                race_eth,
                age_group_big,
                age_cat_big,
                death_type,
                decomp_component
            ) |>
            dplyr::summarize(contribution = sum(contribution), .groups = "drop") |>
            dplyr::arrange(
                decomp_target,
                decomp_component,
                race_eth,
                sex,
                age_cat_big,
                death_type,
                state_abb,
                year_i
            )

        ## Save
        fs::dir_create(dirname(f_path))
        arrow::write_parquet(temp_holder, f_path)

        rm(temp_x, temp_result, temp_holder, temp_df)
    }
}

## Close up ----
doParallel::stopImplicitCluster()
closeAllConnections()

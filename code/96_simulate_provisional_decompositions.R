## 96_simulate_provisional_decompositions.R ----
##
## Runs Monte Carlo simulations of Kitagawa decompositions of the provisional
## declines for the national rate, race-specific rates, and states, and saves
## the simulated age-standardized rates. Saves each batch as a parquet file.
##
## Inputs:
##   - code/utils.R
##   - code/utils_provisional.R
##   - data_private/provisional/analytic_data_provisional.RDS
##   - data_private/provisional/overdispersion_provisional.RDS
##
## Outputs:
##   - temp_output/provisional_sims/{output}/{comparison}/*.parquet

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(arrow)
library(doParallel)
library(doRNG)
library(foreach)
source(here::here("code", "utils.R"))
source(here::here("code", "utils_provisional.R"))

## CONSTANTS ----
FORCE_REFRESH <- TRUE
NCORES <- 14
BATCH_SIZE <- 50
N_BATCH <- 200
MAX_TRIES <- 1000
N_COLS <- c("n_all_drugs", "n_t40_4", "n_t50_9", "n_t50_9_and_t40_4")
set.seed(94304)

## Helper functions ----
## Suppressed cells hold 1-9 deaths. Draw each one, redrawing until the four
## filters are consistent (subsets no larger than their supersets).
fill_suppressed_cells <- function(df) {
    obs <- as.matrix(df[N_COLS])
    is_supp <- is.na(obs)
    todo <- rowSums(is_supp) > 0

    for (i in seq_len(MAX_TRIES)) {
        if (!any(todo)) {
            break
        }
        idx <- which(todo)
        cur <- obs[idx, , drop = FALSE]
        supp_x <- is_supp[idx, , drop = FALSE]
        cur[supp_x] <- sample.int(9, sum(supp_x), replace = TRUE)
        ok <- cur[, 2] <= cur[, 1] &
            cur[, 3] <= cur[, 1] &
            cur[, 4] <= pmin(cur[, 2], cur[, 3]) &
            cur[, 1] - cur[, 2] - cur[, 3] + cur[, 4] >= 0
        obs[idx[ok], ] <- cur[ok, , drop = FALSE]
        todo[idx[ok]] <- FALSE
    }
    if (any(todo)) {
        stop("Suppressed cells could not be filled consistently")
    }

    df[N_COLS] <- as.data.frame(obs)
    df
}

## Fentanyl-involved is any T40.4; unspecified is T50.9 without T40.4
derive_drug_groups <- function(df, key_cols) {
    df |>
        dplyr::mutate(
            `fentanyl-involved` = n_t40_4,
            unspecified = n_t50_9 - n_t50_9_and_t40_4,
            `non-fentanyl` = n_all_drugs - n_t40_4 - unspecified
        ) |>
        tidyr::pivot_longer(
            cols = c(`fentanyl-involved`, `non-fentanyl`, unspecified),
            names_to = "fentanyl_involved",
            values_to = "n_deaths"
        ) |>
        dplyr::group_by(dplyr::across(dplyr::all_of(
            c("period", key_cols, "fentanyl_involved")
        ))) |>
        dplyr::summarize(n_deaths = sum(n_deaths), .groups = "drop")
}

## One simulated set of deaths: fill, derive, adjust, then negative binomial
draw_deaths <- function(deaths_df, theta_df, ratio_df, key_cols) {
    temp_df <- deaths_df |>
        fill_suppressed_cells() |>
        derive_drug_groups(key_cols)

    if (!is.null(ratio_df)) {
        temp_df <- temp_df |>
            dplyr::left_join(ratio_df, by = intersect(
                names(ratio_df),
                c("period", key_cols)
            )) |>
            dplyr::mutate(
                ratio = dplyr::case_when(
                    is.na(ratio_all) ~ 1,
                    fentanyl_involved == "fentanyl-involved" ~ ratio_t40_4,
                    .default = ratio_non_t40_4
                ),
                n_deaths = n_deaths * ratio
            ) |>
            dplyr::select(-dplyr::starts_with("ratio"))
    }

    temp_df <- temp_df |>
        dplyr::mutate(year = dplyr::if_else(period == "2023", 2023, 2024)) |>
        dplyr::left_join(
            theta_df,
            by = c("year", key_cols, "fentanyl_involved")
        )
    if (anyNA(temp_df$theta)) {
        stop("Some cells have no overdispersion parameter")
    }

    temp_df |>
        dplyr::mutate(
            n_deaths = suppressWarnings(stats::rnbinom(
                dplyr::n(),
                size = theta,
                mu = n_deaths
            ))
        ) |>
        dplyr::select(-year, -theta)
}

## Age-standardized rates by race-ethnicity and drug group, plus totals
calculate_std_rates <- function(nat_x) {
    death_x <- dplyr::bind_rows(
        nat_x,
        nat_x |>
            dplyr::mutate(cause = "all_drugs")
    ) |>
        dplyr::select(year, race_eth, sex, age, cause, n_deaths)
    death_x <- dplyr::bind_rows(
        death_x,
        death_x |>
            dplyr::mutate(race_eth = "all")
    ) |>
        dplyr::group_by(year, race_eth, age, cause) |>
        dplyr::summarize(n_deaths = sum(n_deaths), .groups = "drop")

    pop_x <- nat_x |>
        dplyr::distinct(year, race_eth, sex, age, population, C)
    pop_x <- dplyr::bind_rows(
        pop_x,
        pop_x |>
            dplyr::mutate(race_eth = "all")
    ) |>
        dplyr::group_by(year, race_eth, age, C) |>
        dplyr::summarize(population = sum(population), .groups = "drop")

    death_x |>
        dplyr::left_join(pop_x, by = c("year", "race_eth", "age")) |>
        dplyr::group_by(year, race_eth, cause) |>
        dplyr::summarize(
            std_rate = sum(C * n_deaths / population) * 100000,
            .groups = "drop"
        )
}

## Data ----
analytic_list <- readRDS(
    here::here(
        "data_private",
        "provisional",
        "analytic_data_provisional.RDS"
    )
)
theta_list <- readRDS(
    here::here(
        "data_private",
        "provisional",
        "overdispersion_provisional.RDS"
    )
)

## Comparisons ----
## Consecutive calendar years, and the latest 12 months against the same
## months a year earlier (with and without the VSRR delay adjustment)
period_vec <- unique(analytic_list$national_deaths$period)
year_vec <- sort(stringr::str_subset(period_vec, "^\\d{4}$"))
latest_window <- max(stringr::str_subset(period_vec, "^12mo_ending_"))

comparison_df <- dplyr::bind_rows(
    tibble::tibble(
        comparison = sprintf(
            "annual_%s_%s",
            utils::head(year_vec, -1),
            year_vec[-1]
        ),
        period_i = utils::head(year_vec, -1),
        period_j = year_vec[-1],
        vsrr_adjusted = FALSE
    ),
    tibble::tibble(
        comparison = c("latest", "latest_vsrr"),
        period_i = return_prior_window(latest_window),
        period_j = latest_window,
        vsrr_adjusted = c(FALSE, TRUE)
    )
)

## Run decomposition on a bunch of simulated deaths ----
sim_grid <- tidyr::expand_grid(
    batch = 1:N_BATCH,
    comparison_df
) |>
    dplyr::mutate(f_path = here::here(
        "temp_output",
        "provisional_sims",
        "national_rate",
        comparison,
        sprintf("national_rate_%s_batch%03d.parquet", comparison, batch)
    )) |>
    dplyr::sample_frac()

## Make directories up front so workers do not race to create them
tidyr::expand_grid(
    output = c("national_rate", "race_specific", "state", "std_rates"),
    comparison = comparison_df$comparison
) |>
    purrr::pwalk(\(output, comparison) {
        fs::dir_create(here::here(
            "temp_output",
            "provisional_sims",
            output,
            comparison
        ))
    })

doParallel::registerDoParallel(cores = NCORES)

foreach::foreach(i = 1:NROW(sim_grid),
                 .options.multicore = list(preschedule = FALSE)) %dorng% {
    batch_x <- sim_grid$batch[i]
    comparison_x <- sim_grid$comparison[i]
    period_i <- sim_grid$period_i[i]
    period_j <- sim_grid$period_j[i]
    f_paths <- purrr::map_chr(
        c("national_rate", "race_specific", "state", "std_rates"),
        \(x) {
            here::here(
                "temp_output",
                "provisional_sims",
                x,
                comparison_x,
                sprintf("%s_%s_batch%03d.parquet", x, comparison_x, batch_x)
            )
        }
    )

    if (!fs::file_exists(sim_grid$f_path[i]) || FORCE_REFRESH) {
        ## Subset rows
        nat_deaths <- analytic_list$national_deaths |>
            dplyr::filter(period %in% c(period_i, period_j))
        state_deaths <- analytic_list$state_deaths |>
            dplyr::filter(period %in% c(period_i, period_j))
        nat_pop <- analytic_list$national_pop |>
            dplyr::filter(period %in% c(period_i, period_j))
        state_pop <- analytic_list$state_pop |>
            dplyr::filter(period %in% c(period_i, period_j))

        if (sim_grid$vsrr_adjusted[i]) {
            nat_ratio <- analytic_list$vsrr_ratios |>
                dplyr::filter(state_abb == "US") |>
                dplyr::select(-state_abb)
            state_ratio <- analytic_list$vsrr_ratios |>
                dplyr::filter(state_abb != "US")
        } else {
            nat_ratio <- NULL
            state_ratio <- NULL
        }

        holder <- vector("list", BATCH_SIZE)

        for (j in 1:BATCH_SIZE) {
            ## Simulate a draw of national deaths, reshape for decompose_rate()
            nat_x <- nat_deaths |>
                draw_deaths(
                    theta_list$national,
                    nat_ratio,
                    c("race_eth", "sex", "age_group")
                ) |>
                dplyr::left_join(
                    nat_pop,
                    by = c("period", "race_eth", "sex", "age_group")
                ) |>
                dplyr::transmute(
                    year = dplyr::if_else(period == period_i, 1, 2),
                    subpop = paste(sex, race_eth, sep = "-"),
                    race_eth,
                    sex,
                    geography = "US",
                    age = age_group,
                    cause = fentanyl_involved,
                    n_deaths,
                    population = pop_est,
                    mx = n_deaths / population,
                    pi_national = pop_prop_national,
                    pi_race = pop_prop_race,
                    C = unitw
                )

            ## Same for states, by ten-year age group
            state_x <- state_deaths |>
                draw_deaths(
                    theta_list$state,
                    state_ratio,
                    c("state_abb", "age_group")
                ) |>
                dplyr::left_join(
                    state_pop,
                    by = c("period", "state_abb", "age_group")
                ) |>
                dplyr::transmute(
                    year = dplyr::if_else(period == period_i, 1, 2),
                    subpop = "all",
                    geography = state_abb,
                    age = age_group,
                    cause = fentanyl_involved,
                    n_deaths,
                    population = pop_est,
                    mx = n_deaths / population,
                    pi = pop_prop_national,
                    C = unitw
                )

            ## Run decomps
            holder[[j]] <- list(
                national_rate = nat_x |>
                    dplyr::rename(pi = pi_national) |>
                    decompose_rate(),
                race_specific = nat_x |>
                    dplyr::rename(pi = pi_race) |>
                    decompose_rate(),
                state = decompose_rate(state_x),
                std_rates = calculate_std_rates(nat_x)
            ) |>
                purrr::map(\(x) {
                    dplyr::mutate(x, batch_id = batch_x, sim_id = j)
                })
        }

        ## Collapse age and rename back, then save each output
        sims <- purrr::map(
            c("national_rate", "race_specific", "state", "std_rates"),
            \(x) {
                dplyr::bind_rows(purrr::map(holder, x))
            }
        ) |>
            rlang::set_names(c(
                "national_rate",
                "race_specific",
                "state",
                "std_rates"
            ))

        for (x in c("national_rate", "race_specific")) {
            sims[[x]] <- sims[[x]] |>
                tidyr::separate(
                    subpop,
                    into = c("sex", "race_eth"),
                    sep = "-"
                ) |>
                dplyr::rename(age_group = age) |>
                aggregate_age_groups() |>
                dplyr::group_by(
                    batch_id,
                    sim_id,
                    sex,
                    race_eth,
                    age_group_big,
                    age_cat_big,
                    fentanyl_involved = cause,
                    decomp_component = component
                ) |>
                dplyr::summarize(
                    contribution = sum(contribution, na.rm = TRUE),
                    .groups = "drop"
                )
        }

        sims$state <- sims$state |>
            dplyr::group_by(
                batch_id,
                sim_id,
                state_abb = geography,
                fentanyl_involved = cause,
                decomp_component = component
            ) |>
            dplyr::summarize(
                contribution = sum(contribution, na.rm = TRUE),
                .groups = "drop"
            )

        sims$std_rates <- sims$std_rates |>
            dplyr::mutate(
                period = dplyr::if_else(year == 1, period_i, period_j)
            ) |>
            dplyr::select(-year)

        sims <- purrr::map(sims, \(x) {
            dplyr::mutate(
                x,
                comparison = comparison_x,
                period_i = period_i,
                period_j = period_j,
                .before = 1
            )
        })

        ## Save
        purrr::walk2(sims, f_paths, arrow::write_parquet)

        rm(nat_x, state_x, holder, sims)
    }
}

## Close up ----
doParallel::stopImplicitCluster()
closeAllConnections()

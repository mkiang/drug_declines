## utils.R ----
##
## Shared utility functions for the drug declines project: decomposition,
## simulation, death flagging, categorization, and spatial correlation helpers.
##
## Inputs:
##    --
## Outputs:
##    --

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(adespatial)
library(spdep)
library(sf)
library(wCorr)
library(matrixStats)
library(writexl)

## Helper functions ----

#' Compute MSR-adjusted p-value for population-weighted Spearman correlation
#'
#' Generates spatially-constrained permutations of x via adespatial::msr(),
#' computes null distribution of weighted Spearman rho, returns two-sided
#' p-value with Phipson-Smyth correction.
#'
#' @param x numeric vector of exposure values
#' @param y numeric vector of outcome values
#' @param w numeric vector of population weights
#' @param listw spatial weights list (from spdep)
#' @param n_msr number of MSR permutations (default 100000)
#' @returns list with rho_obs and msr_pval
compute_msr_pval <- function(x, y, w, listw, n_msr = 100000) {
    rho_obs <- tryCatch(
        wCorr::weightedCorr(x = x, y = y, weights = w, method = "Spearman"),
        error = function(e) NA_real_
    )
    if (is.na(rho_obs)) {
        return(list(rho_obs = NA_real_, msr_pval = NA_real_))
    }

    x_msr <- adespatial::msr(x = x, listwORorthobasis = listw, nrepet = n_msr)

    rho_null <- vapply(seq_len(n_msr), function(i) {
        tryCatch(
            wCorr::weightedCorr(
                x = x_msr[, i], y = y, weights = w, method = "Spearman"
            ),
            error = function(e) NA_real_
        )
    }, numeric(1))
    rho_null <- rho_null[!is.na(rho_null)]

    n_extreme <- sum(abs(rho_null) >= abs(rho_obs))
    msr_pval <- (n_extreme + 1) / (length(rho_null) + 1)

    list(rho_obs = rho_obs, msr_pval = msr_pval)
}

#' Build spatial weights for a subset of states (k-nearest neighbors)
#'
#' @param state_abbs character vector of state abbreviations to include
#' @param centroids_df data frame with state_abb, st_lon, st_lat columns
#' @param k number of nearest neighbors (default 5)
#' @returns spdep listw object
build_weights_subset <- function(state_abbs, centroids_df, k = 5) {
    sub_centroids <- centroids_df |> dplyr::filter(state_abb %in% state_abbs)
    sub_sf <- sf::st_as_sf(
        sub_centroids,
        coords = c("st_lon", "st_lat"), crs = 4326
    )
    sub_coords <- sf::st_coordinates(sub_sf)
    k_use <- min(k, nrow(sub_centroids) - 1)
    ## longlat = TRUE is required -- these are degrees, and the default ranks
    ## neighbors by Euclidean distance in degree space.
    sub_knn <- spdep::knearneigh(sub_coords, k = k_use, longlat = TRUE)
    sub_nb <- spdep::knn2nb(sub_knn)
    spdep::nb2listw(sub_nb, style = "W")
}

## Death flagging functions ----

#' Flag deaths involving only unspecified drugs
#'
#' @param df data frame with drug_death, n_drugs, unspecified_drug_present
#' @returns df with flag_unspecified_alone column
flag_unspecified_death <- function(df) {
    df |>
        dplyr::mutate(flag_unspecified_alone = dplyr::case_when(
            drug_death == 1 &
                n_drugs == 1 &
                unspecified_drug_present == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving fentanyl alone (or fentanyl + unspecified)
#'
#' @param df data frame with drug_death, fentanyl_present, n_drugs,
#'   unspecified_drug_present
#' @returns df with flag_fentanyl_alone column
flag_fentanyl_death <- function(df) {
    df |>
        dplyr::mutate(flag_fentanyl_alone = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                n_drugs == 1 ~ 1,
            drug_death == 1 &
                fentanyl_present == 1 &
                unspecified_drug_present == 1 &
                n_drugs == 2 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving benzodiazepines alone
#'
#' @param df data frame with drug_death, benzo_present, n_drugs
#' @returns df with flag_benzo_alone column
flag_benzo_death <- function(df) {
    df |>
        dplyr::mutate(flag_benzo_alone = dplyr::case_when(
            drug_death == 1 &
                benzo_present == 1 &
                n_drugs == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving cocaine alone
#'
#' @param df data frame with drug_death, cocaine_present, n_drugs
#' @returns df with flag_cocaine_alone column
flag_cocaine_death <- function(df) {
    df |>
        dplyr::mutate(flag_cocaine_alone = dplyr::case_when(
            drug_death == 1 &
                cocaine_present == 1 &
                n_drugs == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving heroin alone
#'
#' @param df data frame with drug_death, heroin_present, n_drugs
#' @returns df with flag_heroin_alone column
flag_heroin_death <- function(df) {
    df |>
        dplyr::mutate(flag_heroin_alone = dplyr::case_when(
            drug_death == 1 &
                heroin_present == 1 &
                n_drugs == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving methadone alone
#'
#' @param df data frame with drug_death, methadone_present, n_drugs
#' @returns df with flag_methadone_alone column
flag_methadone_death <- function(df) {
    df |>
        dplyr::mutate(flag_methadone_alone = dplyr::case_when(
            drug_death == 1 &
                methadone_present == 1 &
                n_drugs == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving methamphetamine alone
#'
#' @param df data frame with drug_death, meth_present, n_drugs
#' @returns df with flag_meth_alone column
flag_meth_death <- function(df) {
    df |>
        dplyr::mutate(flag_meth_alone = dplyr::case_when(
            drug_death == 1 &
                meth_present == 1 &
                n_drugs == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving prescription opioids alone
#'
#' @param df data frame with drug_death, prescription_opioid_present, n_drugs
#' @returns df with flag_prescription_alone column
flag_prescription_death <- function(df) {
    df |>
        dplyr::mutate(flag_prescription_alone = dplyr::case_when(
            drug_death == 1 &
                prescription_opioid_present == 1 &
                n_drugs == 1 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving fentanyl + benzodiazepine (with or without unspecified)
#'
#' @param df data frame with drug_death, fentanyl_present, benzo_present,
#'   n_drugs, unspecified_drug_present
#' @returns df with flag_fentanyl_benzo column
flag_fentanyl_benzo_death <- function(df) {
    df |>
        dplyr::mutate(flag_fentanyl_benzo = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                benzo_present == 1 &
                n_drugs == 2 ~ 1,
            drug_death == 1 &
                fentanyl_present == 1 &
                benzo_present == 1 &
                unspecified_drug_present == 1 &
                n_drugs == 3 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving fentanyl + cocaine (with or without unspecified)
#'
#' @param df data frame with drug_death, fentanyl_present, cocaine_present,
#'   n_drugs, unspecified_drug_present
#' @returns df with flag_fentanyl_cocaine column
flag_fentanyl_cocaine_death <- function(df) {
    df |>
        dplyr::mutate(flag_fentanyl_cocaine = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                cocaine_present == 1 &
                n_drugs == 2 ~ 1,
            drug_death == 1 &
                fentanyl_present == 1 &
                cocaine_present == 1 &
                unspecified_drug_present == 1 &
                n_drugs == 3 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving fentanyl + heroin (with or without unspecified)
#'
#' @param df data frame with drug_death, fentanyl_present, heroin_present,
#'   n_drugs, unspecified_drug_present
#' @returns df with flag_fentanyl_heroin column
flag_fentanyl_heroin_death <- function(df) {
    df |>
        dplyr::mutate(flag_fentanyl_heroin = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                heroin_present == 1 &
                n_drugs == 2 ~ 1,
            drug_death == 1 &
                fentanyl_present == 1 &
                heroin_present == 1 &
                unspecified_drug_present == 1 &
                n_drugs == 3 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving fentanyl + methamphetamine (with or without unspecified)
#'
#' @param df data frame with drug_death, fentanyl_present, meth_present,
#'   n_drugs, unspecified_drug_present
#' @returns df with flag_fentanyl_meth column
flag_fentanyl_meth_death <- function(df) {
    df |>
        dplyr::mutate(flag_fentanyl_meth = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                meth_present == 1 &
                n_drugs == 2 ~ 1,
            drug_death == 1 &
                fentanyl_present == 1 &
                meth_present == 1 &
                unspecified_drug_present == 1 &
                n_drugs == 3 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving fentanyl + prescription opioid (with or without
#' unspecified)
#'
#' @param df data frame with drug_death, fentanyl_present,
#'   prescription_opioid_present, n_drugs, unspecified_drug_present
#' @returns df with flag_fentanyl_prescription column
flag_fentanyl_prescription_death <- function(df) {
    df |>
        dplyr::mutate(flag_fentanyl_prescription = dplyr::case_when(
            drug_death == 1 &
                fentanyl_present == 1 &
                prescription_opioid_present == 1 &
                n_drugs == 2 ~ 1,
            drug_death == 1 &
                fentanyl_present == 1 &
                prescription_opioid_present == 1 &
                unspecified_drug_present == 1 &
                n_drugs == 3 ~ 1,
            .default = 0
        ))
}

#' Flag deaths involving other narcotics alone
#'
#' @param df data frame with drug_death, n_drugs, other_narcotic_present
#' @returns df with flag_other_narcotic_alone column
flag_other_narcotic_death <- function(df) {
    df |>
        dplyr::mutate(flag_other_narcotic_alone = dplyr::case_when(
            drug_death == 1 &
                n_drugs == 1 &
                other_narcotic_present == 1 ~ 1,
            .default = 0
        ))
}

## Decomposition functions ----

#' Decompose the change in the national age-standardized mortality rate across
#' two years by geography (e.g., state), age, cause of death, and some set
#' of mutually exclusive subpopulation identifiers.
#'
#' @param asmr.df a dataframe the must contain specified columns (see notes)
#'
#' `asmr.df` must have the following columns:
#'      - year: numeric consisting of exactly two unique values
#'      - subpop: string consisting of some population identifier. This can
#'          be just one distinct value (e.g., "all") or by a single covariate
#'          (e.g., "male" and "female") or by any combination of covariates
#'          (e.g., "male-nhw", "female-nhb").
#'      - geography: string consist of locations to be decomposed
#'      - age: numeric age groupings
#'      - cause: string describing mutually-exclusive causes of death, the
#'          sum of which will be what is decomposed (e.g., specific drug
#'          types that make up all drug deaths)
#'      - n_deaths: numeric with the number of deaths in this strata
#'      - population: the year-sex-subgroup-age-geography specific population
#'          estimate (same across all causes)
#'      - mx: numeric age-specific mortality rate (n_deaths / population)
#'      - pi: year-subgroup-age-specific population share (same across sex and causes)
#'      - C: unit weight of the standard population to be used (same across
#'          all years, sexes, subgroups, geographies, and causes).
#'
#'  Function was made by Antonino Polizzi. Original is commented out below.
#'
#' @returns a dataframe
decompose_rate <- function(asmr.df) {
    ## Input validation
    required_cols <- c(
        "year", "subpop", "geography", "age", "cause",
        "n_deaths", "population", "mx", "pi", "C"
    )
    if (!all(required_cols %in% names(asmr.df))) {
        stop("Variables missing or problems with variable names.")
    }

    ## Extract and validate standard population weights
    C_lookup <- dplyr::distinct(asmr.df, age, C) |>
        dplyr::arrange(age)

    if (!isTRUE(all.equal(sum(C_lookup$C), 1))) {
        stop("Standard population does not sum to 1.")
    }

    ## Identify time points
    year_min <- min(asmr.df$year)
    year_max <- max(asmr.df$year)

    ## Split by year
    join_keys <- c("subpop", "geography", "age", "cause")

    df_t1 <- asmr.df |>
        dplyr::filter(year == year_min) |>
        dplyr::select(dplyr::all_of(c(join_keys, "mx", "pi"))) |>
        dplyr::rename(mx_1 = mx, pi_1 = pi)

    df_t2 <- asmr.df |>
        dplyr::filter(year == year_max) |>
        dplyr::select(dplyr::all_of(c(join_keys, "mx", "pi"))) |>
        dplyr::rename(mx_2 = mx, pi_2 = pi)

    ## Join time points and standard population
    wide <- dplyr::inner_join(df_t1, df_t2, by = join_keys) |>
        dplyr::left_join(C_lookup, by = "age")

    ## Vectorized Kitagawa decomposition
    wide <- wide |>
        dplyr::mutate(
            composition = C * (pi_2 - pi_1) * (mx_1 + mx_2) / 2,
            mortality = C * (mx_2 - mx_1) * (pi_1 + pi_2) / 2
        )

    ## Reshape to long format
    wide |>
        dplyr::select(subpop, geography, age, cause, composition, mortality) |>
        tidyr::pivot_longer(
            cols = c(composition, mortality),
            names_to = "component",
            values_to = "contribution"
        ) |>
        tibble::as_tibble() |>
        dplyr::arrange(subpop, cause, component, geography, age)
}

## Simulation functions ----

#' Simulate age-standardized rates with full uncertainty quantification
#'
#' Returns a summary tibble (mean, var, quantiles) for all geographies x
#' years. Used by script 05 to produce the master age_standardized_rates.RDS.
#'
#' @param sub_df analytic data frame with n_deaths, theta, pop_est, unitw,
#'   state_abb, year, age_group columns
#' @param n_sims number of simulations (default 5000)
#' @returns tibble with measure, year, state_abb, summary statistics
return_simulated_std_rate_optimized <- function(sub_df,
                                                n_sims = 5000) {
    ## Sort so rows are grouped by (state, year, age) in a predictable order.
    ## This lets us use integer indexing for grouped operations below.
    sub_df <- sub_df |>
        dplyr::arrange(state_abb, year, age_group)

    ## Extract df elements into vectors
    n_cells <- nrow(sub_df)
    deaths_vec <- sub_df$n_deaths
    theta_vec <- sub_df$theta
    pop_vec <- sub_df$pop_est
    unitw_vec <- sub_df$unitw

    ## Dimensions for the matrix later
    years <- sort(unique(sub_df$year))
    states <- sort(unique(sub_df$state_abb))
    ages <- sort(unique(sub_df$age_group))
    n_years <- length(years)
    n_states <- length(states)
    n_ages <- length(ages)

    ## Draw all simulated deaths at once where each column is a simulation
    ## and each row is number of deaths for some cell in the matrix
    sim_deaths <- matrix(
        suppressWarnings(
            stats::rnbinom(
                n_cells * n_sims,
                size = rep(theta_vec, times = n_sims),
                mu = rep(deaths_vec, times = n_sims)
            )
        ),
        nrow = n_cells,
        ncol = n_sims
    )
    sim_deaths[is.na(sim_deaths)] <- 0L

    ## Calculate age-specific death rates
    sim_rates <- sim_deaths / pop_vec

    ## Age-standardize state-level death rates:
    ##  Every n_ages consecutive rows = one state-year observation
    ##  Multiply by unit weights (unitw), then add up within a block to get
    ##  weighted mean.
    st_yr_grp <- rep(seq_len(n_states * n_years), each = n_ages)
    std_rate_state <- rowsum(sim_rates * unitw_vec, group = st_yr_grp)

    ## National age standardized rates
    yr_age_key <- paste(sub_df$year, sub_df$age_group, sep = "|")
    yr_age_levels <- paste(
        rep(years, each = n_ages),
        rep(ages, times = n_years),
        sep = "|"
    )
    yr_age_grp <- match(yr_age_key, yr_age_levels)

    nat_deaths <- rowsum(sim_deaths, group = yr_age_grp)
    nat_pop <- as.numeric(tapply(pop_vec, yr_age_grp, sum))
    nat_unitw <- as.numeric(tapply(unitw_vec, yr_age_grp, mean))

    nat_rates <- nat_deaths / nat_pop

    yr_grp_nat <- rep(seq_len(n_years), each = n_ages)
    std_rate_nat <- rowsum(nat_rates * nat_unitw, group = yr_grp_nat)

    ## Stack state and national rates into one matrix and add row labels
    state_labels <- tibble::tibble(
        state_abb = rep(states, each = n_years),
        year = rep(years, times = n_states)
    )
    nat_labels <- tibble::tibble(state_abb = "US", year = years)
    all_labels <- dplyr::bind_rows(state_labels, nat_labels)

    ## Calculate the year over year delta and cumulative deltas per geography
    ## (52 geographies for 50 states + DC + national)
    std_rate_all <- rbind(std_rate_state, std_rate_nat)
    std_rate_all[!is.finite(std_rate_all)] <- 0

    n_geo <- n_states + 1L
    delta_all <- matrix(NA_real_, nrow = nrow(std_rate_all), ncol = n_sims)
    cume_all <- matrix(NA_real_, nrow = nrow(std_rate_all), ncol = n_sims)

    for (g in seq_len(n_geo)) {
        rows <- ((g - 1L) * n_years + 1L):(g * n_years)
        block <- std_rate_all[rows, , drop = FALSE]
        d <- block[-1L, , drop = FALSE] - block[-n_years, , drop = FALSE]
        delta_all[rows, ] <- rbind(rep(NA_real_, n_sims), d)
        cume_block <- rbind(rep(0, n_sims), d)
        cume_all[rows, ] <- apply(cume_block, 2, cumsum)
    }

    ## Filter out the first year (no change)
    keep <- which(all_labels$year > min(years))

    ## Summarize everything across simulations
    probs <- c(0.025, 0.25, 0.5, 0.75, 0.975)

    ## Convert matrices into tibbles of the right shape and format
    summarize_mat <- function(mat, rows, labels, measure_name) {
        m <- mat[rows, , drop = FALSE]
        q <- matrixStats::rowQuantiles(m, probs = probs, na.rm = TRUE)
        tibble::tibble(
            measure = measure_name,
            year = labels$year[rows],
            state_abb = labels$state_abb[rows],
            n_sim = ncol(m),
            mean = rowMeans(m, na.rm = TRUE),
            var = matrixStats::rowVars(m, na.rm = TRUE),
            p025 = q[, 1],
            p250 = q[, 2],
            p500 = q[, 3],
            p750 = q[, 4],
            p975 = q[, 5]
        )
    }

    all_rows <- seq_len(nrow(std_rate_all))

    dplyr::bind_rows(
        summarize_mat(std_rate_all, all_rows, all_labels, "age_std_rate"),
        summarize_mat(delta_all, keep, all_labels, "delta_rate"),
        summarize_mat(cume_all, keep, all_labels, "cume_delta")
    )
}

#' Simulate national age-standardized rates, return raw per-simulation matrix
#'
#' Companion to return_simulated_std_rate_optimized. Returns a raw
#' n_years x n_sims matrix (rownames = year as character) of national
#' age-std rates instead of summarized quantiles. Used by script 14 to
#' compute within-simulation rate ratios.
#'
#' @param sub_df analytic data frame (same structure as
#'   return_simulated_std_rate_optimized)
#' @param n_sims number of simulations (default 5000)
#' @returns numeric matrix with years as rownames
simulate_national_rate_raw <- function(sub_df, n_sims = 5000) {
    sub_df <- sub_df |> dplyr::arrange(state_abb, year, age_group)

    deaths_vec <- sub_df$n_deaths
    theta_vec <- sub_df$theta
    pop_vec <- sub_df$pop_est
    unitw_vec <- sub_df$unitw

    years <- sort(unique(sub_df$year))
    ages <- sort(unique(sub_df$age_group))
    n_years <- length(years)
    n_ages <- length(ages)
    n_cells <- nrow(sub_df)

    sim_deaths <- matrix(
        suppressWarnings(stats::rnbinom(
            n_cells * n_sims,
            size = rep(theta_vec, times = n_sims),
            mu = rep(deaths_vec, times = n_sims)
        )),
        nrow = n_cells, ncol = n_sims
    )
    sim_deaths[is.na(sim_deaths)] <- 0L

    yr_age_key <- paste(sub_df$year, sub_df$age_group, sep = "|")
    yr_age_levels <- paste(
        rep(years, each = n_ages), rep(ages, times = n_years),
        sep = "|"
    )
    yr_age_grp <- match(yr_age_key, yr_age_levels)

    nat_deaths <- rowsum(sim_deaths, group = yr_age_grp)
    nat_pop <- as.numeric(tapply(pop_vec, yr_age_grp, sum))
    nat_unitw <- as.numeric(tapply(unitw_vec, yr_age_grp, mean))

    nat_rates <- nat_deaths / nat_pop
    yr_grp_nat <- rep(seq_len(n_years), each = n_ages)
    std_rate_nat <- rowsum(nat_rates * nat_unitw, group = yr_grp_nat)

    std_rate_nat[!is.finite(std_rate_nat)] <- 0
    rownames(std_rate_nat) <- as.character(years)
    std_rate_nat
}

## Summarization functions ----

#' Summarize simulated decomposition contributions across batches/sims
#'
#' @param df data frame with batch_id, sim_id, contribution columns
#'   (typically pre-grouped by substance, state, etc.)
#' @returns tibble with mean, lower, and upper contribution (per 100,000) and
#'   the posterior probability that the contribution is negative
summarize_simulated_contributions <- function(df) {
    df |>
        dplyr::group_by(batch_id, sim_id, .add = TRUE) |>
        dplyr::summarize(contribution = sum(contribution) * 100000) |>
        dplyr::ungroup(sim_id, batch_id) |>
        dplyr::summarize(
            contribution_lower = stats::quantile(contribution, 0.025),
            contribution_upper = stats::quantile(contribution, 0.975),
            ## as.numeric() because the duckdb backend has no avg(BOOLEAN)
            prob_decline = mean(as.numeric(contribution < 0)),
            contribution = mean(contribution)
        ) |>
        dplyr::ungroup()
}

#' Add significance flag based on whether CI excludes zero
#'
#' @param df data frame with contribution_lower and contribution_upper
#' @returns df with significant and significant_cat columns
add_significance <- function(df) {
    df |>
        dplyr::mutate(significant = dplyr::if_else(
            contribution_lower * contribution_upper > 0,
            "Significant",
            "Nonsignificant"
        )) |>
        dplyr::mutate(significant_cat = factor(significant,
            levels = c("Significant", "Nonsignificant"),
            ordered = TRUE
        ))
}

#' Add formatted printable contribution string with CI
#'
#' @param df data frame with contribution, contribution_lower,
#'   contribution_upper
#' @param digits number of decimal places (default 4)
#' @returns df with print_contribution column
add_printable_contribution <- function(df, digits = 4) {
    sprint_char <- paste0(
        "%0.", digits, "f (%0.", digits, "f, %0.", digits, "f)%s."
    )

    df |>
        dplyr::mutate(print_contribution = sprintf(
            sprint_char,
            round(contribution, digits),
            round(contribution_lower, digits),
            round(contribution_upper, digits),
            dplyr::if_else(contribution_lower * contribution_upper > 0, "*", "")
        ))
}

#' Cut contribution into discrete bins for heatmap display
#'
#' @param df data frame with contribution column
#' @returns df with contribution_cut column (ordered factor)
cut_contribution <- function(df) {
    df |>
        dplyr::mutate(contribution_cut = cut(
            contribution,
            ## Open-ended outer bins so large state contributions (e.g., CA,
            ## FL, NY in 2023-2024 exceed -0.5) are never binned to NA and
            ## dropped from the map. Interior breaks unchanged.
            breaks = c(
                -Inf, -.2, -.1, -.05, -.025, 0, .025, .05, .1, .2, Inf
            ),
            include.lowest = TRUE,
            dig.lab = 2,
            ordered_result = TRUE
        ))
}

#' Summarize decomposition simulations by substance type
#'
#' @param decomp_sims decomposition simulation data (arrow/tibble)
#' @param age_std_df age-standardized rates data frame with death_type
#'   metadata
#' @param year_x numeric vector of year(s) to include
#' @returns tibble with contribution summaries by substance
summarize_by_substance <- function(decomp_sims, age_std_df, year_x) {
    decomp_sims |>
        dplyr::filter(
            year_j %in% year_x,
            decomp_target == "national_rate"
        ) |>
        dplyr::left_join(
            age_std_df |>
                dplyr::select(
                    death_type,
                    death_cat,
                    fentanyl_involved,
                    fentanyl_involved_cat
                ) |>
                dplyr::distinct(),
            by = "death_type",
            copy = TRUE
        ) |>
        dplyr::group_by(year_j,
            death_type,
            death_cat,
            fentanyl_involved,
            fentanyl_involved_cat,
            .add = TRUE
        ) |>
        summarize_simulated_contributions() |>
        dplyr::collect() |>
        dplyr::ungroup()
}

#' Summarize decomposition simulations by state (total and by fentanyl)
#'
#' @param decomp_sims decomposition simulation data (arrow/tibble)
#' @param age_std_df age-standardized rates data frame with death_type
#'   metadata
#' @param year_x numeric vector of year(s) to include
#' @returns tibble with contribution summaries by state
summarize_by_state <- function(decomp_sims, age_std_df, year_x) {
    temp_state_total <- decomp_sims |>
        dplyr::filter(
            year_j %in% year_x,
            decomp_target == "national_rate"
        ) |>
        dplyr::group_by(
            year_j,
            state_abb
        ) |>
        summarize_simulated_contributions() |>
        dplyr::collect() |>
        dplyr::arrange(year_j, contribution) |>
        dplyr::mutate(fentanyl_involved = "total") |>
        dplyr::mutate(
            state_cat = forcats::fct_reorder(state_abb, contribution)
        ) |>
        dplyr::mutate(
            state_cat_rev = forcats::fct_reorder(
                state_abb, dplyr::desc(contribution)
            )
        )

    temp_state_fentanyl <- decomp_sims |>
        dplyr::filter(
            year_j %in% year_x,
            decomp_target == "national_rate"
        ) |>
        dplyr::left_join(
            age_std_df |>
                dplyr::select(death_type, fentanyl_involved) |>
                dplyr::distinct(),
            by = "death_type",
            copy = TRUE
        ) |>
        dplyr::group_by(
            year_j,
            state_abb,
            fentanyl_involved
        ) |>
        summarize_simulated_contributions() |>
        dplyr::collect() |>
        dplyr::arrange(contribution) |>
        dplyr::left_join(
            temp_state_total |>
                dplyr::select(dplyr::starts_with("state_")) |>
                dplyr::distinct(),
            by = "state_abb"
        )

    dplyr::bind_rows(temp_state_total, temp_state_fentanyl)
}

#' Aggregate fine age groups into broader categories
#'
#' @param df data frame with age_group column (numeric)
#' @returns df with age_group_big and age_cat_big columns
aggregate_age_groups <- function(df) {
    df |>
        dplyr::mutate(age_group_big = dplyr::case_when(
            dplyr::between(age_group, 0, 19) ~ 0,
            dplyr::between(age_group, 20, 29) ~ 20,
            dplyr::between(age_group, 30, 39) ~ 30,
            dplyr::between(age_group, 40, 49) ~ 40,
            dplyr::between(age_group, 50, 64) ~ 50,
            .default = 65
        )) |>
        dplyr::mutate(age_cat_big = factor(age_group_big,
            levels = c(0, 20, 30, 40, 50, 65),
            labels = c("0-19", "20s", "30s", "40s", "50-64", "65+"),
            ordered = TRUE
        ))
}

#' Collapse the 6-bin age_cat_big to a 4-bin age_cat_big4
#'
#' @param age_cat_big factor or chr with levels 0-19, 20s, 30s, 40s, 50-64, 65+
#' @returns ordered factor with levels 0-19, 20-49, 50-64, 65+
collapse_to_age_cat_big4 <- function(age_cat_big) {
    factor(
        dplyr::case_when(
            age_cat_big == "0-19" ~ "0-19",
            age_cat_big %in% c("20s", "30s", "40s") ~ "20-49",
            age_cat_big == "50-64" ~ "50-64",
            age_cat_big == "65+" ~ "65+"
        ),
        levels = c("0-19", "20-49", "50-64", "65+"),
        ordered = TRUE
    )
}

## Categorization functions ----

#' Categorize death types by fentanyl involvement
#'
#' @param df data frame with death_type column
#' @returns df with fentanyl_involved and fentanyl_involved_cat columns
categorize_fentanyl_involved <- function(df) {
    df |>
        dplyr::mutate(fentanyl_involved = dplyr::case_when(
            death_type %in% c(
                "unspecified_alone", "other_drug_unspecified"
            ) ~ "unspecified",
            grepl("fentanyl", death_type) ~ "fentanyl-involved",
            .default = "non-fentanyl"
        )) |>
        dplyr::mutate(fentanyl_involved_cat = factor(fentanyl_involved,
            levels = c(
                "fentanyl-involved",
                "non-fentanyl",
                "unspecified"
            ),
            labels = c(
                "Fentanyl-involved",
                "Non-fentanyl",
                "Unspecified"
            ),
            ordered = TRUE
        ))
}

#' Categorize sex variable into labeled factor
#'
#' @param df data frame with sex column
#' @returns df with sex_cat and sex_cat_rev columns
categorize_sex <- function(df) {
    df |>
        dplyr::mutate(
            sex_cat = factor(
                sex,
                levels = c("all", "female", "male"),
                labels = c("All", "Female", "Male"),
                ordered = TRUE
            )
        ) |>
        dplyr::mutate(
            sex_cat_rev = factor(
                sex,
                levels = rev(c("all", "female", "male")),
                labels = rev(c("All", "Female", "Male")),
                ordered = TRUE
            )
        )
}

#' Categorize race/ethnicity variable into labeled factor
#'
#' @param df data frame with race_eth column
#' @returns df with race_cat and race_cat_rev columns
categorize_race <- function(df) {
    df |>
        dplyr::mutate(
            race_cat = factor(race_eth,
                levels = c(
                    "all",
                    "hispanic",
                    "nhaian",
                    "nhapi",
                    "nhb",
                    "nhw"
                ),
                labels = c(
                    "All",
                    "Hispanic",
                    "Non-Hispanic\nAmerican Indian/\nAlaska Native",
                    "Non-Hispanic Asian or Pacific Islander",
                    "Non-Hispanic\nBlack",
                    "Non-Hispanic\nWhite"
                ),
                ordered = TRUE
            )
        ) |>
        dplyr::mutate(
            race_cat_rev = factor(race_eth,
                levels = rev(c(
                    "all",
                    "hispanic",
                    "nhaian",
                    "nhapi",
                    "nhb",
                    "nhw"
                )),
                labels = rev(c(
                    "All",
                    "Hispanic",
                    "Non-Hispanic\nAmerican Indian/\nAlaska Native",
                    "Non-Hispanic Asian or Pacific Islander",
                    "Non-Hispanic\nBlack",
                    "Non-Hispanic\nWhite"
                )),
                ordered = TRUE
            )
        )
}

#' Categorize death type into labeled factors for plotting
#'
#' Creates death_cat, death_cat_rev, and death_cat_fentanyl factor columns
#' with human-readable labels and ordering for figures.
#'
#' @param df data frame with death_type column
#' @returns df with death_cat, death_cat_rev, death_cat_fentanyl columns
categorize_death <- function(df) {
    df |>
        dplyr::mutate(
            death_cat = factor(death_type,
                levels = c(
                    "all_drugs",
                    "benzo_alone",
                    "fentanyl_benzo",
                    "heroin_alone",
                    "fentanyl_heroin",
                    "cocaine_alone",
                    "fentanyl_cocaine",
                    "meth_alone",
                    "fentanyl_meth",
                    "methadone_alone",
                    "prescription_alone",
                    "fentanyl_prescription",
                    "fentanyl_alone",
                    "unspecified_alone",
                    "prescription_involved",
                    "fentanyl_involved",
                    "xylazine_involved",
                    "all_fentanyl",
                    "non_fentanyl",
                    "other_narcotic_alone",
                    "other_drug_known",
                    "other_drug_unspecified",
                    "nondrug"
                ),
                labels = c(
                    "All drugs",
                    "Benzodiazepine alone",
                    "Benzodiazepine + Fentanyl",
                    "Heroin alone",
                    "Heroin + Fentanyl",
                    "Cocaine alone",
                    "Cocaine + Fentanyl",
                    "Methamphetamine alone",
                    "Methamphetamine + Fentanyl",
                    "Methadone alone",
                    "Prescription opioid alone",
                    "Prescription opioid + Fentanyl",
                    "Fentanyl alone",
                    "Unspecified drug alone",
                    "Prescription-involved",
                    "Fentanyl-involved",
                    "Xylazine-involved",
                    "All fentanyl-involved",
                    "Non-fentanyl-involved",
                    "Other narcotic alone",
                    "Other drug combo (known)",
                    "Other drug combo (unspecified)",
                    "Non-drug"
                ),
                ordered = TRUE
            )
        ) |>
        dplyr::mutate(
            death_cat_rev = factor(
                death_type,
                levels = rev(c(
                    "all_drugs",
                    "benzo_alone",
                    "fentanyl_benzo",
                    "heroin_alone",
                    "fentanyl_heroin",
                    "cocaine_alone",
                    "fentanyl_cocaine",
                    "meth_alone",
                    "fentanyl_meth",
                    "methadone_alone",
                    "prescription_alone",
                    "fentanyl_prescription",
                    "fentanyl_alone",
                    "unspecified_alone",
                    "prescription_involved",
                    "fentanyl_involved",
                    "xylazine_involved",
                    "all_fentanyl",
                    "non_fentanyl",
                    "other_narcotic_alone",
                    "other_drug_known",
                    "other_drug_unspecified",
                    "nondrug"
                )),
                labels = rev(c(
                    "All drugs",
                    "Benzodiazepine alone",
                    "Benzodiazepine + Fentanyl",
                    "Heroin alone",
                    "Heroin + Fentanyl",
                    "Cocaine alone",
                    "Cocaine + Fentanyl",
                    "Methamphetamine alone",
                    "Methamphetamine + Fentanyl",
                    "Methadone alone",
                    "Prescription opioid alone",
                    "Prescription opioid + Fentanyl",
                    "Fentanyl alone",
                    "Unspecified drug alone",
                    "Prescription-involved",
                    "Fentanyl-involved",
                    "Xylazine-involved",
                    "All fentanyl-involved",
                    "Non-fentanyl-involved",
                    "Other narcotic alone",
                    "Other drug combo (known)",
                    "Other drug combo (unspecified)",
                    "Non-drug"
                )),
                ordered = TRUE
            )
        ) |>
        dplyr::mutate(death_cat_fentanyl = factor(death_type,
            levels = rev(c(
                "fentanyl_alone",
                "fentanyl_benzo",
                "fentanyl_cocaine",
                "fentanyl_heroin",
                "fentanyl_meth",
                "fentanyl_prescription",
                "fentanyl_involved",
                "benzo_alone",
                "cocaine_alone",
                "heroin_alone",
                "methadone_alone",
                "meth_alone",
                "prescription_alone",
                "other_narcotic_alone",
                "other_drug_known",
                "other_drug_unspecified",
                "unspecified_alone"
            )),
            labels = rev(c(
                "Fentanyl alone",
                "Fentanyl + Benzodiazepine",
                "Fentanyl + Cocaine",
                "Fentanyl + Heroin",
                "Fentanyl + Methamphetamine",
                "Fentanyl + Prescription Opioid",
                "Other Fentanyl-involved",
                "Benzodiazepine alone",
                "Cocaine alone",
                "Heroin alone",
                "Methadone alone",
                "Methamphetamine alone",
                "Prescription opioid alone",
                "Other narcotic alone",
                "Other drug combo (known)",
                "Other drug combo (unspecified)",
                "Unspecified drug alone"
            )),
            ordered = TRUE
        ))
}

## Data functions ----

#' Return a tibble of US state information (abbreviations, names, FIPS,
#' coordinates, census divisions, and ordering factors)
#'
#' st_lat and st_lon are the 2020 Census state centers of population -- the
#' population-weighted mean of block centroids -- transcribed from
#' data_raw/CenPop2020_Mean_ST.txt. The "US" and "Unknown" rows carry sentinel
#' values (lat 0, lon 200 and 199) and are not real coordinates.
#'
#' @returns tibble with 53 rows (50 states + DC + US + Unknown)
return_st_info <- function() {
    structure(
        list(
            abbrev = c(
                "AK",
                "AL",
                "AR",
                "AZ",
                "CA",
                "CO",
                "CT",
                "DC",
                "DE",
                "FL",
                "GA",
                "HI",
                "IA",
                "ID",
                "IL",
                "IN",
                "KS",
                "KY",
                "LA",
                "MA",
                "MD",
                "ME",
                "MI",
                "MN",
                "MO",
                "MS",
                "MT",
                "NC",
                "ND",
                "NE",
                "NH",
                "NJ",
                "NM",
                "NV",
                "NY",
                "OH",
                "OK",
                "OR",
                "PA",
                "RI",
                "SC",
                "SD",
                "TN",
                "TX",
                "US",
                "UT",
                "VA",
                "VT",
                "WA",
                "WI",
                "WV",
                "WY",
                NA
            ),
            division = c(
                "Pacific",
                "East South Central",
                "West South Central",
                "Mountain",
                "Pacific",
                "Mountain",
                "New England",
                "South Atlantic",
                "South Atlantic",
                "South Atlantic",
                "South Atlantic",
                "Pacific",
                "West North Central",
                "Mountain",
                "East North Central",
                "East North Central",
                "West North Central",
                "East South Central",
                "West South Central",
                "New England",
                "South Atlantic",
                "New England",
                "East North Central",
                "West North Central",
                "West North Central",
                "East South Central",
                "Mountain",
                "South Atlantic",
                "West North Central",
                "West North Central",
                "New England",
                "Middle Atlantic",
                "Mountain",
                "Mountain",
                "Middle Atlantic",
                "East North Central",
                "West South Central",
                "Pacific",
                "Middle Atlantic",
                "New England",
                "South Atlantic",
                "West North Central",
                "East South Central",
                "West South Central",
                "Whole US",
                "Mountain",
                "South Atlantic",
                "New England",
                "Pacific",
                "East North Central",
                "South Atlantic",
                "Mountain",
                "Unknown"
            ),
            st_lat = c(
                61.408891,
                33.016191,
                35.199251,
                33.371388,
                35.491035,
                39.534747,
                41.492835,
                38.910168,
                39.333614,
                27.839295,
                33.410677,
                21.112376,
                41.936630,
                44.220476,
                41.312077,
                40.144178,
                38.480984,
                37.838308,
                30.696198,
                42.273659,
                39.136636,
                44.267404,
                42.864675,
                45.189990,
                38.432921,
                32.575361,
                46.760509,
                35.538715,
                47.339540,
                41.167883,
                43.149147,
                40.438248,
                34.607808,
                37.015907,
                41.471783,
                40.438553,
                35.606866,
                44.753509,
                40.443486,
                41.755677,
                34.022471,
                43.986511,
                35.821189,
                30.909581,
                0,
                40.385835,
                37.850195,
                44.101952,
                47.329504,
                43.723662,
                38.823276,
                42.694801,
                0
            ),
            st_lon = c(
                -148.961508,
                -86.753353,
                -92.713212,
                -111.882468,
                -119.347852,
                -105.185361,
                -72.878714,
                -77.013993,
                -75.547709,
                -81.636016,
                -83.891248,
                -157.485304,
                -93.037218,
                -115.224610,
                -88.372974,
                -86.251589,
                -96.409286,
                -85.261296,
                -91.474266,
                -71.350366,
                -76.802227,
                -69.764596,
                -84.213172,
                -93.558751,
                -92.234929,
                -89.566275,
                -111.318567,
                -79.675021,
                -99.444952,
                -97.222143,
                -71.455608,
                -74.424465,
                -106.332167,
                -116.173753,
                -74.590827,
                -82.796902,
                -96.854171,
                -122.588257,
                -76.965232,
                -71.450484,
                -80.996482,
                -98.922285,
                -86.332487,
                -97.328656,
                200,
                -111.948021,
                -77.765608,
                -72.824240,
                -121.632620,
                -89.031445,
                -80.671314,
                -106.984779,
                199
            ),
            name = c(
                "Alaska",
                "Alabama",
                "Arkansas",
                "Arizona",
                "California",
                "Colorado",
                "Connecticut",
                "District of Columbia",
                "Delaware",
                "Florida",
                "Georgia",
                "Hawaii",
                "Iowa",
                "Idaho",
                "Illinois",
                "Indiana",
                "Kansas",
                "Kentucky",
                "Louisiana",
                "Massachusetts",
                "Maryland",
                "Maine",
                "Michigan",
                "Minnesota",
                "Missouri",
                "Mississippi",
                "Montana",
                "North Carolina",
                "North Dakota",
                "Nebraska",
                "New Hampshire",
                "New Jersey",
                "New Mexico",
                "Nevada",
                "New York",
                "Ohio",
                "Oklahoma",
                "Oregon",
                "Pennsylvania",
                "Rhode Island",
                "South Carolina",
                "South Dakota",
                "Tennessee",
                "Texas",
                "Whole US",
                "Utah",
                "Virginia",
                "Vermont",
                "Washington",
                "Wisconsin",
                "West Virginia",
                "Wyoming",
                "Unknown State"
            ),
            st_fips = c(
                "02",
                "01",
                "05",
                "04",
                "06",
                "08",
                "09",
                "11",
                "10",
                "12",
                "13",
                "15",
                "19",
                "16",
                "17",
                "18",
                "20",
                "21",
                "22",
                "25",
                "24",
                "23",
                "26",
                "27",
                "29",
                "28",
                "30",
                "37",
                "38",
                "31",
                "33",
                "34",
                "35",
                "32",
                "36",
                "39",
                "40",
                "41",
                "42",
                "44",
                "45",
                "46",
                "47",
                "48",
                "999",
                "49",
                "51",
                "50",
                "53",
                "55",
                "54",
                "56",
                NA
            ),
            alpha_rank = c(
                2L,
                1L,
                4L,
                3L,
                5L,
                6L,
                7L,
                9L,
                8L,
                10L,
                11L,
                12L,
                16L,
                13L,
                14L,
                15L,
                17L,
                18L,
                19L,
                22L,
                21L,
                20L,
                23L,
                24L,
                26L,
                25L,
                27L,
                34L,
                35L,
                28L,
                30L,
                31L,
                32L,
                29L,
                33L,
                36L,
                37L,
                38L,
                39L,
                40L,
                41L,
                42L,
                43L,
                44L,
                52L,
                45L,
                47L,
                46L,
                48L,
                50L,
                49L,
                51L,
                53L
            ),
            name_cat = structure(
                c(
                    2L,
                    1L,
                    4L,
                    3L,
                    5L,
                    6L,
                    7L,
                    9L,
                    8L,
                    10L,
                    11L,
                    12L,
                    16L,
                    13L,
                    14L,
                    15L,
                    17L,
                    18L,
                    19L,
                    22L,
                    21L,
                    20L,
                    23L,
                    24L,
                    26L,
                    25L,
                    27L,
                    34L,
                    35L,
                    28L,
                    30L,
                    31L,
                    32L,
                    29L,
                    33L,
                    36L,
                    37L,
                    38L,
                    39L,
                    40L,
                    41L,
                    42L,
                    43L,
                    44L,
                    51L,
                    46L,
                    48L,
                    47L,
                    49L,
                    52L,
                    50L,
                    53L,
                    45L
                ),
                levels = c(
                    "Alabama",
                    "Alaska",
                    "Arizona",
                    "Arkansas",
                    "California",
                    "Colorado",
                    "Connecticut",
                    "Delaware",
                    "District of Columbia",
                    "Florida",
                    "Georgia",
                    "Hawaii",
                    "Idaho",
                    "Illinois",
                    "Indiana",
                    "Iowa",
                    "Kansas",
                    "Kentucky",
                    "Louisiana",
                    "Maine",
                    "Maryland",
                    "Massachusetts",
                    "Michigan",
                    "Minnesota",
                    "Mississippi",
                    "Missouri",
                    "Montana",
                    "Nebraska",
                    "Nevada",
                    "New Hampshire",
                    "New Jersey",
                    "New Mexico",
                    "New York",
                    "North Carolina",
                    "North Dakota",
                    "Ohio",
                    "Oklahoma",
                    "Oregon",
                    "Pennsylvania",
                    "Rhode Island",
                    "South Carolina",
                    "South Dakota",
                    "Tennessee",
                    "Texas",
                    "Unknown State",
                    "Utah",
                    "Vermont",
                    "Virginia",
                    "Washington",
                    "West Virginia",
                    "Whole US",
                    "Wisconsin",
                    "Wyoming"
                ),
                class = c("ordered", "factor")
            ),
            name_cat_alpha = structure(
                c(
                    2L,
                    1L,
                    4L,
                    3L,
                    5L,
                    6L,
                    7L,
                    9L,
                    8L,
                    10L,
                    11L,
                    12L,
                    16L,
                    13L,
                    14L,
                    15L,
                    17L,
                    18L,
                    19L,
                    22L,
                    21L,
                    20L,
                    23L,
                    24L,
                    26L,
                    25L,
                    27L,
                    34L,
                    35L,
                    28L,
                    30L,
                    31L,
                    32L,
                    29L,
                    33L,
                    36L,
                    37L,
                    38L,
                    39L,
                    40L,
                    41L,
                    42L,
                    43L,
                    44L,
                    52L,
                    45L,
                    47L,
                    46L,
                    48L,
                    50L,
                    49L,
                    51L,
                    53L
                ),
                levels = c(
                    "Alabama",
                    "Alaska",
                    "Arizona",
                    "Arkansas",
                    "California",
                    "Colorado",
                    "Connecticut",
                    "Delaware",
                    "District of Columbia",
                    "Florida",
                    "Georgia",
                    "Hawaii",
                    "Idaho",
                    "Illinois",
                    "Indiana",
                    "Iowa",
                    "Kansas",
                    "Kentucky",
                    "Louisiana",
                    "Maine",
                    "Maryland",
                    "Massachusetts",
                    "Michigan",
                    "Minnesota",
                    "Mississippi",
                    "Missouri",
                    "Montana",
                    "Nebraska",
                    "Nevada",
                    "New Hampshire",
                    "New Jersey",
                    "New Mexico",
                    "New York",
                    "North Carolina",
                    "North Dakota",
                    "Ohio",
                    "Oklahoma",
                    "Oregon",
                    "Pennsylvania",
                    "Rhode Island",
                    "South Carolina",
                    "South Dakota",
                    "Tennessee",
                    "Texas",
                    "Utah",
                    "Vermont",
                    "Virginia",
                    "Washington",
                    "West Virginia",
                    "Wisconsin",
                    "Wyoming",
                    "Whole US",
                    "Unknown State"
                ),
                class = c("ordered", "factor")
            )
        ),
        row.names = c(NA, -53L),
        class = c(
            "tbl_df",
            "tbl", "data.frame"
        )
    )
}

#' Save a table to CSV and XLSX in output/tables/
#'
#' @param df tibble to save (display form, close to gt() object).
#' @param name file stem 
#' @param dir output directory
#' @return invisibly returns `df`.
save_table <- function(df, name = NULL, dir = here::here("output", "tables")) {
    ## Try to extract the qmd file name from the environment
    if (is.null(name)) {
        qmd_file <- Sys.getenv("QUARTO_DOCUMENT_FILE", "")
        if (!nzchar(qmd_file)) {
            stop(
                "save_table: no `name` passed and QUARTO_DOCUMENT_FILE not set. ",
                "Pass `name` explicitly (parameterized QMDs always need this)."
            )
        }
        name <- tools::file_path_sans_ext(basename(qmd_file))
    }
    
    ## Save (xlsx only saves if writexl is installed)
    fs::dir_create(dir)
    readr::write_csv(df, file.path(dir, paste0(name, ".csv")))
    if (requireNamespace("writexl", quietly = TRUE)) {
        writexl::write_xlsx(df, file.path(dir, paste0(name, ".xlsx")))
    } 
    invisible(df)
}

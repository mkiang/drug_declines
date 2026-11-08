## 11_compute_fentanyl_correlations.R ----
##
## State-level correlations between fentanyl market duration (years since
## fentanyl rate >= threshold) and year-over-year change in age-standardized
## drug overdose mortality rate. Population-weighted Spearman with MSR-adjusted
## p-values for all three thresholds. Only states that reached the fentanyl
## threshold are included.
##
## Inputs:
##   - code/utils.R
##   - data_private/age_standardized_rates.RDS
##   - data/pop_est_collapsed_long.RDS
##
## Outputs:
##   - temp_output/fentanyl_msr/*.RDS
##   - data/fentanyl_exposure_delta_rate_scatter.RDS
##   - data/fentanyl_exposure_delta_rate_correlations.RDS

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(wCorr)
library(adespatial)
library(spdep)
library(sf)
library(furrr)
library(future)

source(here::here("code", "utils.R"))

## CONSTANTS ----
FENT_THRESHOLDS <- c(2.5, 5, 10)
DECLINE_YEARS <- c(2018, 2023, 2024)
N_MSR <- 100000
FORCE_REFRESH <- FALSE
N_CORES <- 12
set.seed(94304)

DEATH_TYPE_MAP <- tibble::tribble(
    ~death_type,     ~fentanyl_involved,
    "all_drugs",     "total",
    "all_fentanyl",  "fentanyl-involved",
    "non_fentanyl",  "non-fentanyl",
    "unspecified",   "unspecified"
)

PERIOD_STARTS <- tibble::tribble(
    ~year_j, ~period_start, ~period_label,
    2018,    2017,          "2017-2018",
    2023,    2022,          "2022-2023",
    2024,    2023,          "2023-2024"
)

## Spatial centroids ----
centroids <- return_st_info() |>
    dplyr::select(state_abb = abbrev, st_lon, st_lat) |>
    dplyr::filter(state_abb != "US") |>
    dplyr::arrange(state_abb)

## Data ----
rates_df <- readRDS(here::here("data_private", "age_standardized_rates.RDS"))

fent_rates_df <- rates_df |>
    dplyr::filter(
        sex == "all",
        race_eth == "all",
        death_type == "all_fentanyl",
        measure == "age_std_rate",
        state_abb != "US"
    ) |>
    dplyr::select(state_abb, year, rate = value) |>
    dplyr::mutate(rate = rate * 100000)

delta_rate_df <- rates_df |>
    dplyr::filter(
        sex == "all",
        race_eth == "all",
        death_type %in% DEATH_TYPE_MAP$death_type,
        measure == "delta_rate",
        state_abb != "US",
        year %in% DECLINE_YEARS
    ) |>
    dplyr::select(state_abb, year, death_type, delta_rate = value) |>
    dplyr::mutate(delta_rate = delta_rate * 100000) |>
    dplyr::left_join(DEATH_TYPE_MAP, by = "death_type") |>
    dplyr::rename(year_j = year)

rm(rates_df)

all_states <- fent_rates_df |> dplyr::distinct(state_abb)

geo_pop_df <- readRDS(here::here("data", "pop_est_collapsed_long.RDS")) |>
    dplyr::group_by(year, state_abb) |>
    dplyr::summarize(state_pop = sum(pop_est), .groups = "drop") |>
    dplyr::rename(year_j = year)

## Build scatter and Spearman correlations ----
all_scatter <- list()
all_correlations <- list()

for (thresh in FENT_THRESHOLDS) {
    fent_arrival_df <- fent_rates_df |>
        dplyr::filter(rate >= thresh) |>
        dplyr::group_by(state_abb) |>
        dplyr::summarize(first_year_at_threshold = min(year), .groups = "drop")

    fent_arrival_df <- all_states |>
        dplyr::left_join(fent_arrival_df, by = "state_abb")

    scatter_df <- delta_rate_df |>
        dplyr::left_join(fent_arrival_df, by = "state_abb") |>
        dplyr::left_join(PERIOD_STARTS, by = "year_j") |>
        dplyr::left_join(geo_pop_df, by = c("state_abb", "year_j")) |>
        dplyr::mutate(
            threshold = thresh,
            years_since_fentanyl = period_start - first_year_at_threshold,
            reached_threshold = !is.na(first_year_at_threshold)
        ) |>
        dplyr::select(
            threshold, state_abb, year_j, period_label, fentanyl_involved,
            delta_rate, first_year_at_threshold, years_since_fentanyl,
            reached_threshold, state_pop
        )

    all_scatter[[as.character(thresh)]] <- scatter_df

    corr_input_df <- scatter_df |> dplyr::filter(reached_threshold)
    valid_groups <- corr_input_df |>
        dplyr::count(period_label, fentanyl_involved) |>
        dplyr::filter(n >= 3)
    corr_input_df <- corr_input_df |>
        dplyr::semi_join(valid_groups, by = c("period_label", "fentanyl_involved"))

    groups_df <- corr_input_df |>
        dplyr::distinct(period_label, fentanyl_involved)
    corr_rows <- list()

    for (i in seq_len(nrow(groups_df))) {
        sub_df <- corr_input_df |>
            dplyr::filter(
                period_label == groups_df$period_label[i],
                fentanyl_involved == groups_df$fentanyl_involved[i]
            ) |>
            dplyr::arrange(state_abb)

        rho <- tryCatch(
            stats::cor(sub_df$delta_rate, sub_df$years_since_fentanyl,
                method = "spearman", use = "complete.obs"
            ),
            error = \(e) NA_real_
        )
        pval <- tryCatch(
            stats::cor.test(sub_df$delta_rate, sub_df$years_since_fentanyl,
                method = "spearman"
            )$p.value,
            error = \(e) NA_real_
        )
        w_rho <- tryCatch(
            wCorr::weightedCorr(
                x = sub_df$delta_rate, y = sub_df$years_since_fentanyl,
                weights = sub_df$state_pop, method = "Spearman"
            ),
            error = \(e) NA_real_
        )

        corr_rows[[i]] <- tibble::tibble(
            threshold = thresh,
            period_label = groups_df$period_label[i],
            fentanyl_involved = groups_df$fentanyl_involved[i],
            n_states = nrow(sub_df),
            spearman_rho = rho,
            spearman_pval = pval,
            w_spearman_rho = w_rho,
            w_msr_pval = NA_real_
        )
    }
    all_correlations[[as.character(thresh)]] <- dplyr::bind_rows(corr_rows)
}

scatter_combined <- dplyr::bind_rows(all_scatter)
correlations_combined <- dplyr::bind_rows(all_correlations)

## Run MSR p-values on a bunch of (threshold x period x substance) tasks ----
msr_grid <- correlations_combined |>
    dplyr::filter(!is.na(w_spearman_rho)) |>
    dplyr::mutate(f_path = here::here(
        "temp_output",
        "fentanyl_msr",
        sprintf(
            "thresh%s_y%s_%s.RDS",
            gsub("\\.", "p", as.character(threshold)),
            gsub("-", "_", period_label),
            gsub("[^A-Za-z0-9]+", "_", fentanyl_involved)
        )
    )) |>
    dplyr::sample_frac()

future::plan(future::multisession, workers = N_CORES)
on.exit(future::plan(future::sequential), add = TRUE)

furrr::future_pwalk(
    msr_grid |> dplyr::select(threshold, period_label, fentanyl_involved, f_path),
    function(threshold, period_label, fentanyl_involved, f_path) {
        if (!fs::file_exists(f_path) || FORCE_REFRESH) {
            sub_df <- scatter_combined |>
                dplyr::filter(
                    threshold == !!threshold,
                    period_label == !!period_label,
                    fentanyl_involved == !!fentanyl_involved,
                    reached_threshold == TRUE
                ) |>
                dplyr::arrange(state_abb)

            sub_listw <- build_weights_subset(sub_df$state_abb, centroids, k = 5)

            result <- compute_msr_pval(
                sub_df$delta_rate, sub_df$years_since_fentanyl,
                sub_df$state_pop, sub_listw,
                n_msr = N_MSR
            )

            out <- tibble::tibble(
                threshold = threshold,
                period_label = period_label,
                fentanyl_involved = fentanyl_involved,
                w_msr_pval = result$msr_pval
            )

            fs::dir_create(dirname(f_path))
            saveRDS(out, f_path, compress = "xz")
        }
    },
    .options = furrr::furrr_options(seed = 94304)
)

future::plan(future::sequential)
closeAllConnections()

### Read MSR p-values back in ----
msr_results <- purrr::map(
    .x = fs::dir_ls(here::here("temp_output", "fentanyl_msr"),
        type = "file",
        glob = "*.RDS",
        recurse = FALSE
    ),
    .f = readRDS
) |>
    dplyr::bind_rows()

correlations_combined <- correlations_combined |>
    dplyr::rows_update(
        msr_results,
        by = c("threshold", "period_label", "fentanyl_involved")
    )

## Save ----
saveRDS(scatter_combined,
    here::here("data", "fentanyl_exposure_delta_rate_scatter.RDS"),
    compress = "xz"
)
saveRDS(correlations_combined,
    here::here("data", "fentanyl_exposure_delta_rate_correlations.RDS"),
    compress = "xz"
)

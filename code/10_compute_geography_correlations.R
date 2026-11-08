## 10_compute_geography_correlations.R ----
##
## State-level correlations between geographic coordinates (longitude,
## latitude) and year-over-year change in age-standardized drug overdose
## mortality rate. Population-weighted Spearman with MSR-adjusted p-values.
##
## References:
##   Wagner HH, Dray S. Methods Ecol Evol. 2015;6:1169-1178.
##
## Inputs:
##   - code/utils.R
##   - data_private/age_standardized_rates.RDS
##   - data/pop_est_collapsed_long.RDS
##
## Outputs:
##   - data/geography_delta_rate.RDS
##   - data/geography_delta_rate_correlations.RDS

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

## Constants ----
set.seed(94304)
DECLINE_YEARS <- c(2018, 2023, 2024)
N_MSR <- 100000
N_CORES <- 10

DEATH_TYPE_MAP <- tibble::tribble(
    ~death_type,     ~fentanyl_involved,
    "all_drugs",     "total",
    "all_fentanyl",  "fentanyl-involved",
    "non_fentanyl",  "non-fentanyl",
    "unspecified",   "unspecified"
)

PERIOD_LABELS <- tibble::tribble(
    ~year_j, ~period_label,
    2018,    "2017-2018",
    2023,    "2022-2023",
    2024,    "2023-2024"
)

## Spatial weights ----
centroids <- return_st_info() |>
    dplyr::select(state_abb = abbrev, st_lon, st_lat) |>
    dplyr::filter(state_abb != "US") |>
    dplyr::arrange(state_abb)

states_sf <- sf::st_as_sf(centroids, coords = c("st_lon", "st_lat"), crs = 4326)
coords <- sf::st_coordinates(states_sf)
W5 <- spdep::nb2listw(
    spdep::knn2nb(spdep::knearneigh(coords, k = 5, longlat = TRUE)),
    style = "W"
)

## Data ----
rates_df <- readRDS(here::here("data_private", "age_standardized_rates.RDS"))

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
    dplyr::rename(year_j = year) |>
    dplyr::left_join(PERIOD_LABELS, by = "year_j")

rm(rates_df)

pop_df <- readRDS(here::here("data", "pop_est_collapsed_long.RDS")) |>
    dplyr::group_by(year, state_abb) |>
    dplyr::summarize(state_pop = sum(pop_est), .groups = "drop")

geo_df <- delta_rate_df |>
    dplyr::left_join(centroids, by = "state_abb") |>
    dplyr::filter(!is.na(st_lon)) |>
    dplyr::left_join(
        pop_df |> dplyr::rename(year_j = year),
        by = c("state_abb", "year_j")
    )

## Unweighted Spearman ----
unweighted_results <- geo_df |>
    dplyr::group_by(year_j, period_label, fentanyl_involved) |>
    dplyr::summarize(
        n_states = dplyr::n(),
        lon_spearman_rho = stats::cor(delta_rate, st_lon,
            method = "spearman", use = "complete.obs"
        ),
        lon_spearman_pval = tryCatch(
            stats::cor.test(delta_rate, st_lon, method = "spearman")$p.value,
            error = \(e) NA_real_
        ),
        lat_spearman_rho = stats::cor(delta_rate, st_lat,
            method = "spearman", use = "complete.obs"
        ),
        lat_spearman_pval = tryCatch(
            stats::cor.test(delta_rate, st_lat, method = "spearman")$p.value,
            error = \(e) NA_real_
        ),
        w_lon_spearman_rho = tryCatch(
            wCorr::weightedCorr(
                x = delta_rate, y = st_lon,
                weights = state_pop, method = "Spearman"
            ),
            error = \(e) NA_real_
        ),
        w_lat_spearman_rho = tryCatch(
            wCorr::weightedCorr(
                x = delta_rate, y = st_lat,
                weights = state_pop, method = "Spearman"
            ),
            error = \(e) NA_real_
        ),
        .groups = "drop"
    )

## MSR p-values (parallelized) ----
param_grid <- unweighted_results |>
    dplyr::select(year_j, period_label, fentanyl_involved) |>
    tidyr::expand_grid(measure = c("longitude", "latitude"))

## Set up parallel backend with safety for core crashes
future::plan(future::multisession, workers = N_CORES)
on.exit(future::plan(future::sequential), add = TRUE)

msr_results <- furrr::future_pmap_dfr(
    param_grid,
    function(year_j, period_label, fentanyl_involved, measure) {
        sub_df <- geo_df |>
            dplyr::filter(
                year_j == !!year_j,
                fentanyl_involved == !!fentanyl_involved
            ) |>
            dplyr::arrange(state_abb)

        y_var <- if (measure == "longitude") sub_df$st_lon else sub_df$st_lat

        result <- compute_msr_pval(sub_df$delta_rate, y_var, sub_df$state_pop,
            W5,
            n_msr = N_MSR
        )

        tibble::tibble(
            year_j = year_j,
            period_label = period_label,
            fentanyl_involved = fentanyl_involved,
            measure = measure,
            w_msr_pval = result$msr_pval
        )
    },
    .options = furrr::furrr_options(seed = 94304)
)

future::plan(future::sequential)

## Merge ----
lon_msr <- msr_results |>
    dplyr::filter(measure == "longitude") |>
    dplyr::transmute(
        year_j,
        period_label,
        fentanyl_involved,
        w_lon_msr_pval = w_msr_pval
    )

lat_msr <- msr_results |>
    dplyr::filter(measure == "latitude") |>
    dplyr::transmute(year_j, period_label, fentanyl_involved,
        w_lat_msr_pval = w_msr_pval
    )

correlation_results <- unweighted_results |>
    dplyr::left_join(lon_msr,
        by = c("year_j", "period_label", "fentanyl_involved")
    ) |>
    dplyr::left_join(lat_msr,
        by = c("year_j", "period_label", "fentanyl_involved")
    )

## Save ----
fs::dir_create(here::here("data"))
saveRDS(geo_df,
    here::here("data", "geography_delta_rate.RDS"),
    compress = "xz"
)
saveRDS(correlation_results,
    here::here("data", "geography_delta_rate_correlations.RDS"),
    compress = "xz"
)

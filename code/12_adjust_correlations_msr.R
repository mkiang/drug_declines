## 12_adjust_correlations_msr.R ----
##
## Combines MSR-adjusted correlation results from scripts 10 (geographic)
## and 11 (fentanyl exposure) into a single table. Applies Benjamini-Hochberg
## FDR correction across all tests.
##
## Inputs:
##   - data/geography_delta_rate_correlations.RDS
##   - data/fentanyl_exposure_delta_rate_correlations.RDS
##
## Outputs:
##   - data/ecological_correlations_msr_adjusted.RDS

## Imports ----
library(tidyverse)
library(here)

## Load ----
geo_corr <- readRDS(here::here("data", "geography_delta_rate_correlations.RDS"))
fent_corr <- readRDS(here::here("data", "fentanyl_exposure_delta_rate_correlations.RDS"))

## Reshape ----
geo_lon <- geo_corr |>
    dplyr::transmute(
        analysis = "Geographic", measure = "Longitude",
        year_j, period_label, fentanyl_involved,
        rho_weighted = w_lon_spearman_rho,
        msr_pval_weighted = w_lon_msr_pval
    )

geo_lat <- geo_corr |>
    dplyr::transmute(
        analysis = "Geographic", measure = "Latitude",
        year_j, period_label, fentanyl_involved,
        rho_weighted = w_lat_spearman_rho,
        msr_pval_weighted = w_lat_msr_pval
    )

fent_long <- fent_corr |>
    dplyr::filter(threshold == 5) |>
    dplyr::transmute(
        analysis = "Fentanyl market duration",
        measure = "Years since threshold",
        year_j = as.numeric(substr(period_label, 6, 9)),
        period_label, fentanyl_involved,
        rho_weighted = w_spearman_rho,
        msr_pval_weighted = w_msr_pval
    )

## Combine + FDR ----
all_msr <- dplyr::bind_rows(geo_lon, geo_lat, fent_long) |>
    dplyr::mutate(fdr_q_weighted = stats::p.adjust(msr_pval_weighted, method = "BH"))

## Save ----
fs::dir_create(here::here("data"))
saveRDS(all_msr,
    here::here("data", "ecological_correlations_msr_adjusted.RDS"),
    compress = "xz"
)

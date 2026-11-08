## 08_compute_geographic_concentration.R ----
##
## Computes concentration metrics (HHI, Lorenz, top-N shares) and ranked
## state contributions from pre-computed state-level contributions.
##
## Inputs:
##   - code/utils.R
##   - data/decomposition_summary.RDS
##
## Outputs:
##   - data/geographic_concentration.RDS

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "utils.R"))

## Constants ----
DECLINE_YEARS <- c(2018, 2023, 2024)

## Data ----
all_state_totals <- readRDS(
    here::here("data", "decomposition_summary.RDS")
)$state_contributions

## Concentration metrics ----
lorenz_data <- all_state_totals |>
    dplyr::filter(fentanyl_involved == "total") |>
    dplyr::group_by(year_j) |>
    dplyr::arrange(contribution, .by_group = TRUE) |>
    dplyr::mutate(
        national_total = sum(contribution),
        cume_contribution = cumsum(contribution),
        cume_pct = cume_contribution / national_total * 100,
        rank = dplyr::row_number()
    ) |>
    dplyr::ungroup()

concentration_metrics <- lorenz_data |>
    dplyr::group_by(year_j) |>
    dplyr::summarize(
        national_total = dplyr::first(national_total),
        n_sig_dec = sum(contribution < 0 &
            significant_cat == "Significant"),
        n_sig_inc = sum(contribution > 0 &
            significant_cat == "Significant"),
        n_for_50 = which(cume_pct >= 50)[1],
        n_for_80 = which(cume_pct >= 80)[1],
        top3_share = cume_pct[3],
        top10_share = cume_pct[10],
        hhi = {
            neg <- contribution[contribution < 0]
            sum((neg / sum(neg))^2)
        },
        .groups = "drop"
    ) |>
    dplyr::mutate(effective_n = 1 / hhi)

## Save ----
fs::dir_create(here::here("data"))
saveRDS(
    list(
        concentration_metrics = concentration_metrics,
        lorenz_data = lorenz_data
    ),
    here::here("data", "geographic_concentration.RDS"),
    compress = "xz"
)

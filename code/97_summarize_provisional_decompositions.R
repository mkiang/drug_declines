## 97_summarize_provisional_decompositions.R ----
##
## Summarizes the provisional decomposition and rate simulations into
## contribution, concentration, and rate data frames using the mortality
## component.
##
## Inputs:
##   - code/utils.R
##   - temp_output/provisional_sims/**/*.parquet
##
## Outputs:
##   - data/decomposition_summary_provisional.RDS
##   - data/geographic_concentration_provisional.RDS

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)

source(here::here("code", "utils.R"))

## Helper functions ----
return_sims_tbl <- function(con, output) {
    dplyr::tbl(
        con,
        sprintf(
            "read_parquet('%s')",
            here::here(
                "temp_output",
                "provisional_sims",
                output,
                "**/*.parquet"
            )
        )
    )
}

## Data ----
con <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
national_sims <- return_sims_tbl(con, "national_rate") |>
    dplyr::filter(decomp_component == "mortality")
race_sims <- return_sims_tbl(con, "race_specific") |>
    dplyr::filter(decomp_component == "mortality")
state_sims <- return_sims_tbl(con, "state") |>
    dplyr::filter(decomp_component == "mortality")
rate_sims <- return_sims_tbl(con, "std_rates") |>
    dplyr::collect()
n_sims <- rate_sims |>
    dplyr::distinct(batch_id, sim_id) |>
    nrow()

# National rate ----
national_total <- national_sims |>
    dplyr::group_by(comparison, period_i, period_j) |>
    summarize_simulated_contributions() |>
    dplyr::collect() |>
    add_significance()

fent_nonfent <- national_sims |>
    dplyr::group_by(comparison, period_i, period_j, fentanyl_involved) |>
    summarize_simulated_contributions() |>
    dplyr::collect() |>
    add_significance() |>
    dplyr::mutate(
        fentanyl_involved_cat = factor(
            fentanyl_involved,
            levels = c("fentanyl-involved", "non-fentanyl", "unspecified"),
            labels = c("Fentanyl-involved", "Non-fentanyl", "Unspecified")
        )
    )

# Race-specific rates ----
race_total <- race_sims |>
    dplyr::group_by(comparison, period_i, period_j, race_eth) |>
    summarize_simulated_contributions() |>
    dplyr::collect() |>
    add_significance()

race_fent <- race_sims |>
    dplyr::group_by(
        comparison,
        period_i,
        period_j,
        race_eth,
        fentanyl_involved
    ) |>
    summarize_simulated_contributions() |>
    dplyr::collect() |>
    add_significance()

# States ----
state_contributions <- dplyr::bind_rows(
    state_sims |>
        dplyr::group_by(comparison, period_i, period_j, state_abb) |>
        summarize_simulated_contributions() |>
        dplyr::collect() |>
        dplyr::mutate(fentanyl_involved = "total"),
    state_sims |>
        dplyr::group_by(
            comparison,
            period_i,
            period_j,
            state_abb,
            fentanyl_involved
        ) |>
        summarize_simulated_contributions() |>
        dplyr::collect()
) |>
    add_significance() |>
    add_printable_contribution()

## Concentration metrics ----
lorenz_data <- state_contributions |>
    dplyr::filter(fentanyl_involved == "total") |>
    dplyr::group_by(comparison) |>
    dplyr::arrange(contribution, .by_group = TRUE) |>
    dplyr::mutate(
        national_total = sum(contribution),
        cume_contribution = cumsum(contribution),
        cume_pct = cume_contribution / national_total * 100,
        rank = dplyr::row_number()
    ) |>
    dplyr::ungroup()

concentration_metrics <- lorenz_data |>
    dplyr::group_by(comparison, period_i, period_j) |>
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

# Age-standardized rates and rate ratios ----
std_rates <- rate_sims |>
    dplyr::group_by(comparison, period, race_eth, cause) |>
    dplyr::summarize(
        std_rate_lower = stats::quantile(std_rate, 0.025),
        std_rate_upper = stats::quantile(std_rate, 0.975),
        std_rate = mean(std_rate),
        .groups = "drop"
    )

rate_changes <- rate_sims |>
    dplyr::mutate(
        period_x = dplyr::if_else(period == period_i, "i", "j")
    ) |>
    dplyr::select(-period) |>
    tidyr::pivot_wider(names_from = period_x, values_from = std_rate) |>
    dplyr::mutate(
        rate_change = j - i,
        pct_change = (j - i) / i * 100
    ) |>
    dplyr::group_by(comparison, period_i, period_j, race_eth, cause) |>
    dplyr::summarize(
        rate_change_lower = stats::quantile(rate_change, 0.025),
        rate_change_upper = stats::quantile(rate_change, 0.975),
        rate_change = mean(rate_change),
        pct_change_lower = stats::quantile(pct_change, 0.025),
        pct_change_upper = stats::quantile(pct_change, 0.975),
        pct_change = mean(pct_change),
        .groups = "drop"
    )

rate_ratios <- rate_sims |>
    dplyr::filter(race_eth != "all") |>
    dplyr::group_by(comparison, period, cause, batch_id, sim_id) |>
    dplyr::mutate(
        rate_ratio = std_rate / std_rate[race_eth == "nhw"]
    ) |>
    dplyr::group_by(comparison, period, race_eth, cause) |>
    dplyr::summarize(
        rate_ratio_lower = stats::quantile(rate_ratio, 0.025),
        rate_ratio_upper = stats::quantile(rate_ratio, 0.975),
        rate_ratio = mean(rate_ratio),
        .groups = "drop"
    )

## Close out ----
duckdb::dbDisconnect(con)

## Save ----
saveRDS(
    list(
        national_total = national_total,
        fent_nonfent = fent_nonfent,
        race_total = race_total,
        race_fent = race_fent,
        state_contributions = state_contributions,
        std_rates = std_rates,
        rate_changes = rate_changes,
        rate_ratios = rate_ratios,
        n_sims = n_sims
    ),
    here::here("data", "decomposition_summary_provisional.RDS"),
    compress = "xz"
)
saveRDS(
    list(
        concentration_metrics = concentration_metrics,
        lorenz_data = lorenz_data
    ),
    here::here("data", "geographic_concentration_provisional.RDS"),
    compress = "xz"
)

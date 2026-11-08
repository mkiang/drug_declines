## 09_compute_equity_metrics.R ----
##
## Computes equity metrics from race-specific decomposition simulations:
## Absolute group differences at the simulation level (for correct UIs),
## which groups experienced significant decline per period, rate ratios by
## race across years (NHW baseline), and unspecified drug proportion.
##
## Inputs:
##   - code/utils.R
##   - data_private/age_standardized_rates.RDS
##   - data/decomposition_summary.RDS
##   - data_private/analytic_data.RDS
##   - data_private/overdispersion_parameters.RDS
##   - temp_output/decomposition_sims/race_specific/**/*.parquet
##
## Outputs:
##   - data/equity_metrics.RDS

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)

source(here::here("code", "utils.R"))

## Constants ----
DECLINE_YEARS <- c(2018, 2023, 2024)
RR_YEARS <- 1999:2024
RR_RACES <- c("nhw", "nhb", "nhaian", "hispanic", "nhapi")
N_SIM <- 10000
set.seed(94304)

RACE_ABBREV <- c(
    "hispanic" = "Hispanic",
    "nhaian" = "NH AIAN",
    "nhapi" = "NH Asian/PI",
    "nhb" = "NH Black",
    "nhw" = "NH White"
)

## Data ----
temp_x <- readRDS(
    here::here("data_private", "age_standardized_rates.RDS")
) |>
    categorize_race() |>
    categorize_sex() |>
    categorize_death() |>
    categorize_fentanyl_involved()

age_std_df <- temp_x |>
    dplyr::filter(measure == "age_std_rate") |>
    dplyr::rename(std_rate = value) |>
    dplyr::select(-measure)

rm(temp_x)

race_total_contributions <- readRDS(
    here::here("data", "decomposition_summary.RDS")
)$race_total

## Rate ratio simulation inputs ----
rr_analytic_df <- readRDS(here::here("data_private", "analytic_data.RDS"))
theta_df <- readRDS(here::here("data_private", "overdispersion_parameters.RDS"))

## DuckDB connection for simulation-level equity diffs ----
SQL_RACE <- sprintf(
    "read_parquet('%s')",
    here::here(
        "temp_output",
        "decomposition_sims",
        "race_specific",
        "**/*.parquet"
    )
)

con <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
decomp_sims_race_rate <- dplyr::tbl(con, SQL_RACE) |>
    dplyr::filter(decomp_component == "mortality")

## Abs. diff in improvements (NHW - Other) at simulation level ----
## Positive = Other group improved more than NHW (gap closing)
## Negative = NHW improved more (gap widening)
equity_diff <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race_rate |>
            dplyr::filter(year_j == yr) |>
            dplyr::group_by(race_eth, batch_id, sim_id) |>
            dplyr::summarize(
                total = sum(contribution) * 100000,
                .groups = "drop"
            ) |>
            dplyr::collect() |>
            tidyr::pivot_wider(
                names_from = race_eth,
                values_from = total
            ) |>
            dplyr::transmute(
                batch_id, sim_id,
                Hispanic = nhw - hispanic,
                `NH AIAN` = nhw - nhaian,
                `NH Asian/PI` = nhw - nhapi,
                `NH Black` = nhw - nhb
            ) |>
            tidyr::pivot_longer(
                cols = c(Hispanic, `NH AIAN`, `NH Asian/PI`, `NH Black`),
                names_to = "comparison",
                values_to = "diff"
            ) |>
            dplyr::group_by(comparison) |>
            dplyr::summarize(
                equity_diff = mean(diff),
                equity_diff_lower = stats::quantile(diff, 0.025),
                equity_diff_upper = stats::quantile(diff, 0.975),
                .groups = "drop"
            ) |>
            dplyr::mutate(year_j = yr)
    })
) |>
    dplyr::mutate(
        sig = equity_diff_lower * equity_diff_upper > 0,
        period = factor(year_j,
            levels = c(2018, 2023, 2024),
            labels = c("2017-18", "2022-23", "2023-24")
        )
    )

## Equity summary: which groups declined significantly per period ----
equity_by_period <- race_total_contributions |>
    dplyr::mutate(
        sig_decline = contribution < 0 &
            significant_cat == "Significant",
        race_abbr = RACE_ABBREV[race_eth]
    )

equity_summary <- equity_by_period |>
    dplyr::group_by(year_j) |>
    dplyr::summarize(
        n_sig = sum(sig_decline),
        n_total = dplyr::n(),
        groups_declining = paste(race_abbr[sig_decline], collapse = ", "),
        .groups = "drop"
    )

## Rate ratios (NHW baseline) with simulation-based 95% UIs ----
## For each year y: simulate age-std rate from NB(size=theta, mu=observed_deaths_y)
## Rate ratio = sim_rate_race / sim_rate_nhw within each simulation

## Population weights for "All Other" pooled group (observed, not simulated)
pop_weights <- age_std_df |>
    dplyr::filter(
        state_abb == "US", sex == "all", death_type == "all_drugs",
        race_eth %in% c("nhb", "hispanic", "nhaian", "nhapi")
    ) |>
    dplyr::select(race_eth, year, population) |>
    dplyr::group_by(year) |>
    dplyr::mutate(pop_weight = population / sum(population)) |>
    dplyr::ungroup()

## State-level input data for RR simulation (no US aggregate rows)
rr_sub_base <- rr_analytic_df |>
    dplyr::filter(
        state_abb != "US",
        sex == "all",
        death_type == "all_drugs",
        year %in% RR_YEARS
    ) |>
    dplyr::left_join(
        theta_df |> dplyr::select(-mu, -var, -state_name, -state_fips),
        by = c("state_abb", "sex", "race_eth", "age_group")
    ) |>
    dplyr::select(year, 
                  state_abb,
                  age_group,
                  race_eth,
                  n_deaths,
                  pop_est, 
                  unitw,
                  theta)

## Simulate national age-std rates per race into long tibble:
##      race_eth, year, sim_id, sim_rate
rr_sim_long <- purrr::map(RR_RACES, \(r) {
    sub <- rr_sub_base |>
        dplyr::filter(race_eth == r) |>
        dplyr::select(-race_eth)

    raw <- simulate_national_rate_raw(sub, n_sims = N_SIM)

    tibble::as_tibble(t(raw), .name_repair = "minimal") |>
        dplyr::mutate(sim_id = dplyr::row_number()) |>
        tidyr::pivot_longer(-sim_id, names_to = "year", values_to = "sim_rate") |>
        dplyr::mutate(year = as.integer(year), race_eth = r)
}) |>
    dplyr::bind_rows() |>
    dplyr::mutate(sim_rate_per100k = sim_rate * 100000)

## NHW reference within each simulation
nhw_sim <- rr_sim_long |>
    dplyr::filter(race_eth == "nhw") |>
    dplyr::select(year, sim_id, nhw_sim_rate = sim_rate_per100k)

## Per-group rate ratios
per_group <- rr_sim_long |>
    dplyr::left_join(nhw_sim, by = c("year", "sim_id")) |>
    dplyr::mutate(sim_rr = sim_rate_per100k / nhw_sim_rate) |>
    dplyr::group_by(race_eth, year) |>
    dplyr::summarize(
        rate = mean(sim_rate_per100k),
        nhw_rate = mean(nhw_sim_rate),
        rr = mean(sim_rr),
        rr_lower = stats::quantile(sim_rr, 0.025),
        rr_upper = stats::quantile(sim_rr, 0.975),
        .groups = "drop"
    )

## "All Other" pooled group (population-weighted non-NHW rate)
all_other <- rr_sim_long |>
    dplyr::filter(race_eth != "nhw") |>
    dplyr::left_join(
        pop_weights |> dplyr::select(race_eth, year, pop_weight),
        by = c("race_eth", "year")
    ) |>
    dplyr::group_by(year, sim_id) |>
    dplyr::summarize(
        other_rate = sum(sim_rate_per100k * pop_weight),
        .groups = "drop"
    ) |>
    dplyr::left_join(nhw_sim, by = c("year", "sim_id")) |>
    dplyr::mutate(sim_rr = other_rate / nhw_sim_rate) |>
    dplyr::group_by(year) |>
    dplyr::summarize(
        race_eth = "all_other",
        rate = mean(other_rate),
        nhw_rate = mean(nhw_sim_rate),
        rr = mean(sim_rr),
        rr_lower = stats::quantile(sim_rr, 0.025),
        rr_upper = stats::quantile(sim_rr, 0.975),
        .groups = "drop"
    )

rate_ratios_all <- dplyr::bind_rows(per_group, all_other) |>
    dplyr::arrange(year, race_eth)

## Unspecified drug proportion over time ----
unspec_prop <- age_std_df |>
    dplyr::filter(
        state_abb == "US",
        sex == "all",
        race_eth == "all",
        death_type %in% c("all_drugs", "unspecified_alone"),
        year %in% c(2017, 2022, 2024)
    ) |>
    dplyr::select(year, death_type, std_rate) |>
    tidyr::pivot_wider(names_from = death_type, values_from = std_rate) |>
    dplyr::mutate(pct_unspec = unspecified_alone / all_drugs * 100)

## Close out ----
duckdb::dbDisconnect(con, shutdown = TRUE)
closeAllConnections()

## Save ----
fs::dir_create(here::here("data"))
saveRDS(
    list(
        equity_diff = equity_diff,
        equity_summary = equity_summary,
        rate_ratios = rate_ratios_all,
        unspec_prop = unspec_prop
    ),
    here::here("data", "equity_metrics.RDS"),
    compress = "xz"
)

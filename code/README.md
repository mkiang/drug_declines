# `code/`

## Analysis files

1. `01_ingest_death_data.R`: Reads NCHS restricted-access multiple-cause-of-death raw text files, subsets columns, and saves as parquets.
    - **Inputs**: `code/utils.R`, `data_private/mcod_raw/MULT*.zip`
    - **Outputs**: `data_private/mcod_processed/mcod_{year}.parquet`
2. `02_ingest_population_data.R`: Reads SEER bridged-race population estimates and saves collapsed long-format population data.
    - **Inputs**: `data_raw/us.1990_2024.20ages.adjusted.txt.gz`
    - **Outputs**: `data/pop_est_collapsed_long.RDS`
3. `03_create_analytic_data.R`: Merges death and population data, flags mutually exclusive drug categories, and calculates mortality rates.
    - **Inputs**: `code/utils.R`, `data/pop_est_collapsed_long.RDS`, `data_private/mcod_processed/*.parquet`
    - **Outputs**: `data_private/analytic_data.RDS`
4. `04_calculate_overdispersion_parameter.R`: Calculates negative binomial overdispersion parameter (theta) by state, race, sex, and age group.
    - **Inputs**: `data_private/analytic_data.RDS`
    - **Outputs**: `data_private/overdispersion_parameters.RDS`
5. `05_calculate_and_simulate_rates.R`: Calculates age-standardized rates and simulates Monte Carlo uncertainty intervals via negative binomial draws.
    - **Inputs**: `code/utils.R`, `data_private/analytic_data.RDS`, `data_private/overdispersion_parameters.RDS`
    - **Outputs**: `temp_output/age_std_rates/simulated_rates_*.RDS`, `data_private/age_standardized_rates.RDS`
6. `06_simulate_decompositions.R`: Runs Monte Carlo simulations of Kitagawa decompositions for national-rate and race-specific targets.
    - **Inputs**: `code/utils.R`, `data_private/analytic_data.RDS`, `data_private/overdispersion_parameters.RDS`
    - **Outputs**: `temp_output/decomposition_sims/national_rate/{year}/*.parquet`, `temp_output/decomposition_sims/race_specific/{year}/*.parquet`
7. `07_summarize_decompositions.R`: Summarizes decomposition simulations into analytic dataframes.
    - **Inputs**: `code/utils.R`, `data_private/age_standardized_rates.RDS`, `temp_output/decomposition_sims/**/*.parquet`
    - **Outputs**: `data/decomposition_summary.RDS`
8. `08_compute_geographic_concentration.R`: Computes concentration metrics (HHI, Lorenz, top-N shares) and ranked state contributions from pre-computed state-level contributions.
    - **Inputs**: `code/utils.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `data/geographic_concentration.RDS`
9. `09_compute_equity_metrics.R`: Computes equity metrics.
    - **Inputs**: `code/utils.R`, `data_private/age_standardized_rates.RDS`, `data/decomposition_summary.RDS`, `data_private/analytic_data.RDS`, `data_private/overdispersion_parameters.RDS`, `temp_output/decomposition_sims/race_specific/**/*.parquet`
    - **Outputs**: `data/equity_metrics.RDS`
10. `10_compute_geography_correlations.R`: State-level correlations between longitude/latitude and year-over-year mortality rate change (population-weighted Spearman with MSR-adjusted p-values).
    - **Inputs**: `code/utils.R`, `data_private/age_standardized_rates.RDS`, `data/pop_est_collapsed_long.RDS`
    - **Outputs**: `data/geography_delta_rate.RDS`, `data/geography_delta_rate_correlations.RDS`
11. `11_compute_fentanyl_correlations.R`: State-level correlations between fentanyl-market duration and year-over-year mortality rate change (population-weighted Spearman with MSR-adjusted p-values).
    - **Inputs**: `code/utils.R`, `data_private/age_standardized_rates.RDS`, `data/pop_est_collapsed_long.RDS`
    - **Outputs**: `data/fentanyl_exposure_delta_rate_scatter.RDS`, `data/fentanyl_exposure_delta_rate_correlations.RDS`
12. `12_adjust_correlations_msr.R`: Combines geographic and fentanyl correlation results and applies Benjamini-Hochberg FDR correction.
    - **Inputs**: `data/geography_delta_rate_correlations.RDS`, `data/fentanyl_exposure_delta_rate_correlations.RDS`
    - **Outputs**: `data/ecological_correlations_msr_adjusted.RDS`
## Utility files

- `utils.R`: Shared utility functions.
- `mk_nytimes.R`: Custom ggplot2 theme.

## Figure files

Each figure script reads from `./data` (or `./data_private`) and writes a PDF and JPG to `./plots` plus a CSV of the plotted data to `./output`. All of them source `code/mk_nytimes.R` for the theme.

### Main manuscript figures

13. `13_fig01_race_trajectories.R`: Age-standardized rate trajectories by race/ethnicity over the full study period, with the three decline periods shaded and ribbon uncertainty intervals.
    - **Inputs**: `code/utils.R`, `code/mk_nytimes.R`, `data_private/age_standardized_rates.RDS`
    - **Outputs**: `plots/fig01_race_trajectories.{pdf,jpg}`, `output/fig01_race_trajectories.csv`
14. `14_fig02_race_contributions.R`: Race-specific and national contributions to rate change by fentanyl involvement across the three periods. Dodged point-range plot in a 2x3 grid.
    - **Inputs**: `code/utils.R`, `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/fig02_race_contributions.{pdf,jpg}`, `output/fig02_race_contributions.csv`
15. `15_fig03to05_state_maps.R`: Choropleth maps of state-level contributions to the national decline, one figure per decline period, in a 2x2 grid (all drug deaths plus the three substance categories that partition them). Non-significant states are left unfilled; see `26` for the version that fills every state.
    - **Inputs**: `code/utils.R`, `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/fig0{3,4,5}_state_maps_*.{pdf,jpg}`, `output/fig0{3,4,5}_state_maps_*.csv`

### Supplemental figures

16. `16_efig01_sex_race_deltas.R`: eFigure 1 — sex-stratified contributions by race/ethnicity across the three periods.
    - **Inputs**: `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/efig01_sex_race_deltas.{pdf,jpg}`, `output/efig01_sex_race_deltas.csv`
17. `17_efig02_age_race_deltas.R`: eFigure 2 — contributions by 4-bin age group and race/ethnicity across the three periods.
    - **Inputs**: `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/efig02_age_race_deltas.{pdf,jpg}`, `output/efig02_age_race_deltas.csv`
18. `18_efig03_composition_sensitivity.R`: eFigure 3 — compares the mortality-only decomposition (primary) with the composition + mortality combined change. Also writes the combined-component summary used by the sensitivity eTable.
    - **Inputs**: `code/utils.R`, `code/mk_nytimes.R`, `data_private/age_standardized_rates.RDS`, `data/decomposition_summary.RDS`, `temp_output/decomposition_sims/**/*.parquet`
    - **Outputs**: `data/decomposition_summary_combined.RDS`, `plots/efig03_composition_sensitivity.{pdf,jpg}`, `output/efig03_composition_sensitivity.csv`
19. `19_efig04_substance_detail.R`: eFigure 4 — substance-specific contributions to the national decline, 17 mutually exclusive categories.
    - **Inputs**: `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/efig04_substance_detail.{pdf,jpg}`, `output/efig04_substance_detail.csv`
20. `20_efig05_to_08_race_substance_detail.R`: eFigures 5-8 — race x substance contributions, absolute for each period plus percent-of-total for 2023-2024.
    - **Inputs**: `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/efig0{5,6,7}_race_substance_abs_*.{pdf,jpg}`, `plots/efig08_race_substance_pct_2024.{pdf,jpg}`, `output/efig05_to_08_race_substance_detail.csv`
21. `21_efig09_rate_ratios_over_time.R`: eFigure 9 — mortality rate ratios over time with NH White as reference, 1999-2024, log scale with 95% uncertainty intervals.
    - **Inputs**: `code/mk_nytimes.R`, `data/equity_metrics.RDS`
    - **Outputs**: `plots/efig09_rate_ratios_over_time.{pdf,jpg}`, `output/efig09_rate_ratios_over_time.csv`
22. `22_efig10_lorenz_curves.R`: eFigure 10 — Lorenz curves for the geographic concentration of the decline, by period.
    - **Inputs**: `code/mk_nytimes.R`, `data/geographic_concentration.RDS`
    - **Outputs**: `plots/efig10_lorenz_curves.{pdf,jpg}`, `output/efig10_lorenz_curves.csv`
23. `23_efig11_scatter_fentanyl_exposure.R`: eFigure 11 — state-level rate change vs years since fentanyl arrival, by period and fentanyl involvement (threshold = 5 per 100,000). Also writes the annotation table used on the figure.
    - **Inputs**: `code/mk_nytimes.R`, `data_private/age_standardized_rates.RDS`, `data/fentanyl_exposure_delta_rate_scatter.RDS`, `data/fentanyl_exposure_delta_rate_correlations.RDS`, `data/ecological_correlations_msr_adjusted.RDS`
    - **Outputs**: `data/fentanyl_exposure_correlation_summary.RDS`, `plots/efig11_scatter_fentanyl_exposure.{pdf,jpg}`, `output/efig11_scatter_fentanyl_exposure.csv`
24. `24_efig12_scatter_longitude.R`: eFigure 12 — state center-of-population longitude vs year-over-year rate change, by period and fentanyl involvement.
    - **Inputs**: `code/mk_nytimes.R`, `data_private/age_standardized_rates.RDS`, `data/geography_delta_rate.RDS`, `data/ecological_correlations_msr_adjusted.RDS`
    - **Outputs**: `plots/efig12_scatter_lon.{pdf,jpg}`, `output/efig12_scatter_lon.csv`
25. `25_efig13_scatter_latitude.R`: eFigure 13 — the same, for latitude.
    - **Inputs**: `code/mk_nytimes.R`, `data_private/age_standardized_rates.RDS`, `data/geography_delta_rate.RDS`, `data/ecological_correlations_msr_adjusted.RDS`
    - **Outputs**: `plots/efig13_scatter_lat.{pdf,jpg}`, `output/efig13_scatter_lat.csv`
26. `26_efig14_state_maps_all_states.R`: eFigure 14 — the Figure 3-5 maps with every state filled regardless of significance, all three periods in one grid.
    - **Inputs**: `code/utils.R`, `code/mk_nytimes.R`, `data/decomposition_summary.RDS`
    - **Outputs**: `plots/efig14_state_maps_all_states.{pdf,jpg}`, `output/efig14_state_maps_all_states.csv`

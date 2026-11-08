# `data/`

Processed, analysis-ready RDS files produced by scripts in `./code/`. Dataframes have one row per `year_j` (the second year in a two-year range; e.g., 2018 in 2017-2018). Rates are per person (i.e., not per 100,000).

## `pop_est_collapsed_long.RDS`

Dataframe. Cleaned up SEER bridged-race population estimates, long format: `year, state_abb, state_fips, sex, race_eth, age_group, pop_est`. *From `02`. Used by `03`, `10`, `11`.*

## `decomposition_summary.RDS`

Named list. Mortality-rate component of the Kitagawa decomposition across three decline periods (2017-18, 2022-23, 2023-24). All items carry `contribution, contribution_lower, contribution_upper, year_j, significant`; grouping varies.

- **`$state_contributions`**: state x fentanyl involvement.
- **`$substance_contributions`**: national decomposition by substance (17 mutually exclusive categories) and fentanyl involvement.
- **`$fent_nonfent`**: national totals by fentanyl involvement (fentanyl / non-fentanyl / unspecified).
- **`$national_total`**: national all-drug totals.
- **`$national_sex`**: national totals by sex.
- **`$age_total_big4`**: national totals by 4-bin age group (0-19, 20-49, 50-64, 65+).
- **`$race_total`**: race/ethnicity totals (5 groups x 3 years).
- **`$race_fent`**: race x fentanyl involvement.
- **`$race_substance`**: race x substance x fentanyl involvement, with `total_contribution` and `pct_of_total`.
- **`$race_sex`**: race x sex.
- **`$age_race`**: race x 6-bin age group.
- **`$age_race_big4`**: race x 4-bin age group (0-19, 20-49, 50-64, 65+).

*From `07`. Used by `08`, `09`, `14`-`20`, `26`; qmds `00`, `02`, `08`, `10`-`13`.*

## `decomposition_summary_combined.RDS`

Named list (4 items). Same structure as above but using the *composition + mortality* combined component (total observed change) for sensitivity analysis. Contains `$fent_nonfent`, `$national_total`, `$race_total`, `$race_fent`. *From `18`. Used by qmds `11`.*

## `equity_metrics.RDS`

Named list (4 items).

- **`$equity_diff`**: NHW-minus-group rate-change differences with 95% UIs (4 comparisons x 3 years).
- **`$equity_summary`**: count of groups with significant declines per period.
- **`$rate_ratios`**: group/NHW rate ratios with simulation UIs.
- **`$unspec_prop`**: unspecified-drug proportion per year.

*From `09`. Used by `21`; qmds `00`, `02`, `04`-`07`.*

## `geographic_concentration.RDS`

Named list (2 items).

- **`$concentration_metrics`**: HHI, effective N, top-3/top-10 share, number of states needed for 50/80% of the decline.
- **`$lorenz_data`**: ranked state contributions for Lorenz curves (`cume_contribution`, `cume_pct`).

*From `08`. Used by `22`; qmds `00`, `14`.*

## `geography_delta_rate.RDS`

Dataframe. State-level year-over-year rate change with centroid coords and state population, by fentanyl involvement. *From `10`. Used by `24`, `25`.*

## `geography_delta_rate_correlations.RDS`

Dataframe. Longitude and latitude Spearman correlations (unweighted + population-weighted), with MSR-adjusted p-values, by period and fentanyl involvement. *From `10`. Used by `12`.*

## `fentanyl_exposure_delta_rate_scatter.RDS`

Dataframe. State x period scatter data — delta rate vs years since fentanyl arrival — at three thresholds (2.5, 5, 10 per 100k). *From `11`. Used by `23`.*

## `fentanyl_exposure_delta_rate_correlations.RDS`

Dataframe. Spearman correlations between fentanyl market duration and rate change, with MSR-adjusted p-values (threshold = 5). *From `11`. Used by `12`, `23`; qmds `16`.*

## `fentanyl_exposure_correlation_summary.RDS`

Dataframe. Annotation-ready correlation table for the fentanyl-exposure scatter figure. *From `23`. Used for figure annotation only.*

## `ecological_correlations_msr_adjusted.RDS`

Dataframe. Combined geography + fentanyl correlations with MSR p-values and Benjamini-Hochberg FDR q-values. *From `12`. Used by `23`-`25`; qmds `00`, `15`.*

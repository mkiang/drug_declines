
<!-- README.md is generated from README.Rmd. Please edit that file -->

## Racial and geographic inequities during periods of declining drug overdose mortality rates

<img src="./plots/fig02_race_contributions.jpg" width="750px" style="display: block; margin: auto;" />

This repository, [`drug_declines`](https://github.com/mkiang/drug_declines), contains reproducible code and (when possible) data for our paper, “[Racial and geographic inequities during periods of declining drug overdose mortality rates](https://doi.org/10.1001/jamahealthforum.2026.4598)”, which uses restricted-use [National Center for Health Statistics](https://www.cdc.gov/nchs/) multiple cause-of-death data to decompose three year-over-year declines in US drug overdose mortality (2017-2018, 2022-2023, 2023-2024) by race/ethnicity, substance involvement, and geography.

The full citation is:

> Kiang MV, Polizzi A, Riddell CA, Humphreys K, Alexander MJ. Racial and geographic inequities during periods of declining drug overdose mortality rates. *JAMA Health Forum*. 2026;7(12):e264598. doi:[10.1001/jamahealthforum.2026.4598](https://doi.org/10.1001/jamahealthforum.2026.4598)

The code and data as they stood at publication are in the [`at-publication`](https://github.com/mkiang/drug_declines/releases/tag/at-publication) release. We may update this repository with more recent analyses as new data become available, so results from the current version may differ from the paper.

## Updated analyses with provisional data (unpublished)

We also created a (not peer-reviewed) unpublished supplement that applies the paper’s decomposition to more recent provisional death data from [CDC WONDER](https://wonder.cdc.gov/mcd-icd10-provisional.html).

It extends our analyses to the 2024-2025 decline as well as the decline from the latest 12 months available (compared to the 12 months earlier), which we will update regularly. You can [view the current version](https://htmlpreview.github.io/?https://github.com/mkiang/drug_declines/blob/main/qmds/provisional/90_provisional_declines_May2025toMay2026.html) in a browser or download its HTML and Word files from [`./qmds/provisional`](./qmds/provisional).

Note that provisional counts change as death records are completed, so these results may differ from the final data and from the paper. We had to adapt our method (which used individual-level data) to the aggregated and suppressed provisional data, so the method is not identical. Details are described in the appendix of the document.

## Issues

Please report issues via email or the [issues page](https://github.com/mkiang/drug_declines/issues).

## About this repository

All code can be found in the `./code` folder and is designed to be run sequentially. The first few lines of each code file contain a brief description of the tasks related to that file.

- **`./code`**: Contains all analytic code. Scripts `01` through `04` ingest death data, population data, and compute overdispersion parameters. Scripts `05` through `07` run Monte Carlo simulations of age-standardized rates and Kitagawa decompositions. Scripts `08` through `12` perform different analyses (geographic concentration, equity metrics, ecological correlations with MSR spatial adjustment). Scripts `13` through `26` generate all manuscript figures. Scripts `90` through `98` produce the unpublished provisional supplement. The `utils.R` file contains shared utility functions and `mk_nytimes.R` contains the custom ggplot2 theme.
- **`./data`**: Contains processed analysis-ready data files (RDS format). These are the intermediate outputs used by figure scripts and QMD table files.
- **`./data_raw`**: Contains publicly available raw data (SEER bridged-race population estimates, plus the CDC WONDER exports, Census Bureau population estimates, and NCHS provisional overdose counts used by the provisional supplement). See `./data_raw/README.md` for sources and access dates.
- **`./data_private`**: Contains restricted-use NCHS multiple cause-of-death data and derived files. These files are **not included in this repository** due to data use agreement restrictions. See the **Reproducibility** section below.
- **`./output`**: Contains CSV representations of all figures (plotted data only), and a `tables/` subfolder with CSV and XLSX twins of every rendered table.
- **`./plots`**: Contains all manuscript figures in PDF (vector) and JPG formats.
- **`./qmds`**: Contains Quarto documents that generate inline manuscript numbers (`00`) and all supplemental tables (`01`-`17`). The `provisional/` subfolder holds the unpublished provisional supplement.
- **`./temp_output`**: Contains Monte Carlo simulation parquets (age-standardized rates, decomposition batches, MSR permutation bounds). This folder is large and **not included on GitHub**.
- The project root also contains `_quarto.yml` and `_quarto_param_qmds.sh` files, which are helpful for generating all Tables and eTables.

### `./code` folder

The analytic pipeline in the `./code` folder is designed to have each file run sequentially. Each file performs a discrete task and some tasks may be dependent on the output of previous tasks. See `./code/README.md` for full input/output details for every script.

- **`01_ingest_death_data.R`**: Reads NCHS restricted-access MCOD raw text files, subsets columns, and saves as parquets.
- **`02_ingest_population_data.R`**: Reads SEER bridged-race population estimates and saves collapsed long-format population data.
- **`03_create_analytic_data.R`**: Merges death and population data, flags mutually exclusive drug categories, and calculates mortality rates.
- **`04_calculate_overdispersion_parameter.R`**: Calculates negative binomial overdispersion parameter (theta) by state, race, sex, and age group.
- **`05_calculate_and_simulate_rates.R`**: Calculates age-standardized rates and simulates Monte Carlo uncertainty intervals via negative binomial draws.
- **`06_simulate_decompositions.R`**: Runs Monte Carlo simulations of Kitagawa decompositions for national-rate and race-specific targets.
- **`07_summarize_decompositions.R`**: Summarizes decomposition simulations into 10 analysis-ready contribution data frames (mortality-only component).
- **`08_compute_geographic_concentration.R`**: Computes concentration metrics (HHI, Lorenz, top-N shares) from state-level contributions.
- **`09_compute_equity_metrics.R`**: Computes equity metrics — NHW vs. other group improvement differences, rate ratios, and unspecified drug proportions.
- **`10_compute_geography_correlations.R`**: State-level correlations between longitude/latitude and year-over-year mortality rate change (population-weighted Spearman with MSR-adjusted p-values).
- **`11_compute_fentanyl_correlations.R`**: State-level correlations between fentanyl market duration and year-over-year mortality rate change (population-weighted Spearman with MSR-adjusted p-values).
- **`12_adjust_correlations_msr.R`**: Combines geographic and fentanyl correlation results and applies Benjamini-Hochberg FDR correction.
- **`13` to `15`**: Figures 1 to 5 for the main manuscript (`15` emits Figures 3, 4, and 5, one per decline period).
- **`16` to `26`**: eFigures 1 to 14 for supplemental materials.
- **`90` to `98`**: The unpublished provisional supplement (CDC WONDER ingest, Census Bureau and VSRR downloads, simulations, summaries, and validation against the paper).

### `./qmds` folder

You can render all related tables (including the parameterized tables) by running `quarto render` in your terminal in the project root.

- **`00`**: All numbers used in the manuscript (code generated).
- **`01`**: eTable 1 — national age-standardized rates.
- **`02`**: eTable 2 — clinical snapshot by race/ethnicity.
- **`03`-`07`**: eTables 3-7 — age-standardized rates by race/ethnicity.
- **`08`-`11`**: eTables 8-11 — race contributions, sex-stratified contributions, age-stratified contributions, composition sensitivity.
- **`12`**: eTables 12-14 — substance-specific contributions (*parameterized* across three periods).
- **`13`**: eTables 15-17 — state-level contributions (*parameterized* across three periods).
- **`14`**: eTable 18 — geographic concentration metrics.
- **`15`**: eTables 19-21 — ecological correlations.
- **`16`**: eTable 22 — fentanyl market duration threshold sensitivity.
- **`17`**: eTable 23 — substances involved in drug deaths.
- **`provisional/`**: The unpublished provisional supplement. Run `quarto render` inside this folder to build its HTML and Word files.

## Authors (alphabetical)

- [Monica Alexander](https://www.monicaalexander.com)
- [Keith Humphreys](https://profiles.stanford.edu/keith-humphreys)
- [Mathew V Kiang](https://mathewkiang.com) (![Github](http://i.imgur.com/9I6NRUm.png): [mkiang](https://github.com/mkiang))
- [Antonino Polizzi](https://www.demogr.mpg.de/en/about_us_6113/staff_directory_1899/antonino_polizzi_4312)
- [Corinne Riddell](https://publichealth.berkeley.edu/people/corinne-riddell/)

## Acknowledgements

Anthropic’s Claude (Opus 4.8) was used in this project to:

- Reformat code into a consistent style across scripts.
- Rename and renumber scripts and output files to consistent conventions.
- Consolidate shared helper functions into `utils.R` and remove redundant code.
- Add `{roxygen2}` documentation to shared functions and a header to each script listing its inputs and outputs.
- Improve the `README` files, including this one and those in `./code`, `./data`, and `./data_raw`.
- Debug the analytic pipeline.
- Optimize code (e.g., speed up the simulation code).
- Generate every number reported in the manuscript text from code (`./qmds/00_numbers_in_text.qmd`) and check each against the manuscript.
- Verify that the full pipeline runs from scratch, in order, without errors.

## Notes on reproducibility

### Data availability

The primary data source is restricted-use NCHS multiple cause-of-death microdata (1999-2024), which cannot be shared publicly due to the data use agreement. Researchers can apply for access through the [NCHS Research Data Center](https://www.cdc.gov/nchs/data-access/index.html). Population denominators are publicly available from the [SEER program](https://seer.cancer.gov/popdata/) and are included in `./data_raw`.

### Computational requirements

All simulations and computation can be done with ~12 cores and assuming ~10GB of memory per core.

### Package management

This project uses the [`renv`](https://rstudio.github.io/renv/articles/renv.html) package for package version control. To use this, open the project in [RStudio](https://rstudio.com/) and run `renv::restore()`.

### Session info

``` r
> sessioninfo::session_info()
─ Session info ───────────────────────────────────────────────────────────────
 setting  value
 version  R version 4.5.2 (2025-10-31)
 os       macOS Tahoe 26.6.1
 system   aarch64, darwin20
 ui       X11
 language (EN)
 collate  en_US.UTF-8
 ctype    en_US.UTF-8
 tz       America/Los_Angeles
 date     2026-08-12
 pandoc   3.10 @ /opt/homebrew/bin/pandoc
 quarto   1.9.37 @ /usr/local/bin/quarto

─ Packages ───────────────────────────────────────────────────────────────────
 package      * version   date (UTC) lib source
 ade4           1.7-24    2026-03-21 [1] CRAN (R 4.5.2)
 adegenet       2.1.11    2025-02-06 [1] CRAN (R 4.5.0)
 adegraphics    1.0-22    2025-04-07 [1] CRAN (R 4.5.0)
 adephylo       1.1-17    2025-03-14 [1] CRAN (R 4.5.0)
 adespatial   * 0.3-29    2026-03-21 [1] CRAN (R 4.5.2)
 ape            5.8-1     2024-12-16 [1] CRAN (R 4.5.0)
 arrow        * 25.0.0    2026-07-16 [1] CRAN (R 4.5.2)
 assertthat     0.2.1     2019-03-21 [1] CRAN (R 4.5.0)
 bit            4.6.0     2025-03-06 [1] CRAN (R 4.5.0)
 bit64          4.6.0-1   2025-01-16 [1] CRAN (R 4.5.0)
 boot           1.3-32    2025-08-29 [1] CRAN (R 4.5.2)
 class          7.3-23    2025-01-01 [1] CRAN (R 4.5.2)
 classInt       0.4-11    2025-01-08 [1] CRAN (R 4.5.0)
 cli            3.6.6     2026-04-09 [1] CRAN (R 4.5.2)
 cluster        2.1.8.1   2025-03-12 [1] CRAN (R 4.5.2)
 codetools      0.2-20    2024-03-31 [1] CRAN (R 4.5.2)
 colorspace     2.1-1     2024-07-26 [1] CRAN (R 4.5.0)
 crayon         1.5.3     2024-06-20 [1] CRAN (R 4.5.0)
 DBI          * 1.2.3     2024-06-02 [1] CRAN (R 4.5.0)
 deldir         2.0-4     2024-02-28 [1] CRAN (R 4.5.0)
 digest         0.6.39    2025-11-19 [1] CRAN (R 4.5.2)
 doParallel   * 1.0.17    2022-02-07 [1] CRAN (R 4.5.0)
 doRNG        * 1.8.6.3   2026-02-05 [1] CRAN (R 4.5.2)
 dplyr        * 1.1.4     2023-11-17 [1] CRAN (R 4.5.0)
 duckdb       * 1.5.5     2026-07-25 [1] CRAN (R 4.5.2)
 e1071          1.7-16    2024-09-16 [1] CRAN (R 4.5.0)
 evaluate       1.0.3     2025-01-10 [1] CRAN (R 4.5.0)
 farver         2.1.2     2024-05-13 [1] CRAN (R 4.5.0)
 fastmap        1.2.0     2024-05-15 [1] CRAN (R 4.5.0)
 forcats      * 1.0.0     2023-01-29 [1] CRAN (R 4.5.0)
 foreach      * 1.5.2     2022-02-02 [1] CRAN (R 4.5.0)
 fs           * 2.1.0     2026-04-18 [1] CRAN (R 4.5.2)
 furrr        * 0.3.1     2022-08-15 [1] CRAN (R 4.5.0)
 future       * 1.49.0    2025-05-09 [1] CRAN (R 4.5.0)
 generics       0.1.4     2025-05-09 [1] CRAN (R 4.5.0)
 ggblend      * 0.1.2     2025-10-05 [1] CRAN (R 4.5.0)
 ggplot2      * 3.5.2     2025-04-09 [1] CRAN (R 4.5.0)
 ggsci        * 3.2.0     2024-06-18 [1] CRAN (R 4.5.0)
 globals        0.18.0    2025-05-08 [1] CRAN (R 4.5.0)
 glue           1.8.1     2026-04-17 [1] CRAN (R 4.5.2)
 gt           * 1.3.0     2026-01-22 [1] CRAN (R 4.5.2)
 gtable         0.3.6     2024-10-25 [1] CRAN (R 4.5.0)
 haven          2.5.4     2023-11-30 [1] CRAN (R 4.5.0)
 here         * 1.0.1     2020-12-13 [1] CRAN (R 4.5.0)
 hms            1.1.3     2023-03-21 [1] CRAN (R 4.5.0)
 htmltools      0.5.9     2025-12-04 [1] CRAN (R 4.5.2)
 httpuv         1.6.17    2026-03-18 [1] CRAN (R 4.5.2)
 httr           1.4.7     2023-08-15 [1] CRAN (R 4.5.0)
 igraph         2.1.4     2025-01-23 [1] CRAN (R 4.5.0)
 interp         1.1-6     2024-01-26 [1] CRAN (R 4.5.0)
 iterators    * 1.0.14    2022-02-05 [1] CRAN (R 4.5.0)
 jpeg           0.1-11    2025-03-21 [1] CRAN (R 4.5.0)
 KernSmooth     2.23-26   2025-01-01 [1] CRAN (R 4.5.2)
 knitr        * 1.50      2025-03-16 [1] CRAN (R 4.5.0)
 later          1.4.8     2026-03-05 [1] CRAN (R 4.5.2)
 lattice        0.22-7    2025-04-02 [1] CRAN (R 4.5.2)
 latticeExtra   0.6-31    2025-09-10 [1] CRAN (R 4.5.0)
 lifecycle      1.0.5     2026-01-08 [1] CRAN (R 4.5.2)
 listenv        0.9.1     2024-01-29 [1] CRAN (R 4.5.0)
 lubridate    * 1.9.4     2024-12-08 [1] CRAN (R 4.5.0)
 magrittr       2.0.5     2026-04-04 [1] CRAN (R 4.5.2)
 MASS           7.3-65    2025-02-28 [1] CRAN (R 4.5.2)
 Matrix         1.7-4     2025-08-28 [1] CRAN (R 4.5.2)
 matrixStats  * 1.5.0     2025-01-07 [1] CRAN (R 4.5.0)
 mgcv           1.9-3     2025-04-04 [1] CRAN (R 4.5.2)
 mime           0.13      2025-03-17 [1] CRAN (R 4.5.0)
 minqa          1.2.8     2024-08-17 [1] CRAN (R 4.5.0)
 mirai        * 2.7.2     2026-07-20 [1] CRAN (R 4.5.2)
 mnormt         2.1.2     2026-01-27 [1] CRAN (R 4.5.2)
 nanonext       1.10.1    2026-07-09 [1] CRAN (R 4.5.2)
 narcan       * 0.5.3     2026-08-13 [1] Github (mkiang/narcan@8528b9f)
 nlme           3.1-168   2025-03-31 [1] CRAN (R 4.5.2)
 otel           0.2.0     2025-08-29 [1] CRAN (R 4.5.0)
 parallelly     1.44.0    2025-05-07 [1] CRAN (R 4.5.0)
 patchwork    * 1.3.0     2024-09-16 [1] CRAN (R 4.5.0)
 permute        0.9-8     2025-06-25 [1] CRAN (R 4.5.0)
 phylobase      0.8.12    2024-01-30 [1] CRAN (R 4.5.0)
 pillar         1.10.2    2025-04-05 [1] CRAN (R 4.5.0)
 pkgconfig      2.0.3     2019-09-22 [1] CRAN (R 4.5.0)
 plyr           1.8.9     2023-10-02 [1] CRAN (R 4.5.0)
 png            0.1-8     2022-11-29 [1] CRAN (R 4.5.0)
 prettyunits    1.2.0     2023-09-24 [1] CRAN (R 4.5.0)
 progress       1.2.3     2023-12-06 [1] CRAN (R 4.5.0)
 promises       1.5.0     2025-11-01 [1] CRAN (R 4.5.0)
 proxy          0.4-27    2022-06-09 [1] CRAN (R 4.5.0)
 purrr        * 1.0.4     2025-02-05 [1] CRAN (R 4.5.0)
 R6             2.6.1     2025-02-15 [1] CRAN (R 4.5.0)
 RColorBrewer   1.1-3     2022-04-03 [1] CRAN (R 4.5.0)
 Rcpp           1.1.1-1.1 2026-04-24 [1] CRAN (R 4.5.2)
 readr        * 2.1.5     2024-01-10 [1] CRAN (R 4.5.0)
 reshape2       1.4.4     2020-04-09 [1] CRAN (R 4.5.0)
 rlang          1.2.0     2026-04-06 [1] CRAN (R 4.5.2)
 rncl           0.8.10    2026-08-04 [1] CRAN (R 4.5.2)
 RNeXML         2.4.11    2023-02-01 [1] CRAN (R 4.5.0)
 rngtools     * 1.5.2     2021-09-20 [1] CRAN (R 4.5.0)
 rprojroot      2.0.4     2023-11-05 [1] CRAN (R 4.5.0)
 s2             1.1.8     2025-05-12 [1] CRAN (R 4.5.0)
 scales         1.4.0     2025-04-24 [1] CRAN (R 4.5.0)
 seqinr         4.2-44    2026-04-28 [1] CRAN (R 4.5.2)
 sessioninfo    1.2.4     2026-06-04 [1] CRAN (R 4.5.2)
 sf           * 1.1-2     2026-07-23 [1] CRAN (R 4.5.2)
 shiny          1.13.0    2026-02-20 [1] CRAN (R 4.5.2)
 sp             2.2-0     2025-02-01 [1] CRAN (R 4.5.0)
 spData       * 2.3.5     2026-05-04 [1] CRAN (R 4.5.2)
 spdep        * 1.4-2     2026-02-13 [1] CRAN (R 4.5.2)
 stringi        1.8.7     2025-03-27 [1] CRAN (R 4.5.0)
 stringr      * 1.6.0     2025-11-04 [1] CRAN (R 4.5.0)
 tibble       * 3.2.1     2023-03-20 [1] CRAN (R 4.5.0)
 tidyr        * 1.3.1     2024-01-24 [1] CRAN (R 4.5.0)
 tidyselect     1.2.1     2024-03-11 [1] CRAN (R 4.5.0)
 tidyverse    * 2.0.0     2023-02-22 [1] CRAN (R 4.5.0)
 timechange     0.3.0     2024-01-18 [1] CRAN (R 4.5.0)
 tzdb           0.5.0     2025-03-15 [1] CRAN (R 4.5.0)
 units          0.8-7     2025-03-11 [1] CRAN (R 4.5.0)
 usmap        * 1.0.0     2025-08-29 [1] CRAN (R 4.5.0)
 uuid           1.2-1     2024-07-29 [1] CRAN (R 4.5.0)
 vctrs          0.7.3     2026-04-11 [1] CRAN (R 4.5.2)
 vegan          2.7-1     2025-06-05 [1] CRAN (R 4.5.0)
 wCorr        * 1.9.8     2023-08-19 [1] CRAN (R 4.5.0)
 withr          3.0.2     2024-10-28 [1] CRAN (R 4.5.0)
 wk             0.9.4     2024-10-11 [1] CRAN (R 4.5.0)
 writexl      * 2.0.0     2026-08-05 [1] CRAN (R 4.5.2)
 xfun           0.52      2025-04-02 [1] CRAN (R 4.5.0)
 XML            3.99-0.23 2026-03-20 [1] CRAN (R 4.5.2)
 xml2           1.3.8     2025-03-14 [1] CRAN (R 4.5.0)
 xtable         1.8-8     2026-02-22 [1] CRAN (R 4.5.2)

 [1] /Library/Frameworks/R.framework/Versions/4.5-arm64/Resources/library
 * ── Packages attached to the search path.

──────────────────────────────────────────────────────────────────────────────
```

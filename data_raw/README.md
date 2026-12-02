# `data_raw/`

### Death data

**These files live in `../data_private/mcod_raw/`, not in this folder**, and are not shared.

- All restricted-use files in `data_private/mcod_raw` come from the [National Center for Health Statistics](https://www.cdc.gov/nchs/nvss/nvss-restricted-data.htm). These are restricted-use data and are available through [a data request to the NCHS](https://www.cdc.gov/nchs/nvss/nvss-restricted-data.htm#anchor_1553801903). These files are unaltered and appear as follows:

```
> tree .
.
├── MULT1999.AllCnty.zip
├── MULT2000.AllCnty.zip
├── MULT2001.AllCnty.zip
├── MULT2002.USPSAllCnty.zip
├── MULT2003.USPSAllCnty.zip
├── MULT2004.USPSAllCnty.zip
├── MULT2005.USPSAllCnty.zip
├── MULT2006.USPSAllCnty.zip
├── MULT2007.USPSAllCnty.zip
├── MULT2008.USPSAllCnty.zip
├── MULT2009.USAllCnty.txt.zip
├── MULT2010.USPSAllCnty.zip
├── MULT2011.USPSAllCnty.zip
├── MULT2012.USPSAllCnty.zip
├── MULT2013.USPSAllCnty.zip
├── MULT2014.USPSAllCnty.zip
├── MULT2015.USPSAllCnty.zip
├── MULT2016.USPSAllCnty.zip
├── MULT2017.USPSAllCnty.zip
├── MULT2018.USAllCnty.zip
├── MULT2019.USAllCnty.zip
├── MULT2020.USAllCnty.zip
├── MULT2021US.AllCnty.txt.zip
├── MULT2022US.AllCnty.txt.zip
├── MULT2023.US.AllCounty.txt.zip
└── MULT2024.US.AllCounty.txt.zip
```

### Provisional death data (CDC WONDER)

These files are used only by the unpublished provisional supplement (`qmds/provisional/90_provisional_declines_*.qmd`), not by the manuscript. They come from the CDC WONDER *Provisional Mortality Statistics, 2018 through Last Week* database (deaths through November 21, 2026, as of November 29, 2026). Years through 2024 are final and later months are provisional. WONDER does not show deaths from external causes of injury or drug poisoning for the most recent 24 weeks (its "6 month lag" for delays in completing death certificates), so overdose deaths are shown only through May 2026.

Every query limits the underlying cause to drug poisonings (unintentional X40-X44, suicide X60-X64, homicide X85, undetermined Y10-Y14) and the multiple cause to the codes named at the end of the file name: `all_drugs` is T36-T50, `t40_4` is T40.4, `t50_9` is T50.9, and `t50_9_and_t40_4` is T50.9 and T40.4 on the same record. `annual_2023_2025` files are grouped by year and `12mo_ending_YYYY_MM` files cover the 12 months ending that month. `national` files are grouped by single race 6, Hispanic origin, sex, and five-year age; `hisp` files drop race; `api` files restrict race to Asian or Native Hawaiian or Other Pacific Islander and drop it from the grouping; `monthly` files are grouped by month only; `state` files are grouped by state of residence and ten-year age. Each file also lists its full query at the bottom.

- `wonder_provisional/provisional_national_annual_2023_2025_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F810) on 12/1/2026.
- `wonder_provisional/provisional_national_annual_2023_2025_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F811) on 12/1/2026.
- `wonder_provisional/provisional_national_annual_2023_2025_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F812) on 12/1/2026.
- `wonder_provisional/provisional_national_annual_2023_2025_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F813) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2025_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F814) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2025_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F815) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2025_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F816) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2025_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F817) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2026_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F818) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2026_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F819) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2026_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F820) on 12/1/2026.
- `wonder_provisional/provisional_national_12mo_ending_2026_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F822) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2026_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F823) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2026_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F824) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2026_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F825) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2026_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F826) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2025_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F827) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2025_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F828) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2025_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F829) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_12mo_ending_2025_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F830) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_annual_2023_2025_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F831) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_annual_2023_2025_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F832) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_annual_2023_2025_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F833) on 12/1/2026.
- `wonder_provisional/provisional_national_hisp_annual_2023_2025_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F834) on 12/1/2026.
- `wonder_provisional/provisional_national_api_annual_2023_2025_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F835) on 12/1/2026.
- `wonder_provisional/provisional_national_api_annual_2023_2025_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F836) on 12/1/2026.
- `wonder_provisional/provisional_national_api_annual_2023_2025_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F837) on 12/1/2026.
- `wonder_provisional/provisional_national_api_annual_2023_2025_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F838) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2025_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F839) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2025_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F840) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2025_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F841) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2025_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F842) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2026_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F843) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2026_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F844) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2026_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F845) on 12/1/2026.
- `wonder_provisional/provisional_national_api_12mo_ending_2026_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F846) on 12/1/2026.
- `wonder_provisional/provisional_national_monthly_2024_2026_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F848) on 12/1/2026.
- `wonder_provisional/provisional_national_monthly_2024_2026_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F849) on 12/1/2026.
- `wonder_provisional/provisional_national_monthly_2024_2026_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F850) on 12/1/2026.
- `wonder_provisional/provisional_state_annual_2023_2025_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F852) on 12/1/2026.
- `wonder_provisional/provisional_state_annual_2023_2025_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F853) on 12/1/2026.
- `wonder_provisional/provisional_state_annual_2023_2025_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F854) on 12/1/2026.
- `wonder_provisional/provisional_state_annual_2023_2025_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F855) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2025_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F856) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2025_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F857) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2025_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F858) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2025_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F859) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2026_05_all_drugs.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F860) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2026_05_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F861) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2026_05_t50_9.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F862) on 12/1/2026.
- `wonder_provisional/provisional_state_12mo_ending_2026_05_t50_9_and_t40_4.tsv` from [CDC WONDER](https://wonder.cdc.gov/controller/saved/D176/D530F863) on 12/1/2026.

### Population files

- Population estimates for 1999 through 2024 are in the `us.1990_2024.20ages.adjusted.txt.gz` file, which was downloaded from the [SEER website](https://seer.cancer.gov/popdata/download.html#19) on 3/2/2026. ([Data dictionary](https://seer.cancer.gov/popdata/popdic.html))

- Vintage 2025 state population estimates by age, sex, race, and Hispanic origin are in `census_v2025/sc-est2025-alldata6.csv`, which was downloaded from the [US Census Bureau](https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/state/asrh/sc-est2025-alldata6.csv) on 12/1/2026 using `91_pull_census_population.R`. Used only by the unpublished provisional supplement.

### Provisional overdose counts adjusted for reporting delays

- `vsrr/vsrr_provisional_drug_overdose_counts.csv` was downloaded from the NCHS [VSRR Provisional Drug Overdose Death Counts](https://data.cdc.gov/National-Center-for-Health-Statistics/VSRR-Provisional-Drug-Overdose-Death-Counts/xkb8-kh2a) on 12/1/2026 using `93_pull_vsrr_counts.R`. Used only by the unpublished provisional supplement.

### Centers of Population

- Downloaded from [US Census](https://www2.census.gov/geo/docs/reference/cenpop2020/CenPop2020_Mean_ST.txt) on 8/9/2026.

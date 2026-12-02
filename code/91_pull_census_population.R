## 91_pull_census_population.R ----
##
## Downloads the Census Bureau Vintage 2025 state population estimates by
## age, sex, race, and Hispanic origin.
## 
## Outputs:
##   - data_raw/census_v2025/sc-est2025-alldata6.csv

## Imports ----
library(here)
library(fs)

## Constants ----
SAVE_DIR <- here::here("data_raw", "census_v2025")
CENSUS_URL <- paste0(
    "https://www2.census.gov/programs-surveys/popest/datasets/",
    "2020-2025/state/asrh/sc-est2025-alldata6.csv"
)

## Download ----
save_path <- here::here(SAVE_DIR, fs::path_file(CENSUS_URL))
if (!fs::file_exists(save_path)) {
    fs::dir_create(SAVE_DIR)
    utils::download.file(CENSUS_URL, save_path, mode = "wb", quiet = TRUE)
}

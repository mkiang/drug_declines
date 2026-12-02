## 93_pull_vsrr_counts.R ----
##
## Downloads the NCHS VSRR provisional drug overdose death counts, which
## include counts adjusted for reporting delays.
## 
##
## Outputs:
##   - data_raw/vsrr/vsrr_provisional_drug_overdose_counts.csv

## Imports ----
library(here)
library(fs)

## Constants ----
SAVE_DIR <- here::here("data_raw", "vsrr")
VSRR_URL <- paste0(
    "https://data.cdc.gov/api/views/xkb8-kh2a/rows.csv",
    "?accessType=DOWNLOAD"
)

## Download ----
save_path <- here::here(SAVE_DIR, "vsrr_provisional_drug_overdose_counts.csv")
if (!fs::file_exists(save_path)) {
    fs::dir_create(SAVE_DIR)
    utils::download.file(VSRR_URL, save_path, mode = "wb", quiet = TRUE)
}

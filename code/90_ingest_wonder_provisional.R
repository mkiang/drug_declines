## 90_ingest_wonder_provisional.R ----
##
## Reads the CDC WONDER provisional mortality exports, recodes them to the
## race-ethnicity, sex, and age groups used in the main analysis, and saves.
##
## Inputs:
##   - code/utils.R
##   - code/utils_provisional.R
##   - data_raw/wonder_provisional/provisional_*.tsv
##
## Outputs:
##   - data_private/provisional/wonder_national.RDS
##   - data_private/provisional/wonder_state.RDS
##   - data_private/provisional/wonder_monthly.RDS
##   - data_private/provisional/wonder_metadata.RDS

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "utils.R"))
source(here::here("code", "utils_provisional.R"))

## Constants ----
RAW_DIR <- here::here("data_raw", "wonder_provisional")
SAVE_DIR <- here::here("data_private", "provisional")
FILE_REGEX <- paste0(
    "^provisional_(national|state)_(?:(hisp|api|monthly)_)?",
    "(annual_\\d{4}_\\d{4}|12mo_ending_\\d{4}_\\d{2}|\\d{4}_\\d{4})_",
    "(all_drugs|t40_4|t50_9|t50_9_and_t40_4)\\.tsv$"
)

## Helper functions ----
## WONDER puts the query notes below a "---" line after the table
read_wonder_export <- function(f_path) {
    all_lines <- readr::read_lines(f_path)
    n_table <- which(all_lines == "\"---\"")[1] - 1

    readr::read_tsv(
        I(all_lines[1:n_table]),
        col_types = readr::cols(.default = "c"),
        na = character()
    )
}

recode_wonder_deaths <- function(df) {
    df |>
        dplyr::mutate(
            suppressed = (Deaths == "Suppressed") + 0,
            n_deaths = dplyr::if_else(
                suppressed == 1,
                NA_real_,
                suppressWarnings(as.numeric(Deaths))
            )
        )
}

## Data ----
file_df <- tibble::tibble(
    f_path = fs::dir_ls(RAW_DIR, glob = "*provisional_*.tsv")
) |>
    dplyr::mutate(f_name = fs::path_file(f_path)) |>
    tidyr::extract(
        f_name,
        into = c("geography", "subset", "period_set", "mcd_filter"),
        regex = FILE_REGEX
    ) |>
    dplyr::mutate(
        subset = dplyr::if_else(is.na(subset) | subset == "", "race", subset),
        data = purrr::map(f_path, read_wonder_export)
    )

last_month <- file_df$period_set |>
    stringr::str_subset("^12mo_ending_") |>
    return_window_end() |>
    max()

## National ----
national_df <- file_df |>
    dplyr::filter(geography == "national", subset != "monthly") |>
    dplyr::select(subset, period_set, mcd_filter, data) |>
    tidyr::unnest(data) |>
    recode_wonder_deaths()

## Hispanic deaths of any race come from the files without a race grouping,
## and non-Hispanic Asian or Pacific Islander from the race-filtered files
national_df <- national_df |>
    dplyr::mutate(
        race_eth = dplyr::case_when(
            subset == "hisp" &
                `Hispanic Origin Code` == "2135-2" ~ "hispanic",
            subset == "api" &
                `Hispanic Origin Code` == "2186-2" ~ "nhapi",
            subset == "race" &
                `Hispanic Origin Code` == "2186-2" &
                `Single Race 6 Code` == "2106-3" ~ "nhw",
            subset == "race" &
                `Hispanic Origin Code` == "2186-2" &
                `Single Race 6 Code` == "2054-5" ~ "nhb",
            subset == "race" &
                `Hispanic Origin Code` == "2186-2" &
                `Single Race 6 Code` == "1002-5" ~ "nhaian",
            .default = NA_character_
        )
    ) |>
    dplyr::filter(!is.na(race_eth))

national_df <- national_df |>
    dplyr::mutate(
        period = dplyr::if_else(
            grepl("^annual_", period_set),
            `Year Code`,
            period_set
        ),
        sex = dplyr::case_when(
            `Sex Code` == "F" ~ "female",
            `Sex Code` == "M" ~ "male",
            .default = NA_character_
        ),
        age_wonder = `Five-Year Age Groups Code`,
        age_group = dplyr::case_when(
            age_wonder %in% c("1", "1-4") ~ 0,
            age_wonder %in% c("85-89", "90-94", "95-99", "100+") ~ 85,
            age_wonder == "NS" ~ NA_real_,
            .default = as.numeric(stringr::str_extract(age_wonder, "^\\d+"))
        )
    ) |>
    dplyr::filter(!is.na(age_group)) |>
    dplyr::select(
        period,
        race_eth,
        sex,
        age_wonder,
        age_group,
        mcd_filter,
        n_deaths,
        suppressed
    ) |>
    dplyr::arrange(mcd_filter, period, race_eth, sex, age_group, age_wonder)

## State ----
state_df <- file_df |>
    dplyr::filter(geography == "state") |>
    dplyr::select(period_set, mcd_filter, data) |>
    tidyr::unnest(data) |>
    recode_wonder_deaths() |>
    dplyr::mutate(
        period = dplyr::if_else(
            grepl("^annual_", period_set),
            `Year Code`,
            period_set
        ),
        state_fips = `Residence State (without Puerto Rico) Code`,
        age_wonder = `Ten-Year Age Groups Code`,
        age_group = dplyr::case_when(
            age_wonder %in% c("1", "1-4", "5-14") ~ 0,
            age_wonder == "85+" ~ 85,
            age_wonder == "NS" ~ NA_real_,
            .default = as.numeric(stringr::str_extract(age_wonder, "^\\d+"))
        )
    ) |>
    dplyr::filter(!is.na(age_group)) |>
    dplyr::left_join(
        return_st_info() |>
            dplyr::select(
                state_abb = abbrev,
                state_fips = st_fips,
                state_name = name
            ),
        by = "state_fips"
    ) |>
    dplyr::select(
        period,
        state_fips,
        state_abb,
        state_name,
        age_wonder,
        age_group,
        mcd_filter,
        n_deaths,
        suppressed
    ) |>
    dplyr::arrange(mcd_filter, period, state_abb, age_group, age_wonder)

## Monthly ----
## Overdose deaths after the latest window are withheld and show as zero
monthly_df <- file_df |>
    dplyr::filter(subset == "monthly") |>
    dplyr::select(mcd_filter, data) |>
    tidyr::unnest(data) |>
    recode_wonder_deaths() |>
    dplyr::mutate(month = lubridate::ym(`Month Code`)) |>
    dplyr::filter(month <= last_month) |>
    dplyr::transmute(
        month,
        partial = grepl("partial", Month) + 0,
        mcd_filter,
        n_deaths,
        suppressed
    ) |>
    dplyr::arrange(mcd_filter, month)

## Data currency ----
## Every export in a pull must come from the same WONDER data release
currency_vec <- purrr::map_chr(file_df$f_path, \(x) {
    readr::read_lines(x) |>
        stringr::str_subset("Deaths occurring through") |>
        dplyr::first() |>
        stringr::str_extract("through .+ as of [^.]+")
})
if (dplyr::n_distinct(currency_vec) > 1) {
    stop("WONDER exports come from different data releases")
}
final_str <- readr::read_lines(file_df$f_path[1]) |>
    stringr::str_subset("final Multiple Cause of Death Files")

metadata_df <- tibble::tibble(
    deaths_through = lubridate::mdy(
        stringr::str_match(currency_vec[1], "through (.+) as of")[, 2]
    ),
    as_of = lubridate::mdy(
        stringr::str_match(currency_vec[1], "as of (.+)$")[, 2]
    ),
    final_through = as.numeric(
        stringr::str_match(final_str, "Files, \\d{4}-(\\d{4})")[, 2]
    ),
    latest_month = last_month
)

## Save ----
fs::dir_create(SAVE_DIR)
saveRDS(
    national_df,
    here::here(SAVE_DIR, "wonder_national.RDS"),
    compress = "xz"
)
saveRDS(
    state_df,
    here::here(SAVE_DIR, "wonder_state.RDS"),
    compress = "xz"
)
saveRDS(
    monthly_df,
    here::here(SAVE_DIR, "wonder_monthly.RDS"),
    compress = "xz"
)
saveRDS(
    metadata_df,
    here::here(SAVE_DIR, "wonder_metadata.RDS"),
    compress = "xz"
)

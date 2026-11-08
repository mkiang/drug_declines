## 01_ingest_death_data.R ----
##
## Reads in the NCHS restricted access raw text files, subsets columns of
## interest, and then saves as parquets in `data_private`.
##
## Inputs:
##   - code/utils.R
##   - data_private/mcod_raw/MULT*.zip
##
## Outputs:
##   - data_private/mcod_processed/mcod_{year}.parquet

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(arrow)
library(doParallel)
library(foreach)
library(narcan) # remotes::install_github("mkiang/narcan")

source(here::here("code", "utils.R"))

## Constants ----
SAVE_DIR <- here::here("data_private", "mcod_processed")
RAW_DIR <- here::here("data_private", "mcod_raw")
YEARS <- 1999:2024
NCORES <- 13
FORCE_REFRESH <- FALSE

doParallel::registerDoParallel(cores = NCORES)
on.exit(doParallel::stopImplicitCluster(), add = TRUE)
foreach::foreach(y = YEARS, .inorder = FALSE) %dopar% {
    save_path <- here::here(SAVE_DIR, sprintf("mcod_%i.parquet", y))

    ## NOTE: You *must* use an explicit return here. foreach() won't skip this
    ## step if you use an implicit return.
    if (fs::file_exists(save_path) & !FORCE_REFRESH) {
        return(NULL)
    }

    ## Get file path and column positions
    f_path <- fs::dir_ls(RAW_DIR,
        type = "file",
        regexp = sprintf("\\<MULT%i.*\\.zip\\>", y)
    )

    ## Pull out the column mappings. Note I assume 2023 is identical to 2022
    ## because the documentation NCHS sent me is for 2021 but I haven't checked
    ## the file manually.
    if (y < 2023) {
        fwf_col_pos <- narcan::mcod_fwf_dicts |>
            dplyr::filter(year == y) |>
            dplyr::select("start", "end", col_names = "name")
        c_types <- narcan::mcod_fwf_dicts |>
            dplyr::filter(year == y) |>
            dplyr::pull("type") |>
            paste(collapse = "")
    } else {
        fwf_col_pos <- narcan::mcod_fwf_dicts |>
            dplyr::filter(year == 2022) |>
            dplyr::select("start", "end", col_names = "name")
        c_types <- narcan::mcod_fwf_dicts |>
            dplyr::filter(year == 2022) |>
            dplyr::pull("type") |>
            paste(collapse = "")
    }

    ## Read in
    temp_df <- readr::read_fwf(
        file = f_path,
        col_positions = readr::fwf_positions(
            start = fwf_col_pos$start,
            end = fwf_col_pos$end,
            col_names = fwf_col_pos$col_names
        ),
        col_types = c_types,
        na = c("", "NA", " ")
    )

    ## Add year
    temp_df <- temp_df |>
        dplyr::mutate(year = y)

    ## US residents only
    temp_df <- temp_df |>
        dplyr::filter(restatus %in% 1:3)

    ## Make race-ethnicity variable
    ## Consistent with SEER population, make five race groupings: Hispanic,
    ## non-Hispanic White, non-Hispanic Black, non-Hispanic American Indian /
    ## Alaska Native, non-Hispanic Asian
    if (y %in% 1999:2002) {
        temp_df <- temp_df |>
            dplyr::mutate(
                race_eth = dplyr::case_when(
                    hispanic %in% 1:5 ~ "hispanic",
                    hispanic == 0 & race == 1 ~ "nhw",
                    hispanic == 0 & race == 2 ~ "nhb",
                    hispanic == 0 & race == 3 ~ "nhaian",
                    hispanic == 0 & race > 3 ~ "nhapi",
                    .default = NA_character_
                )
            )
    } else if (y %in% 2003:2020) {
        temp_df <- temp_df |>
            dplyr::mutate(
                race_eth = dplyr::case_when(
                    hispanic %in% 200:299 ~ "hispanic",
                    hispanic %in% 100:199 & race == 1 ~ "nhw",
                    hispanic %in% 100:199 & race == 2 ~ "nhb",
                    hispanic %in% 100:199 & race == 3 ~ "nhaian",
                    hispanic %in% 100:199 & race > 3 ~ "nhapi",
                    .default = NA_character_
                )
            )
    } else if (y %in% 2021:2024) {
        temp_df <- temp_df |>
            dplyr::mutate(
                race_eth = dplyr::case_when(
                    hispanic %in% 200:299 ~ "hispanic",
                    hispanic %in% 100:199 & racer40 == 1 ~ "nhw",
                    hispanic %in% 100:199 & racer40 == 2 ~ "nhb",
                    hispanic %in% 100:199 & racer40 == 3 ~ "nhaian",
                    hispanic %in% 100:199 & racer40 %in% 4:14 ~ "nhapi",
                    .default = NA_character_
                )
            )
    }

    ## Clean up the columns that are inconsistently coded across years
    ## From 1999 to 2002, countyrs used NCHS coding instead of FIPS, so
    ## switch it back. From 2003 to 2022, they use state abbreviation so
    ## replace that with state fips.
    if (y %in% 1999:2002) {
        temp_df <- temp_df |>
            dplyr::rename(county_orig = countyrs) |>
            dplyr::rename(county_fips = fipsctyr)
    } else {
        temp_df <- temp_df |>
            dplyr::rename(county_orig = countyrs)

        temp_df <- temp_df |>
            dplyr::mutate(abbrev = substr(county_orig, 1, 2)) |>
            dplyr::left_join(
                return_st_info() |>
                    dplyr::select(abbrev, st_fips),
                by = "abbrev"
            ) |>
            dplyr::mutate(county_fips = paste0(st_fips, substr(county_orig, 3, 5))) |>
            dplyr::select(-st_fips)
    }

    temp_df <- temp_df |>
        dplyr::mutate(state_fips = substr(county_fips, 1, 2)) |>
        dplyr::left_join(
            return_st_info() |>
                dplyr::select(
                    state_abb = abbrev,
                    state_fips = st_fips,
                    state_name = name
                ),
            by = "state_fips"
        )

    temp_df <- temp_df |>
        dplyr::filter(
            !is.na(state_name),
            state_name != "Unknown State"
        )

    ## Fix education
    ## In 2003, education switched to the 2003 system but retained a column
    ## called edu89. In 2014, educ89 was dropped.
    if (y %in% 2003:2013) {
        temp_df <- temp_df |>
            dplyr::rename(educ_old = educ) |>
            dplyr::rename(educ = educ89)
    }

    ## Fix marital category
    temp_df <- temp_df |>
        dplyr::mutate(
            marstat = dplyr::case_when(
                marstat == 1 ~ "single_never_married",
                marstat == 2 ~ "married",
                marstat == 3 ~ "widowed",
                marstat == 4 ~ "divorced",
                marstat == 8 ~ "not_on_certificate",
                marstat == 9 ~ "not_stated",
                is.na(marstat) ~ "unknown",
                marstat == "S" ~ "single_never_married",
                marstat == "M" ~ "married",
                marstat == "W" ~ "widowed",
                marstat == "D" ~ "divorced",
                marstat == "N" ~ "not_on_certificate",
                marstat == "U" ~ "not_stated",
                is.na(marstat) ~ "unknown",
                .default = as.character(marstat)
            )
        )

    ## Recode detailed age age_years
    ## Also make a variable called age_years, which will be more consistent
    if (y %in% 1989:2002) {
        temp_df <- temp_df |>
            dplyr::mutate(age_years = dplyr::case_when(
                age %in% c(299, 399, 499, 599, 699, 999) ~ NA_real_,
                age > 199 ~ 0,
                age <= 199 ~ age,
                .default = NA_real_
            ))
    } else {
        temp_df <- temp_df |>
            dplyr::mutate(age_years = dplyr::case_when(
                age %in% c(9999, 1999, 2999, 4999, 5999, 6999) ~ NA_real_,
                age > 1999 ~ 0,
                age < 1999 ~ age - 1000,
                .default = NA_real_
            ))
    }

    ## Fix sex category
    temp_df <- temp_df |>
        dplyr::mutate(
            sex = dplyr::case_when(
                sex == 1 ~ "male",
                sex == "M" ~ "male",
                sex == 2 ~ "female",
                sex == "F" ~ "female",
                sex == "Male" ~ "male",
                sex == "Female" ~ "female",
                .default = as.character(sex)
            )
        )

    ## Add age groupings
    temp_df <- temp_df |>
        dplyr::mutate(age_cat = cut(age_years,
            breaks = c(seq(0, 85, 5), Inf),
            include.lowest = TRUE,
            ordered_result = TRUE
        )) |>
        dplyr::mutate(age_group = (as.numeric(age_cat) - 1) * 5)

    ## Clean up MCOD columns
    temp_df <- temp_df |>
        narcan::unite_records(year = y) |>
        dplyr::select(-dplyr::starts_with("econd")) |>
        dplyr::select(-dplyr::starts_with("enico"))

    ## Flag drug types
    ## Assume T42.7 and T46.5 are xylazine: 10.1016/j.drugalcdep.2025.112781
    temp_df <- temp_df |>
        dplyr::mutate(all_deaths = 1) |>
        narcan::flag_drug_deaths(year = y, keep_cols = TRUE) |>
        narcan::flag_opioid_deaths(year = y, keep_cols = TRUE) |>
        dplyr::mutate(antibiotics_present = grepl("T36", f_records_all) + 0) |>
        dplyr::mutate(antiinfectives_present = grepl("T37", f_records_all) + 0) |>
        dplyr::mutate(hormones_present = grepl("T38", f_records_all) + 0) |>
        dplyr::mutate(nonopioid_analgesics_present = grepl("T39", f_records_all) + 0) |>
        dplyr::mutate(opium_present = grepl("T400", f_records_all) + 0) |>
        dplyr::mutate(heroin_present = grepl("T401", f_records_all) + 0) |>
        dplyr::mutate(prescription_opioid_present = grepl("T402", f_records_all) + 0) |>
        dplyr::mutate(methadone_present = grepl("T403", f_records_all) + 0) |>
        dplyr::mutate(fentanyl_present = grepl("T404", f_records_all) + 0) |>
        dplyr::mutate(cocaine_present = grepl("T405", f_records_all) + 0) |>
        ## Collapsing T40.6 (other narcotic) to just general "other drug"
        dplyr::mutate(other_narcotic_present = grepl("T406", f_records_all) + 0) |>
        dplyr::mutate(cannabis_present = grepl("T407", f_records_all) + 0) |>
        dplyr::mutate(lsd_present = grepl("T408", f_records_all) + 0) |>
        dplyr::mutate(other_psychodysleptic_present = grepl("T409", f_records_all) + 0) |>
        dplyr::mutate(anesthetic_present = grepl("T41", f_records_all) + 0) |>
        ## Antiepileptics *except* T42.7 (xylazine)
        dplyr::mutate(antiepileptic_present = grepl("T42[0123568]{1}", f_records_all) + 0) |>
        dplyr::mutate(benzo_present = grepl("T424", f_records_all) + 0) |>
        dplyr::mutate(psychotropic_present = grepl("T43[01234589]{1}", f_records_all) + 0) |>
        dplyr::mutate(meth_present = grepl("T436", f_records_all) + 0) |>
        dplyr::mutate(ans_present = grepl("T44", f_records_all) + 0) |>
        dplyr::mutate(hema_present = grepl("T45", f_records_all) + 0) |>
        ## CVS *except* T46.5 (xylazine)
        dplyr::mutate(cvs_present = grepl("T46[012346789]{1}", f_records_all) + 0) |>
        dplyr::mutate(xylazine_present = grepl("T465|T427", f_records_all) + 0) |>
        dplyr::mutate(gastro_present = grepl("T47", f_records_all) + 0) |>
        dplyr::mutate(skeletal_present = grepl("T48", f_records_all) + 0) |>
        dplyr::mutate(skin_present = grepl("T49", f_records_all) + 0) |>
        dplyr::mutate(unspecified_drug_present = grepl("T509", f_records_all) + 0) |>
        ## "Other drugs that act on the autonomic system"
        ## NOTE: T50.0 to T50.8 = ~3300 mentions or 0.1% of deaths so collapsing
        dplyr::mutate(other_drug_present = grepl("T50[012345678]{1}", f_records_all) + 0) |>
        dplyr::mutate(n_drugs = rowSums(dplyr::across(dplyr::ends_with("_present"))))

    ## Reorder and subset columns
    ## We need to subset columns to call things as a duckdb database because
    ## columns change across years
    temp_df <- temp_df |>
        dplyr::select(
            year,
            month = monthdth,
            state_name,
            state_abb,
            state_fips,
            race_eth,
            sex,
            age_years,
            age_group,
            age_cat,
            ucod,
            f_records_all,
            all_deaths,
            n_drugs,
            drug_death:other_drug_present
        )

    ## Save
    fs::dir_create(dirname(save_path))
    arrow::write_parquet(temp_df,
        save_path,
        compression = "snappy",
        use_dictionary = TRUE,
        write_statistics = TRUE
    )
}

## Close out ----
doParallel::stopImplicitCluster()
closeAllConnections()

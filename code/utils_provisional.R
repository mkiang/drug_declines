## utils_provisional.R ----

library(tidyverse)

#' Last month of a 12-month window period (e.g., "12mo_ending_2026_05")
#'
#' @param period character vector of window period labels
#' @returns Date vector (first day of the last month)
return_window_end <- function(period) {
    lubridate::ym(stringr::str_remove(period, "^12mo_ending_"))
}

#' First month of a 12-month window period
#'
#' @param period character vector of window period labels
#' @returns Date vector (first day of the first month)
return_window_start <- function(period) {
    return_window_end(period) - lubridate::period(11, "months")
}

#' Midpoint of a 12-month window period (first day of its seventh month)
#'
#' @param period character vector of window period labels
#' @returns Date vector
return_window_midpoint <- function(period) {
    return_window_start(period) + lubridate::period(6, "months")
}

#' Window label for the window 12 months before a given window
#'
#' @param period character vector of window period labels
#' @returns character vector of window period labels
return_prior_window <- function(period) {
    prior_end <- return_window_end(period) - lubridate::period(1, "year")
    sprintf("12mo_ending_%s", format(prior_end, "%Y_%m"))
}

#' Printable label for a period, e.g., "Jun 2025-May 2026" or "2024"
#'
#' @param period character vector of period labels (years or windows)
#' @returns character vector
return_period_label <- function(period) {
    is_window <- grepl("^12mo_ending_", period)
    period[is_window] <- sprintf(
        "%s-%s",
        format(return_window_start(period[is_window]), "%b %Y"),
        format(return_window_end(period[is_window]), "%b %Y")
    )
    period
}

#' Collapse five-year age groups to ten-year groups (0-14, 15-24, ..., 85+)
#'
#' @param age_group numeric vector of five-year age group starts
#' @returns numeric vector of ten-year age group starts
recode_ten_year_age <- function(age_group) {
    dplyr::case_when(
        age_group %in% c(0, 5, 10) ~ 0,
        age_group == 85 ~ 85,
        .default = floor((age_group - 5) / 10) * 10 + 5
    )
}

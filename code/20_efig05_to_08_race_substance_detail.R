## 20_efig05_to_08_race_substance_detail.R ----
##
## Race-specific substance contributions to each group's own rate change.
## Produces four figures: one percentage (2023-2024) and three absolute
## (all periods). Faceted by fentanyl involvement (rows) and
## race/ethnicity (columns). Alternating grey bands.
##
## Inputs:
##   - data/decomposition_summary.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig08_race_substance_pct_2024.{pdf,jpg}
##   - plots/efig05_race_substance_abs_2018.{pdf,jpg}
##   - plots/efig06_race_substance_abs_2023.{pdf,jpg}
##   - plots/efig07_race_substance_abs_2024.{pdf,jpg}
##   - output/efig05_to_08_race_substance_detail.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
FIG_WIDTH <- 18
FIG_HEIGHT <- 7
FIG_SCALE <- 0.8

RACE_LABELS <- c(
    "all" = "Total population",
    "hispanic" = "Hispanic",
    "nhaian" = "Non-Hispanic American Indian or Alaska Native",
    "nhapi" = "Non-Hispanic Asian or Pacific Islander",
    "nhb" = "Non-Hispanic Black",
    "nhw" = "Non-Hispanic White"
)

SUBSTANCE_LABELS <- c(
    "fentanyl_alone" = "Fentanyl alone",
    "fentanyl_cocaine" = "Fentanyl + cocaine",
    "fentanyl_meth" = "Fentanyl + methamphetamine",
    "fentanyl_heroin" = "Fentanyl + heroin",
    "fentanyl_benzo" = "Fentanyl + benzodiazepine",
    "fentanyl_prescription" = "Fentanyl + prescription opioid",
    "fentanyl_involved" = "Other fentanyl-involved",
    "cocaine_alone" = "Cocaine alone",
    "meth_alone" = "Methamphetamine alone",
    "heroin_alone" = "Heroin alone",
    "prescription_alone" = "Prescription opioid alone",
    "methadone_alone" = "Methadone alone",
    "benzo_alone" = "Benzodiazepine alone",
    "other_narcotic_alone" = "Other narcotic alone",
    "other_drug_known" = "Other non-fentanyl combination",
    "unspecified_alone" = "Unspecified drug alone",
    "other_drug_unspecified" = "Other drug combination (unspecified)"
)

PERIOD_META <- tibble::tibble(
    year_j = c(2018, 2023, 2024),
    period_lab = c("2017-2018", "2022-2023", "2023-2024"),
    fig_name_pct = c(NA, NA, "efig08_race_substance_pct_2024"),
    fig_name_abs = c(
        "efig05_race_substance_abs_2018",
        "efig06_race_substance_abs_2023",
        "efig07_race_substance_abs_2024"
    )
)

## Data ----
decomp_summary <- readRDS(here::here("data", "decomposition_summary.RDS"))
race_totals <- decomp_summary$race_total

## Add national totals as race_eth = "all"
national_totals <- decomp_summary$national_total |>
    dplyr::mutate(race_eth = "all")
race_totals <- dplyr::bind_rows(race_totals, national_totals)

## National substance-specific contributions
nat_substance <- decomp_summary$substance_contributions |>
    dplyr::filter(state_abb == "US") |>
    dplyr::mutate(race_eth = "all") |>
    dplyr::select(
        race_eth, death_type, death_cat, fentanyl_involved,
        fentanyl_involved_cat, contribution, contribution_lower,
        contribution_upper, year_j, significant, significant_cat,
        print_contribution
    )

race_substance_all <- dplyr::bind_rows(
    decomp_summary$race_substance,
    nat_substance
)

rm(decomp_summary)

race_substance_all <- race_substance_all |>
    dplyr::mutate(
        substance_label = factor(
            death_type,
            levels = names(SUBSTANCE_LABELS),
            labels = SUBSTANCE_LABELS
        ),
        race_label = factor(
            race_eth,
            levels = names(RACE_LABELS),
            labels = RACE_LABELS
        )
    )

## Helper: build figure for one year ----
#' Build a faceted horizontal bar chart of race-specific substance contributions
#'
#' @param df Data frame with race x substance decomposition results
#' @param yr Numeric decline year (2018, 2023, or 2024)
#' @param period_lab Character label for the period (e.g., "2023-2024")
#' @param scale One of "pct" (percentage of total change) or "abs" (per 100k)
#' @returns A ggplot object with 6-column facets (one per race group)
build_race_substance_fig <- function(df, yr, period_lab,
                                     scale = c("pct", "abs")) {
    scale <- match.arg(scale)
    plot_df <- df |> dplyr::filter(year_j == yr)

    ## Build race labels with total decline for this year
    yr_totals <- race_totals |>
        dplyr::filter(year_j == yr)

    race_label_total <- stats::setNames(
        sprintf(
            "%s\n(Total: %0.2f;\n95%% UI: %0.2f, %0.2f)",
            RACE_LABELS[yr_totals$race_eth],
            yr_totals$contribution,
            yr_totals$contribution_lower,
            yr_totals$contribution_upper
        ),
        yr_totals$race_eth
    )

    ordered_old <- RACE_LABELS[names(RACE_LABELS)]
    ordered_new <- race_label_total[names(RACE_LABELS)]

    plot_df <- plot_df |>
        dplyr::mutate(
            race_label = factor(
                as.character(race_label),
                levels = ordered_old,
                labels = ordered_new
            )
        )

    ## Scale to percentage of each race group's total change
    race_totals_yr <- plot_df |>
        dplyr::group_by(race_eth) |>
        dplyr::summarize(total_change = sum(contribution), .groups = "drop")

    plot_df <- plot_df |>
        dplyr::left_join(race_totals_yr, by = "race_eth") |>
        dplyr::mutate(
            pct = contribution / total_change * 100,
            pct_lower = contribution_lower / total_change * 100,
            pct_upper = contribution_upper / total_change * 100
        )

    if (scale == "pct") {
        x_var <- "pct"
        xmin_var <- "pct_lower"
        xmax_var <- "pct_upper"
        x_lab <- sprintf("Proportion of total contribution to\nyear-over-year change, %s (%%)", period_lab)
    } else {
        x_var <- "contribution"
        xmin_var <- "contribution_lower"
        xmax_var <- "contribution_upper"
        x_lab <- sprintf("Contribution to year-over-year change in mortality rate, %s\n(per 100,000)", period_lab)
    }

    ggplot2::ggplot(
        plot_df,
        ggplot2::aes(
            x = .data[[x_var]],
            y = forcats::fct_rev(substance_label),
            xmin = .data[[xmin_var]],
            xmax = .data[[xmax_var]],
            color = fentanyl_involved_cat,
            alpha = significant_cat
        )
    ) +
        ## Alternating grey bands across all 17 rows
        ggplot2::annotate(
            "rect",
            ymin = seq(1.5, 15.5, by = 2),
            ymax = seq(2.5, 16.5, by = 2),
            xmin = -Inf, xmax = Inf,
            fill = "grey90", alpha = 0.8, color = NA
        ) +
        ## Group separators
        ggplot2::geom_hline(
            yintercept = c(2.5, 10.5),
            color = "black", linewidth = 0.6
        ) +
        ggplot2::geom_vline(
            xintercept = 0, linetype = "solid", color = "grey60", linewidth = 0.4
        ) +
        ggplot2::geom_linerange(linewidth = 0.5) +
        ggplot2::geom_point(size = 3) +
        ggplot2::facet_wrap(
            ~race_label,
            nrow = 1, ncol = 6,
            labeller = ggplot2::labeller(
                race_label = function(x) {
                    purrr::map_chr(x, \(s) {
                        parts <- strsplit(s, "\n")[[1]]
                        wrapped <- purrr::map_chr(parts, \(p) {
                            paste(strwrap(p, width = 25), collapse = "\n")
                        })
                        paste(wrapped, collapse = "\n")
                    })
                }
            )
        ) +
        ggplot2::scale_color_manual(
            NULL,
            values = c(
                "Fentanyl-involved" = "#1b9e77",
                "Non-fentanyl" = "#d95f02",
                "Unspecified" = "#7570b3"
            ),
            guide = "none"
        ) +
        ggplot2::scale_alpha_manual(
            values = c("Significant" = 1, "Nonsignificant" = 0.4),
            guide = "none"
        ) +
        ggplot2::scale_x_continuous(
            x_lab,
            expand = ggplot2::expansion(mult = 0.02)
        ) +
        ggplot2::scale_y_discrete(NULL, expand = ggplot2::expansion(mult = 0.03)) +
        mk_nytimes(
            panel.grid.major.y = ggplot2::element_blank()
        )
}

## Generate and save all six figures ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))

#' Save a ggplot to PDF, JPG, and CSV
#'
#' @param fig_p A ggplot object to save
#' @param fig_name Base filename (without extension)
#' @returns NULL (called for side effects)
save_fig <- function(fig_p, fig_name) {
    ggplot2::ggsave(
        here::here("plots", sprintf("%s.pdf", fig_name)),
        fig_p,
        width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE,
        device = grDevices::quartz, type = "pdf"
    )
    ggplot2::ggsave(
        here::here("plots", sprintf("%s.jpg", fig_name)),
        fig_p,
        width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE, dpi = 600
    )
}

## Percentage version (2023-2024 only)
purrr::pwalk(PERIOD_META, function(year_j, period_lab, fig_name_pct, fig_name_abs) {
    if (!is.na(fig_name_pct)) {
        save_fig(
            build_race_substance_fig(race_substance_all, year_j, period_lab, scale = "pct"),
            fig_name_pct
        )
    }
})

## Absolute versions (supplement only)
purrr::pwalk(PERIOD_META, function(year_j, period_lab, fig_name_pct, fig_name_abs) {
    save_fig(
        build_race_substance_fig(race_substance_all, year_j, period_lab, scale = "abs"),
        fig_name_abs
    )
})

readr::write_csv(
    race_substance_all |>
        dplyr::select(
            race_label, substance_label, fentanyl_involved_cat, year_j,
            contribution, contribution_lower, contribution_upper,
            significant_cat
        ),
    here::here("output", "efig05_to_08_race_substance_detail.csv")
)

## 14_fig02_race_contributions.R ----
##
## Race-specific and national contributions to rate change by substance
## (fentanyl-involved vs non-fentanyl-involved vs all) across three decline
## periods. Dodged point-range plot faceted by race/ethnicity group +
## total population in a 2x3 grid.
##
## Inputs:
##   - data/decomposition_summary.RDS
##   - code/mk_nytimes.R
##   - code/utils.R
##
## Outputs:
##   - plots/fig02_race_contributions.pdf
##   - plots/fig02_race_contributions.jpg
##   - output/fig02_race_contributions.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "mk_nytimes.R"))
source(here::here("code", "utils.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 7.5
FIG_NAME <- "fig02_race_contributions"
FIG_SCALE <- 0.7

SUBSTANCE_LEVELS <- c(
    "All drug deaths",
    "Fentanyl-involved drug deaths",
    "Non-fentanyl-involved drug deaths",
    "Unspecified drug deaths"
)

RACE_ABBREV <- c(
    "hispanic" = "Hispanic",
    "nhaian" = "Non-Hispanic American Indian\nor Alaska Native",
    "nhapi" = "Non-Hispanic Asian\nor Pacific Islander",
    "nhb" = "Non-Hispanic Black",
    "nhw" = "Non-Hispanic White"
)

FACET_LEVELS <- c(
    "Total population", "Hispanic", "Non-Hispanic American Indian\nor Alaska Native",
    "Non-Hispanic Asian\nor Pacific Islander",
    "Non-Hispanic Black", "Non-Hispanic White"
)

## Data ----
decomp <- readRDS(here::here("data", "decomposition_summary.RDS"))
race_fent_contributions <- decomp$race_fent
race_total_contributions <- decomp$race_total
fent_nonfent_national <- decomp$fent_nonfent
national_total_df <- decomp$national_total
rm(decomp)

## Prep: race-specific data ----
race_contrib <- dplyr::bind_rows(
    race_fent_contributions |>
        dplyr::mutate(
            substance = dplyr::case_when(
                fentanyl_involved == "fentanyl-involved" ~ "Fentanyl-involved drug deaths",
                fentanyl_involved == "non-fentanyl" ~ "Non-fentanyl-involved drug deaths",
                fentanyl_involved == "unspecified" ~ "Unspecified drug deaths"
            )
        ) |>
        dplyr::select(
            race_eth, year_j, substance,
            contribution, contribution_lower,
            contribution_upper, significant_cat
        ),
    race_total_contributions |>
        dplyr::mutate(substance = "All drug deaths") |>
        dplyr::select(
            race_eth, year_j, substance,
            contribution, contribution_lower,
            contribution_upper, significant_cat
        )
) |>
    dplyr::mutate(
        race_abbr = RACE_ABBREV[race_eth]
    )

## Prep: national total population data ----
national_fent <- fent_nonfent_national |>
    dplyr::transmute(
        race_eth = "total",
        race_abbr = "Total population",
        year_j,
        substance = dplyr::case_when(
            fentanyl_involved_cat == "Fentanyl-involved" ~ "Fentanyl-involved drug deaths",
            fentanyl_involved_cat == "Non-fentanyl" ~ "Non-fentanyl-involved drug deaths",
            fentanyl_involved_cat == "Unspecified" ~ "Unspecified drug deaths"
        ),
        contribution, contribution_lower, contribution_upper, significant_cat
    )

national_total <- national_total_df |>
    dplyr::transmute(
        race_eth = "total",
        race_abbr = "Total population",
        year_j,
        substance = "All drug deaths",
        contribution, contribution_lower, contribution_upper, significant_cat
    )

## Combine all data ----
fig02_contrib <- dplyr::bind_rows(
    race_contrib,
    national_fent,
    national_total
) |>
    dplyr::mutate(
        race_abbr = factor(race_abbr, levels = FACET_LEVELS),
        substance = factor(substance, levels = SUBSTANCE_LEVELS),
        period = factor(
            year_j,
            levels = c(2018, 2023, 2024),
            labels = c("2017-\n2018", "2022-\n2023", "2023-\n2024")
        )
    )

## Build figure ----
fig02_p <- ggplot2::ggplot(
    fig02_contrib,
    ggplot2::aes(
        x = contribution,
        y = forcats::fct_rev(period),
        xmin = contribution_lower,
        xmax = contribution_upper,
        color = substance,
        alpha = significant_cat
    )
) +
    ggplot2::annotate(
        "rect",
        ymin = 1.5, ymax = 2.5,
        xmin = -Inf, xmax = Inf,
        fill = "grey90", alpha = 0.8, color = NA
    ) +
    ggplot2::geom_vline(
        xintercept = 0, linetype = "solid", color = "grey40", linewidth = 0.5
    ) +
    ggplot2::geom_linerange(
        linewidth = 0.5,
        position = ggplot2::position_dodge(width = 0.6)
    ) +
    ggplot2::geom_point(
        size = 3,
        position = ggplot2::position_dodge(width = 0.6)
    ) +
    ggplot2::facet_wrap(
        ~race_abbr,
        nrow = 2, ncol = 3, scales = "fixed"
    ) +
    ggplot2::scale_color_manual(
        NULL,
        values = c(
            "Fentanyl-involved drug deaths" = "#1b9e77",
            "Non-fentanyl-involved drug deaths" = "#d95f02",
            "All drug deaths" = "black",
            "Unspecified drug deaths" = "#7570b3"
        )
    ) +
    ggplot2::scale_alpha_manual(
        values = c("Significant" = 1, "Nonsignificant" = 1),
        guide = "none"
    ) +
    ggplot2::scale_x_continuous(
        "Contribution to year-over-year change in population-specific mortality rate\n(per 100,000)",
        expand = ggplot2::expansion(mult = 0.02)
    ) +
    ggplot2::scale_y_discrete(NULL, expand = ggplot2::expansion(mult = 0.25)) +
    mk_nytimes(
        legend.position = "bottom",
        panel.grid.major.y = ggplot2::element_blank()
    ) +
    ggplot2::theme(
        axis.text.y = ggplot2::element_text(hjust = 0)
    )

## Save ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))
ggplot2::ggsave(
    here::here("plots", sprintf("%s.pdf", FIG_NAME)),
    fig02_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE,
    device = grDevices::quartz, type = "pdf"
)
ggplot2::ggsave(
    here::here("plots", sprintf("%s.jpg", FIG_NAME)),
    fig02_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE, dpi = 600
)

readr::write_csv(
    fig02_contrib |>
        dplyr::select(
            race_abbr, period, substance,
            contribution, contribution_lower, contribution_upper,
            significant_cat
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

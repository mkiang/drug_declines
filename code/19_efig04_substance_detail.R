## 19_efig04_substance_detail.R ----
##
## Detailed substance-specific contributions to the national drug overdose
## mortality decline across three periods. Horizontal dot plot with 17
## mutually exclusive categories, faceted by decline period (columns).
## Horizontal lines separate fentanyl-involved, non-fentanyl, and
## unspecified groupings.
##
## Inputs:
##   - data/decomposition_summary.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig04_substance_detail.pdf
##   - plots/efig04_substance_detail.jpg
##   - output/efig04_substance_detail.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 7
FIG_NAME <- "efig04_substance_detail"
FIG_SCALE <- 1

PERIOD_LABELS <- c(
    "2018" = "2017-18",
    "2023" = "2022-23",
    "2024" = "2023-24"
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

## Data ----
decomp <- readRDS(here::here("data", "decomposition_summary.RDS"))
national_total <- decomp$national_total

## Build period labels with total decline
period_labels_with_total <- national_total |>
    dplyr::transmute(
        year_j,
        period_label = sprintf(
            "%s\n(Total: %0.2f; 95%% UI: %0.2f, %0.2f)",
            PERIOD_LABELS[as.character(year_j)],
            contribution, contribution_lower, contribution_upper
        )
    )

PERIOD_LABELS_TOTAL <- stats::setNames(
    period_labels_with_total$period_label,
    as.character(period_labels_with_total$year_j)
)

substance_df <- decomp$substance_contributions |>
    dplyr::mutate(
        substance_label = factor(
            death_type,
            levels = names(SUBSTANCE_LABELS),
            labels = SUBSTANCE_LABELS
        ),
        period = factor(
            year_j,
            levels = c(2018, 2023, 2024),
            labels = PERIOD_LABELS_TOTAL
        )
    )
rm(decomp)

fig_p <- ggplot2::ggplot(
    substance_df,
    ggplot2::aes(
        x = contribution,
        y = forcats::fct_rev(substance_label),
        xmin = contribution_lower,
        xmax = contribution_upper,
        color = fentanyl_involved_cat,
        alpha = significant_cat
    )
) +
    ggplot2::annotate(
        "rect",
        ymin = seq(1.5, 15.5, by = 2),
        ymax = seq(2.5, 16.5, by = 2),
        xmin = -Inf, xmax = Inf,
        fill = "grey90", alpha = 0.8, color = NA
    ) +
    ggplot2::geom_hline(
        yintercept = c(2.5, 10.5),
        color = "black", linewidth = 0.6
    ) +
    ggplot2::geom_vline(
        xintercept = 0, linetype = "solid", color = "grey60", linewidth = 0.4
    ) +
    ggplot2::geom_linerange(linewidth = 0.5) +
    ggplot2::geom_point(size = 3) +
    ggplot2::facet_wrap(~period, nrow = 1) +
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
        "Contribution to year-over-year change in mortality rate\n(per 100,000)",
        expand = ggplot2::expansion(mult = 0.02)
    ) +
    ggplot2::scale_y_discrete(NULL, expand = ggplot2::expansion(mult = 0.03)) +
    mk_nytimes(
        panel.grid.major.y = ggplot2::element_blank()
    )

## Save ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))
ggplot2::ggsave(
    here::here("plots", sprintf("%s.pdf", FIG_NAME)),
    fig_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE,
    device = grDevices::quartz, type = "pdf"
)
ggplot2::ggsave(
    here::here("plots", sprintf("%s.jpg", FIG_NAME)),
    fig_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE, dpi = 600
)

readr::write_csv(
    substance_df |>
        dplyr::select(
            substance_label, period, fentanyl_involved_cat,
            contribution, contribution_lower, contribution_upper,
            significant_cat
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

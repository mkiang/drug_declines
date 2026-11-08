## 21_efig09_rate_ratios_over_time.R ----
##
## eFigure 9: Drug overdose mortality rate ratios over time, with NH White as
## the reference group, by race/ethnicity, 1999-2024. 2x2 facet plot showing
## rate ratio (log scale) with 95% uncertainty intervals.
##
## Inputs:
##   - data/equity_metrics.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig09_rate_ratios_over_time.pdf
##   - plots/efig09_rate_ratios_over_time.jpg
##   - output/efig09_rate_ratios_over_time.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(ggsci)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 7
FIG_NAME <- "efig09_rate_ratios_over_time"
FIG_SCALE <- 0.6

RACE_LEVELS <- c("hispanic", "nhaian", "nhapi", "nhb")
RACE_LABELS <- c(
    "hispanic" = "Hispanic",
    "nhaian" = "Non-Hispanic American Indian or Alaska Native",
    "nhapi" = "Non-Hispanic Asian or Pacific Islander",
    "nhb" = "Non-Hispanic Black"
)

## Data ----
rr_data <- readRDS(here::here("data", "equity_metrics.RDS"))$rate_ratios |>
    dplyr::filter(race_eth %in% RACE_LEVELS) |>
    dplyr::transmute(
        race_eth = factor(race_eth, levels = RACE_LEVELS, labels = RACE_LABELS),
        year, rr,
        rr_lower = as.numeric(rr_lower),
        rr_upper = as.numeric(rr_upper)
    )

MIN_YEAR <- min(rr_data$year)
MAX_YEAR <- max(rr_data$year)

decline_rects <- tibble::tibble(
    xmin = c(2017.6, 2022.6, 2023.6),
    xmax = c(2018.4, 2023.4, 2024.4),
    ymin = 0.05,
    ymax = 5
)

jama_pal <- ggsci::pal_jama()(5)
RACE_COLORS <- stats::setNames(
    jama_pal[1:4],
    c(
        "Hispanic",
        "Non-Hispanic American Indian or Alaska Native",
        "Non-Hispanic Asian or Pacific Islander",
        "Non-Hispanic Black"
    )
)

## Build figure ----
fig_p <- ggplot2::ggplot(
    rr_data,
    ggplot2::aes(
        x = year, y = rr,
        ymin = rr_lower, ymax = rr_upper,
        color = race_eth, fill = race_eth
    )
) +
    ggplot2::geom_rect(
        data = decline_rects,
        ggplot2::aes(
            xmin = xmin, xmax = xmax,
            ymin = ymin, ymax = ymax
        ),
        inherit.aes = FALSE,
        fill = "grey85", alpha = 0.5
    ) +
    ggplot2::geom_hline(
        yintercept = 1, linetype = "dashed", color = "grey40", linewidth = 0.5
    ) +
    ggplot2::geom_ribbon(alpha = 0.12, color = NA) +
    ggplot2::geom_line(linewidth = 0.8, alpha = 0.9) +
    ggplot2::geom_point(size = 1.5, alpha = 0.9) +
    ggplot2::scale_color_manual(NULL, values = RACE_COLORS) +
    ggplot2::scale_fill_manual(NULL, values = RACE_COLORS) +
    ggplot2::scale_x_continuous(
        NULL,
        breaks = seq(MIN_YEAR, MAX_YEAR, 5),
        expand = ggplot2::expansion(mult = c(0.01, 0.01))
    ) +
    ggplot2::scale_y_continuous(
        "Rate ratio relative to Non-Hispanic White (log scale)",
        trans = "log",
        breaks = c(0.1, 0.2, 0.5, 1, 2, 5),
        labels = c("0.1", "0.2", "0.5", "1", "2", "5"),
        expand = ggplot2::expansion(mult = c(0.02, 0.05))
    ) +
    ggplot2::coord_cartesian(ylim = c(0.09, 2.1)) +
    mk_nytimes(legend.position = "bottom") +
    ggplot2::guides(
        color = ggplot2::guide_legend(nrow = 2, byrow = TRUE),
        fill = ggplot2::guide_legend(nrow = 2, byrow = TRUE)
    ) +
    ggplot2::theme(
        axis.text.x = ggplot2::element_text(
            hjust = c(0, rep(0.5, length(seq(MIN_YEAR, MAX_YEAR, 5)) - 2), 1)
        )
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
    rr_data |>
        dplyr::transmute(
            race_eth, year,
            rate_ratio = rr,
            rate_ratio_lower = rr_lower,
            rate_ratio_upper = rr_upper
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

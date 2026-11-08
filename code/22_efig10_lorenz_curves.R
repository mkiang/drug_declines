## 22_efig10_lorenz_curves.R ----
##
## Lorenz curves showing the geographic concentration of the national
## drug overdose mortality decline across states for each decline period.
## States are ranked by their contribution; the diagonal represents
## perfectly equal distribution.
##
## Inputs:
##   - data/geographic_concentration.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig10_lorenz_curves.pdf
##   - plots/efig10_lorenz_curves.jpg
##   - output/efig10_lorenz_curves.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
FIG_WIDTH <- 7
FIG_HEIGHT <- 6
FIG_NAME <- "efig10_lorenz_curves"
FIG_SCALE <- 0.8

## Data ----
lorenz_data <- readRDS(here::here("data", "geographic_concentration.RDS"))$lorenz_data

## Prep ----
lorenz_df <- lorenz_data |>
    dplyr::group_by(year_j) |>
    dplyr::bind_rows(
        lorenz_data |>
            dplyr::group_by(year_j) |>
            dplyr::slice_head(n = 1) |>
            dplyr::mutate(rank = 0, cume_pct = 0)
    ) |>
    dplyr::arrange(year_j, rank) |>
    dplyr::ungroup()

## Build figure ----
fig_p <- ggplot2::ggplot(
    lorenz_df,
    ggplot2::aes(
        x = rank,
        y = cume_pct,
        color = factor(year_j)
    )
) +
    ggplot2::geom_abline(
        slope = 100 / max(lorenz_df$rank),
        intercept = 0,
        linetype = "dashed", alpha = .4
    ) +
    ggplot2::geom_step(linewidth = 0.8) +
    ggplot2::scale_x_continuous(
        "Number of states (ranked by contribution)",
        breaks = seq(0, 51, 5),
        expand = ggplot2::expansion(mult = 0.02)
    ) +
    ggplot2::scale_y_continuous(
        "Cumulative share of contribution to national\nyear-over-year change in drug-related mortality rate (%)",
        breaks = seq(0, 175, 25),
        expand = ggplot2::expansion(mult = 0.02)
    ) +
    ggplot2::scale_color_manual(
        NULL,
        values = c(
            "2018" = "#7570b3",
            "2023" = "#e7298a",
            "2024" = "#66a61e"
        ),
        labels = c(
            "2017-2018",
            "2022-2023",
            "2023-2024"
        )
    ) +
    mk_nytimes(
        legend.position = c(0.99, 0.01),
        legend.justification = c(1, 0),
        legend.background = ggplot2::element_rect(
            fill = "grey98", color = "black", linewidth = 0.3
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
    lorenz_df |>
        dplyr::transmute(
            period = factor(
                year_j,
                labels = c("2017-2018", "2022-2023", "2023-2024")
            ),
            rank, cume_pct
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

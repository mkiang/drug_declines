## 15_fig03to05_state_maps.R ----
##
## Choropleth maps of state-level contributions to the national rate
## decline, in a 2x2 grid: all drug deaths, then the three substance
## categories that partition them. One figure per decline period.
## Non-significant states are fully transparent; see
## 26_efig14_state_maps_all_states.R for the version that fills every state.
##
## Period totals are NOT drawn on the figures. They belong in the
## manuscript captions:
##   2017-2018  Total: -0.94 (95% UI, -1.25 to -0.64)
##   2022-2023  Total: -1.28 (95% UI, -1.68 to -0.88)
##   2023-2024  Total: -7.84 (95% UI, -8.19 to -7.48)
##
## Inputs:
##   - data/decomposition_summary.RDS
##   - code/mk_nytimes.R
##   - code/utils.R
##
## Outputs:
##   - plots/fig03_state_maps_2017_2018.{pdf,jpg}
##   - plots/fig04_state_maps_2022_2023.{pdf,jpg}
##   - plots/fig05_state_maps_2023_2024.{pdf,jpg}
##   - output/fig03_state_maps_2017_2018.csv
##   - output/fig04_state_maps_2022_2023.csv
##   - output/fig05_state_maps_2023_2024.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(usmap)
library(sf)

source(here::here("code", "mk_nytimes.R"))
source(here::here("code", "utils.R"))

## Constants ----
FIG_WIDTH <- 8.5
FIG_HEIGHT <- 7.5
FIG_SCALE <- 0.8

PERIOD_LABELS <- c(
    "2018" = "2017-2018",
    "2023" = "2022-2023",
    "2024" = "2023-2024"
)

## One figure per period, numbered in manuscript order. The period is in
## the filename because the figure number alone does not say which decline
## a map shows.
FIG_NAMES <- c(
    "2018" = "fig03_state_maps_2017_2018",
    "2023" = "fig04_state_maps_2022_2023",
    "2024" = "fig05_state_maps_2023_2024"
)

## "total" occupies the first cell of the 2x2; the remaining three
## categories partition it.
SUBSTANCE_KEEP <- c("total", "fentanyl-involved", "non-fentanyl", "unspecified")

## Data ----
decomp <- readRDS(here::here("data", "decomposition_summary.RDS"))
all_state_totals <- decomp$state_contributions
rm(decomp)

state_coords <- return_st_info() |>
    dplyr::select(state_abb = abbrev, st_lon, st_lat) |>
    dplyr::filter(state_abb != "US")

## Prep ----
us_map_df <- usmap::us_map("states") |>
    dplyr::select(state_abb = abbr, geom) |>
    dplyr::distinct()

all_states_map <- all_state_totals |>
    dplyr::mutate(
        fentanyl_involved_cat = factor(
            fentanyl_involved,
            levels = c("total", "fentanyl-involved", "non-fentanyl", "unspecified"),
            labels = c("Total", "Fentanyl-involved", "Non-fentanyl", "Unspecified"),
            ordered = TRUE
        )
    ) |>
    dplyr::left_join(us_map_df, by = "state_abb") |>
    dplyr::left_join(state_coords, by = "state_abb") |>
    cut_contribution() |>
    dplyr::filter(fentanyl_involved %in% SUBSTANCE_KEEP)

## Build and save one figure per period ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))

for (yr in names(FIG_NAMES)) {
    fig_name <- FIG_NAMES[[yr]]
    period_df <- all_states_map |>
        dplyr::filter(year_j == as.numeric(yr))

    fig_p <- ggplot2::ggplot(
        period_df,
        ggplot2::aes(fill = contribution_cut,
                     alpha = significant_cat)
    ) +
        ggplot2::geom_sf(ggplot2::aes(geometry = geom)) +
        ggplot2::facet_wrap(~fentanyl_involved_cat, nrow = 2, ncol = 2) +
        mk_nytimes(
            axis.text = ggplot2::element_blank(),
            panel.grid.major = ggplot2::element_blank(),
            legend.position = "bottom",
            panel.spacing = ggplot2::unit(0, "lines")
        ) +
        ggplot2::scale_fill_brewer(
            "Contribution to change in national drug-related mortality rate (per 100,000)",
            palette = "RdYlBu",
            drop = FALSE,
            direction = -1,
            guide = ggplot2::guide_colorsteps(
                title.position = "top",
                barwidth = ggplot2::unit(15, "cm"),
                barheight = ggplot2::unit(.5, "cm")
            )
        ) +
        ggplot2::scale_alpha_manual(
            "",
            values = c("Significant" = 1, "Nonsignificant" = 0),
            guide = "none"
        )

    ggplot2::ggsave(
        here::here("plots", sprintf("%s.pdf", fig_name)),
        fig_p,
        width = FIG_WIDTH,
        height = FIG_HEIGHT,
        scale = FIG_SCALE,
        device = grDevices::quartz,
        type = "pdf"
    )
    ggplot2::ggsave(
        here::here("plots", sprintf("%s.jpg", fig_name)),
        fig_p,
        width = FIG_WIDTH,
        height = FIG_HEIGHT,
        scale = FIG_SCALE,
        dpi = 600
    )

    readr::write_csv(
        period_df |>
            dplyr::transmute(
                state_abb,
                period = PERIOD_LABELS[as.character(year_j)],
                fentanyl_involved_cat,
                contribution, contribution_cut, significant_cat
            ),
        here::here("output", sprintf("%s.csv", fig_name))
    )
}

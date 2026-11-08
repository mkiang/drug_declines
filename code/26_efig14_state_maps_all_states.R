## 26_efig14_state_maps_all_states.R ----
##
## Supplemental companion to Figures 3-5. Same choropleth maps of
## state-level contributions to the national rate decline, but every state
## is filled regardless of whether its contribution is statistically
## significant, and all three decline periods appear in a single grid.
##
## Figures 3-5 leave non-significant states unfilled for legibility. This
## figure is what those captions point to for the full set of state values.
##
## Inputs:
##   - data/decomposition_summary.RDS
##   - code/mk_nytimes.R
##   - code/utils.R
##
## Outputs:
##   - plots/efig14_state_maps_all_states.pdf
##   - plots/efig14_state_maps_all_states.jpg
##   - output/efig14_state_maps_all_states.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(usmap)
library(sf)

source(here::here("code", "mk_nytimes.R"))
source(here::here("code", "utils.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 9.5
FIG_NAME <- "efig14_state_maps_all_states"
FIG_SCALE <- 0.8

PERIOD_LABELS <- c(
    "2018" = "2017-2018",
    "2023" = "2022-2023",
    "2024" = "2023-2024"
)

SUBSTANCE_KEEP <- c("fentanyl-involved", "non-fentanyl", "unspecified")

## Data ----
decomp <- readRDS(here::here("data", "decomposition_summary.RDS"))
all_state_totals <- decomp$state_contributions
national_total <- decomp$national_total
rm(decomp)

## Build period labels with total decline ----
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

## Build figure ----
## Every state is filled: both significance levels get alpha 1.
fig_p <- ggplot2::ggplot(
    all_states_map,
    ggplot2::aes(fill = contribution_cut,
                 alpha = significant_cat)
) +
    ggplot2::geom_sf(ggplot2::aes(geometry = geom)) +
    ggplot2::facet_grid(
        fentanyl_involved_cat ~ year_j,
        labeller = ggplot2::labeller(year_j = PERIOD_LABELS_TOTAL)
    ) +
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
        values = c("Significant" = 1, "Nonsignificant" = 1),
        guide = "none"
    )

## Save ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))
ggplot2::ggsave(
    here::here("plots", sprintf("%s.pdf", FIG_NAME)),
    fig_p,
    width = FIG_WIDTH,
    height = FIG_HEIGHT,
    scale = FIG_SCALE,
    device = grDevices::quartz,
    type = "pdf"
)
ggplot2::ggsave(
    here::here("plots", sprintf("%s.jpg", FIG_NAME)),
    fig_p,
    width = FIG_WIDTH,
    height = FIG_HEIGHT,
    scale = FIG_SCALE,
    dpi = 600
)

readr::write_csv(
    all_states_map |>
        dplyr::transmute(
            state_abb,
            period = PERIOD_LABELS[as.character(year_j)],
            fentanyl_involved_cat,
            contribution, contribution_cut, significant_cat
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

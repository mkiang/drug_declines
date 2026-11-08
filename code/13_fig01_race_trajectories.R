## 13_fig01_race_trajectories.R ----
##
## Age-standardized drug overdose mortality rate trajectories by
## race/ethnicity over the full study period, with shaded rectangles
## marking the three decline periods and ribbon uncertainty intervals.
##
## Inputs:
##   - data_private/age_standardized_rates.RDS
##   - code/mk_nytimes.R
##   - code/utils.R
##
## Outputs:
##   - plots/fig01_race_trajectories.pdf
##   - plots/fig01_race_trajectories.jpg
##   - output/fig01_race_trajectories.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)

source(here::here("code", "mk_nytimes.R"))
source(here::here("code", "utils.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 6
FIG_NAME <- "fig01_race_trajectories"
FIG_SCALE <- 0.6

## Data ----
temp_x <- readRDS(
    here::here(
        "data_private", "age_standardized_rates.RDS"
    )
) |>
    categorize_race() |>
    categorize_sex() |>
    categorize_death() |>
    categorize_fentanyl_involved()

age_std_df <- temp_x |>
    dplyr::filter(measure == "age_std_rate") |>
    dplyr::rename(std_rate = value) |>
    dplyr::select(-measure)
rm(temp_x)

## Prep ----
MIN_YEAR <- min(age_std_df$year)
MAX_YEAR <- max(age_std_df$year)

RACE_LABELS_CLEAN <- c(
    "all" = "Total population",
    "hispanic" = "Hispanic",
    "nhaian" = "Non-Hispanic American Indian or Alaska Native",
    "nhapi" = "Non-Hispanic Asian or Pacific Islander",
    "nhb" = "Non-Hispanic Black",
    "nhw" = "Non-Hispanic White"
)

race_trends <- age_std_df |>
    dplyr::filter(
        state_abb == "US",
        sex == "all",
        death_type == "all_drugs"
    ) |>
    dplyr::mutate(
        is_total = race_eth == "all",
        race_cat = factor(
            RACE_LABELS_CLEAN[race_eth],
            levels = RACE_LABELS_CLEAN
        )
    )

decline_rects <- tibble::tibble(
    xmin = c(2017.6, 2022.6, 2023.6),
    xmax = c(2018.4, 2023.4, 2024.4),
    ymin = -Inf,
    ymax = Inf
)

race_only <- race_trends |> dplyr::filter(!is_total)
total_only <- race_trends |> dplyr::filter(is_total)

jama_pal <- ggsci::pal_jama()(5)
race_levels_no_total <- RACE_LABELS_CLEAN[c("hispanic", "nhaian", "nhapi", "nhb", "nhw")]
RACE_COLORS <- c(
    "Total population" = "black",
    stats::setNames(jama_pal, race_levels_no_total)
)

## Build figure ----
fig01_p <- ggplot2::ggplot(
    race_trends,
    ggplot2::aes(
        x = year,
        y = std_rate * 100000,
        ymin = p025 * 100000,
        ymax = p975 * 100000,
        color = race_cat,
        fill = race_cat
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
    ggplot2::geom_ribbon(alpha = 0.12, color = NA) +
    ggplot2::geom_line(
        data = total_only,
        linewidth = 1.3
    ) +
    ggplot2::geom_line(
        data = race_only,
        linewidth = 0.8, alpha = 0.8
    ) +
    ggplot2::geom_point(
        data = total_only,
        size = 1.8
    ) +
    ggplot2::geom_point(
        data = race_only,
        size = 1.5, alpha = 0.8
    ) +
    ggplot2::scale_x_continuous(
        NULL,
        breaks = seq(MIN_YEAR, MAX_YEAR, 5),
        expand = ggplot2::expansion(mult = c(0.01, 0.01))
    ) +
    ggplot2::scale_y_continuous(
        "Age-standardized drug overdose\nmortality rate (per 100,000)",
        limits = c(0, NA),
        expand = ggplot2::expansion(mult = c(0, 0.05))
    ) +
    ggplot2::scale_color_manual(NULL, values = RACE_COLORS) +
    ggplot2::scale_fill_manual(NULL, values = RACE_COLORS) +
    mk_nytimes(legend.position = "none") +
    ggplot2::theme(
        axis.text.x = ggplot2::element_text(
            hjust = c(0, rep(0.5, 4), 1)
        ),
        legend.position = c(0.01, 0.99),
        legend.justification = c(0, 1),
        legend.background = ggplot2::element_rect(
            fill = "grey98", color = "black", linewidth = 0.3
        ),
        legend.key.size = ggplot2::unit(0.4, "cm"),
        legend.text = ggplot2::element_text(size = 8),
        legend.margin = ggplot2::margin(4, 6, 4, 6)
    )

## Save ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))
ggplot2::ggsave(
    here::here("plots", sprintf("%s.pdf", FIG_NAME)),
    fig01_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE,
    device = grDevices::quartz,
    type = "pdf"
)
ggplot2::ggsave(
    here::here("plots", sprintf("%s.jpg", FIG_NAME)),
    fig01_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE, dpi = 600
)

readr::write_csv(
    race_trends |>
        dplyr::transmute(
            year, race_cat,
            std_rate_per100k = std_rate * 100000,
            p025_per100k = p025 * 100000,
            p975_per100k = p975 * 100000
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

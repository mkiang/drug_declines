## 17_efig02_age_race_deltas.R ----
##
## eFigure 2: Subgroup (by 4-bin age group) mortality rate contributions to
## year-over-year change in age-standardized drug overdose mortality, by
## race/ethnicity, across three decline periods. Dodged point-range plot
## faceted by race/ethnicity in a 2x3 grid. Styled to match efig01.
##
## Inputs:
##   - data/decomposition_summary.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig02_age_race_deltas.pdf
##   - plots/efig02_age_race_deltas.jpg
##   - output/efig02_age_race_deltas.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(ggsci)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 7
FIG_NAME <- "efig02_age_race_deltas"
FIG_SCALE <- 0.7

DECLINE_YEARS <- c(2018, 2023, 2024)

RACE_ABBREV <- c(
    "hispanic" = "Hispanic",
    "nhaian" = "Non-Hispanic American Indian\nor Alaska Native",
    "nhapi" = "Non-Hispanic Asian\nor Pacific Islander",
    "nhb" = "Non-Hispanic Black",
    "nhw" = "Non-Hispanic White"
)

FACET_LEVELS <- c(
    "Total population", "Hispanic",
    "Non-Hispanic American Indian\nor Alaska Native",
    "Non-Hispanic Asian\nor Pacific Islander",
    "Non-Hispanic Black", "Non-Hispanic White"
)

AGE_LEVELS <- c("All ages\n(primary result)", "0-19", "20-49", "50-64", "65+")

decomp_summary <- readRDS(here::here("data", "decomposition_summary.RDS"))

race_age_contributions <- decomp_summary$age_race_big4
race_both_contributions <- decomp_summary$race_total
national_age_contributions <- decomp_summary$age_total_big4 |>
    dplyr::mutate(race_eth = "total")
national_both_contributions <- decomp_summary$national_total |>
    dplyr::mutate(race_eth = "total")

rm(decomp_summary)

age_data <- dplyr::bind_rows(
    race_age_contributions |>
        dplyr::mutate(race_abbr = RACE_ABBREV[race_eth]),
    national_age_contributions |>
        dplyr::mutate(race_abbr = "Total population")
) |>
    dplyr::mutate(age_label = as.character(age_cat_big4))

both_data <- dplyr::bind_rows(
    race_both_contributions |>
        dplyr::mutate(race_abbr = RACE_ABBREV[race_eth]),
    national_both_contributions |>
        dplyr::mutate(race_abbr = "Total population")
) |>
    dplyr::mutate(age_label = "All ages\n(primary result)")

plot_data <- dplyr::bind_rows(age_data, both_data) |>
    dplyr::mutate(
        age_label = factor(age_label, levels = AGE_LEVELS),
        race_abbr = factor(race_abbr, levels = FACET_LEVELS),
        period = factor(
            year_j,
            levels = c(2018, 2023, 2024),
            labels = c("2017-\n2018", "2022-\n2023", "2023-\n2024")
        )
    )

## Build figure ----
AGE_COLORS <- c(
    "0-19" = ggsci::pal_aaas()(4)[1],
    "20-49" = ggsci::pal_aaas()(4)[2],
    "50-64" = ggsci::pal_aaas()(4)[3],
    "65+" = ggsci::pal_aaas()(4)[4],
    "All ages\n(primary result)" = "black"
)

AGE_ALPHAS <- c(
    "0-19" = 1,
    "20-49" = 1,
    "50-64" = 1,
    "65+" = 1,
    "All ages\n(primary result)" = 0.5
)

fig_p <- ggplot2::ggplot(
    plot_data,
    ggplot2::aes(
        x = contribution,
        y = forcats::fct_rev(period),
        xmin = contribution_lower,
        xmax = contribution_upper,
        color = age_label,
        alpha = age_label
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
        position = ggplot2::position_dodge(width = 0.8)
    ) +
    ggplot2::geom_point(
        size = 2.5,
        position = ggplot2::position_dodge(width = 0.8)
    ) +
    ggplot2::facet_wrap(
        ~race_abbr,
        nrow = 2, ncol = 3, scales = "fixed"
    ) +
    ggplot2::scale_color_manual(
        NULL,
        values = AGE_COLORS,
        breaks = c("0-19", "20-49", "50-64", "65+", "All ages\n(primary result)")
    ) +
    ggplot2::scale_alpha_manual(
        NULL,
        values = AGE_ALPHAS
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
    ggplot2::guides(
        color = ggplot2::guide_legend(
            override.aes = list(alpha = c(1, 1, 1, 1, 0.5), size = 3)
        ),
        alpha = "none"
    ) +
    ggplot2::theme(
        axis.text.y = ggplot2::element_text(hjust = 0)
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
    plot_data |>
        dplyr::transmute(
            race_abbr,
            age = age_label, period,
            contribution, contribution_lower, contribution_upper,
            significant_cat
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

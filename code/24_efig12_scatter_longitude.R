## 24_efig12_scatter_longitude.R ----
##
## Scatterplots: state center of population longitude vs year-over-year change in
## drug-related mortality rate, faceted by period and fentanyl involvement.
##
## Inputs:
##   - data_private/age_standardized_rates.RDS
##   - data/geography_delta_rate.RDS
##   - data/ecological_correlations_msr_adjusted.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig12_scatter_lon.pdf
##   - plots/efig12_scatter_lon.jpg
##   - output/efig12_scatter_lon.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(ggblend)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
FIG_WIDTH <- 12
FIG_HEIGHT <- 13
FIG_SCALE <- 0.7
FIG_NAME <- "efig12_scatter_lon"

FENT_LABELS <- c("total" = "All drugs", 
                 "fentanyl-involved" = "Fentanyl-involved",
                 "non-fentanyl" = "Non-fentanyl", 
                 "unspecified" = "Unspecified")
FENT_ORDER <- c("total", "fentanyl-involved", "non-fentanyl", "unspecified")
PERIOD_LABELS <- c("2018" = "2017-2018", "2023" = "2022-2023", "2024" = "2023-2024")
SCATTER_COLORS <- c("Significant decline" = "#4477AA",
                    "No significant change" = "#BBBBBB",
                    "Significant increase" = "#CC6677")

## Data ----
rates_df <- readRDS(here::here("data_private", "age_standardized_rates.RDS"))
sig_df <- rates_df |>
    dplyr::filter(measure == "delta_rate", sex == "all", race_eth == "all", state_abb != "US") |>
    dplyr::transmute(state_abb, year, death_type,
        sig_change = factor(
            dplyr::case_when(
                p975 * 1e5 < 0 ~ "Significant decline",
                p025 * 1e5 > 0 ~ "Significant increase",
                .default = "No significant change"
            ),
            levels = c("Significant decline", "No significant change", "Significant increase")
        )
    )
rm(rates_df)

geo_dr <- readRDS(here::here("data", "geography_delta_rate.RDS")) |>
    dplyr::left_join(sig_df, by = c("state_abb", "year_j" = "year", "death_type"))

msr_all <- readRDS(here::here("data", "ecological_correlations_msr_adjusted.RDS")) |>
    dplyr::filter(analysis == "Geographic", measure == "Longitude")

## Annotation labels ----
anno <- msr_all |>
    dplyr::mutate(
        fentanyl_involved = factor(fentanyl_involved, levels = FENT_ORDER, labels = FENT_LABELS[FENT_ORDER]),
        period_label = PERIOD_LABELS[as.character(year_j)]
    ) |>
    dplyr::transmute(period_label, fentanyl_involved,
        label = sprintf(
            "rho == '%0.2f'~~~MSR~italic(P)~%s", rho_weighted,
            dplyr::if_else(msr_pval_weighted < 0.001, "'< .001'",
                sprintf("'= %s'", sub("^0\\.", ".", sprintf("%0.3f", msr_pval_weighted)))
            )
        )
    )

## Build figure ----
plot_df <- geo_dr |>
    dplyr::mutate(
        fentanyl_involved = factor(fentanyl_involved, levels = FENT_ORDER, labels = FENT_LABELS[FENT_ORDER]),
        period_label = PERIOD_LABELS[as.character(year_j)]
    )

fig_p <- ggplot2::ggplot(plot_df, ggplot2::aes(x = st_lon, y = delta_rate, color = sig_change)) +
    ggplot2::geom_hline(yintercept = 0, alpha = .4, linetype = "dashed") +
    (ggplot2::geom_point(size = 2, alpha = 0.7) |> ggblend::blend("multiply")) +
    ggplot2::geom_text(
        data = anno, ggplot2::aes(x = -Inf, y = -Inf, label = label),
        parse = TRUE, hjust = -0.05, vjust = -0.5, size = 3.5, family = "serif",
        color = "black", inherit.aes = FALSE
    ) +
    ggplot2::facet_grid(fentanyl_involved ~ period_label, scales = "fixed") +
    ggplot2::scale_color_manual("Change in drug-related mortality", values = SCATTER_COLORS, drop = FALSE) +
    ggplot2::scale_x_continuous("Longitude of state center of population\n(lower is more westerly)") +
    ggplot2::scale_y_continuous("Year-over-year change in\ndrug-related mortality rate (per 100,000)") +
    mk_nytimes(legend.position = "bottom") +
    ggplot2::guides(color = ggplot2::guide_legend(title.position = "top"))

## Save ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))
ggplot2::ggsave(here::here("plots", sprintf("%s.pdf", FIG_NAME)), fig_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE,
    device = grDevices::quartz, type = "pdf"
)
ggplot2::ggsave(here::here("plots", sprintf("%s.jpg", FIG_NAME)), fig_p,
    width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE, dpi = 600
)

readr::write_csv(
    plot_df |>
        dplyr::transmute(
            state_abb, period_label, fentanyl_involved,
            st_lon, delta_rate, sig_change
        ),
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

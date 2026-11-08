## 23_efig11_scatter_fentanyl_exposure.R ----
##
## Scatterplots: state-level rate change (delta_rate) vs years since
## fentanyl arrival, faceted by decline period (columns) and fentanyl
## involvement (rows). Uses threshold = 5 per 100k as primary.
##
## Inputs:
##   - data_private/age_standardized_rates.RDS
##   - data/fentanyl_exposure_delta_rate_scatter.RDS
##   - data/fentanyl_exposure_delta_rate_correlations.RDS
##   - data/ecological_correlations_msr_adjusted.RDS
##   - code/mk_nytimes.R
##
## Outputs:
##   - plots/efig11_scatter_fentanyl_exposure.pdf
##   - plots/efig11_scatter_fentanyl_exposure.jpg
##   - data/fentanyl_exposure_correlation_summary.RDS
##   - output/efig11_scatter_fentanyl_exposure.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(ggblend)

source(here::here("code", "mk_nytimes.R"))

## Constants ----
PRIMARY_THRESHOLD <- 5

FENT_LABELS <- c(
    "total" = "All drugs",
    "fentanyl-involved" = "Fentanyl-involved",
    "non-fentanyl" = "Non-fentanyl",
    "unspecified" = "Unspecified"
)
FENT_ORDER <- c("total", "fentanyl-involved", "non-fentanyl", "unspecified")

FIG_NAME <- "efig11_scatter_fentanyl_exposure"
FIG_WIDTH <- 12
FIG_HEIGHT <- 13
FIG_SCALE <- 0.7

## Helper: save a figure as PDF + JPG ----
#' Save a ggplot to PDF and JPG
#'
#' @param p A ggplot object to save
#' @param name Base filename (without extension)
#' @param width Figure width in inches
#' @param height Figure height in inches
#' @param scale Scaling factor passed to ggsave()
#' @returns NULL (called for side effects)
save_fig <- function(p, name, width = FIG_WIDTH, height = FIG_HEIGHT, scale = FIG_SCALE) {
    fs::dir_create(here::here("plots"))
    fs::dir_create(here::here("output"))
    ggplot2::ggsave(
        here::here("plots", sprintf("%s.pdf", name)), p,
        width = width, height = height, scale = scale,
        device = grDevices::quartz, type = "pdf"
    )
    ggplot2::ggsave(
        here::here("plots", sprintf("%s.jpg", name)), p,
        width = width, height = height, scale = scale, dpi = 600
    )
}

## Helper: build a fentanyl exposure scatter ----
#' Build a faceted scatterplot of fentanyl exposure vs delta rate
#'
#' @param df Data frame with state-level fentanyl exposure and delta rates
#' @param msr_df Data frame with MSR-adjusted correlation statistics
#' @param y_var Column name (string) for the y-axis variable
#' @param y_label Axis label for the y-axis
#' @returns A ggplot object faceted by fentanyl involvement x period
plot_fent_exposure <- function(df, msr_df, y_var, y_label) {
    ## Enforce facet row order
    df <- df |>
        dplyr::mutate(fentanyl_involved = factor(fentanyl_involved,
            levels = FENT_ORDER, labels = FENT_LABELS[FENT_ORDER]
        ))

    ## Build MSR annotation labels
    msr_sub <- msr_df |>
        dplyr::filter(analysis == "Fentanyl market duration") |>
        dplyr::mutate(fentanyl_involved = factor(fentanyl_involved,
            levels = FENT_ORDER, labels = FENT_LABELS[FENT_ORDER]
        ))

    anno <- msr_sub |>
        dplyr::transmute(
            period_label,
            fentanyl_involved,
            label = sprintf(
                "rho == '%0.2f'~~~MSR~italic(P)~%s",
                rho_weighted,
                dplyr::if_else(msr_pval_weighted < 0.001, "'< .001'",
                    sprintf("'= %s'", sub("^0\\.", ".", sprintf("%0.3f", msr_pval_weighted)))
                )
            )
        )

    ggplot2::ggplot(
        df |> dplyr::filter(!is.na(years_since_fentanyl)),
        ggplot2::aes(
            x = years_since_fentanyl,
            y = .data[[y_var]],
            color = sig_improved
        )
    ) +
        ggplot2::geom_hline(yintercept = 0, alpha = .4, linetype = "dashed") +
        (ggplot2::geom_point(size = 2, alpha = 0.7) |> ggblend::blend("multiply")) +
        ggplot2::geom_text(
            data = anno,
            ggplot2::aes(x = -Inf, y = -Inf, label = label),
            parse = TRUE, hjust = -0.05, vjust = -0.5,
            size = 3.5, family = "serif", color = "black", inherit.aes = FALSE
        ) +
        ggplot2::facet_grid(
            fentanyl_involved ~ period_label,
            scales = "fixed",
            labeller = ggplot2::label_value
        ) +
        ggplot2::scale_color_manual(
            "Change in drug-related mortality",
            values = c(
                "Significant decline" = "#4477AA",
                "No significant change" = "#BBBBBB",
                "Significant increase" = "#CC6677"
            ),
            drop = FALSE
        ) +
        ggplot2::scale_x_continuous(
            expression("Years since fentanyl saturation" ~
                "(Fentanyl mortality rate first hit" >= "5 deaths per 100,000)")
        ) +
        ggplot2::scale_y_continuous(y_label) +
        mk_nytimes(legend.position = "bottom") +
        ggplot2::guides(color = ggplot2::guide_legend(title.position = "top"))
}

## Data ----
rates_df <- readRDS(here::here("data_private", "age_standardized_rates.RDS"))
sig_df <- rates_df |>
    dplyr::filter(
        measure == "delta_rate", sex == "all", race_eth == "all",
        state_abb != "US", death_type == "all_drugs"
    ) |>
    dplyr::transmute(state_abb,
        year_j = year,
        sig_improved = factor(
            dplyr::case_when(
                p975 * 1e5 < 0 ~ "Significant decline",
                p025 * 1e5 > 0 ~ "Significant increase",
                .default = "No significant change"
            ),
            levels = c("Significant decline", "No significant change", "Significant increase")
        )
    )
rm(rates_df)

dr_df <- readRDS(
    here::here("data", "fentanyl_exposure_delta_rate_scatter.RDS")
) |>
    dplyr::filter(threshold == PRIMARY_THRESHOLD) |>
    dplyr::left_join(sig_df, by = c("state_abb", "year_j"))
dr_cor <- readRDS(
    here::here("data", "fentanyl_exposure_delta_rate_correlations.RDS")
) |>
    dplyr::filter(threshold == PRIMARY_THRESHOLD)

msr_all <- readRDS(here::here("data", "ecological_correlations_msr_adjusted.RDS"))

p_dr <- plot_fent_exposure(
    dr_df, msr_all,
    y_var = "delta_rate",
    y_label = "Year-over-year change in\ndrug-related mortality rate (per 100,000)"
)
save_fig(p_dr, FIG_NAME)

## Correlation summary table ----
all_dr_cor <- readRDS(
    here::here("data", "fentanyl_exposure_delta_rate_correlations.RDS")
)

summary_tbl <- all_dr_cor |>
    dplyr::transmute(
        threshold, period_label, fentanyl_involved,
        n_states,
        w_rho = w_spearman_rho, w_p = spearman_pval
    )

saveRDS(summary_tbl,
    here::here("data", "fentanyl_exposure_correlation_summary.RDS"),
    compress = "xz"
)
readr::write_csv(
    summary_tbl,
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

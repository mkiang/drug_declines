## 18_efig03_composition_sensitivity.R ----
##
## Sensitivity analysis: compare mortality-only decomposition (primary)
## with composition + mortality combined (total observed change).
## Panel A: race-specific + total population (2*3 grid).
## Panel B: national fentanyl vs non-fentanyl (1*3).
##
## Inputs:
##   - data_private/age_standardized_rates.RDS
##   - data/decomposition_summary.RDS
##   - temp_output/decomposition_sims/national_rate/**/*.parquet
##   - temp_output/decomposition_sims/race_specific/**/*.parquet
##   - code/utils.R
##   - code/mk_nytimes.R
##
## Outputs:
##   - data/decomposition_summary_combined.RDS
##   - plots/efig03_composition_sensitivity.pdf
##   - plots/efig03_composition_sensitivity.jpg
##   - output/efig03_composition_sensitivity.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)
library(patchwork)
source(here::here("code", "utils.R"))
source(here::here("code", "mk_nytimes.R"))

## Constants ----
DECLINE_YEARS <- c(2018, 2023, 2024)

FIG_WIDTH <- 12
FIG_HEIGHT <- 10
FIG_SCALE <- 0.7
FIG_NAME <- "efig03_composition_sensitivity"

RACE_LABELS_FULL <- c(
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

FENT_LEVELS <- c("Fentanyl-involved", "Non-fentanyl", "Unspecified")

SOURCE_LEVELS <- c(
    "Composition +\nmortality",
    "Mortality only\n(primary result)"
)

SOURCE_COLORS <- c(
    "Composition +\nmortality" = "#E69F00",
    "Mortality only\n(primary result)" = "black"
)

SOURCE_ALPHAS <- c(
    "Composition +\nmortality" = 1,
    "Mortality only\n(primary result)" = 0.6
)

## Data ----
temp_x <- readRDS(
    here::here("data_private", "age_standardized_rates.RDS")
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

## Load primary (mortality-only) results ----
primary <- readRDS(here::here("data", "decomposition_summary.RDS"))

## National rate: fentanyl vs non-fentanyl ----
SQL_NATIONAL <- sprintf(
    "read_parquet('%s')",
    here::here(
        "temp_output", "decomposition_sims",
        "national_rate", "**/*.parquet"
    )
)

con_national <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
decomp_sims_national <- dplyr::tbl(con_national, SQL_NATIONAL)

fent_nonfent_combined <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_national |>
            dplyr::filter(year_j == yr) |>
            dplyr::left_join(
                age_std_df |>
                    dplyr::select(
                        death_type,
                        fentanyl_involved,
                        fentanyl_involved_cat
                    ) |>
                    dplyr::distinct(),
                by = "death_type",
                copy = TRUE
            ) |>
            dplyr::group_by(fentanyl_involved, fentanyl_involved_cat) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

national_total_combined <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_national |>
            dplyr::filter(year_j == yr) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

duckdb::dbDisconnect(con_national, shutdown = TRUE)


## Race-specific: total by race and race x fentanyl ----
SQL_RACE <- sprintf(
    "read_parquet('%s')",
    here::here(
        "temp_output", "decomposition_sims",
        "race_specific", "**/*.parquet"
    )
)

con_race <- duckdb::dbConnect(duckdb::duckdb(), read_only = TRUE)
decomp_sims_race <- dplyr::tbl(con_race, SQL_RACE)

race_total_combined <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::group_by(race_eth) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

race_fent_combined <- dplyr::bind_rows(
    purrr::map(DECLINE_YEARS, \(yr) {
        decomp_sims_race |>
            dplyr::filter(year_j == yr) |>
            dplyr::left_join(
                age_std_df |>
                    dplyr::select(
                        death_type,
                        fentanyl_involved,
                        fentanyl_involved_cat
                    ) |>
                    dplyr::distinct(),
                by = "death_type",
                copy = TRUE
            ) |>
            dplyr::group_by(race_eth, fentanyl_involved) |>
            summarize_simulated_contributions() |>
            dplyr::collect() |>
            dplyr::mutate(year_j = yr)
    })
) |>
    add_significance()

duckdb::dbDisconnect(con_race, shutdown = TRUE)


## Save combined summaries ----
fs::dir_create(here::here("data"))
saveRDS(
    list(
        fent_nonfent = fent_nonfent_combined,
        national_total = national_total_combined,
        race_total = race_total_combined,
        race_fent = race_fent_combined
    ),
    here::here("data", "decomposition_summary_combined.RDS"),
    compress = "xz"
)

## Panel A: Race-specific + total population ----
primary_race <- dplyr::bind_rows(
    primary$national_total |>
        dplyr::mutate(race_label = "Total population"),
    primary$race_total |>
        dplyr::filter(race_eth %in% names(RACE_LABELS_FULL)) |>
        dplyr::mutate(race_label = RACE_LABELS_FULL[race_eth])
) |>
    dplyr::mutate(source = "Mortality only\n(primary result)")

combined_race <- dplyr::bind_rows(
    national_total_combined |>
        dplyr::mutate(race_label = "Total population"),
    race_total_combined |>
        dplyr::filter(race_eth %in% names(RACE_LABELS_FULL)) |>
        dplyr::mutate(race_label = RACE_LABELS_FULL[race_eth])
) |>
    dplyr::mutate(source = "Composition +\nmortality")

plot_race_df <- dplyr::bind_rows(primary_race, combined_race) |>
    dplyr::mutate(
        race_label = factor(race_label, levels = FACET_LEVELS),
        period = factor(
            year_j,
            levels = c(2018, 2023, 2024),
            labels = c("2017-\n2018", "2022-\n2023", "2023-\n2024")
        ),
        source = factor(source, levels = SOURCE_LEVELS)
    )

panel_a <- ggplot2::ggplot(
    plot_race_df,
    ggplot2::aes(
        x = contribution,
        y = forcats::fct_rev(period),
        xmin = contribution_lower,
        xmax = contribution_upper,
        color = source,
        alpha = source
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
        position = ggplot2::position_dodge(width = 0.7)
    ) +
    ggplot2::geom_point(
        size = 3,
        position = ggplot2::position_dodge(width = 0.7)
    ) +
    ggplot2::facet_wrap(~race_label, nrow = 2, ncol = 3) +
    ggplot2::scale_color_manual(NULL, values = SOURCE_COLORS) +
    ggplot2::scale_alpha_manual(NULL, values = SOURCE_ALPHAS) +
    ggplot2::scale_x_continuous(expand = ggplot2::expansion(mult = 0.02)) +
    ggplot2::scale_y_discrete(NULL, expand = ggplot2::expansion(mult = 0.25)) +
    mk_nytimes(
        panel.grid.major.y = ggplot2::element_blank()
    ) +
    ggplot2::guides(
        color = ggplot2::guide_legend(
            override.aes = list(alpha = c(1, 0.6), size = 3)
        ),
        alpha = "none"
    ) +
    ggplot2::theme(
        axis.title.x = ggplot2::element_blank(),
        axis.text.y = ggplot2::element_text(hjust = 0)
    )

## Panel B: National fentanyl vs non-fentanyl ----
primary_fent <- primary$fent_nonfent |>
    dplyr::mutate(source = "Mortality only\n(primary result)")

combined_fent <- fent_nonfent_combined |>
    dplyr::mutate(source = "Composition +\nmortality")

plot_fent_df <- dplyr::bind_rows(primary_fent, combined_fent) |>
    dplyr::mutate(
        substance = factor(fentanyl_involved_cat, levels = FENT_LEVELS),
        period = factor(
            year_j,
            levels = c(2018, 2023, 2024),
            labels = c("2017-\n2018", "2022-\n2023", "2023-\n2024")
        ),
        source = factor(source, levels = SOURCE_LEVELS)
    )

panel_b <- ggplot2::ggplot(
    plot_fent_df,
    ggplot2::aes(
        x = contribution,
        y = forcats::fct_rev(period),
        xmin = contribution_lower,
        xmax = contribution_upper,
        color = source,
        alpha = source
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
        position = ggplot2::position_dodge(width = 0.7)
    ) +
    ggplot2::geom_point(
        size = 3,
        position = ggplot2::position_dodge(width = 0.7)
    ) +
    ggplot2::facet_wrap(~substance, nrow = 1, ncol = 3) +
    ggplot2::scale_color_manual(NULL, values = SOURCE_COLORS) +
    ggplot2::scale_alpha_manual(NULL, values = SOURCE_ALPHAS) +
    ggplot2::scale_x_continuous(
        "Contribution to year-over-year change in population-specific mortality rate\n(per 100,000)",
        expand = ggplot2::expansion(mult = 0.02)
    ) +
    ggplot2::scale_y_discrete(NULL, expand = ggplot2::expansion(mult = 0.25)) +
    mk_nytimes(
        panel.grid.major.y = ggplot2::element_blank()
    ) +
    ggplot2::guides(
        color = ggplot2::guide_legend(
            override.aes = list(alpha = c(1, 0.6), size = 3)
        ),
        alpha = "none"
    ) +
    ggplot2::theme(
        axis.text.y = ggplot2::element_text(hjust = 0)
    )

## Combine panels ----
combined_fig <- panel_a / panel_b +
    patchwork::plot_layout(heights = c(2, 1), guides = "collect") +
    patchwork::plot_annotation(tag_levels = "A") &
    ggplot2::theme(legend.position = "bottom")

## Save ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))

ggplot2::ggsave(
    here::here("plots", sprintf("%s.pdf", FIG_NAME)),
    combined_fig,
    width = FIG_WIDTH, 
    height = FIG_HEIGHT,
    scale = FIG_SCALE,
    device = grDevices::quartz, 
    type = "pdf"
)
ggplot2::ggsave(
    here::here("plots", sprintf("%s.jpg", FIG_NAME)),
    combined_fig,
    width = FIG_WIDTH, 
    height = FIG_HEIGHT, 
    scale = FIG_SCALE, 
    dpi = 600
)

csv_data <- dplyr::bind_rows(
    plot_race_df |>
        dplyr::transmute(
            panel = "A", 
            facet = as.character(race_label),
            source, 
            period,
            contribution, 
            contribution_lower, 
            contribution_upper
        ),
    plot_fent_df |>
        dplyr::transmute(
            panel = "B", 
            facet = as.character(substance),
            source, 
            period,
            contribution,
            contribution_lower,
            contribution_upper
        )
)
readr::write_csv(
    csv_data,
    here::here("output", sprintf("%s.csv", FIG_NAME))
)

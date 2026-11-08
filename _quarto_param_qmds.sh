#!/bin/bash
## _quarto_param_qmds.sh
##
## Renders the parameterized QMDs (substance detail and state contributions)
## with all three period variants. Invoked *automatically* by `quarto render`
## as a pre-render hook per _quarto.yml.

set -e

cd qmds

## Substance detail: eTables 12 (2017-2018), 13 (2022-2023), 14 (2023-2024)
quarto render 12_etable12_to_14_substance_detail.qmd \
  -P year_j:2018 -P etable_num:12 \
  -o 12_etable12_substance_detail_2018.html

quarto render 12_etable12_to_14_substance_detail.qmd \
  -P year_j:2023 -P etable_num:13 \
  -o 12_etable13_substance_detail_2023.html

quarto render 12_etable12_to_14_substance_detail.qmd \
  -P year_j:2024 -P etable_num:14 \
  -o 12_etable14_substance_detail_2024.html

## State contributions: eTables 15 (2017-2018), 16 (2022-2023), 17 (2023-2024)
quarto render 13_etable15_to_17_state_contributions.qmd \
  -P year_j:2018 -P etable_num:15 \
  -o 13_etable15_state_contributions_2018.html

quarto render 13_etable15_to_17_state_contributions.qmd \
  -P year_j:2023 -P etable_num:16 \
  -o 13_etable16_state_contributions_2023.html

quarto render 13_etable15_to_17_state_contributions.qmd \
  -P year_j:2024 -P etable_num:17 \
  -o 13_etable17_state_contributions_2024.html

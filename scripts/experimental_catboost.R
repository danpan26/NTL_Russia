# Experimental CatBoost workspace.
#
# This script is intentionally outside the stable report pipeline. The main
# report should use prepared outputs from scripts/run_data_checks.R and the
# model scripts, while CatBoost remains an appendix/experimental branch.
#
# Before using this script, install CatBoost explicitly in the local R
# environment. Do not install packages from inside MS.qmd.

source("R/00_packages.R", encoding = "UTF-8")

require_packages(setdiff(core_packages(), c("catboost")))
ensure_output_dirs()

if (!requireNamespace("catboost", quietly = TRUE)) {
  stop(
    "Package 'catboost' is not installed. Install it manually before running this experimental script.",
    call. = FALSE
  )
}

month_model_ivbo <- readr::read_csv("outputs/data/month_model_ivbo.csv", show_col_types = FALSE)

message("Experimental CatBoost workspace loaded. Add ML experiments here after the baseline models are stable.")

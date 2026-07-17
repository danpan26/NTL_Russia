# NTL Russia Pipeline

This project studies whether VIIRS nighttime lights can be used as a proxy for regional economic activity in Russia.

## Structure

- `MS.qmd` is the research report and presentation layer.
- `R/00_packages.R` bootstraps packages, modules, and output folders.
- `R/01_load_econ.R` loads and reshapes economic Excel data, sector structure, economy-level controls, and optional region coordinates.
- `R/02_load_ntl.R` loads yearly and monthly VIIRS CSV data.
- `R/06_monthly_ntl_processing.R` builds monthly NTL variants: percentile masking, PCHIP interpolation, YoY, and winsorized regressors.
- `R/03_build_panels.R` builds yearly/monthly panels and data checks.
- `R/04_models.R` contains reusable ANOVA and panel model helpers.
- `R/05_forecast.R` contains rolling forecast helpers with region-safe lags.
- `data_dictionary/region_crosswalk.csv` is the single source of truth for manual region name matching.
- `outputs/` is reserved for generated data, figures, tables, and checks.

## Recommended Workflow

1. Load packages and modules through `source("R/00_packages.R")`, `require_packages()`, and `source_pipeline_modules()`.
2. Run `scripts/run_data_checks.R` after R/Quarto are available to validate row counts, keys, and missingness.
3. Run `scripts/run_baseline_models.R` to estimate the first NTL-only baseline models on strict model-ready panels.
4. Run `scripts/run_monthly_ntl_sensitivity.R` to compare monthly IVBO coefficients across raw, percentile-masked, and winsorized NTL variants.
5. Run `scripts/run_monthly_controlled_models.R` to compare monthly IVBO specifications with sector, economy-level, coverage, seasonal, and fixed-effect controls.
6. Run `scripts/run_diagnostics.R` to export internal diagnostic tables and figures for NTL distributions, raw vs masked NTL, variance, positive values, and monthly YoY distributions.
7. Run `scripts/run_yearly_panel_models.R` to reproduce yearly ANOVA and pooling/FE/RE panel specifications for `real_vrp`, `vrp_per_capita`, and yearly `ivbo`.
8. Keep raw source data in `Monthly_Data/`, `Yearly_Data/`, and the Excel workbooks.
9. Write generated artifacts only under `outputs/`.

## Current Notes

- The original report body is intentionally preserved in the first refactor iteration.
- CatBoost remains experimental and is not part of the stable pipeline yet.
- Use `C:\Program Files\R\R-4.3.2\bin\x64\Rscript.exe` for the current verified command-line R environment.
- The report now distinguishes broad staging panels from strict model-ready panels.
- The primary monthly IVBO model-ready panel currently uses `sum_1pct_yoy_w_10` as `ntl_value`; `month_model_ivbo_raw_yoy.csv` preserves the raw YoY alternative.
- The monthly model-ready panel includes sector shares, dominant sector, 2019 economy-level quartiles, season, and coordinate columns. Coordinates depend on GADM availability through `geodata`; if GADM cannot be reached, `lat`/`lon` remain empty while the rest of the pipeline still runs.
- Yearly `ivbo` is treated as an already-relative index; the pipeline does not calculate `ivbo_yoy` or a `log_index` specification for `ivbo`.

# NTL Russia Pipeline DAG

Эта схема показывает фактический порядок зависимостей между входными файлами, R-модулями, скриптами и итоговыми outputs.

```mermaid
flowchart TD
  %% Inputs
  subgraph raw["Raw input data"]
    excel_year["Econ&EnergyData_Year.xlsx"]
    excel_month["Econ_Data.xlsx"]
    yearly_csv["Yearly_Data/*.csv"]
    monthly_csv["Monthly_Data/*.csv"]
    crosswalk["data_dictionary/region_crosswalk.csv"]
  end

  %% R modules
  subgraph modules["Reusable R modules"]
    packages["R/00_packages.R"]
    econ_loader["R/01_load_econ.R"]
    ntl_loader["R/02_load_ntl.R"]
    monthly_ntl["R/06_monthly_ntl_processing.R"]
    panels["R/03_build_panels.R"]
    models["R/04_models.R"]
    forecast["R/05_forecast.R"]
  end

  packages --> econ_loader
  packages --> ntl_loader
  packages --> monthly_ntl
  packages --> panels
  packages --> models
  packages --> forecast

  %% Data checks and model-ready panels
  subgraph data_checks["scripts/run_data_checks.R"]
    run_checks["Build staging panels, model-ready panels, checks"]
  end

  excel_year --> run_checks
  excel_month --> run_checks
  yearly_csv --> run_checks
  monthly_csv --> run_checks
  crosswalk --> run_checks
  econ_loader --> run_checks
  ntl_loader --> run_checks
  monthly_ntl --> run_checks
  panels --> run_checks

  run_checks --> csv_counts["outputs/checks/csv_row_counts.csv"]
  run_checks --> key_checks["outputs/checks/model_key_uniqueness.csv"]
  run_checks --> dup_profile["outputs/checks/staging_duplicate_profile.csv"]
  run_checks --> missing_year["outputs/checks/year_missing_share.csv"]
  run_checks --> missing_month["outputs/checks/month_missing_share.csv"]
  run_checks --> masking_checks["outputs/checks/monthly_ntl_masking.csv"]

  run_checks --> year_real["outputs/data/year_model_real_vrp.csv"]
  run_checks --> year_vrp_pc["outputs/data/year_model_vrp_per_capita.csv"]
  run_checks --> year_cons["outputs/data/year_model_cons_electro.csv"]
  run_checks --> year_ivbo["outputs/data/year_model_ivbo.csv"]
  run_checks --> month_staging["outputs/data/month_panel_staging.csv"]
  run_checks --> month_ivbo_raw["outputs/data/month_model_ivbo_raw_yoy.csv"]
  run_checks --> month_ivbo["outputs/data/month_model_ivbo.csv"]
  run_checks --> month_ivbo_1pct["outputs/data/month_model_ivbo_1pct_w10.csv"]

  %% Diagnostics
  subgraph diagnostics["scripts/run_diagnostics.R"]
    run_diag["Build internal diagnostic tables and figures"]
  end

  year_real --> run_diag
  year_vrp_pc --> run_diag
  year_ivbo --> run_diag
  month_ivbo --> run_diag
  month_staging --> run_diag
  masking_checks --> run_diag

  run_diag --> year_ntl_summary["outputs/checks/year_ntl_distribution_summary.csv"]
  run_diag --> month_ntl_summary["outputs/checks/month_ntl_distribution_summary.csv"]
  run_diag --> positive_ntl["outputs/checks/positive_ntl_summary.csv"]
  run_diag --> variance_summary["outputs/checks/month_ntl_variance_comparison.csv"]
  run_diag --> raw_stable_summary["outputs/checks/raw_vs_stable_ntl_summary.csv"]
  run_diag --> yoy_summary["outputs/checks/monthly_yoy_distribution_summary.csv"]
  run_diag --> fig_year_ntl["outputs/figures/yearly_ntl_sum_distribution.png"]
  run_diag --> fig_raw_stable["outputs/figures/monthly_raw_vs_stable_ntl.png"]
  run_diag --> fig_variance["outputs/figures/monthly_ntl_variance_comparison.png"]
  run_diag --> fig_yoy["outputs/figures/monthly_yoy_distributions.png"]

  %% Baseline models
  subgraph baseline["scripts/run_baseline_models.R"]
    run_baseline["Estimate first NTL-only baseline models"]
  end

  year_real --> run_baseline
  year_vrp_pc --> run_baseline
  year_cons --> run_baseline
  month_ivbo --> run_baseline
  models --> run_baseline

  run_baseline --> baseline_coef["outputs/tables/baseline_model_coefficients.csv"]
  run_baseline --> baseline_fit["outputs/tables/baseline_model_fit.csv"]
  run_baseline --> baseline_anova["outputs/tables/baseline_anova.csv"]

  %% Monthly sensitivity
  subgraph monthly_sens["scripts/run_monthly_ntl_sensitivity.R"]
    run_month_sens["Compare monthly IVBO coefficients across NTL variants"]
  end

  month_ivbo --> run_month_sens
  models --> run_month_sens
  run_month_sens --> monthly_sensitivity["outputs/tables/monthly_ntl_sensitivity.csv"]

  %% Monthly controlled models
  subgraph monthly_ctrl["scripts/run_monthly_controlled_models.R"]
    run_month_ctrl["Estimate monthly IVBO controlled specifications"]
  end

  month_ivbo --> run_month_ctrl
  models --> run_month_ctrl
  run_month_ctrl --> monthly_controlled["outputs/tables/monthly_controlled_models.csv"]

  %% Yearly panel models
  subgraph yearly_models["scripts/run_yearly_panel_models.R"]
    run_yearly["Estimate yearly ANOVA and pooling/FE/RE panel models"]
  end

  year_real --> run_yearly
  year_vrp_pc --> run_yearly
  year_ivbo --> run_yearly
  models --> run_yearly

  run_yearly --> yearly_coef["outputs/tables/yearly_panel_coefficients.csv"]
  run_yearly --> yearly_diag["outputs/tables/yearly_panel_diagnostics.csv"]
  run_yearly --> yearly_pref["outputs/tables/yearly_panel_preferred_models.csv"]
  run_yearly --> yearly_anova["outputs/tables/yearly_anova.csv"]

  %% Visual schema
  subgraph schema["scripts/render_pipeline_schema.py"]
    render_schema["Render conceptual pipeline schema"]
  end

  render_schema --> fig_schema["outputs/figures/pipeline_schema.png"]

  %% Report
  subgraph report["MS.qmd"]
    ms_report["Load outputs, show tables/figures, interpret results"]
  end

  csv_counts --> ms_report
  key_checks --> ms_report
  dup_profile --> ms_report
  missing_year --> ms_report
  missing_month --> ms_report
  masking_checks --> ms_report
  year_ntl_summary --> ms_report
  month_ntl_summary --> ms_report
  positive_ntl --> ms_report
  variance_summary --> ms_report
  raw_stable_summary --> ms_report
  yoy_summary --> ms_report
  fig_year_ntl --> ms_report
  fig_raw_stable --> ms_report
  fig_variance --> ms_report
  fig_yoy --> ms_report
  fig_schema --> ms_report
  monthly_sensitivity --> ms_report
  monthly_controlled --> ms_report
  yearly_coef --> ms_report
  yearly_diag --> ms_report
  yearly_pref --> ms_report
  yearly_anova --> ms_report

  %% Experimental branch
  subgraph experimental["Experimental / outside stable DAG"]
    catboost["scripts/experimental_catboost.R"]
  end

  month_ivbo --> catboost
```

## Execution Order

1. `scripts/run_data_checks.R`
2. `scripts/run_diagnostics.R`
3. `scripts/run_baseline_models.R`
4. `scripts/run_monthly_ntl_sensitivity.R`
5. `scripts/run_monthly_controlled_models.R`
6. `scripts/run_yearly_panel_models.R`
7. `scripts/render_pipeline_schema.py`, when the conceptual PNG schema needs to be refreshed
8. `MS.qmd`

## Notes

- `MS.qmd` should not perform ETL or estimate models. It reads existing files from `outputs/`.
- `scripts/experimental_catboost.R` is intentionally outside the stable DAG.
- `r-library/` is local environment state and should not be committed.

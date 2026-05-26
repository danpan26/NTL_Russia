# NTL Russia Pipeline Schema

```mermaid
flowchart TD
    A["Raw data"] --> A1["Excel: Econ&EnergyData_Year.xlsx"]
    A --> A2["Excel: Econ_Data.xlsx"]
    A --> A3["CSV: Yearly_Data/*.csv"]
    A --> A4["CSV: Monthly_Data/*.csv"]

    A1 --> B1["load_econ_year()"]
    A2 --> B2["load_econ_month()"]
    A3 --> B3["load_ntl_year()"]
    A4 --> B4["load_ntl_month()"]

    D["data_dictionary/region_crosswalk.csv"] --> C1["apply_crosswalk()"]

    B1 --> C1
    B2 --> C1
    B3 --> C2["NTL normalization + YoY"]
    B4 --> C3["Monthly NTL processing: percentile masking + PCHIP + YoY + winsor"]

    C1 --> E1["year_panel_staging"]
    C2 --> E1
    C1 --> E2["month_panel_staging"]
    C3 --> E2

    E1 --> F1["staging checks"]
    E2 --> F1

    F1 --> G1["outputs/checks/staging_duplicate_profile.csv"]
    F1 --> G2["outputs/checks/missing_share.csv"]
    F1 --> G3["outputs/checks/csv_row_counts.csv"]

    E1 --> H1["prepare_year_model_panel(target)"]
    E2 --> H2["prepare_month_model_panel(target)"]

    H1 --> I1["year_model_real_vrp.csv"]
    H1 --> I2["year_model_vrp_per_capita.csv"]
    H1 --> I3["year_model_cons_electro.csv"]
    H2 --> I4["month_model_ivbo.csv"]

    I1 --> J["model checks: unique keys"]
    I2 --> J
    I3 --> J
    I4 --> J

    J --> K["outputs/checks/model_key_uniqueness.csv"]

    I1 --> L["run_baseline_models.R"]
    I2 --> L
    I3 --> L
    I4 --> L

    L --> M1["baseline_model_coefficients.csv"]
    L --> M2["baseline_model_fit.csv"]
    L --> M3["baseline_anova.csv"]

    M1 --> N["MS.qmd report"]
    M2 --> N
    M3 --> N
    I1 --> N
    I2 --> N
    I3 --> N
    I4 --> N
```

## Logic

1. **Raw data**  
   Excel and CSV files remain unchanged source data.

2. **Load layer**  
   `load_econ_*()` and `load_ntl_*()` read and normalize source files. Monthly NTL then gets percentile-masked variants (`1%`, `3%`, `5%`), PCHIP interpolation, YoY growth, and winsorized regressors.

3. **Dictionary layer**  
   `region_crosswalk.csv` is the single source of truth for manual region matching.

4. **Staging panels**  
   `year_panel_staging` and `month_panel_staging` stay broad and flexible. Duplicates and missing values are allowed here as diagnostics.

5. **Checks**  
   Staging checks describe row counts, missingness, and duplicate profiles.

6. **Model-ready panels**  
   `prepare_*_model_panel()` creates strict tables where one region-period key equals one observation.

7. **Model layer**  
   `run_baseline_models.R` estimates baseline models only on strict model-ready panels.

8. **Report layer**  
   `MS.qmd` consumes prepared panels and result tables instead of carrying all ETL and modeling logic inline.

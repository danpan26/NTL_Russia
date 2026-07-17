source("R/00_packages.R", encoding = "UTF-8")

require_packages()
source_pipeline_modules()
ensure_output_dirs()

crosswalk <- load_region_crosswalk()
econ_year <- load_econ_year("Econ&EnergyData_Year.xlsx")
econ_month <- load_econ_month("Econ_Data.xlsx")
ntl_year <- load_ntl_year("Yearly_Data")
ntl_month_raw <- load_ntl_month("Monthly_Data")
ntl_month <- build_monthly_ntl_features(ntl_month_raw, year_from = 2021, year_to = 2025)
monthly_masking_checks <- attr(ntl_month, "masking_checks")

year_panel_staging <- build_year_panel(econ_year, ntl_year, crosswalk)
month_panel_staging <- build_month_panel(econ_month, ntl_month, crosswalk)

year_model_real_vrp <- prepare_year_model_panel(year_panel_staging, target = "real_vrp", ntl_metric = "sum")
year_model_vrp_per_capita <- prepare_year_model_panel(year_panel_staging, target = "vrp_per_capita", ntl_metric = "sum")
year_model_cons_electro <- prepare_year_model_panel(year_panel_staging, target = "cons_electro", ntl_metric = "sum")
year_model_ivbo <- prepare_year_model_panel(year_panel_staging, target = "ivbo", ntl_metric = "sum")
month_model_ivbo <- prepare_month_model_panel(month_panel_staging, target = "ivbo", ntl_metric = "sum_raw_yoy")
month_model_ivbo_1pct_w10 <- prepare_month_model_panel(month_panel_staging, target = "ivbo", ntl_metric = "sum_1pct_yoy_w_10")

csv_counts <- check_csv_row_counts("Monthly_Data", "Yearly_Data")

staging_duplicate_profile <- dplyr::bind_rows(
  summarise_duplicate_profile(year_panel_staging, c("canonical_name", "year")) |>
    dplyr::mutate(panel = "year_panel_staging", key = "canonical_name-year", .before = 1),
  summarise_duplicate_profile(month_panel_staging, c("canonical_name", "date")) |>
    dplyr::mutate(panel = "month_panel_staging", key = "canonical_name-date", .before = 1)
)

model_key_checks <- dplyr::bind_rows(
  check_unique_keys(year_model_real_vrp, c("canonical_name", "year")) |>
    dplyr::mutate(panel = "year_model_real_vrp", .before = 1),
  check_unique_keys(year_model_vrp_per_capita, c("canonical_name", "year")) |>
    dplyr::mutate(panel = "year_model_vrp_per_capita", .before = 1),
  check_unique_keys(year_model_cons_electro, c("canonical_name", "year")) |>
    dplyr::mutate(panel = "year_model_cons_electro", .before = 1),
  check_unique_keys(year_model_ivbo, c("canonical_name", "year")) |>
    dplyr::mutate(panel = "year_model_ivbo", .before = 1),
  check_unique_keys(month_model_ivbo, c("canonical_name", "date")) |>
    dplyr::mutate(panel = "month_model_ivbo_raw_yoy", .before = 1),
  check_unique_keys(month_model_ivbo_1pct_w10, c("canonical_name", "date")) |>
    dplyr::mutate(panel = "month_model_ivbo_1pct_w10", .before = 1)
)

year_missing <- check_missing_share(
  year_panel_staging,
  c("canonical_name", "real_vrp", "vrp_per_capita", "ivbo", "sum", "sum_yoy", "cf_cvg")
)
month_missing <- check_missing_share(
  month_panel_staging,
  c(
    "canonical_name",
    "ivbo",
    "sum_raw",
    "sum_1pct",
    "sum_3pct",
    "sum_5pct",
    "sum_raw_yoy",
    "sum_1pct_yoy",
    "sum_3pct_yoy",
    "sum_5pct_yoy",
    "sum_1pct_yoy_w_10",
    "cf_cvg",
    "electro_yoy",
    "sector",
    "agriculture_share",
    "industry_share",
    "service_share",
    "constructing_share",
    "economy_level",
    "economy_per_level",
    "lat",
    "lon",
    "season"
  )
)

readr::write_csv(csv_counts, "outputs/checks/csv_row_counts.csv")
readr::write_csv(staging_duplicate_profile, "outputs/checks/staging_duplicate_profile.csv")
readr::write_csv(model_key_checks, "outputs/checks/model_key_uniqueness.csv")
readr::write_csv(monthly_masking_checks, "outputs/checks/monthly_ntl_masking.csv")
readr::write_csv(year_missing, "outputs/checks/year_missing_share.csv")
readr::write_csv(month_missing, "outputs/checks/month_missing_share.csv")
readr::write_csv(year_model_real_vrp, "outputs/data/year_model_real_vrp.csv")
readr::write_csv(year_model_vrp_per_capita, "outputs/data/year_model_vrp_per_capita.csv")
readr::write_csv(year_model_cons_electro, "outputs/data/year_model_cons_electro.csv")
readr::write_csv(year_model_ivbo, "outputs/data/year_model_ivbo.csv")
readr::write_csv(month_panel_staging, "outputs/data/month_panel_staging.csv")
readr::write_csv(month_model_ivbo, "outputs/data/month_model_ivbo_raw_yoy.csv")
readr::write_csv(month_model_ivbo_1pct_w10, "outputs/data/month_model_ivbo.csv")
readr::write_csv(month_model_ivbo_1pct_w10, "outputs/data/month_model_ivbo_1pct_w10.csv")

message("Data checks written to outputs/checks/")

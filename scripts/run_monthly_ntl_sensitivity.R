source("R/00_packages.R", encoding = "UTF-8")

require_packages()
source_pipeline_modules()
ensure_output_dirs()

month_ivbo <- readr::read_csv("outputs/data/month_model_ivbo.csv", show_col_types = FALSE)

ntl_vars <- c(
  "sum_raw_yoy",
  "sum_1pct_yoy",
  "sum_3pct_yoy",
  "sum_5pct_yoy",
  "sum_raw_yoy_w_5",
  "sum_1pct_yoy_w_5",
  "sum_3pct_yoy_w_5",
  "sum_5pct_yoy_w_5",
  "sum_raw_yoy_w_10",
  "sum_1pct_yoy_w_10",
  "sum_3pct_yoy_w_10",
  "sum_5pct_yoy_w_10"
)

run_monthly_variant <- function(x_var, data) {
  model_data <- data |>
    dplyr::filter(year >= 2022) |>
    dplyr::filter(!is.na(ivbo), !is.na(.data[[x_var]])) |>
    dplyr::mutate(ntl_variant = .data[[x_var]])

  model <- fixest::feols(
    ivbo ~ ntl_variant | canonical_name + date,
    data = model_data,
    vcov = ~canonical_name
  )

  coef_table <- as.data.frame(fixest::coeftable(model))
  row <- coef_table["ntl_variant", , drop = FALSE]

  tibble::tibble(
    ntl_variable = x_var,
    estimate = row[["Estimate"]],
    std_error = row[["Std. Error"]],
    statistic = row[["t value"]],
    p_value = row[["Pr(>|t|)"]],
    nobs = model$nobs,
    r2 = fixest::fitstat(model, "r2")[[1]],
    r2_within = fixest::fitstat(model, "wr2")[[1]],
    non_missing_ntl = sum(!is.na(model_data[[x_var]])),
    mean_ntl = mean(model_data[[x_var]], na.rm = TRUE),
    sd_ntl = stats::sd(model_data[[x_var]], na.rm = TRUE)
  )
}

sensitivity_tbl <- purrr::map_dfr(ntl_vars, run_monthly_variant, data = month_ivbo) |>
  dplyr::mutate(
    mask = dplyr::case_when(
      stringr::str_detect(ntl_variable, "raw") ~ "raw",
      stringr::str_detect(ntl_variable, "1pct") ~ "1pct_mask_pchip",
      stringr::str_detect(ntl_variable, "3pct") ~ "3pct_mask_pchip",
      stringr::str_detect(ntl_variable, "5pct") ~ "5pct_mask_pchip",
      TRUE ~ "unknown"
    ),
    trim = dplyr::case_when(
      stringr::str_detect(ntl_variable, "w_5$") ~ "winsor_5pct",
      stringr::str_detect(ntl_variable, "w_10$") ~ "winsor_10pct",
      TRUE ~ "none"
    ),
    significant_10pct = p_value < 0.10,
    significant_5pct = p_value < 0.05,
    significant_1pct = p_value < 0.01
  ) |>
  dplyr::arrange(p_value)

readr::write_csv(sensitivity_tbl, "outputs/tables/monthly_ntl_sensitivity.csv")

message("Monthly NTL sensitivity written to outputs/tables/monthly_ntl_sensitivity.csv")

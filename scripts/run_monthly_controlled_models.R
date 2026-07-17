source("R/00_packages.R", encoding = "UTF-8")

require_packages()
source_pipeline_modules()
ensure_output_dirs()

month_ivbo <- readr::read_csv("outputs/data/month_model_ivbo.csv", show_col_types = FALSE)

ntl_vars <- c(
  "sum_raw_yoy_w_10",
  "sum_1pct_yoy_w_10",
  "sum_3pct_yoy_w_10",
  "sum_5pct_yoy_w_10",
  "sum_raw_yoy_w_5",
  "sum_1pct_yoy_w_5",
  "sum_3pct_yoy_w_5",
  "sum_5pct_yoy_w_5"
)

available_controls <- function(data, controls) {
  controls[vapply(controls, function(col) {
    col %in% names(data) && any(!is.na(data[[col]]))
  }, logical(1))]
}

rhs_terms <- function(base_terms, controls = character(), factor_controls = character()) {
  factor_terms <- if (length(factor_controls) > 0) {
    paste0("factor(", factor_controls, ")")
  } else {
    character()
  }

  paste(c(base_terms, controls, factor_terms), collapse = " + ")
}

build_formula <- function(dep_var, rhs, fixed_effects = NULL) {
  if (is.null(fixed_effects) || length(fixed_effects) == 0) {
    stats::as.formula(paste0(dep_var, " ~ ", rhs))
  } else {
    stats::as.formula(paste0(dep_var, " ~ ", rhs, " | ", paste(fixed_effects, collapse = " + ")))
  }
}

tidy_monthly_model <- function(model, model_name, ntl_variable, controls_included) {
  coef_table <- as.data.frame(fixest::coeftable(model))
  coef_table$term <- rownames(coef_table)
  rownames(coef_table) <- NULL
  model_nobs <- model$nobs
  model_r2 <- fixest::fitstat(model, "r2")[[1]]
  model_wr2 <- fixest::fitstat(model, "wr2")[[1]]
  controls_label <- paste(controls_included, collapse = "; ")

  row <- coef_table |>
    dplyr::filter(.data$term == "ntl_variant")

  if (nrow(row) == 0) {
    return(tibble::tibble(
      model = model_name,
      ntl_variable = ntl_variable,
      term = "ntl_variant",
      estimate = NA_real_,
      std_error = NA_real_,
      statistic = NA_real_,
      p_value = NA_real_,
      nobs = model_nobs,
      r2 = model_r2,
      r2_within = model_wr2,
      controls = controls_label
    ))
  }

  row |>
    dplyr::transmute(
      model = model_name,
      ntl_variable = ntl_variable,
      term = term,
      estimate = Estimate,
      std_error = `Std. Error`,
      statistic = `t value`,
      p_value = `Pr(>|t|)`,
      nobs = model_nobs,
      r2 = model_r2,
      r2_within = model_wr2,
      controls = controls_label
    )
}

run_controlled_variant <- function(x_var, data) {
  model_data <- data |>
    dplyr::filter(.data$year >= 2022) |>
    dplyr::filter(!is.na(.data$ivbo), !is.na(.data[[x_var]])) |>
    dplyr::mutate(
      ntl_variant = .data[[x_var]],
      sector = as.factor(.data$sector),
      economy_level = as.factor(.data$economy_level),
      economy_per_level = as.factor(.data$economy_per_level),
      season = as.factor(.data$season)
    )

  numeric_controls <- available_controls(model_data, c("cf_cvg", "lat", "lon"))
  structural_controls <- available_controls(model_data, c("sector", "economy_level", "economy_per_level"))
  seasonal_controls <- available_controls(model_data, c("season"))

  specs <- list(
    pooled_controls = list(
      rhs = rhs_terms(
        "ntl_variant",
        controls = numeric_controls,
        factor_controls = c(structural_controls, seasonal_controls)
      ),
      fixed_effects = NULL,
      controls = c(numeric_controls, paste0("factor(", c(structural_controls, seasonal_controls), ")"))
    ),
    date_fe_controls = list(
      rhs = rhs_terms(
        "ntl_variant",
        controls = numeric_controls,
        factor_controls = structural_controls
      ),
      fixed_effects = "date",
      controls = c(numeric_controls, paste0("factor(", structural_controls, ")"), "date FE")
    ),
    region_fe_season = list(
      rhs = rhs_terms(
        "ntl_variant",
        controls = numeric_controls,
        factor_controls = seasonal_controls
      ),
      fixed_effects = "canonical_name",
      controls = c(numeric_controls, paste0("factor(", seasonal_controls, ")"), "region FE")
    ),
    twoway_fe_ntl_cf = list(
      rhs = rhs_terms("ntl_variant", controls = "cf_cvg"),
      fixed_effects = c("canonical_name", "date"),
      controls = c("cf_cvg", "region FE", "date FE")
    ),
    twoway_fe_ntl_only = list(
      rhs = "ntl_variant",
      fixed_effects = c("canonical_name", "date"),
      controls = c("region FE", "date FE")
    )
  )

  purrr::imap_dfr(specs, function(spec, model_name) {
    model <- fixest::feols(
      build_formula("ivbo", spec$rhs, spec$fixed_effects),
      data = model_data,
      vcov = ~canonical_name
    )

    tidy_monthly_model(
      model = model,
      model_name = model_name,
      ntl_variable = x_var,
      controls_included = spec$controls
    )
  })
}

controlled_tbl <- purrr::map_dfr(ntl_vars, run_controlled_variant, data = month_ivbo) |>
  dplyr::mutate(
    mask = dplyr::case_when(
      stringr::str_detect(.data$ntl_variable, "raw") ~ "raw",
      stringr::str_detect(.data$ntl_variable, "1pct") ~ "1pct_mask_pchip",
      stringr::str_detect(.data$ntl_variable, "3pct") ~ "3pct_mask_pchip",
      stringr::str_detect(.data$ntl_variable, "5pct") ~ "5pct_mask_pchip",
      TRUE ~ "unknown"
    ),
    trim = dplyr::case_when(
      stringr::str_detect(.data$ntl_variable, "w_5$") ~ "winsor_5pct",
      stringr::str_detect(.data$ntl_variable, "w_10$") ~ "winsor_10pct",
      TRUE ~ "none"
    ),
    significant_10pct = .data$p_value < 0.10,
    significant_5pct = .data$p_value < 0.05,
    significant_1pct = .data$p_value < 0.01
  ) |>
  dplyr::arrange(.data$model, .data$p_value)

readr::write_csv(controlled_tbl, "outputs/tables/monthly_controlled_models.csv")

message("Monthly controlled model outputs written to outputs/tables/monthly_controlled_models.csv")

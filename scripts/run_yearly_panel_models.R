source("R/00_packages.R", encoding = "UTF-8")

require_packages()
source_pipeline_modules()
ensure_output_dirs()

year_real_vrp <- readr::read_csv("outputs/data/year_model_real_vrp.csv", show_col_types = FALSE)
year_vrp_per_capita <- readr::read_csv("outputs/data/year_model_vrp_per_capita.csv", show_col_types = FALSE)
year_ivbo <- readr::read_csv("outputs/data/year_model_ivbo.csv", show_col_types = FALSE)

safe_write_csv <- function(data, path) {
  tryCatch(
    {
      readr::write_csv(data, path)
      path
    },
    error = function(e) {
      fallback <- sub("\\.csv$", ".new.csv", path)
      warning("Could not write ", path, "; writing ", fallback, " instead. Reason: ", conditionMessage(e), call. = FALSE)
      readr::write_csv(data, fallback)
      fallback
    }
  )
}

clean_panel_data <- function(data, dep_var, x_var, log_model = FALSE) {
  out <- data |>
    dplyr::filter(!is.na(.data[[dep_var]]), !is.na(.data[[x_var]]), !is.na(.data$canonical_name), !is.na(.data$year)) |>
    dplyr::filter(!is.na(.data$cf_cvg))

  if (log_model) {
    out <- out |>
      dplyr::filter(.data[[dep_var]] > 0, .data[[x_var]] > 0) |>
      dplyr::mutate(
        dep_model = log(.data[[dep_var]]),
        ntl_model = log(.data[[x_var]])
      )
  } else {
    out <- out |>
      dplyr::mutate(
        dep_model = .data[[dep_var]],
        ntl_model = .data[[x_var]]
      )
  }

  out |>
    dplyr::arrange(.data$canonical_name, .data$year)
}

tidy_plm_coef <- function(
  model,
  model_name,
  target,
  specification,
  estimator,
  nobs,
  frequency,
  period_start,
  period_end,
  term = "ntl_model"
) {
  coef_table <- lmtest::coeftest(
    model,
    vcov. = plm::vcovHC(model, method = "arellano", type = "HC1", cluster = "group")
  )

  if (!term %in% rownames(coef_table)) {
    return(tibble::tibble(
      model = model_name,
      target = target,
      specification = specification,
      frequency = frequency,
      period_start = period_start,
      period_end = period_end,
      estimator = estimator,
      term = term,
      estimate = NA_real_,
      std_error = NA_real_,
      statistic = NA_real_,
      p_value = NA_real_,
      nobs = nobs
    ))
  }

  tibble::tibble(
    model = model_name,
    target = target,
    specification = specification,
    frequency = frequency,
    period_start = period_start,
    period_end = period_end,
    estimator = estimator,
    term = term,
    estimate = unname(coef_table[term, "Estimate"]),
    std_error = unname(coef_table[term, "Std. Error"]),
    statistic = unname(coef_table[term, "t value"]),
    p_value = unname(coef_table[term, "Pr(>|t|)"]),
    nobs = nobs
  )
}

tidy_plm_diagnostics <- function(models, model_name, target, specification, frequency, period_start, period_end) {
  f_test <- tryCatch(plm::pFtest(models$fe, models$pooling), error = identity)
  bp_test <- tryCatch(plm::plmtest(models$pooling, type = "bp"), error = identity)
  hausman_test <- tryCatch(plm::phtest(models$fe, models$re), error = identity)

  tests <- list(
    f_test_fe_vs_pooling = f_test,
    bp_test_pooling_vs_panel = bp_test,
    hausman_fe_vs_re = hausman_test
  )

  purrr::imap_dfr(tests, function(test, test_name) {
    if (inherits(test, "error")) {
      return(tibble::tibble(
        model = model_name,
        target = target,
        specification = specification,
        frequency = frequency,
        period_start = period_start,
        period_end = period_end,
        test = test_name,
        statistic = NA_real_,
        p_value = NA_real_,
        note = conditionMessage(test)
      ))
    }

    test_statistic <- unname(test$statistic)[1]
    test_p_value <- test$p.value[1]
    test_note <- test$method[1]

    tibble::tibble(
      model = model_name,
      target = target,
      specification = specification,
      frequency = frequency,
      period_start = period_start,
      period_end = period_end,
      test = test_name,
      statistic = test_statistic,
      p_value = test_p_value,
      note = test_note
    )
  })
}

run_yearly_spec <- function(data, target, dep_var, x_var, specification, log_model = FALSE) {
  model_data <- clean_panel_data(data, dep_var = dep_var, x_var = x_var, log_model = log_model)
  frequency <- "yearly"
  period_start <- min(model_data$year, na.rm = TRUE)
  period_end <- max(model_data$year, na.rm = TRUE)
  pdata <- plm::pdata.frame(model_data, index = c("canonical_name", "year"))
  formula <- dep_model ~ ntl_model + cf_cvg
  model_name <- paste(target, specification, sep = "_")

  models <- list(
    pooling = plm::plm(formula, data = pdata, model = "pooling"),
    fe = plm::plm(formula, data = pdata, model = "within", effect = "twoways"),
    re = plm::plm(formula, data = pdata, model = "random", effect = "twoways")
  )

  coefficients <- purrr::imap_dfr(models, function(model, estimator) {
    tidy_plm_coef(
      model = model,
      model_name = model_name,
      target = target,
      specification = specification,
      estimator = estimator,
      nobs = nrow(model_data),
      frequency = frequency,
      period_start = period_start,
      period_end = period_end
    )
  })

  diagnostics <- tidy_plm_diagnostics(
    models = models,
    model_name = model_name,
    target = target,
    specification = specification,
    frequency = frequency,
    period_start = period_start,
    period_end = period_end
  )

  preferred <- diagnostics |>
    dplyr::select(model, target, specification, frequency, period_start, period_end, test, p_value) |>
    tidyr::pivot_wider(names_from = test, values_from = p_value) |>
    dplyr::mutate(
      preferred_estimator = dplyr::case_when(
        !is.na(hausman_fe_vs_re) && hausman_fe_vs_re < 0.05 ~ "fe",
        !is.na(bp_test_pooling_vs_panel) && bp_test_pooling_vs_panel < 0.05 ~ "re",
        TRUE ~ "pooling"
      )
    ) |>
    dplyr::select(model, target, specification, frequency, period_start, period_end, preferred_estimator)

  list(coefficients = coefficients, diagnostics = diagnostics, preferred = preferred)
}

specs <- list(
  list(data = year_real_vrp, target = "real_vrp", dep = "real_vrp", x = "sum", specification = "log_level", log_model = TRUE),
  list(data = year_real_vrp, target = "real_vrp", dep = "real_vrp_yoy", x = "sum_yoy", specification = "growth", log_model = FALSE),
  list(data = year_vrp_per_capita, target = "vrp_per_capita", dep = "vrp_per_capita", x = "sum", specification = "log_level", log_model = TRUE),
  list(data = year_vrp_per_capita, target = "vrp_per_capita", dep = "vrp_per_capita_yoy", x = "sum_yoy", specification = "growth", log_model = FALSE),
  list(data = year_ivbo, target = "ivbo", dep = "ivbo", x = "sum_yoy", specification = "index_vs_ntl_yoy", log_model = FALSE)
)

results <- purrr::map(specs, function(spec) {
  run_yearly_spec(
    data = spec$data,
    target = spec$target,
    dep_var = spec$dep,
    x_var = spec$x,
    specification = spec$specification,
    log_model = spec$log_model
  )
})

coef_tbl <- purrr::map_dfr(results, "coefficients")
diagnostics_tbl <- purrr::map_dfr(results, "diagnostics")
preferred_tbl <- purrr::map_dfr(results, "preferred") |>
  dplyr::left_join(
    coef_tbl |>
      dplyr::select(model, estimator, estimate, std_error, p_value, nobs),
    by = c("model", "preferred_estimator" = "estimator")
  )

anova_tbl <- dplyr::bind_rows(
  get_anova_pvals(year_real_vrp, dep_var = "real_vrp", x_var = "ntl_value", year_from = 2017, year_to = 2022, transform = log) |>
    dplyr::mutate(target = "real_vrp", specification = "log_level", .before = 1),
  get_anova_pvals(year_real_vrp, dep_var = "real_vrp_yoy", x_var = "sum_yoy", year_from = 2017, year_to = 2022) |>
    dplyr::mutate(target = "real_vrp", specification = "growth", .before = 1),
  get_anova_pvals(year_vrp_per_capita, dep_var = "vrp_per_capita", x_var = "ntl_value", year_from = 2017, year_to = 2022, transform = log) |>
    dplyr::mutate(target = "vrp_per_capita", specification = "log_level", .before = 1),
  get_anova_pvals(year_vrp_per_capita, dep_var = "vrp_per_capita_yoy", x_var = "sum_yoy", year_from = 2017, year_to = 2022) |>
    dplyr::mutate(target = "vrp_per_capita", specification = "growth", .before = 1),
  get_anova_pvals(year_ivbo, dep_var = "ivbo", x_var = "sum_yoy", year_from = 2015, year_to = 2023) |>
    dplyr::mutate(target = "ivbo", specification = "index_vs_ntl_yoy", .before = 1)
)

safe_write_csv(coef_tbl, "outputs/tables/yearly_panel_coefficients.csv")
safe_write_csv(diagnostics_tbl, "outputs/tables/yearly_panel_diagnostics.csv")
safe_write_csv(anova_tbl, "outputs/tables/yearly_anova.csv")
safe_write_csv(preferred_tbl, "outputs/tables/yearly_panel_preferred_models.csv")

message("Yearly panel model outputs written to outputs/tables/")

# Reusable model helpers for ANOVA and panel regressions.

get_anova_pvals <- function(data, dep_var, x_var, year_from, year_to, transform = identity) {
  df <- data |>
    dplyr::filter(year >= year_from, year <= year_to)

  dep_expr <- if (identical(transform, log)) paste0("log(", dep_var, ")") else dep_var
  x_expr <- if (identical(transform, log)) paste0("log(", x_var, ")") else x_var

  f_pool <- stats::as.formula(paste0(dep_expr, " ~ ", x_expr))
  f_year_fe <- stats::as.formula(paste0(dep_expr, " ~ ", x_expr, " + factor(year)"))
  f_slopes <- stats::as.formula(paste0(dep_expr, " ~ ", x_expr, " * factor(year)"))

  m_pool <- stats::lm(f_pool, data = df)
  m_year_fe <- stats::lm(f_year_fe, data = df)
  m_slopes <- stats::lm(f_slopes, data = df)

  tibble::tibble(
    comparison = c("Pool vs Year FE", "Year FE vs Slopes"),
    p_value = c(
      stats::anova(m_pool, m_year_fe)$`Pr(>F)`[2],
      stats::anova(m_year_fe, m_slopes)$`Pr(>F)`[2]
    )
  )
}

run_panel_specs <- function(data, dep_var, x_var, index, controls = c("cf_cvg", "lat"), factor_vars = c("sector"), log_model = FALSE) {
  pdata <- plm::pdata.frame(data, index = index)

  y <- if (log_model) paste0("log(", dep_var, ")") else dep_var
  x <- if (log_model) paste0("log(", x_var, ")") else x_var
  control_terms <- controls[controls %in% names(data)]
  factor_terms <- factor_vars[factor_vars %in% names(data)]

  rhs_pool_re <- c(x, control_terms, paste0("factor(", factor_terms, ")"))
  rhs_fe <- c(x, "factor(year)"[("year" %in% names(data))])

  f_pool <- stats::as.formula(paste0(y, " ~ ", paste(rhs_pool_re, collapse = " + ")))
  f_fe <- stats::as.formula(paste0(y, " ~ ", paste(rhs_fe, collapse = " + ")))
  f_re <- f_pool

  models <- list(
    pooling = plm::plm(f_pool, data = pdata, model = "pooling"),
    fe = plm::plm(f_fe, data = pdata, model = "within", effect = "twoways"),
    re = plm::plm(f_re, data = pdata, model = "random", effect = "twoways")
  )

  diagnostics <- list(
    f_test = plm::pFtest(models$fe, models$pooling),
    bp_test = plm::plmtest(models$pooling, type = "bp"),
    hausman_test = plm::phtest(models$fe, models$re)
  )

  list(
    pdata = pdata,
    formulas = list(pooling = f_pool, fe = f_fe, re = f_re),
    models = models,
    diagnostics = diagnostics
  )
}

extract_panel_coef <- function(model, term_name, robust = TRUE) {
  coef_mat <- summary(model)$coefficients

  if (!term_name %in% rownames(coef_mat)) {
    stop("Term not found in model coefficients: ", term_name, call. = FALSE)
  }

  out <- tibble::tibble(
    term = term_name,
    estimate = unname(coef_mat[term_name, "Estimate"]),
    std_error = unname(coef_mat[term_name, "Std. Error"])
  )

  if (robust) {
    vcov_rob <- plm::vcovHC(model, method = "arellano", type = "HC1", cluster = "group")
    rob_mat <- lmtest::coeftest(model, vcov. = vcov_rob)
    out$robust_std_error <- unname(rob_mat[term_name, "Std. Error"])
  }

  out
}

run_fixest_fe <- function(data, dep_var, x_var, unit = "canonical_name", time = "year", cluster = unit) {
  required <- c(dep_var, x_var, unit, time)
  missing <- setdiff(required, names(data))
  if (length(missing) > 0) {
    stop("Missing model columns: ", paste(missing, collapse = ", "), call. = FALSE)
  }

  formula <- stats::as.formula(
    paste0(dep_var, " ~ ", x_var, " | ", unit, " + ", time)
  )

  fixest::feols(
    formula,
    data = data,
    vcov = stats::as.formula(paste0("~", cluster))
  )
}

tidy_fixest_main_coef <- function(model, model_name, term_name) {
  coef_table <- as.data.frame(fixest::coeftable(model))
  coef_table$term <- rownames(coef_table)
  rownames(coef_table) <- NULL
  n_obs <- model$nobs
  within_r2 <- fixest::fitstat(model, "wr2")[[1]]

  coef_table |>
    dplyr::filter(term == term_name) |>
    dplyr::transmute(
      model = model_name,
      term = term,
      estimate = Estimate,
      std_error = `Std. Error`,
      statistic = `t value`,
      p_value = `Pr(>|t|)`,
      nobs = n_obs,
      r2_within = within_r2
    )
}

model_fit_row <- function(model, model_name) {
  n_obs <- model$nobs
  r2 <- fixest::fitstat(model, "r2")[[1]]
  within_r2 <- fixest::fitstat(model, "wr2")[[1]]

  tibble::tibble(
    model = model_name,
    nobs = n_obs,
    r2 = r2,
    r2_within = within_r2
  )
}

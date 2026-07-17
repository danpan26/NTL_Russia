source("R/00_packages.R", encoding = "UTF-8")

require_packages()
source_pipeline_modules()
ensure_output_dirs()

year_real_vrp <- readr::read_csv("outputs/data/year_model_real_vrp.csv", show_col_types = FALSE)
year_vrp_per_capita <- readr::read_csv("outputs/data/year_model_vrp_per_capita.csv", show_col_types = FALSE)
year_cons_electro <- readr::read_csv("outputs/data/year_model_cons_electro.csv", show_col_types = FALSE)
month_ivbo <- readr::read_csv("outputs/data/month_model_ivbo.csv", show_col_types = FALSE)

positive_model_data <- function(data, dep_var, x_var = "ntl_value") {
  data |>
    dplyr::filter(!is.na(.data[[dep_var]]), !is.na(.data[[x_var]])) |>
    dplyr::filter(.data[[dep_var]] > 0, .data[[x_var]] > 0) |>
    dplyr::mutate(
      log_dep = log(.data[[dep_var]]),
      log_ntl = log(.data[[x_var]])
    )
}

growth_model_data <- function(data, dep_var, x_var = "sum_yoy") {
  data |>
    dplyr::filter(!is.na(.data[[dep_var]]), !is.na(.data[[x_var]])) |>
    dplyr::mutate(
      dep_growth = .data[[dep_var]],
      ntl_growth = .data[[x_var]]
    )
}

monthly_model_data <- function(data, dep_var = "ivbo", x_var = "ntl_value") {
  data |>
    dplyr::filter(year >= 2022) |>
    dplyr::filter(!is.na(.data[[dep_var]]), !is.na(.data[[x_var]])) |>
    dplyr::mutate(
      dep_level = .data[[dep_var]],
      ntl_growth = .data[[x_var]]
    )
}

model_specs <- list(
  yearly_log_real_vrp = list(
    data = positive_model_data(year_real_vrp |> dplyr::filter(year <= 2022), "real_vrp"),
    dep = "log_dep",
    x = "log_ntl",
    unit = "canonical_name",
    time = "year",
    term = "log_ntl"
  ),
  yearly_log_vrp_per_capita = list(
    data = positive_model_data(year_vrp_per_capita |> dplyr::filter(year <= 2022), "vrp_per_capita"),
    dep = "log_dep",
    x = "log_ntl",
    unit = "canonical_name",
    time = "year",
    term = "log_ntl"
  ),
  yearly_log_cons_electro = list(
    data = positive_model_data(year_cons_electro |> dplyr::filter(year <= 2024), "cons_electro"),
    dep = "log_dep",
    x = "log_ntl",
    unit = "canonical_name",
    time = "year",
    term = "log_ntl"
  ),
  yearly_growth_real_vrp = list(
    data = growth_model_data(year_real_vrp |> dplyr::filter(year >= 2017, year <= 2022), "real_vrp_yoy"),
    dep = "dep_growth",
    x = "ntl_growth",
    unit = "canonical_name",
    time = "year",
    term = "ntl_growth"
  ),
  yearly_growth_vrp_per_capita = list(
    data = growth_model_data(year_vrp_per_capita |> dplyr::filter(year >= 2017, year <= 2022), "vrp_per_capita_yoy"),
    dep = "dep_growth",
    x = "ntl_growth",
    unit = "canonical_name",
    time = "year",
    term = "ntl_growth"
  ),
  yearly_growth_cons_electro = list(
    data = growth_model_data(year_cons_electro |> dplyr::filter(year >= 2015, year <= 2024), "cons_electro_yoy"),
    dep = "dep_growth",
    x = "ntl_growth",
    unit = "canonical_name",
    time = "year",
    term = "ntl_growth"
  ),
  monthly_ivbo = list(
    data = monthly_model_data(month_ivbo),
    dep = "dep_level",
    x = "ntl_growth",
    unit = "canonical_name",
    time = "date",
    term = "ntl_growth"
  )
)

models <- purrr::imap(model_specs, function(spec, model_name) {
  run_fixest_fe(
    data = spec$data,
    dep_var = spec$dep,
    x_var = spec$x,
    unit = spec$unit,
    time = spec$time
  )
})

coef_tbl <- purrr::imap_dfr(models, function(model, model_name) {
  tidy_fixest_main_coef(model, model_name, model_specs[[model_name]]$term)
})

fit_tbl <- purrr::imap_dfr(models, model_fit_row)

anova_tbl <- dplyr::bind_rows(
  get_anova_pvals(year_real_vrp, dep_var = "real_vrp", x_var = "ntl_value", year_from = 2017, year_to = 2022, transform = log) |>
    dplyr::mutate(model = "anova_log_real_vrp", .before = 1),
  get_anova_pvals(year_vrp_per_capita, dep_var = "vrp_per_capita", x_var = "ntl_value", year_from = 2017, year_to = 2022, transform = log) |>
    dplyr::mutate(model = "anova_log_vrp_per_capita", .before = 1),
  get_anova_pvals(year_cons_electro, dep_var = "cons_electro", x_var = "ntl_value", year_from = 2014, year_to = 2024, transform = log) |>
    dplyr::mutate(model = "anova_log_cons_electro", .before = 1),
  get_anova_pvals(year_real_vrp, dep_var = "real_vrp_yoy", x_var = "sum_yoy", year_from = 2017, year_to = 2022) |>
    dplyr::mutate(model = "anova_growth_real_vrp", .before = 1),
  get_anova_pvals(year_vrp_per_capita, dep_var = "vrp_per_capita_yoy", x_var = "sum_yoy", year_from = 2017, year_to = 2022) |>
    dplyr::mutate(model = "anova_growth_vrp_per_capita", .before = 1),
  get_anova_pvals(year_cons_electro, dep_var = "cons_electro_yoy", x_var = "sum_yoy", year_from = 2015, year_to = 2024) |>
    dplyr::mutate(model = "anova_growth_cons_electro", .before = 1)
)

readr::write_csv(coef_tbl, "outputs/tables/baseline_model_coefficients.csv")
readr::write_csv(fit_tbl, "outputs/tables/baseline_model_fit.csv")
readr::write_csv(anova_tbl, "outputs/tables/baseline_anova.csv")

message("Baseline model outputs written to outputs/tables/")

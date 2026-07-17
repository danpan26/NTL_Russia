source("R/00_packages.R", encoding = "UTF-8")

require_packages()
source_pipeline_modules()
ensure_output_dirs()

year_real_vrp <- readr::read_csv("outputs/data/year_model_real_vrp.csv", show_col_types = FALSE)
year_vrp_per_capita <- readr::read_csv("outputs/data/year_model_vrp_per_capita.csv", show_col_types = FALSE)
year_ivbo <- readr::read_csv("outputs/data/year_model_ivbo.csv", show_col_types = FALSE)
month_ivbo <- readr::read_csv("outputs/data/month_model_ivbo.csv", show_col_types = FALSE)
month_staging <- readr::read_csv("outputs/data/month_panel_staging.csv", show_col_types = FALSE)

ntl_month_variants <- c(
  "sum_raw",
  "sum_1pct",
  "sum_3pct",
  "sum_5pct",
  "sum_raw_yoy",
  "sum_1pct_yoy",
  "sum_3pct_yoy",
  "sum_5pct_yoy",
  "sum_raw_yoy_w_5",
  "sum_raw_yoy_w_10",
  "sum_1pct_yoy_w_10"
)

summary_stats <- function(data, vars, panel) {
  purrr::map_dfr(vars, function(var) {
    x <- data[[var]]
    tibble::tibble(
      panel = panel,
      variable = var,
      rows = length(x),
      non_missing = sum(!is.na(x)),
      missing = sum(is.na(x)),
      non_positive = sum(!is.na(x) & x <= 0),
      mean = mean(x, na.rm = TRUE),
      sd = stats::sd(x, na.rm = TRUE),
      min = min(x, na.rm = TRUE),
      p01 = stats::quantile(x, 0.01, na.rm = TRUE, names = FALSE),
      p05 = stats::quantile(x, 0.05, na.rm = TRUE, names = FALSE),
      p25 = stats::quantile(x, 0.25, na.rm = TRUE, names = FALSE),
      median = stats::median(x, na.rm = TRUE),
      p75 = stats::quantile(x, 0.75, na.rm = TRUE, names = FALSE),
      p95 = stats::quantile(x, 0.95, na.rm = TRUE, names = FALSE),
      p99 = stats::quantile(x, 0.99, na.rm = TRUE, names = FALSE),
      max = max(x, na.rm = TRUE)
    )
  })
}

year_ntl_summary <- dplyr::bind_rows(
  summary_stats(year_real_vrp, c("sum", "sum_yoy", "cf_cvg"), "year_real_vrp"),
  summary_stats(year_vrp_per_capita, c("sum", "sum_yoy", "cf_cvg"), "year_vrp_per_capita"),
  summary_stats(year_ivbo, c("sum", "sum_yoy", "cf_cvg"), "year_ivbo")
)

month_ntl_summary <- summary_stats(
  month_ivbo,
  ntl_month_variants[ntl_month_variants %in% names(month_ivbo)],
  "month_ivbo"
)

positive_ntl <- dplyr::bind_rows(year_ntl_summary, month_ntl_summary) |>
  dplyr::select(panel, variable, rows, non_missing, missing, non_positive)

variance_comparison <- month_ivbo |>
  dplyr::select(dplyr::any_of(ntl_month_variants)) |>
  tidyr::pivot_longer(dplyr::everything(), names_to = "variable", values_to = "value") |>
  dplyr::group_by(variable) |>
  dplyr::summarise(
    variance = stats::var(value, na.rm = TRUE),
    sd = stats::sd(value, na.rm = TRUE),
    iqr = stats::IQR(value, na.rm = TRUE),
    .groups = "drop"
  ) |>
  dplyr::arrange(dplyr::desc(variance))

raw_vs_stable_summary <- month_ivbo |>
  dplyr::select(date, canonical_name, sum_raw, sum_1pct, sum_3pct, sum_5pct) |>
  tidyr::pivot_longer(
    cols = dplyr::starts_with("sum_"),
    names_to = "variant",
    values_to = "value"
  ) |>
  dplyr::group_by(variant) |>
  dplyr::summarise(
    non_missing = sum(!is.na(value)),
    mean = mean(value, na.rm = TRUE),
    median = stats::median(value, na.rm = TRUE),
    sd = stats::sd(value, na.rm = TRUE),
    p95 = stats::quantile(value, 0.95, na.rm = TRUE, names = FALSE),
    p99 = stats::quantile(value, 0.99, na.rm = TRUE, names = FALSE),
    .groups = "drop"
  )

monthly_yoy_summary <- month_ivbo |>
  dplyr::select(dplyr::contains("_yoy")) |>
  dplyr::select(dplyr::where(is.numeric)) |>
  tidyr::pivot_longer(dplyr::everything(), names_to = "variable", values_to = "value") |>
  dplyr::group_by(variable) |>
  dplyr::summarise(
    non_missing = sum(!is.na(value)),
    mean = mean(value, na.rm = TRUE),
    median = stats::median(value, na.rm = TRUE),
    sd = stats::sd(value, na.rm = TRUE),
    p05 = stats::quantile(value, 0.05, na.rm = TRUE, names = FALSE),
    p95 = stats::quantile(value, 0.95, na.rm = TRUE, names = FALSE),
    .groups = "drop"
  )

readr::write_csv(year_ntl_summary, "outputs/checks/year_ntl_distribution_summary.csv")
readr::write_csv(month_ntl_summary, "outputs/checks/month_ntl_distribution_summary.csv")
readr::write_csv(positive_ntl, "outputs/checks/positive_ntl_summary.csv")
readr::write_csv(variance_comparison, "outputs/checks/month_ntl_variance_comparison.csv")
readr::write_csv(raw_vs_stable_summary, "outputs/checks/raw_vs_stable_ntl_summary.csv")
readr::write_csv(monthly_yoy_summary, "outputs/checks/monthly_yoy_distribution_summary.csv")

year_plot_data <- year_real_vrp |>
  dplyr::filter(!is.na(sum), sum > 0) |>
  dplyr::mutate(log_sum = log(sum))

p_year_dist <- ggplot2::ggplot(year_plot_data, ggplot2::aes(log_sum)) +
  ggplot2::geom_histogram(bins = 40, fill = "#3b6ea8", color = "white") +
  ggplot2::facet_wrap(~year, scales = "free_y") +
  ggplot2::labs(title = "Yearly NTL sum distribution", x = "log(sum)", y = "Count") +
  ggplot2::theme_minimal()

raw_stable_plot <- month_ivbo |>
  dplyr::select(sum_raw, sum_1pct, sum_3pct, sum_5pct) |>
  tidyr::pivot_longer(dplyr::everything(), names_to = "variant", values_to = "value") |>
  dplyr::filter(!is.na(value), value > 0) |>
  dplyr::mutate(log_value = log(value))

p_raw_stable <- ggplot2::ggplot(raw_stable_plot, ggplot2::aes(log_value, color = variant)) +
  ggplot2::geom_density(linewidth = 0.8) +
  ggplot2::labs(title = "Monthly raw vs percentile-masked NTL", x = "log(value)", y = "Density") +
  ggplot2::theme_minimal()

yoy_plot <- month_ivbo |>
  dplyr::select(sum_raw_yoy, sum_1pct_yoy, sum_3pct_yoy, sum_5pct_yoy, sum_raw_yoy_w_10, sum_1pct_yoy_w_10) |>
  tidyr::pivot_longer(dplyr::everything(), names_to = "variant", values_to = "value") |>
  dplyr::filter(!is.na(value), value >= 0, value <= 250)

p_yoy <- ggplot2::ggplot(yoy_plot, ggplot2::aes(value, color = variant)) +
  ggplot2::geom_density(linewidth = 0.8) +
  ggplot2::labs(title = "Monthly NTL YoY distributions", x = "YoY index", y = "Density") +
  ggplot2::theme_minimal()

p_variance <- ggplot2::ggplot(variance_comparison, ggplot2::aes(stats::reorder(variable, sd), sd)) +
  ggplot2::geom_col(fill = "#6a8f4e") +
  ggplot2::coord_flip() +
  ggplot2::labs(title = "Monthly NTL variance comparison", x = NULL, y = "Standard deviation") +
  ggplot2::theme_minimal()

ggplot2::ggsave("outputs/figures/yearly_ntl_sum_distribution.png", p_year_dist, width = 12, height = 8, dpi = 150)
ggplot2::ggsave("outputs/figures/monthly_raw_vs_stable_ntl.png", p_raw_stable, width = 9, height = 6, dpi = 150)
ggplot2::ggsave("outputs/figures/monthly_yoy_distributions.png", p_yoy, width = 9, height = 6, dpi = 150)
ggplot2::ggsave("outputs/figures/monthly_ntl_variance_comparison.png", p_variance, width = 9, height = 6, dpi = 150)

message("Diagnostics written to outputs/checks/ and outputs/figures/")

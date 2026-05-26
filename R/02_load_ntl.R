# Nighttime lights data loaders and transformations.

load_ntl_year <- function(dir = "Yearly_Data") {
  stopifnot(dir.exists(dir))

  files <- list.files(dir, pattern = "\\.csv$", full.names = TRUE)
  if (length(files) == 0) {
    stop("No yearly NTL CSV files found in ", dir, call. = FALSE)
  }

  purrr::map(files, readr::read_csv, show_col_types = FALSE) |>
    dplyr::bind_rows() |>
    dplyr::select(NL_NAME_1, year, mean, median, sum, cf_cvg_mean) |>
    dplyr::mutate(
      date = lubridate::make_date(year),
      canonical_name = dplyr::coalesce(NL_NAME_1, "Москва")
    ) |>
    dplyr::rename(cf_cvg = cf_cvg_mean) |>
    dplyr::select(canonical_name, year, date, mean, median, sum, cf_cvg) |>
    add_combined_admin_regions(frequency = "year")
}

load_ntl_month <- function(dir = "Monthly_Data") {
  stopifnot(dir.exists(dir))

  files <- list.files(dir, pattern = "\\.csv$", full.names = TRUE)
  if (length(files) == 0) {
    stop("No monthly NTL CSV files found in ", dir, call. = FALSE)
  }

  purrr::map(files, readr::read_csv, show_col_types = FALSE) |>
    dplyr::bind_rows() |>
    dplyr::select(NL_NAME_1, avg_rad_mean, avg_rad_median, avg_rad_sum, cf_cvg_mean, month, year) |>
    dplyr::mutate(
      date = lubridate::make_date(year, month, 1),
      canonical_name = dplyr::coalesce(NL_NAME_1, "Москва")
    ) |>
    dplyr::rename(
      mean = avg_rad_mean,
      median = avg_rad_median,
      sum = avg_rad_sum,
      cf_cvg = cf_cvg_mean
    ) |>
    dplyr::select(canonical_name, year, month, date, mean, median, sum, cf_cvg) |>
    add_combined_admin_regions(frequency = "month")
}

add_combined_admin_regions <- function(data, frequency = c("year", "month")) {
  frequency <- match.arg(frequency)
  group_cols <- if (frequency == "year") {
    c("canonical_name", "year", "date")
  } else {
    c("canonical_name", "year", "month", "date")
  }

  combined <- data |>
    dplyr::filter(canonical_name %in% c(
      "Тюменская область",
      "Архангельская область",
      "Ненецкий АОк",
      "Ямало-Ненецкий АОк",
      "Ханты-Мансийский АОк"
    )) |>
    dplyr::mutate(
      canonical_name = dplyr::case_when(
        canonical_name %in% c("Тюменская область", "Ямало-Ненецкий АОк", "Ханты-Мансийский АОк") ~ "Тюменская область с округами",
        canonical_name %in% c("Архангельская область", "Ненецкий АОк") ~ "Архангельская область с округами",
        TRUE ~ canonical_name
      )
    ) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(group_cols))) |>
    dplyr::summarise(
      mean = mean(mean, na.rm = TRUE),
      median = median(median, na.rm = TRUE),
      sum = sum(sum, na.rm = TRUE),
      cf_cvg = mean(cf_cvg, na.rm = TRUE),
      .groups = "drop"
    )

  dplyr::bind_rows(data, combined)
}

add_yoy_growth <- function(data, group_col = "canonical_name", value_cols = c("mean", "median", "sum")) {
  data |>
    dplyr::group_by(dplyr::across(dplyr::all_of(group_col))) |>
    dplyr::arrange(date, .by_group = TRUE) |>
    dplyr::mutate(
      dplyr::across(
        dplyr::all_of(value_cols),
        ~ dplyr::if_else(dplyr::lag(.x, 1) <= 0 | is.na(dplyr::lag(.x, 1)), NA_real_, .x / dplyr::lag(.x, 1) * 100),
        .names = "{.col}_yoy"
      )
    ) |>
    dplyr::ungroup()
}

make_ntl_stable <- function(data, value_col = "sum", p = 0.01, group_col = "canonical_name") {
  value_sym <- rlang::sym(value_col)

  data |>
    dplyr::group_by(dplyr::across(dplyr::all_of(group_col))) |>
    dplyr::arrange(date, .by_group = TRUE) |>
    dplyr::mutate(
      q_low = stats::quantile(!!value_sym, probs = p, na.rm = TRUE, type = 7),
      q_high = stats::quantile(!!value_sym, probs = 1 - p, na.rm = TRUE, type = 7),
      stable_value = dplyr::if_else((!!value_sym) <= q_low | (!!value_sym) >= q_high, NA_real_, as.numeric(!!value_sym))
    ) |>
    dplyr::select(-q_low, -q_high) |>
    dplyr::ungroup()
}

# Panel builders and lightweight data checks.

`%||%` <- function(x, y) {
  if (is.null(x)) y else x
}

load_region_crosswalk <- function(path = "data_dictionary/region_crosswalk.csv") {
  stopifnot(file.exists(path))

  readr::read_csv(path, show_col_types = FALSE) |>
    dplyr::mutate(dplyr::across(dplyr::everything(), as.character))
}

apply_crosswalk <- function(data, source, name_col, crosswalk) {
  name_sym <- rlang::sym(name_col)

  data |>
    dplyr::left_join(
      crosswalk |> dplyr::filter(.data$source == source),
      by = stats::setNames("source_name", name_col)
    ) |>
    dplyr::mutate(canonical_name = dplyr::coalesce(.data$canonical_name, as.character(!!name_sym))) |>
    dplyr::select(-dplyr::any_of(c("source", "source_name", "notes")))
}

build_year_panel <- function(econ_year, ntl_year, crosswalk) {
  econ <- apply_crosswalk(econ_year, source = "econ_year", name_col = "regions", crosswalk = crosswalk)

  ntl <- ntl_year |>
    add_yoy_growth(group_col = "canonical_name", value_cols = c("mean", "median", "sum"))

  panel <- econ |>
    dplyr::full_join(ntl, by = c("canonical_name", "year", "date")) |>
    dplyr::group_by(canonical_name) |>
    dplyr::arrange(date, .by_group = TRUE) |>
    dplyr::mutate(
      dplyr::across(
        c(cons_electro, vrp_per_capita, real_vrp, nom_vrp),
        ~ dplyr::if_else(dplyr::lag(.x, 1) <= 0 | is.na(dplyr::lag(.x, 1)), NA_real_, .x / dplyr::lag(.x, 1) * 100),
        .names = "{.col}_yoy"
      )
    ) |>
    dplyr::ungroup()

  panel
}

build_month_panel <- function(econ_month, ntl_month, crosswalk) {
  ivbo <- apply_crosswalk(econ_month$ivbo_m, source = "ivbo_month", name_col = "region", crosswalk = crosswalk)
  electro <- apply_crosswalk(econ_month$electro, source = "electro_month", name_col = "regions", crosswalk = crosswalk)
  sector_features <- econ_month$sector_features %||% tibble::tibble(canonical_name = character())
  economy_levels <- econ_month$economy_levels %||% tibble::tibble(canonical_name = character())
  coordinates <- econ_month$coordinates %||% tibble::tibble(canonical_name = character())

  ntl <- if (all(c("sum_raw", "sum_raw_yoy") %in% names(ntl_month))) {
    ntl_month
  } else {
    ntl_month |>
      add_yoy_growth(group_col = "canonical_name", value_cols = c("mean", "median", "sum"))
  }

  ivbo |>
    dplyr::full_join(ntl, by = c("canonical_name", "year", "month", "date")) |>
    dplyr::left_join(
      electro |> dplyr::select(canonical_name, date, electro_yoy),
      by = c("canonical_name", "date")
    ) |>
    dplyr::left_join(sector_features, by = "canonical_name") |>
    dplyr::left_join(economy_levels, by = "canonical_name") |>
    dplyr::left_join(coordinates, by = "canonical_name") |>
    dplyr::mutate(
      season = dplyr::case_when(
        .data$month %in% c(12L, 1L, 2L) ~ "winter",
        .data$month %in% c(3L, 4L, 5L) ~ "spring",
        .data$month %in% c(6L, 7L, 8L) ~ "summer",
        .data$month %in% c(9L, 10L, 11L) ~ "autumn",
        TRUE ~ NA_character_
      )
    ) |>
    add_monthly_ntl_winsor_variants()
}

first_non_missing <- function(x) {
  idx <- which(!is.na(x))
  if (length(idx) == 0) {
    x[1]
  } else {
    x[idx[1]]
  }
}

summarise_duplicate_profile <- function(data, keys) {
  key_dupes <- data |>
    dplyr::add_count(dplyr::across(dplyr::all_of(keys)), name = "key_n") |>
    dplyr::filter(key_n > 1)

  if (nrow(key_dupes) == 0) {
    return(tibble::tibble(
      rows_with_duplicated_keys = 0L,
      duplicated_keys = 0L,
      fully_identical_extra_rows = 0L,
      keys_only_identical = 0L,
      keys_conflicting = 0L
    ))
  }

  key_summary <- key_dupes |>
    dplyr::group_by(dplyr::across(dplyr::all_of(keys))) |>
    dplyr::summarise(
      rows = dplyr::n(),
      distinct_full_rows = nrow(dplyr::distinct(dplyr::pick(dplyr::everything()))),
      .groups = "drop"
    )

  tibble::tibble(
    rows_with_duplicated_keys = nrow(key_dupes),
    duplicated_keys = nrow(key_summary),
    fully_identical_extra_rows = nrow(key_dupes) - nrow(dplyr::distinct(key_dupes, dplyr::across(-key_n))),
    keys_only_identical = sum(key_summary$distinct_full_rows == 1),
    keys_conflicting = sum(key_summary$distinct_full_rows > 1)
  )
}

collapse_to_unique_keys <- function(data, keys) {
  data |>
    dplyr::distinct() |>
    dplyr::mutate(.non_missing_count = rowSums(!is.na(dplyr::pick(dplyr::everything())))) |>
    dplyr::arrange(dplyr::across(dplyr::all_of(keys)), dplyr::desc(.non_missing_count)) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(keys))) |>
    dplyr::summarise(
      dplyr::across(
        -dplyr::all_of(".non_missing_count"),
        first_non_missing
      ),
      .groups = "drop"
    ) |>
    dplyr::arrange(dplyr::across(dplyr::all_of(keys)))
}

assert_unique_keys <- function(data, keys, panel_name = "panel") {
  dupes <- data |>
    dplyr::count(dplyr::across(dplyr::all_of(keys)), name = "n") |>
    dplyr::filter(n > 1)

  if (nrow(dupes) > 0) {
    stop(
      panel_name,
      " must have one row per ",
      paste(keys, collapse = "-"),
      "; found ",
      nrow(dupes),
      " duplicated keys.",
      call. = FALSE
    )
  }

  invisible(data)
}

prepare_year_model_panel <- function(data, target, years = NULL, ntl_metric = "sum") {
  if (!target %in% names(data)) {
    stop("Target column not found in yearly panel: ", target, call. = FALSE)
  }
  if (!ntl_metric %in% names(data)) {
    stop("NTL metric column not found in yearly panel: ", ntl_metric, call. = FALSE)
  }

  out <- data |>
    dplyr::filter(!is.na(.data[[target]]))

  if (!is.null(years)) {
    out <- out |>
      dplyr::filter(year %in% years)
  }

  out <- out |>
    dplyr::mutate(ntl_value = .data[[ntl_metric]]) |>
    collapse_to_unique_keys(c("canonical_name", "year"))

  assert_unique_keys(out, c("canonical_name", "year"), panel_name = paste0("year model panel for ", target))
  out
}

prepare_month_model_panel <- function(data, target, dates = NULL, ntl_metric = "sum_1pct_yoy_w_10") {
  if (!target %in% names(data)) {
    stop("Target column not found in monthly panel: ", target, call. = FALSE)
  }
  if (!ntl_metric %in% names(data)) {
    stop("NTL metric column not found in monthly panel: ", ntl_metric, call. = FALSE)
  }

  out <- data |>
    dplyr::filter(!is.na(.data[[target]]))

  if (!is.null(dates)) {
    out <- out |>
      dplyr::filter(date %in% dates)
  }

  out <- out |>
    dplyr::mutate(ntl_value = .data[[ntl_metric]]) |>
    collapse_to_unique_keys(c("canonical_name", "date"))

  assert_unique_keys(out, c("canonical_name", "date"), panel_name = paste0("month model panel for ", target))
  out
}

check_csv_row_counts <- function(monthly_dir = "Monthly_Data", yearly_dir = "Yearly_Data") {
  monthly <- list.files(monthly_dir, pattern = "\\.csv$", full.names = TRUE)
  yearly <- list.files(yearly_dir, pattern = "\\.csv$", full.names = TRUE)

  monthly_checks <- purrr::map_dfr(monthly, function(path) {
    year <- as.integer(stringr::str_extract(basename(path), "\\d{4}"))
    rows <- nrow(readr::read_csv(path, show_col_types = FALSE))
    expected <- if (year == 2026) 249L else 996L
    tibble::tibble(file = basename(path), frequency = "monthly", year = year, rows = rows, expected_rows = expected, pass = rows == expected)
  })

  yearly_checks <- purrr::map_dfr(yearly, function(path) {
    year <- as.integer(stringr::str_extract(basename(path), "\\d{4}"))
    rows <- nrow(readr::read_csv(path, show_col_types = FALSE))
    tibble::tibble(file = basename(path), frequency = "yearly", year = year, rows = rows, expected_rows = 83L, pass = rows == 83L)
  })

  dplyr::bind_rows(monthly_checks, yearly_checks)
}

check_unique_keys <- function(data, keys) {
  dupes <- data |>
    dplyr::count(dplyr::across(dplyr::all_of(keys)), name = "n") |>
    dplyr::filter(n > 1)

  tibble::tibble(
    check = paste("unique", paste(keys, collapse = "-")),
    duplicate_rows = nrow(dupes),
    pass = nrow(dupes) == 0
  )
}

check_missing_share <- function(data, cols) {
  purrr::map_dfr(cols, function(col) {
    tibble::tibble(
      column = col,
      missing_share = mean(is.na(data[[col]])),
      missing_count = sum(is.na(data[[col]])),
      rows = nrow(data)
    )
  })
}

check_crosswalk_coverage <- function(data, name_col, source, crosswalk) {
  names_in_data <- data |>
    dplyr::transmute(source_name = as.character(.data[[name_col]])) |>
    dplyr::distinct()

  names_in_data |>
    dplyr::anti_join(crosswalk |> dplyr::filter(.data$source == source), by = "source_name") |>
    dplyr::mutate(source = source)
}

winsor_to_na <- function(x, p) {
  q_low <- stats::quantile(x, probs = p, na.rm = TRUE, type = 7)
  q_high <- stats::quantile(x, probs = 1 - p, na.rm = TRUE, type = 7)
  dplyr::if_else(is.na(x), NA_real_, dplyr::if_else(x <= q_low | x >= q_high, NA_real_, as.numeric(x)))
}

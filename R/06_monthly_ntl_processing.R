# Monthly NTL processing: percentile masking, PCHIP interpolation, YoY, and winsor variants.

pchip_fill <- function(x, y) {
  idx_ok <- which(!is.na(y))

  if (length(idx_ok) < 3 || all(!is.na(y))) {
    return(y)
  }

  left_bound <- min(idx_ok)
  right_bound <- max(idx_ok)
  idx_na_inside <- which(
    is.na(y) &
      seq_along(y) >= left_bound &
      seq_along(y) <= right_bound
  )

  if (length(idx_na_inside) == 0) {
    return(y)
  }

  y_filled <- y
  y_filled[idx_na_inside] <- pracma::pchip(
    x[idx_ok],
    y[idx_ok],
    x[idx_na_inside]
  )

  y_filled
}

mask_and_pchip_monthly_ntl <- function(data, p, year_from = 2021, year_to = 2025) {
  data |>
    dplyr::filter(year >= year_from, year <= year_to) |>
    dplyr::arrange(canonical_name, date) |>
    dplyr::group_by(canonical_name) |>
    dplyr::group_modify(~ {
      region_df <- .x |>
        dplyr::arrange(date)

      if (sum(!is.na(region_df$sum)) < 3) {
        return(region_df |>
          dplyr::mutate(
            q_low = NA_real_,
            q_high = NA_real_,
            sum_raw = sum,
            sum_masked = sum,
            sum_clean = sum,
            mask_pct = p * 100
          ))
      }

      q_low <- stats::quantile(region_df$sum, probs = p, na.rm = TRUE, type = 7)
      q_high <- stats::quantile(region_df$sum, probs = 1 - p, na.rm = TRUE, type = 7)

      region_df <- region_df |>
        dplyr::mutate(
          q_low = as.numeric(q_low),
          q_high = as.numeric(q_high),
          sum_raw = sum,
          sum_masked = dplyr::case_when(
            is.na(sum) ~ NA_real_,
            sum <= q_low ~ NA_real_,
            sum >= q_high ~ NA_real_,
            TRUE ~ sum
          ),
          sum_clean = pchip_fill(x = as.numeric(date), y = sum_masked),
          mask_pct = p * 100
        )

      region_df
    }) |>
    dplyr::ungroup()
}

build_monthly_ntl_features <- function(data, year_from = 2021, year_to = 2025) {
  required <- c("canonical_name", "year", "month", "date", "sum", "cf_cvg")
  missing <- setdiff(required, names(data))
  if (length(missing) > 0) {
    stop("Monthly NTL data is missing columns: ", paste(missing, collapse = ", "), call. = FALSE)
  }

  ntl_1pct <- mask_and_pchip_monthly_ntl(data, p = 0.01, year_from = year_from, year_to = year_to)
  ntl_3pct <- mask_and_pchip_monthly_ntl(data, p = 0.03, year_from = year_from, year_to = year_to)
  ntl_5pct <- mask_and_pchip_monthly_ntl(data, p = 0.05, year_from = year_from, year_to = year_to)

  ntl_base <- data |>
    dplyr::select(canonical_name, year, month, date, mean, median, sum, cf_cvg) |>
    dplyr::rename(sum_raw = sum)

  ntl_features <- ntl_base |>
    dplyr::left_join(
      ntl_1pct |> dplyr::select(canonical_name, date, sum_1pct = sum_clean),
      by = c("canonical_name", "date")
    ) |>
    dplyr::left_join(
      ntl_3pct |> dplyr::select(canonical_name, date, sum_3pct = sum_clean),
      by = c("canonical_name", "date")
    ) |>
    dplyr::left_join(
      ntl_5pct |> dplyr::select(canonical_name, date, sum_5pct = sum_clean),
      by = c("canonical_name", "date")
    ) |>
    add_monthly_ntl_yoy()

  attr(ntl_features, "masking_checks") <- dplyr::bind_rows(
    summarise_masking(ntl_1pct, "1pct"),
    summarise_masking(ntl_3pct, "3pct"),
    summarise_masking(ntl_5pct, "5pct")
  )

  ntl_features
}

add_monthly_ntl_yoy <- function(data) {
  yoy_cols <- c("sum_raw", "sum_1pct", "sum_3pct", "sum_5pct", "cf_cvg")
  yoy_cols <- intersect(yoy_cols, names(data))

  data |>
    dplyr::group_by(canonical_name) |>
    dplyr::arrange(date, .by_group = TRUE) |>
    dplyr::mutate(
      dplyr::across(
        dplyr::all_of(yoy_cols),
        ~ dplyr::if_else(
          dplyr::lag(.x, 12) <= 0 | is.na(dplyr::lag(.x, 12)),
          0,
          .x / dplyr::lag(.x, 12) * 100
        ),
        .names = "{.col}_yoy"
      )
    ) |>
    dplyr::ungroup()
}

summarise_masking <- function(data, mask_case) {
  data |>
    dplyr::group_by(canonical_name) |>
    dplyr::summarise(
      n_total = dplyr::n(),
      n_masked = sum(is.na(sum_masked) & !is.na(sum_raw)),
      share_masked = n_masked / n_total,
      .groups = "drop"
    ) |>
    dplyr::mutate(mask_case = mask_case, .before = 1)
}

add_monthly_ntl_winsor_variants <- function(data, p_values = c(0.05, 0.10)) {
  base_cols <- c("sum_raw_yoy", "sum_1pct_yoy", "sum_3pct_yoy", "sum_5pct_yoy")
  base_cols <- intersect(base_cols, names(data))

  out <- data
  for (p in p_values) {
    suffix <- paste0("w_", as.integer(p * 100))
    for (col in base_cols) {
      out[[paste0(col, "_", suffix)]] <- winsor_to_na(out[[col]], p = p)
    }
  }

  out
}

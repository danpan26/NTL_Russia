# Forecast helpers for monthly IVBO models.

add_forecast_lags <- function(data, group_col = "canonical_name") {
  data |>
    dplyr::group_by(dplyr::across(dplyr::all_of(group_col))) |>
    dplyr::arrange(date, .by_group = TRUE) |>
    dplyr::mutate(
      ivbo_1 = dplyr::lag(ivbo, 1),
      ivbo_2 = dplyr::lag(ivbo, 2),
      ivbo_12 = dplyr::lag(ivbo, 12),
      sum_yoy_1 = dplyr::lag(sum_yoy, 1),
      sum_yoy_2 = dplyr::lag(sum_yoy, 2),
      sum_yoy_12 = dplyr::lag(sum_yoy, 12)
    ) |>
    dplyr::ungroup()
}

rolling_fe_forecast <- function(data, target_year = 2025, with_ntl = TRUE, min_year = 2023) {
  data_lagged <- add_forecast_lags(data)
  target_dates <- data_lagged |>
    dplyr::filter(year == target_year) |>
    dplyr::distinct(date) |>
    dplyr::arrange(date) |>
    dplyr::pull(date)

  rhs <- if (with_ntl) {
    "ivbo_1 + ivbo_12 + sum_yoy_1 + sum_yoy_12"
  } else {
    "ivbo_1 + ivbo_12"
  }

  purrr::map_dfr(target_dates, function(i) {
    train <- data_lagged |>
      dplyr::filter(year >= min_year, date <= as.Date(i) %m-% lubridate::months(1)) |>
      as.data.frame()

    test <- data_lagged |>
      dplyr::filter(date == i) |>
      as.data.frame()

    model <- fixest::feols(stats::as.formula(paste0("ivbo ~ ", rhs, " | canonical_name")), data = train)
    test$pred <- stats::predict(model, newdata = test, fixef = TRUE)

    test |>
      dplyr::select(canonical_name, date, pred) |>
      dplyr::mutate(model = if (with_ntl) "fe_with_ntl" else "fe_ar")
  })
}

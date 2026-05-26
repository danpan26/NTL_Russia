# Economic data loaders.

load_econ_year <- function(path = "Econ&EnergyData_Year.xlsx") {
  stopifnot(file.exists(path))

  vrp_real_nom <- readxl::read_excel(path, sheet = "VRP_real_nom", col_names = TRUE)
  vrp_per_capita <- readxl::read_excel(path, sheet = "VRP_per_capita", col_names = TRUE)
  vrp_index <- readxl::read_excel(path, sheet = "index_VRP", col_names = TRUE)
  cons_electro <- readxl::read_excel(path, sheet = "Consumptions_Electroenergy", col_names = TRUE)
  ibved_yearly <- readxl::read_excel(path, sheet = "IBVED_Year", col_names = TRUE)

  ibved_yearly <- ibved_yearly |>
    tidyr::pivot_longer(
      cols = -regions,
      names_to = "year",
      values_to = "ivbo"
    ) |>
    dplyr::filter(!regions %in% c("Архангельская область", "Тюменская область", "г.Севастополь", "Республика Крым")) |>
    dplyr::mutate(year = as.numeric(year))

  econ_year_data <- cons_electro |>
    dplyr::left_join(vrp_index, by = c("regions", "date")) |>
    dplyr::bind_rows(
      dplyr::distinct(cons_electro, regions) |>
        dplyr::mutate(date = as.character(2025))
    ) |>
    dplyr::left_join(vrp_per_capita, by = c("regions", "date"))

  vrp_real_nom <- vrp_real_nom |>
    dplyr::mutate(date = as.character(date))

  econ_year_data <- econ_year_data |>
    dplyr::left_join(vrp_real_nom, by = c("regions", "date")) |>
    dplyr::rename(year = date) |>
    dplyr::mutate(
      date = lubridate::make_date(as.numeric(year)),
      year = as.numeric(year)
    )

  econ_year_data |>
    dplyr::left_join(
      yearly_ibved_crosswalk(),
      by = c("regions" = "econ_name")
    ) |>
    dplyr::mutate(common_name = dplyr::coalesce(ibved_name, regions)) |>
    dplyr::left_join(ibved_yearly, by = c("common_name" = "regions", "year")) |>
    dplyr::select(-common_name, -ibved_name)
}

load_econ_month <- function(path = "Econ_Data.xlsx", year_path = "Econ&EnergyData_Year.xlsx") {
  stopifnot(file.exists(path))

  ivbo_m <- readxl::read_excel(path, sheet = "ivbo_m", col_names = FALSE)
  header_year <- dplyr::slice(ivbo_m, 1)
  month_year <- dplyr::slice(ivbo_m, 2)

  col_id <- tibble::tibble(
    name = names(unlist(header_year)),
    year = unlist(header_year),
    month = unlist(month_year)
  )

  month_map <- tibble::tibble(
    name = unique(col_id$month)[-1],
    month_order = seq_len(12)
  )

  col_id <- col_id |>
    dplyr::left_join(month_map, by = c("month" = "name")) |>
    dplyr::mutate(dplyr::across(c(year, month_order), as.numeric))

  ivbo_m <- ivbo_m |>
    dplyr::slice(-(1:2)) |>
    tidyr::pivot_longer(cols = -1, names_to = "col_id", values_to = "ivbo") |>
    dplyr::left_join(col_id, by = c("col_id" = "name")) |>
    dplyr::select(-col_id, -month) |>
    dplyr::rename(region = ...1, month = month_order) |>
    dplyr::mutate(
      dplyr::across(c(ivbo, year, month), as.numeric),
      date = lubridate::make_date(year, month, 1)
    ) |>
    dplyr::filter(!region %in% c("Архангельская область", "Тюменская область", "г.Севастополь", "Республика Крым"))

  electro <- readxl::read_excel(path, sheet = "electro", col_names = TRUE) |>
    dplyr::mutate(
      year = as.integer(year),
      month_lower = stringr::str_to_lower(month)
    ) |>
    dplyr::left_join(
      month_map |> dplyr::mutate(month_lower = stringr::str_to_lower(name)),
      by = "month_lower"
    ) |>
    dplyr::select(-month, -name, -month_lower) |>
    dplyr::rename(month = month_order) |>
    dplyr::mutate(date = lubridate::make_date(year, month, 1))

  structure <- load_sector_structure(path)
  sector_features <- build_sector_features(structure)
  gdp_per_capita <- load_gdp_per_capita(path)
  economy_levels <- load_economy_levels(year_path = year_path, gdp_per_capita = gdp_per_capita)
  coordinates <- load_region_coordinates()

  list(
    ivbo_m = ivbo_m,
    electro = electro,
    structure = structure,
    sector_features = sector_features,
    gdp_per_capita = gdp_per_capita,
    economy_levels = economy_levels,
    coordinates = coordinates
  )
}

load_sector_structure <- function(path = "Econ_Data.xlsx") {
  structure_grp <- readxl::read_excel(path, sheet = "srtucture_gdp_2018", col_names = FALSE)

  structure_class <- tibble::tibble(
    col_id = names(structure_grp),
    industry_letter = as.character(unlist(structure_grp[2, ])),
    industry_name1 = as.character(unlist(structure_grp[3, ])),
    industry_name2 = as.character(unlist(structure_grp[4, ]))
  ) |>
    dplyr::slice(-c(1:2), -c(15:16)) |>
    dplyr::mutate(
      industry_name2 = dplyr::coalesce(industry_name1, industry_name2),
      industry_letter = stringr::str_remove(industry_letter, "Раздел")
    ) |>
    dplyr::select(-industry_name1)

  structure_clean <- structure_grp |>
    dplyr::slice(-c(1:4)) |>
    tidyr::pivot_longer(cols = -1, names_to = "name_industry", values_to = "value") |>
    dplyr::rename(regions = ...1) |>
    dplyr::left_join(structure_class, by = c("name_industry" = "col_id")) |>
    dplyr::select(-name_industry) |>
    dplyr::mutate(
      value = as.numeric(value),
      industry_letter = as.character(industry_letter),
      industry_letter = stringr::str_replace_all(industry_letter, "\\s+", ""),
      industry_letter = stringr::str_extract(industry_letter, "[A-Z]")
    ) |>
    dplyr::filter(!regions %in% c("Тюменская область", "Архангельская область", "Республика Крым", "г.Севастополь"))

  structure_shares <- structure_clean |>
    dplyr::mutate(
      sector_group = dplyr::case_when(
        industry_letter == "A" ~ "agriculture_share",
        industry_letter %in% c("B", "C", "D", "E") ~ "industry_share",
        industry_letter == "F" ~ "constructing_share",
        industry_letter %in% LETTERS[7:19] ~ "service_share",
        TRUE ~ NA_character_
      )
    ) |>
    dplyr::filter(!is.na(sector_group)) |>
    dplyr::group_by(regions, sector_group) |>
    dplyr::summarise(value = sum(value, na.rm = TRUE), .groups = "drop") |>
    tidyr::pivot_wider(names_from = sector_group, values_from = value, values_fill = 0) |>
    dplyr::select(regions, agriculture_share, industry_share, service_share, constructing_share)

  structure_sector <- structure_shares |>
    dplyr::rowwise() |>
    dplyr::mutate(
      sector = which.max(c(agriculture_share, industry_share, service_share, constructing_share))
    ) |>
    dplyr::ungroup() |>
    dplyr::select(regions, sector)

  list(shares = structure_shares, sector = structure_sector)
}

build_sector_features <- function(structure) {
  structure$sector |>
    dplyr::left_join(structure$shares, by = "regions") |>
    dplyr::mutate(
      canonical_name = dplyr::coalesce(sector_structure_crosswalk()[.data$regions], .data$regions)
    ) |>
    dplyr::select(
      canonical_name,
      sector,
      agriculture_share,
      industry_share,
      service_share,
      constructing_share
    ) |>
    dplyr::distinct()
}

sector_structure_crosswalk <- function() {
  c(
    "Архангельская область без авт.округа" = "Архангельская область",
    "Архангельская область без Ненецкого авт.округа" = "Архангельская область",
    "Архангельская область (кроме Ненецкого автономного округа)" = "Архангельская область",
    "Еврейская автономная  область" = "Eврейская АОб",
    "Еврейская автономная область" = "Eврейская АОб",
    "Кабардино-Балкарская" = "Кабардино-Балкарская Республика",
    "Камчатский край" = "Камчатская край",
    "Карачаево-Черкесская ." = "Карачаево-Черкессия Республика",
    "Карачаево-Черкесская Республика" = "Карачаево-Черкессия Республика",
    "Кемеровская область-Кузбасс" = "Кемеровская область",
    "Кемеровская область - Кузбасс" = "Кемеровская область",
    "Магаданская область" = "Магадан|Магаданская область",
    "Пермский край" = "Пермская край",
    "Республика Ингушетия" = "Респу́блика Ингуше́тия",
    "Республика Адыгея (Адыгея)" = "Республика Адыгея",
    "Республика Саха (Якутия)" = "Республика Саха",
    "Республика Татарстан (Татарстан)" = "Республика Татарстан",
    "Северная Осетия-Алания" = "Республика Северная Осетия-Алани",
    "Республика Северная Осетия-Алания" = "Республика Северная Осетия-Алани",
    "Тюменская область (без Ханты-Мансийского авт.округа-Югра и Ямало-Ненецкого авт.округа)" = "Тюменская область",
    "Тюменская область (кроме Ханты-Мансийского автономного округа-Югры и Ямало-Ненецкого автономного округа)" = "Тюменская область",
    "Чеченская Республика" = "Республика Чечено-Ингушская",
    "Чувашская Республика - Чувашия" = "Чувашская Республика",
    "Чукотский автономный округ" = "Чукотский АОк",
    "Ямало-Ненецкий автономный округ" = "Ямало-Ненецкий АОк",
    "Ямало-Ненецкий авт. округ" = "Ямало-Ненецкий АОк",
    "Ямало-Ненецкий автономный округ (Тюменская область)" = "Ямало-Ненецкий АОк",
    "в т.ч. Ненецкий автономный округ" = "Ненецкий АОк",
    "в т.ч. Ненецкий авт. округ" = "Ненецкий АОк",
    "Ненецкий автономный округ (Архангельская область)" = "Ненецкий АОк",
    "в т.ч. Ханты-Мансийский автономный округ" = "Ханты-Мансийский АОк",
    "в т.ч. Ханты-Мансийский автономный округ-Югра" = "Ханты-Мансийский АОк",
    "в т.ч. Ханты-Мансийский авт. округ-Югра" = "Ханты-Мансийский АОк",
    "Ханты-Мансийский автономный округ - Югра (Тюменская область)" = "Ханты-Мансийский АОк",
    "г.Москва" = "Москва",
    "Город Москва" = "Москва",
    "г.Санкт-Петербург" = "Санкт-Петербург (горсовет)",
    "Город Санкт-Петербург" = "Санкт-Петербург (горсовет)"
  )
}

load_gdp_per_capita <- function(path = "Econ_Data.xlsx") {
  grp_per <- readxl::read_excel(path, sheet = "grp_per_person", col_names = FALSE)
  header_year <- dplyr::slice(grp_per, 1)

  header_year_long <- header_year |>
    dplyr::mutate(dplyr::across(dplyr::everything(), as.numeric)) |>
    tidyr::pivot_longer(cols = dplyr::everything(), names_to = "name_year", values_to = "year") |>
    dplyr::slice(-1)

  grp_per |>
    dplyr::mutate(dplyr::across(-1, as.numeric)) |>
    dplyr::slice(-1) |>
    tidyr::pivot_longer(cols = -1, names_to = "region_col", values_to = "gdp_per") |>
    dplyr::left_join(header_year_long, by = c("region_col" = "name_year")) |>
    dplyr::rename(region = ...1) |>
    dplyr::select(region, year, gdp_per) |>
    dplyr::mutate(
      year = as.integer(year),
      canonical_name = dplyr::coalesce(sector_structure_crosswalk()[.data$region], .data$region)
    )
}

load_economy_levels <- function(year_path = "Econ&EnergyData_Year.xlsx", gdp_per_capita = NULL, level_year = 2019) {
  stopifnot(file.exists(year_path))

  if (is.null(gdp_per_capita)) {
    gdp_per_capita <- load_gdp_per_capita()
  }

  excluded <- c("Тюменская область", "Архангельская область", "г.Севастополь", "Республика Крым")

  gdp_levels <- gdp_per_capita |>
    dplyr::filter(.data$year == level_year, !.data$region %in% excluded) |>
    dplyr::mutate(economy_per_level = dplyr::ntile(.data$gdp_per, 4)) |>
    dplyr::select(canonical_name, economy_per_level)

  vrp_levels <- readxl::read_excel(year_path, sheet = "VRP_real_nom", col_names = TRUE) |>
    dplyr::filter(.data$date == level_year, !.data$regions %in% excluded) |>
    dplyr::mutate(
      canonical_name = dplyr::coalesce(sector_structure_crosswalk()[.data$regions], .data$regions),
      economy_level = dplyr::ntile(.data$real_vrp, 4)
    ) |>
    dplyr::select(canonical_name, economy_level)

  vrp_levels |>
    dplyr::full_join(gdp_levels, by = "canonical_name") |>
    dplyr::distinct()
}

load_region_coordinates <- function(cache_path = "outputs/data/region_coordinates.csv") {
  if (file.exists(cache_path)) {
    return(readr::read_csv(cache_path, show_col_types = FALSE))
  }

  coords <- tryCatch(
    {
      dir.create(dirname(cache_path), recursive = TRUE, showWarnings = FALSE)
      gadm_path <- file.path("outputs", "data", "geodata_cache")
      dir.create(gadm_path, recursive = TRUE, showWarnings = FALSE)

      rus <- geodata::gadm(country = "RUS", level = 1, path = gadm_path)

      sf::st_as_sf(rus) |>
        sf::st_set_crs(sf::st_crs("EPSG:4326")) |>
        sf::st_transform(sf::st_crs("EPSG:20017")) |>
        rmapshaper::ms_simplify(keep = 0.01) |>
        dplyr::select(NL_NAME_1, geometry) |>
        dplyr::rename(canonical_name = NL_NAME_1) |>
        dplyr::mutate(canonical_name = dplyr::coalesce(.data$canonical_name, "Москва")) |>
        sf::st_centroid() |>
        dplyr::mutate(
          lon = sf::st_coordinates(.)[, 1],
          lat = sf::st_coordinates(.)[, 2]
        ) |>
        sf::st_drop_geometry() |>
        dplyr::select(canonical_name, lon, lat) |>
        dplyr::distinct()
    },
    error = function(e) {
      warning("Could not load GADM coordinates: ", conditionMessage(e), call. = FALSE)
      tibble::tibble(canonical_name = character(), lon = numeric(), lat = numeric())
    }
  )

  if (nrow(coords) > 0) {
    readr::write_csv(coords, cache_path)
  }

  coords
}

yearly_ibved_crosswalk <- function() {
  tibble::tibble(
    ibved_name = c(
      "г.Москва",
      "в т.ч. Ненецкий авт. округ",
      "Архангельская область без Ненецкого авт.округа",
      "г.Санкт-Петербург",
      "Республика Адыгея",
      "Республика Татарстан",
      "Чувашская Республика",
      "в т.ч. Ханты-Мансийский автономный округ-Югра",
      "Ямало-Ненецкий автономный округ",
      "Тюменская область (без Ханты-Мансийского авт.округа-Югра и Ямало-Ненецкого авт.округа)",
      "Кемеровская область"
    ),
    econ_name = c(
      "Город Москва",
      "Ненецкий автономный округ (Архангельская область)",
      "Архангельская область (кроме Ненецкого автономного округа)",
      "Город Санкт-Петербург",
      "Республика Адыгея (Адыгея)",
      "Республика Татарстан (Татарстан)",
      "Чувашская Республика - Чувашия",
      "Ханты-Мансийский автономный округ - Югра (Тюменская область)",
      "Ямало-Ненецкий автономный округ (Тюменская область)",
      "Тюменская область (кроме Ханты-Мансийского автономного округа-Югры и Ямало-Ненецкого автономного округа)",
      "Кемеровская область - Кузбасс"
    )
  )
}

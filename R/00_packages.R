# Package and module bootstrap for the NTL Russia research pipeline.

configure_library_paths <- function(root = ".") {
  project_lib <- file.path(root, "r-library")
  user_lib <- chartr("\\", "/", path.expand(Sys.getenv("R_LIBS_USER")))

  dir.create(project_lib, recursive = TRUE, showWarnings = FALSE)
  if (nzchar(user_lib)) {
    dir.create(user_lib, recursive = TRUE, showWarnings = FALSE)
  }

  candidates <- c(project_lib, user_lib, .libPaths())
  candidates <- candidates[nzchar(candidates) & dir.exists(candidates)]
  .libPaths(unique(normalizePath(candidates, winslash = "/", mustWork = FALSE)))

  invisible(.libPaths())
}

core_packages <- function() {
  c(
    "readxl",
    "readr",
    "tibble",
    "rlang",
    "dplyr",
    "tidyr",
    "lubridate",
    "purrr",
    "stringr",
    "ggplot2",
    "sf",
    "raster",
    "rmapshaper",
    "patchwork",
    "sysfonts",
    "showtextdb",
    "showtext",
    "plm",
    "lmtest",
    "sandwich",
    "geodata",
    "pracma",
    "stargazer",
    "fixest",
    "openxlsx2",
    "ggspatial",
    "stringmagic",
    "dreamerr"
  )
}

require_packages <- function(packages = core_packages()) {
  configure_library_paths()

  missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]

  if (length(missing) > 0) {
    stop(
      "Missing required R packages: ",
      paste(missing, collapse = ", "),
      ". Install them in the project environment before rendering the report.",
      call. = FALSE
    )
  }

  invisible(lapply(packages, library, character.only = TRUE))
}

source_pipeline_modules <- function(root = ".") {
  module_files <- file.path(
    root,
    "R",
    c(
      "01_load_econ.R",
      "02_load_ntl.R",
      "06_monthly_ntl_processing.R",
      "03_build_panels.R",
      "04_models.R",
      "05_forecast.R"
    )
  )

  missing <- module_files[!file.exists(module_files)]
  if (length(missing) > 0) {
    stop("Missing pipeline module files: ", paste(missing, collapse = ", "), call. = FALSE)
  }

  invisible(lapply(module_files, source, encoding = "UTF-8"))
}

ensure_output_dirs <- function(root = ".") {
  dirs <- file.path(root, "outputs", c("data", "figures", "tables", "checks"))
  invisible(lapply(dirs, dir.create, recursive = TRUE, showWarnings = FALSE))
}

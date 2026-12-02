# Deep dive setup: packages, configuration, paths and shared helpers.
#
# Every stage Rmd sources this file first. It reads config/park.yml, finds the
# water system in the water systems database, and creates the output folders
# for that system. Nothing is written to the shared WaVA data folder.

suppressPackageStartupMessages({
  library(npswavacore)
  library(npswava)
  library(npswbm)
  library(dplyr)
  library(tidyr)
  library(purrr)
  library(readr)
  library(stringr)
  library(lubridate)
  library(ggplot2)
  library(patchwork)
  library(sf)
  library(terra)
  library(data.table, include.only = c("data.table", "frollsum", "frollmean", "setorder"))
})

# Keep s2 on: package functions such as list_nwis() buffer in lon/lat and
# assume s2 is on (metres). With s2 off the buffer is read as degrees.
sf::sf_use_s2(TRUE)

repo_root <- here::here()
source(file.path(repo_root, "R", "stage_io.R"))
for (f in setdiff(list.files(file.path(repo_root, "R"), pattern = "\\.R$", full.names = TRUE),
                  file.path(repo_root, "R", c("setup.R", "stage_io.R")))) {
  source(f)
}

# --- 1. Configuration --------------------------------------------------------

# Defaults for every setting. config/park.yml overrides these; anything missing
# from park.yml falls back to the value here.
config_defaults <- list(
  system_id     = NULL,
  wava_data_dir = "auto",
  out_dir       = "data/park",
  windows       = list(spinup = 1979, hist = c(1980, 2012), fut = c(2035, 2064),
                       hist_end = 2024, fut_end = 2099),
  aoi           = list(method = "auto", buffer_m = 1000, file = NULL),
  gauge         = list(site_no = "auto", max_dist_km = 50, min_years = 5, max_area_km2 = 500),
  wbm           = list(hock_coef = "auto", hock_grid = 1:6, PET_Method = "Oudin"),
  routing       = list(params = "auto", tau_q = NULL, tau_s = NULL, vs = NULL,
                       n_samples = 300, n_behavioral = 10),
  cfs           = list(skill_region = "auto"),
  demand        = list(use_per_visitor_gal = c(0.84, 2.5), system_share = "auto",
                       K_multipliers = c(1.05, 1.25, 1.5)),
  tank_gal      = "auto",
  modules       = list(noaa = "auto", groundwater = "auto", pods = "auto", tank = "auto",
                       fire = TRUE, spei = TRUE, extremes = TRUE, cold_days = TRUE)
)

config_path <- Sys.getenv("DEEP_DIVE_CONFIG", file.path(repo_root, "config", "park.yml"))
cfg <- utils::modifyList(config_defaults, yaml::read_yaml(config_path))
if (is.null(cfg$system_id)) stop("Set system_id in ", config_path)

is_auto <- function(x) is.null(x) || identical(x, "auto")

if (!is_auto(cfg$wava_data_dir)) options(wava.data_dir = cfg$wava_data_dir)
if (!dir.exists(wava_data_dir())) {
  stop("The shared WaVA data folder was not found at '", wava_data_dir(),
       "'. Set wava_data_dir in park.yml, options(wava.data_dir = ...) or WAVA_DATA_DIR.")
}

# --- 2. The water system -----------------------------------------------------

wsd_all <- suppressMessages(get_wsd())
system_rows <- wsd_all |>
  dplyr::filter(wsd_system_id == cfg$system_id)
if (nrow(system_rows) == 0) stop("system_id '", cfg$system_id, "' is not in the water systems database")

park_code   <- system_rows$park_unit[1]
system_name <- system_rows$water_system_name[1]
system_slug <- cfg$system_id

# --- 3. Paths ----------------------------------------------------------------

out_root   <- file.path(repo_root, cfg$out_dir, park_code, system_slug)
stage_dir  <- file.path(out_root, "stages")
cache_dir  <- file.path(out_root, "cache")
figs_dir   <- file.path(out_root, "figs")
tables_dir <- file.path(out_root, "tables")
for (d in c(stage_dir, cache_dir, figs_dir, tables_dir)) dir.create(d, recursive = TRUE, showWarnings = FALSE)

# --- 4. Windows and units ----------------------------------------------------

spinup_yr <- cfg$windows$spinup
hist_yrs  <- unlist(cfg$windows$hist)
fut_yrs   <- unlist(cfg$windows$fut)
hist_end  <- cfg$windows$hist_end
fut_end   <- cfg$windows$fut_end

in_hist   <- function(yr) yr >= hist_yrs[1] & yr <= hist_yrs[2]
in_fut    <- function(yr) yr >= fut_yrs[1]  & yr <= fut_yrs[2]
in_window <- function(yr) in_hist(yr) | in_fut(yr)

gal_to_cf  <- 0.133681
cf_to_gal  <- 1 / gal_to_cf
cfs_to_gpd <- 86400 * cf_to_gal

# Convert between runoff depth (in/day) over an area (km2) and discharge (cfs)
in_day_to_cfs <- function(in_day, area_km2) in_day / 12 * area_km2 * 1.0764e7 / 86400
cfs_to_in_day <- function(cfs, area_km2)    cfs * 86400 * 12 / (area_km2 * 1.0764e7)

# --- 5. Palette and theme ----------------------------------------------------

pal <- list(black = "black", gold = "#dca237", lightblue = "#6eb2e4", teal = "#459a74",
            yellow = "#eee461", darkblue = "#3070ad", orange = "#c66426", pink = "#c07da5")
nps_pal <- list(blue = "#85b6dc", red = "#c5312a", grey = "#a9a9a9", lightgrey = "#dcdcdc")
cf_colors <- c(Historical = nps_pal$grey, Drier = nps_pal$red, Wetter = nps_pal$blue)

scale_fill_cf  <- function(...) scale_fill_manual("",  values = cf_colors, ...)
scale_color_cf <- function(...) scale_color_manual("", values = cf_colors, ...)

theme_wsva <- function(...) {
  theme_bw(...) +
    theme(legend.position = "bottom",
          legend.margin = margin(t = -10, b = 0, l = 0, r = 0),
          strip.background = element_rect(fill = "gray95"),
          strip.text = element_text(face = "bold"))
}

# --- 6. Helpers --------------------------------------------------------------

# Download once, then reuse the saved copy in this system's cache folder.
# Rasters are saved as GeoTIFFs; everything else as .rds. Empty results are not
# saved, so the next run tries again.
cache_download <- function(name, expr, refresh = FALSE) {
  rds_path <- file.path(cache_dir, paste0(name, ".rds"))
  tif_path <- file.path(cache_dir, paste0(name, ".tif"))
  if (!refresh && file.exists(tif_path)) return(terra::rast(tif_path))
  if (!refresh && file.exists(rds_path)) return(readRDS(rds_path))
  out <- expr
  if (is.null(out) || (is.atomic(out) && all(is.na(out))) ||
      (is.data.frame(out) && nrow(out) == 0)) {
    warning("cache_download('", name, "'): download returned no data; not saved")
    return(out)
  }
  if (inherits(out, "RasterLayer")) out <- terra::rast(out)
  if (inherits(out, "SpatRaster")) {
    terra::writeRaster(out, tif_path, overwrite = TRUE)
    return(terra::rast(tif_path))
  }
  saveRDS(out, rds_path)
  out
}

save_table <- function(df, name) {
  out <- as.data.frame(df)
  if (inherits(df, "sf")) out <- sf::st_drop_geometry(df)
  readr::write_csv(out, file.path(tables_dir, paste0(name, ".csv")))
  invisible(df)
}

save_fig <- function(plot, name, width = 7.5, height = 4, dpi = 300) {
  ggsave(file.path(figs_dir, paste0(name, ".png")), plot, width = width, height = height, dpi = dpi)
  invisible(plot)
}

# --- 7. Decisions ------------------------------------------------------------
#
# Every choice the template makes for you goes through decide() or
# log_decision(). Each one is written to tables/decisions.csv with the rule
# that produced it, so a reader can see what was chosen and why, and can
# override it in config/park.yml.
#
#   decide("gauge_site_no", cfg$gauge$site_no, "nearest eligible gauge", <rule>)
#     -> if park.yml sets gauge: site_no, use that value;
#        otherwise run <rule>, record the result, and return it.

# Name the stage that is running, so decisions are filed under it.
start_stage <- function(name) {
  assign("stage_name", name, envir = .GlobalEnv)
  invisible(name)
}

# Record a decision the template made (or that park.yml overrode).
# Each call replaces the row with the same key in tables/decisions.csv.
log_decision <- function(key, value, rule, overridden = FALSE) {
  path <- file.path(tables_dir, "decisions.csv")
  row <- tibble::tibble(key = key, value = paste(format(value), collapse = ", "),
                        rule = if (overridden) "set in park.yml" else rule,
                        stage = get0("stage_name", envir = .GlobalEnv, ifnotfound = NA_character_),
                        time = format(Sys.time(), "%Y-%m-%d %H:%M"))
  old <- if (file.exists(path)) readr::read_csv(path, show_col_types = FALSE,
                                                 col_types = readr::cols(.default = "c")) else NULL
  new <- dplyr::bind_rows(dplyr::filter(old %||% row[0, ], key != !!key), row)
  readr::write_csv(new, path)
  message("Decision: ", key, " = ", row$value, " (", row$rule, ")")
  invisible(value)
}

# Use the park.yml value if it is set, otherwise run the rule and log it.
decide <- function(key, configured, rule, default_expr) {
  if (!is_auto(configured)) return(log_decision(key, configured, rule, overridden = TRUE))
  log_decision(key, default_expr, rule)
}

# Table of the decisions made in this stage (shown at the end of each stage).
show_decisions <- function(stage = get0("stage_name", envir = .GlobalEnv)) {
  path <- file.path(tables_dir, "decisions.csv")
  if (!file.exists(path)) return(invisible(NULL))
  readr::read_csv(path, show_col_types = FALSE, col_types = readr::cols(.default = "c")) |>
    dplyr::filter(stage == !!stage) |>
    dplyr::select(Decision = key, Value = value, Rule = rule) |>
    knitr::kable()
}

`%||%` <- function(a, b) if (is.null(a)) b else a

knitr::opts_chunk$set(echo = TRUE, message = FALSE, warning = FALSE,
                      fig.width = 8, fig.height = 4.5)

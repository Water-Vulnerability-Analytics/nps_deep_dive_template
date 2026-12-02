# Site and supply helpers: the default rules for the AOI, the gauge and the
# optional modules. See docs/plan.md section 7.

surface_types <- c("river/stream", "lake/reservoir", "surface water", "diversion")

# Classify a supply from its database source types.
supply_kind <- function(source_types) {
  st <- tolower(source_types)
  if (any(st %in% surface_types | grepl("river|stream|creek|lake|reservoir", st))) return("surface")
  if (any(grepl("spring", st))) return("spring")
  if (any(grepl("groundwater|well", st))) return("groundwater")
  "unknown"
}

# The supply point(s) for the system: database rows with coordinates, without hauled water.
system_supply_points <- function(rows) {
  rows |>
    sf::st_drop_geometry() |>
    dplyr::filter(!tolower(source_type) %in% "hauled") |>
    tidyr::drop_na(source_longitude, source_latitude) |>
    dplyr::distinct(source_longitude, source_latitude, .keep_all = TRUE) |>
    sf::st_as_sf(coords = c("source_longitude", "source_latitude"), crs = 4326, remove = FALSE)
}

# Upstream NHDPlus basin for the reach at a point (NLDI comid basin).
comid_basin <- function(pt) {
  comid <- nhdplusTools::discover_nhdplus_id(sf::st_geometry(pt)[1])
  basin <- nhdplusTools::get_nldi_basin(list(featureSource = "comid", featureID = as.character(comid)))
  basin |> sf::st_transform(4326) |> dplyr::mutate(comid = comid)
}

# Area of interest above the supply.
#   surface water: comid basin of the intake's reach (largest if several intakes)
#   spring/groundwater: a buffer around the sources
supply_aoi <- function(points, kind, method = "auto", buffer_m = 1000, file = NULL) {
  if (method == "auto") method <- if (kind == "surface") "nldi_comid" else "buffer"
  aoi <- switch(method,
    nldi_comid = {
      surf <- points |> dplyr::filter(sapply(source_type, supply_kind) == "surface")
      if (nrow(surf) == 0) surf <- points
      basins <- lapply(seq_len(nrow(surf)), function(i) comid_basin(surf[i, ]))
      basins[[which.max(sapply(basins, function(b) as.numeric(sf::st_area(b))))]]
    },
    buffer = points |> sf::st_transform(5070) |> sf::st_buffer(buffer_m) |>
      sf::st_union() |> sf::st_as_sf() |> sf::st_transform(4326),
    file = sf::read_sf(file) |> sf::st_transform(4326) |> sf::st_union() |> sf::st_as_sf(),
    stop("Unknown aoi method: ", method)
  )
  aoi <- sf::st_as_sf(sf::st_geometry(aoi)) |> sf::st_make_valid()
  sf::st_geometry(aoi) <- "geometry"
  aoi |> dplyr::mutate(name = "supply_aoi", method = method,
                       area_km2 = as.numeric(units::set_units(sf::st_area(aoi), "km^2")))
}

# Candidate USGS gauges with daily discharge near the supply, ranked by distance.
# A candidate must have at least `min_years` complete water years inside the
# historical WBM run and a basin no larger than `max_area_km2`.
rank_gauges <- function(pt, max_dist_km = 50, min_years = 5, max_area_km2 = 500,
                        run_years = c(1980, 2024)) {
  pt_poly <- pt |> sf::st_transform(5070) |> sf::st_buffer(10) |> sf::st_transform(4326)
  nw <- list_nwis(aoi = pt_poly, dist = max_dist_km * 1000) |>
    dplyr::filter(data_type_cd == "dv", code == "00060") |>
    dplyr::distinct(site_no, .keep_all = TRUE)
  nw$dist_km <- as.numeric(sf::st_distance(sf::st_transform(nw, 4326), sf::st_transform(pt, 4326)))[seq_len(nrow(nw))] / 1000
  nw <- nw |> dplyr::filter(dist_km <= max_dist_km)
  site_info <- suppressWarnings(dataRetrieval::readNWISsite(nw$site_no)) |>
    dplyr::select(site_no, station_nm, drain_area_va)
  nw |>
    dplyr::left_join(site_info, by = "site_no") |>
    dplyr::mutate(
      begin_date = as.Date(begin_date), end_date = as.Date(end_date),
      overlap_start = pmax(begin_date, as.Date(paste0(run_years[1] - 1, "-10-01"))),
      overlap_end   = pmin(end_date,   as.Date(paste0(run_years[2], "-09-30"))),
      overlap_wy    = pmax(0, floor(as.numeric(overlap_end - overlap_start) / 365.25)),
      area_km2      = drain_area_va * 2.58999,
      eligible      = overlap_wy >= min_years & !is.na(area_km2) & area_km2 <= max_area_km2
    ) |>
    dplyr::arrange(dplyr::desc(eligible), dist_km)
}

# Which optional modules run. A park.yml value of true/false always wins.
resolve_modules <- function(mods, kind, state, tank_gal) {
  pod_states <- c("CO", "UT", "MT")
  rule <- list(
    noaa        = list(TRUE,                     "on by default"),
    groundwater = list(kind %in% c("groundwater", "spring"), "on for groundwater and spring sources"),
    pods        = list(any(state %in% pod_states), "on in states with a working get_pod_* function (CO, UT, MT)"),
    tank        = list(!is.na(tank_gal) && tank_gal > 0, "on when the tank capacity is known")
  )
  for (m in names(mods)) {
    if (is_auto(mods[[m]]) && m %in% names(rule)) {
      mods[[m]] <- log_decision(paste0("module_", m), rule[[m]][[1]], rule[[m]][[2]])
    } else {
      log_decision(paste0("module_", m), isTRUE(mods[[m]]), "set in park.yml", overridden = TRUE)
      mods[[m]] <- isTRUE(mods[[m]])
    }
  }
  mods
}

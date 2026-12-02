# Climate and water balance helpers.

# GCMs available in both MACA and the NPS WBM gridded dataset (CEBR list), with both RCPs.
wbm_gcm_models <- c("inmcm4", "NorESM1-M", "MRI-CGCM3", "MIROC5", "MIROC-ESM-CHEM",
                    "IPSL-CM5A-LR", "HadGEM2-CC365", "GFDL-ESM2G", "CanESM2",
                    "CSIRO-Mk3-6-0", "CNRM-CM5", "CCSM4", "BNU-ESM")
wbm_gcms <- as.vector(outer(wbm_gcm_models, c("rcp45", "rcp85"), paste, sep = "."))

# GCM skill table (CCRP automated climate futures) for one region.
gcm_skill <- function(region) {
  readr::read_delim("https://raw.githubusercontent.com/rossyndicate/CCRP_automated_climate_futures/master/data/general/GCM_skill_by_region.txt",
                    show_col_types = FALSE) |>
    dplyr::filter(Region == region) |>
    dplyr::mutate(GCM = dplyr::recode(GCM, "HadGEM2-ES." = "HadGEM2-ES365.", "HadGEM2-CC." = "HadGEM2-CC365.")) |>
    tidyr::crossing(RCP = c("rcp45", "rcp85")) |>
    dplyr::mutate(GCM = paste0(GCM, RCP), Skill = ifelse(Rank > 18, "Low Skill", "High Skill")) |>
    dplyr::select(GCM, Rank, Region, Skill)
}

# gridMET for a polygon: daily area-weighted climate, the grid cells and their centre points.
# get_climate_historic() writes its grid to the global environment (like issue A4), so it is
# collected from there.
download_hist_climate <- function(poly, name, start, end) {
  clim <- get_climate_historic(sf = dplyr::mutate(sf::st_as_sf(sf::st_geometry(poly)), name = name),
                               col_name = "name", start = start, end = end,
                               vars = c("tmmx", "tmmn", "pr"), exact = TRUE, return_grid = TRUE) |>
    dplyr::mutate(GCM = "GridMET")
  grid <- get("aoi_gridmet_grid", envir = .GlobalEnv)
  list(clim = clim, grid = grid)
}

# MACA for a polygon, one GCM at a time. Each GCM is cached on its own and
# retried, so a dropped connection to the MACA server costs one GCM, not all
# of them. get_climate_future() reports a failed download as an unrelated join
# error ("'by' must specify a uniquely valid column"; package issue E9).
download_future_climate <- function(poly, name, gcms, start, end, pts, tries = 3) {
  purrr::map_dfr(gcms, function(g) {
    cache_download(paste0("clim_fut_", name, "_", g), {
      out <- NULL
      for (i in seq_len(tries)) {
        out <- tryCatch(
          get_climate_future(sf = dplyr::mutate(sf::st_as_sf(sf::st_geometry(poly)), name = name),
                             col_name = "name", start = start, end = end, GCM = g,
                             exact = TRUE, gridmet_points = pts) |>
            dplyr::mutate(GCM = paste0(GCM, ".", RCP)) |>
            dplyr::select(-dplyr::any_of(c("Ensemble", "RCP"))),
          error = function(e) { message(g, " attempt ", i, " failed: ", conditionMessage(e)); NULL })
        if (!is.null(out)) break
        Sys.sleep(30)
      }
      if (is.null(out)) stop("MACA download failed for ", g, " after ", tries, " attempts; rerun the stage to retry")
      out
    })
  })
}

clim_points <- function(clim) {
  clim |>
    dplyr::ungroup() |>
    dplyr::distinct(x, y, area_weight) |>
    sf::st_as_sf(coords = c("x", "y"), crs = 4326, remove = FALSE)
}

# Run the NPS WBM over a polygon. Settings follow CEBR except the Hock coefficient.
run_wbm <- function(clim, pts, poly, grid, hock_coef, PET_Method = "Oudin",
                    ret_final_cond = FALSE, use_final = FALSE, param_list = NULL) {
  run_NPS_WBM_points(points = pts, climate_data = clim, Direct_Frac = 0, Return_Rate = 1,
                     PET_Method = PET_Method, hock_coef = hock_coef, Snowpack.Init = 0,
                     Soil.Init = 0, Shade.Coeff = 1, T.Base = 0, Soil_mult = 1, PET_mult = 1,
                     area_weighted = TRUE, aoi = poly, grid = grid,
                     ret_final_cond = ret_final_cond, use_final = use_final,
                     param_list = param_list, aggregate = TRUE)
}

# Future-minus-baseline differentials for every GCM (CEBR gcm_differentials, trimmed).
wbm_differentials <- function(wbm_all) {
  stats <- wbm_all |>
    dplyr::mutate(year = lubridate::year(date),
                  period = dplyr::case_when(in_hist(year) & GCM == "GridMET" ~ "Baseline",
                                            in_fut(year) & GCM != "GridMET" ~ "Future")) |>
    dplyr::filter(!is.na(period)) |>
    dplyr::group_by(GCM, period) |>
    dplyr::summarize(mean_precip_in = mean(precip_in_wbm) * 365.25,
                     mean_tmean_C   = mean(tmean_C),
                     mean_runoff_in = mean(runoff_in_wbm) * 365.25,
                     mean_aet_in    = mean(aet_in_wbm) * 365.25,
                     .groups = "drop")
  base <- dplyr::filter(stats, period == "Baseline")
  stats |>
    dplyr::filter(period == "Future") |>
    dplyr::mutate(delta_precip_in = mean_precip_in - base$mean_precip_in,
                  delta_tmean_C   = mean_tmean_C   - base$mean_tmean_C,
                  delta_runoff_in = mean_runoff_in - base$mean_runoff_in,
                  delta_aet_in    = mean_aet_in    - base$mean_aet_in,
                  RCP = stringr::str_sub(GCM, -5))
}

# Pick the Drier and Wetter futures. Uses npswava::select_cfs_deep_dive(); if it
# errors (issues A1/A2), falls back to the same idea done directly: among the
# GCMs warming more than the median, Hot Wet = largest precipitation increase
# and Hot Dry = largest decrease.
pick_cfs <- function(diffs, region) {
  out <- tryCatch({
    s <- select_cfs_deep_dive(df = diffs, x = "delta_tmean_C", y = "delta_precip_in",
                              x_name = "Temp (C)", y_name = "Precip (in)",
                              high_x = "Hot", low_x = "Warm", high_y = "Wet", low_y = "Dry",
                              to_plot = TRUE, region = region, highlight = c("Hot Dry", "Hot Wet"))
    sel <- s[[1]] |> dplyr::filter(CF %in% c("Hot Wet", "Hot Dry")) |>
      dplyr::distinct(GCM, CF)
    if (!all(c("Hot Wet", "Hot Dry") %in% sel$CF)) stop("select_cfs_deep_dive() did not return both Hot Wet and Hot Dry")
    list(cfs = sel, plot = s[[2]], rule = "npswava::select_cfs_deep_dive()")
  }, error = function(e) {
    message("select_cfs_deep_dive() failed (", conditionMessage(e), "); using the fallback rule")
    hot <- dplyr::filter(diffs, delta_tmean_C >= stats::median(delta_tmean_C))
    sel <- dplyr::bind_rows(
      dplyr::slice_max(hot, delta_precip_in, n = 1) |> dplyr::mutate(CF = "Hot Wet"),
      dplyr::slice_min(hot, delta_precip_in, n = 1) |> dplyr::mutate(CF = "Hot Dry")) |>
      dplyr::select(GCM, CF)
    p <- ggplot(diffs, aes(delta_tmean_C, delta_precip_in)) + geom_point(color = "grey50") +
      geom_point(data = dplyr::left_join(sel, diffs, by = "GCM"), aes(color = CF), size = 4) +
      ggrepel_or_text(diffs) + labs(x = "Change in temperature (C)", y = "Change in precipitation (in)") + theme_wsva()
    list(cfs = sel, plot = p, rule = "fallback: warmer-than-median GCMs, wettest and driest")
  })
  out$cfs <- out$cfs |> dplyr::mutate(CF = ifelse(CF == "Hot Wet", "Wetter", "Drier"))
  out
}

ggrepel_or_text <- function(d) geom_text(data = d, aes(label = GCM), size = 2, vjust = -0.8, color = "grey40")

# Function renames and new functions (running list)

For Appendix B of the best practices guide (`Deep_Dive_General`). Update this list whenever a function is renamed, added or moved.

## Renamed when moved from park `src/` into the packages

| Old name (park `src/`) | New name | Package |
| --- | --- | --- |
| `getParkBoundary` | `get_park_boundary` | npswavacore |
| `getParkSystem` | `get_park_system` | npswavacore |
| `getUnitVisitation` | `get_unit_visitation` | npswavacore |
| `get_wsd` | `get_wsd` (now takes `path`) | npswavacore |
| `getBuildings` | `get_buildings` | npswava |
| `getNOAA` | `get_noaa` | npswava |
| `getOvernightStays` | `get_overnight_stays` | npswava |
| `getSNOTEL` | `get_snotel` | npswava |
| `getXYWatersheds` | `get_xy_watersheds` | npswava |
| `listNWIS` | `list_nwis` | npswava |
| `mapNHDPlusHR` | `map_nhdplus_hr` | npswava |
| `getPODCalifornia` | `get_pod_california` | npswava |
| `getPODColorado` | `get_pod_colorado` | npswava |
| `getPODNevada` | `get_pod_nevada` | npswava |
| `getPODNewMexico` | `get_pod_new_mexico` | npswava |
| `getPODUtah` | `get_pod_utah` | npswava |
| `getWaterRightsMontana` | `get_water_rights_montana` | npswava |
| `getWaterSuppliersUtah` | `get_water_suppliers_utah` | npswava |
| `getWaterUseUtah` | `get_water_use_utah` | npswava |
| `ID.redundant.gcm` (internal) | `id_redundant_gcm` (internal) | npswava |

## Unchanged names

`add_gw_meta`, `aquifer_volume`, `baseflow_eckhardt`, `calc_water_year`, `get_aoi_source`, `get_climate_future`, `get_climate_historic`, `get_rockd`, `get_rockd_aoi`, `get_surficial_geology`, `make_ym`, `nldi_finder`, `select_cfs_deep_dive`, and all `npswbm` functions (`nps_wbm`, `run_NPS_WBM_points`, `runoff_routing_gw`, `runoff_routing_snow_fun`, `test_model_fit`, `get30yearWBMGridMET`, `getHistoricWBMDayMET`, …).

## New functions in this template

Written in this template's `R/` folder (2026-11-30). They move to a package once stable.

| Function | File | What it does |
| --- | --- | --- |
| `cache_download`, `save_table`, `save_fig` | `R/setup.R` | CEBR helpers, now writing to the system's own folders |
| `log_decision`, `decide` | `R/setup.R` | record each default rule (or park.yml override) in `tables/decisions.csv` |
| `start_stage`, `show_decisions` | `R/setup.R` | tag decisions with the stage that made them, and print that stage's decisions at the end of its report |
| `save_stage`, `load_stage` | `R/stage_io.R` | per-stage `.rds` outputs in place of one `.RData` workspace |
| `supply_kind`, `system_supply_points` | `R/site.R` | classify the supply and get its points from the water systems database |
| `comid_basin`, `supply_aoi` | `R/site.R` | AOI rule: NLDI comid basin for surface water, buffer for springs and wells |
| `rank_gauges` | `R/site.R` | gauge rule: nearest gauge with enough overlapping years and a small enough basin |
| `resolve_modules` | `R/site.R` | switch optional modules on or off from the source type and state |
| `gcm_skill`, `download_hist_climate`, `download_future_climate`, `clim_points`, `run_wbm`, `wbm_differentials`, `pick_cfs` | `R/climate.R` | climate download, WBM run and climate future selection (with a fallback if `select_cfs_deep_dive()` fails) |
| `KGE`, `KGE_log`, `objective`, `fit_stats` | `R/calibration.R` | Kling-Gupta efficiency on flow and log flow (issue B3), their mean as the fitting score for Hock and routing, and fit statistics |
| `route`, `calibrate_routing`, `route_ensemble` | `R/calibration.R` | automatic routing calibration and the low/high envelope |

## Proposed new functions (not written)

To be named once Kristen decides where they go: SPEI-6 by CF, 3-day extremes, tank mass balance, D:S / S:D ratios, visitation projection (from MORA `project_visitation`), WHP percentile, Gao fire probability, Hock calibration, routing calibration ensemble, `KGE`, a groundwater-level download (USGS Water Data API), `get_nps_tiles_token` / `get_nps_basemap`, and `render_map_3d`.

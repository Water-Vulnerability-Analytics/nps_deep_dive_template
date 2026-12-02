# Deep dive template: gap analysis and proposed structure (first pass)

Status: draft for Kristen's review, 2026-11-10. Nothing has been built yet.

## What I looked at

| Source | Version inspected |
| --- | --- |
| `npswavacore` | GitHub `main` @ `deae42c` (0.1.0). Installed locally. |
| `npswava` | GitHub `main` @ `10bcc20` (0.1.0). Not installed locally. |
| `npswbm` | GitHub `main` @ `33bc143` (0.1.0). Not installed locally. |
| Old template | `nps_water_vulnerability/Reports/Example_Deep_Dive.Rmd` (3,483 lines) |
| CEBR | `CEBR_WSVA/Reports/CEBR_Deep_Dive.Rmd` (4,714 lines) and `src/` |
| MORA | `MORA_Paradise_WSVA/Reports/MORA_Deep_Dive_workflow.Rmd` (8,766 lines), `report_setup.R` and `src/` |
| GLAC, VALL, ZION | Section headers and `src/` listings only. Not read in depth. |

The packages were cloned read-only into a scratch folder to compare them. I made no changes to the packages or the park repositories. I ran no package functions yet, so "fails" below means a failure I could see by reading the code, not a test result.

## 1. Exported package functions

**npswavacore** (6): `get_park_boundary`, `get_park_system`, `get_unit_visitation`, `get_wsd`, `wava_data_dir`, `wava_data_path`

**npswava** (29): `add_gw_meta`, `aquifer_volume`, `baseflow_eckhardt`, `calc_water_year`, `get_aoi_source`, `get_buildings`, `get_climate_future`, `get_climate_historic`, `get_formation_info`, `get_noaa`, `get_overnight_stays`, `get_pod_california`, `get_pod_colorado`, `get_pod_nevada`, `get_pod_new_mexico`, `get_pod_utah`, `get_rockd`, `get_rockd_aoi`, `get_snotel`, `get_surficial_geology`, `get_water_rights_montana`, `get_water_suppliers_utah`, `get_water_use_utah`, `get_xy_watersheds`, `list_nwis`, `make_ym`, `map_nhdplus_hr`, `nldi_finder`, `select_cfs_deep_dive`

**npswbm** (36): `nps_wbm`, `run_NPS_WBM_points`, `get_nps_wbm_params`, `load_wbm_rasters`, `runoff_routing_gw`, `runoff_routing_snow_fun`, `test_model_fit`, `get_future_wbm`, `get_wbm_aoi`, `get_wbm_grids`, `get30yearWBMGridMET`, `getHistoricWBMDayMET`, the WBM components (`get_AET`, `get_GDD`, `get_OudinPET`, `get_daylength`, `get_freeze`, `get_melt`, `get_rain`, `get_snow`, `get_snowpack`, `get_soil`, `get_storage`, `ET_Hamon_daily`, `ET_PenmanMonteith_daily`), the fit metrics (`COD`, `MAE`, `NSE`, `PBIAS`, `RMSE`, `RSR`, `SSE`) and a re-exported `%>%`.

Renamed functions (camelCase to snake_case) are listed in [`function_renames.md`](function_renames.md) for Appendix B of the best practices guide.

## 2. Section map: old template, CEBR and MORA to package functions

"Inline" means the code is written in the Rmd chunk. "src" means a park `src/` file that has no package equivalent.

| Stage / analysis | Old template | CEBR | MORA | Package function | Gap |
| --- | --- | --- | --- | --- | --- |
| Setup, packages, palettes, windows | `setup` chunk | `setup` chunk + inline helpers (`in_hist`, `in_fut`, `cache_download`, `save_table`) | `report_setup.R` (`theme_wsva`, validated palette) | none | **No function yet.** The window helpers, caching, palette and theme belong in the template or a package. |
| Park boundary | `getParkBoundary` | same | same | `npswavacore::get_park_boundary` | Rename only |
| Water supply database | `get_wsd`/xlsx | reads xlsx directly | `get_wsd` | `npswavacore::get_wsd` | Package version takes `path`; park version hard-codes it |
| Springs, wells, site visit data | — | inline, park-specific | inline | none | Park-specific; leave as a stub |
| Watersheds | `getXYWatersheds` | `getXYWatersheds`, `getAOIWatersheds` | `delineate_watershed` (lidar), `extract_stream_profile` | `get_xy_watersheds` | `getAOIWatersheds`, `delineate_watershed`, `extract_stream_profile`, `extract_mainstem_path`, `delineate_streamlines` have **no function yet** |
| Flowlines (NHDPlus HR) | `mapNHDPlusHR` | same | same | `map_nhdplus_hr` | Rename only |
| Geology | inline (NPS GRI gdb) | inline + well logs | inline + `get_rockd`, profiles | `get_rockd`, `get_rockd_aoi`, `get_surficial_geology`, `get_formation_info`, `aquifer_volume` | The GRI geodatabase read and the geology figure are inline |
| Buildings | — | — | `getBuildings` | `get_buildings` | Rename only |
| NOAA stations | `getNOAA` | same | same | `get_noaa` | `rnoaa` is archived on CRAN (it installs from GitHub) and NOAA retired the v2 API it uses. **Possible failure; test first.** |
| SNOTEL | `getSNOTEL` | `getSNOTEL` **rewritten for the NRCS AWDB REST API** | `getSNOTEL` (soilDB, same as package) | `get_snotel` (soilDB `fetchSCAN`) | **Park newer than package.** Port the CEBR AWDB version. |
| USGS surface water | `listNWIS` + inline | same | same | `list_nwis`, `nldi_finder` | Download and normalization are inline |
| USGS groundwater | inline `readNWISgwl` | inline, **moved to the USGS Water Data API** because `readNWISgwl()` was retired | inline | `add_gw_meta` | **Old template fails** (retired function). No groundwater-level download function yet. |
| Baseflow | `baseflow_eckhardt` | — | `baseflow_eckhardt` | `baseflow_eckhardt` | OK |
| Points of diversion / water rights | `get*POD` by state | same | — | `get_pod_*`, `get_water_rights_montana`, `get_water_suppliers_utah`, `get_water_use_utah` | No wrapper picks the right state function; CEBR builds a lookup inline. No WA, AZ, WY, ID, OR. |
| GCM skill screen + CF selection | `select_cfs_deep_dive` | same, CF relabel inline | same, plus `select_climate_cells` (src) | `select_cfs_deep_dive` | Possible bug, see section 3. `select_climate_cells` has **no function yet**. |
| Historical and future climate | `get_climate_historic`/`_future` | same, cached | same | `get_climate_historic`, `get_climate_future` | Same logic (base pipe refactor only) |
| WBM run | `run_NPS_WBM_points` | same, `hock_coef = 2` fixed | same | `nps_wbm`, `run_NPS_WBM_points` | **Park newer than package**, see section 3 |
| Hock melt calibration to SNOTEL | — | not done (fixed at 2) | `hock_calibration` chunk, inline | none | **No function yet.** Shared methods say Hock is calibrated to SNOTEL; only MORA does it. |
| Differentials (future minus baseline) | inline | inline | inline | none | **No function yet** |
| Runoff routing | `runoff_routing_gw` | `run_routing_gw` wrapper, calibrated `tau_q`/`tau_s`, low/central/high bounds | `routing_nse`, `route_ensemble`, unit converters, Nisqually check against VIC | `runoff_routing_gw`, `runoff_routing_snow_fun`, `test_model_fit`, `NSE`… | Calibration and ensemble wrappers are inline. CEBR has `KGE`, the package does not. |
| Visitation: logistic + GAM projection | inline (`logistic`, `monthly_vis_model`, `annual_vis_model`, `compare_models`, `proj_vis`) | inline, refined (`fit_vis_logistic`, `fit_smooth_logistic`, `get_metrics`) | `project_visitation()` + `calc_monthly_proportions()` in src | `get_unit_visitation` (download only) | **No function yet.** MORA's `project_visitation()` is the closest to a package function. |
| Water use / demand | inline | inline, low/mid/high per-visitor rates | inline, metered use, leak check, per-visitor use | `get_water_use_utah` (UT only) | **No function yet** |
| Supply vs demand (D:S, S:D) | inline | inline | inline | none | **No function yet** |
| Tank mass balance | inline (`sup_dem_tank_storage`) | inline `run_tank`, `calc_storage_details`, carries over month to month | inline `calc_storage_details`; `storage_check` in src | none | **No function yet.** CEBR's continuous simulation is the newest. |
| SPEI-6 drought | inline, **double-aggregation bug** | inline `calc_spei_cf`, baseline 1980–2012, caps ±3 | inline `calc_spei_cf`, **fixes the double aggregation and the Hist/future overlap**, consecutive-month guard | none | **No function yet; the three versions disagree.** See section 3. |
| Snow drought | — | — | `calc_snow_drought_season` (src) | none | **No function yet** (optional) |
| Snow persistence, ENSO | — | — | inline | none | Optional, MORA-specific |
| Extremes (3-day sum ≥ hist p99) | inline, copy-pasted twice | `make_extreme_event_fig()` helper | inline, copy-pasted twice | none | **No function yet.** CEBR's helper is the newest. |
| Annual runoff variability, dry/wet streaks | inline | inline `max_run_yrs` | inline | none | `streak_finder` in MORA src is unused |
| Seasonality, snowmelt timing | inline | inline `seasonal_boxplot` | inline | none | **No function yet** |
| Fire: perimeters, NLCD forest | inline | inline | inline `burned_share` | none | **No function yet** |
| Fire: Gao 2021 probability, pyrome | inline | inline | inline | none | **No function yet** |
| Fire: WHP percentile and % High | inline | inline | inline | none | **No function yet** |
| Cold days | inline | inline | inline | none | **No function yet** |
| Tables 1–4 | inline | inline, `save_table` | inline | none | Template code |
| Site figure + NPS basemap | `figure_2` | inline | `get_nps_basemap`, `geom_nps_basemap` (src `nps_basemap.R`) | none | **No function yet.** `get_nps_tiles_token()` lives in CEBR `src/nps_basemap.R`. |
| 3D site figure | — | `3D_Map.Rmd` + `src/map_3d.R` | `MORA_3D_Catchment.Rmd` | none | **No function yet** (`render_map_3d`, `map3d_layer`, `map3d_view`, `map3d_callout`) |
| Save workspace | `save.image` | `save.image` + `cache_download` per input | `save.image` | none | The template should save each stage's outputs as `.rds` (see section 4) |

GLAC, VALL and ZION add no analyses that CEBR or MORA lack, except ZION's isotope work and LOCA2 helpers (`download_raw_loca2`). I only checked their headers and `src/` listings, so this needs a second look.

## 3. Package code compared with the newer park versions

I compared each package file with its park `src/` copy after removing comments, namespace prefixes and pipe style. Most differences are only the snake_case rename, `pkg::` prefixes, the base pipe, and `wava_data_path()` in place of hard-coded `data/` paths. These are the real differences:

**The park version is newer (port into the packages):**

1. **`get_snotel`**: CEBR's `getSNOTEL` calls the NRCS AWDB REST API directly (`wcc.sc.egov.usda.gov/awdbRestApi`), in 5-year chunks with retries. The package and MORA still use `soilDB::fetchSCAN`. Find out why CEBR switched; I suspect `fetchSCAN` failed or timed out.
2. **`nps_wbm`**: CEBR and MORA have a `ROS` argument (rain-on-snow melt through `get_melt_ros`). The package has no `ROS` argument and no `get_melt_ros`. The park `src/NPS_WBM/` also has `get_ablation`, `get_deficit`, `get_runoff`, `get_rh`, `get_w`, `get_w_pet` and `ET_Thorn_monthly`, which the package does not have. Some of these may be unused.
3. **`run_NPS_WBM_points`**: the park version matches points with `round(x, 6)` and stops with a clear error when a point or GCM has no climate rows. The package compares floating-point coordinates exactly, which can silently return no rows.
4. **`KGE`**: in CEBR and MORA `Objective_Functions.R`, missing from `npswbm`.
5. **The old template's groundwater chunk** uses `readNWISgwl()`, which has been retired. CEBR's Water Data API version should become a package function.

**Possible failures seen in the package code (untested):**

6. **`select_cfs_deep_dive`, internal `id_redundant_gcm()`**: calls `dplyr::count(PCA$diagonals)$x` and `$freq`. That is `plyr::count`'s interface; `dplyr::count()` does not accept a bare vector and returns `n`, not `freq`. This branch only runs when one GCM is selected for two CFs, so it may never have run. The park `src` copy has the same code. The same function also has `if (missing_quadrants %in% ...)`, which errors in R ≥ 4.2 when more than one quadrant is missing.
7. **`npswbm::load_wbm_rasters`** assigns `dem`, `soil` and `jtemp` into the global environment with `<<-`. This works in an Rmd but is fragile inside a package and will fail `R CMD check` notes.
8. **`npswbm`** still uses `%>%` and re-exports it, while the other two packages moved to `|>`. This is a style difference, not a bug.
9. **`get_noaa`** relies on `rnoaa`, which is archived and uses the retired NOAA v2 web services. It needs a live test.
10. Tests are thin: `npswavacore` has 8 `test_that` blocks, `npswava` 7 and `npswbm` 6. Most check exports and golden cases, and none call the network functions.

**Analysis code that changed between the old template, CEBR and MORA (to settle before writing package functions):**

- **SPEI.** The old template sums to 6-month blocks and then calls `spei(scale = 2)` on a frequency-2 series, which aggregates twice and breaks the calendar-month fitting. It also anchors `ts()` at the end date, which shifts every value when Historical and future rows overlap. CEBR uses monthly data, `scale = 6`, a 1980–2012 reference period and caps values at ±3. MORA fixes the overlap, adds a consecutive-month check, and also uses the 1980–2012 reference period (`ref.start`/`ref.end` from `hist_yrs`). **Proposal:** one function that combines CEBR's reference period and cap with MORA's overlap fix and month check.
- **Extremes.** The old template and MORA filter the baseline with `year < hist_yrs[2]`, which drops 2012 from the inclusive 1980–2012 window. CEBR's helper uses `in_hist()` and fixes this. The old template also has duplicate chunk labels (`extreme_runoff_frequency` and `table_3` each appear twice), so it will not knit.
- **Hock coefficient.** CEBR uses a fixed `hock_coef = 2`. MORA calibrates it to SNOTEL. The shared methods say it is calibrated, so CEBR may need a note.
- **Tank.** CEBR runs a continuous simulation with carry-over and spill. The old template does not. CEBR's version should be the standard.
- **CF names.** These differ by park ("Drier"/"Wetter", "Less Snowy Dry"/"Snowy Wet", "Hot Dry"/"Warm Wet"). They should be a config value, not hard-coded in chunks.

## 4. Proposed repository structure

```
nps_deep_dive_template/
├── README.md                     how to start a new park
├── config/
│   └── park.yml                  all park inputs and module switches
├── R/                            template helpers not yet in a package
│   ├── setup.R                   packages, windows, palette, theme_wsva(), cache_download(), save_table()
│   └── stage_io.R                save_stage() / load_stage(): .rds per stage instead of one .RData
├── Reports/
│   ├── 00_setup.Rmd              child doc: reads park.yml and sources R/
│   ├── 01_site_supply.Rmd        boundary, WSD, supply points, AOI/watershed, flowlines, geology, PODs
│   ├── 02_observations.Rmd       NOAA, SNOTEL, NWIS surface water and groundwater, baseflow, park data
│   ├── 03_climate_wbm.Rmd        GCM screen, CF selection, climate download, Hock calibration, WBM, differentials
│   ├── 04_routing.Rmd            routing calibration and low/central/high ensemble
│   ├── 05_demand.Rmd             visitation projection, water use, demand
│   ├── 06_supply_demand.Rmd      D:S, S:D, tank mass balance
│   ├── 07_hazards.Rmd            SPEI-6, extremes, runoff variability, seasonality, cold days, fire (WHP, Gao)
│   ├── 08_tables_figures.Rmd     report tables and figures, site map
│   └── 09_map_3d.Rmd             render_map_3d() site figure
├── tests/
│   └── smoke_test.Rmd            runs every package function on the test park
├── docs/
│   ├── plan.md                   this file
│   └── function_renames.md       running list for Appendix B
└── data/park/<PARK>/             gitignored; stage outputs, Figs/, Tables/
```

How it works:

- Each numbered Rmd reads the previous stage's `.rds` outputs and writes its own. A stage can be rerun alone, and nobody has to load one large `.RData`.
- `park.yml` holds the park code, supply IDs, AOI method, state, CF labels, analysis windows, tank capacity, per-visitor use rates, routing parameters and a `modules:` block of `true`/`false` switches. Optional chunks use `eval = params$modules$tank`, so removing an analysis means changing one line.
- `get_nps_tiles_token()` reads the Mapbox token at run time. No token goes into any file.

**Core vs optional (proposal):**

| Core (every park) | Optional (switch in `park.yml`) |
| --- | --- |
| Boundary, WSD, supply points, AOI/watershed | Geology / Macrostrat / aquifer volume |
| GCM screen, CF selection, climate, WBM, differentials | NOAA stations |
| SPEI-6, extremes (precip; runoff when routed) | SNOTEL + Hock calibration (on for snow-dominated parks) |
| Visitation projection and demand | NWIS surface water / groundwater, baseflow |
| D:S and S:D ratios | Runoff routing (spring- or stream-fed supplies only) |
| Fire: WHP, Gao 2021, burned and forest fraction | Tank mass balance (supplies with storage) |
| Tables and figures, site map | Water rights / PODs (supported states only) |
| | Snow drought, snow persistence, cold days, seasonality / snowmelt timing |
| | 3D site figure; isotopes, sinkholes, turbidity (park-specific stubs) |

## 5. Decisions (Kristen, 2026-11-10)

| Question | Decision |
| --- | --- |
| Rmd split | Numbered stage Rmds plus `config/park.yml`, as in section 4 |
| Optional analyses | Core/optional split as proposed in section 4, with a `park.yml` switch for each optional module |
| Testing | Both: `testthat` in the packages and a smoke-test Rmd in this template |
| Package fixes | Issue list first; no package code changes until it has been reviewed |
| Test park | CEBR |
| New analysis functions | Write them in this template's `R/` for now; move them to a package once stable |
| Workspace | Per-stage `.rds` outputs in place of a single `save.image()` `.RData` |

## 6. Next steps

1. ~~Write the package issue list~~: done, see [`package_issues.md`](package_issues.md). Waiting for Kristen's review.
2. ~~Write `tests/smoke_test.Rmd`~~: done and run on CEBR. 93 calls passed and 10 failed, covering 6 functions. See section E of [`package_issues.md`](package_issues.md). The heavy run found that the WBM THREDDS server (`yellowstone.solutions/thredds`) returns 404, so `get_wbm_grids`, `get_future_wbm`, `get_wbm_aoi` and `getHistoricWBMDayMET` cannot run until it is back (issue E8). `get30yearWBMGridMET` passed.
3. Scaffold `config/park.yml`, `R/setup.R` and `R/stage_io.R`, then the stage Rmds in order, porting CEBR code and MORA's SPEI fix. Done for the SEKI Lodgepole example (2026-12-02): all seven stages run end to end and are written as walkthroughs (intro box, numbered steps with explanations and plots, and a per-stage decision table). Demand is still a placeholder. See section 7.

## 7. Template design: one input, default rules (2026-11-30)

Kristen's direction: apart from choosing the water system, the template should make no decisions that a person has to make. Each choice the CEBR report made by hand becomes a default rule. The rule runs automatically and is written to `tables/decisions.csv`, and any rule can be overridden in `config/park.yml`. In a real report most of these get revisited later, but the template must run as is.

The only required input is `system_id` (the `wsd_system_id` in the water systems database, e.g. `SEQU_WS_011`).

| Decision | CEBR (by hand) | Template default rule |
| --- | --- | --- |
| Park unit, state, region | typed in | From the database row for `system_id` (`park_unit`), then the NPS boundary |
| Supply points | filtered by hand | All database rows for `system_id` with coordinates, excluding hauled water |
| Area of interest (AOI) | recharge polygon picked by number (polygon 9) | Surface water: the NHDPlus upstream basin of the reach at the intake (NLDI `comid` basin). Groundwater or spring: a buffer around the source (default 1 km). The USGS split-catchment service is down (issue E2), so the comid basin is used. It can include a little area below the intake. |
| Stream gauge for routing | two gauges picked by number | The nearest USGS gauge with daily discharge, at least 5 complete water years overlapping the historical WBM run (1980–2024) and a basin no larger than 500 km², within 50 km. If the supply stream has no gauge, the nearest one is used and its calibrated parameters are transferred. |
| GCM skill region | `"SWR"` typed in | From the NPS region: PW → PWR, IM → SWR, SE → SER, otherwise the all-region mean |
| Climate futures | picked from the plot | `select_cfs_deep_dive()` on WBM deltas (2035–2064 vs 1980–2012); "Hot Wet" becomes Wetter and "Hot Dry" becomes Drier |
| Hock melt coefficient | 2, typed in | Grid search (1–6) against the gauge: the value whose routed flow fits best (mean of KGE on flow and on log flow, so low flows count) |
| Routing parameters | tau_q 24, tau_s 68, vs 0.5 by hand | Fitted to the gauge (mean of KGE on flow and on log flow) on area-normalized flow (in/day), then applied to the supply AOI |
| Low/high supply bounds | 0.5× and 1.5× scale factor | The envelope of the 10 best-fitting parameter sets |
| Visitation ceiling K | 0.8, 1.25 and 1.5 million, typed in | 1.05×, 1.25× and 1.5× the maximum observed annual visitation |
| Use per visitor | 0.84–2.5 gal (CEBR sources) | Same range by default; set it in `park.yml` |
| Share of park visitors served by the system | 100% (CEBR has one system) | The system's share of active storage capacity among the park unit's systems (storage is a rough proxy for demand). Flagged as a placeholder. |
| Tank capacity | typed in | `storage_capacity_gallons` from the database |
| Water rights / PODs | Utah function | Runs only for states whose `get_pod_*` function works (CO, UT, MT); otherwise skipped and logged |
| Optional modules | edited per park | Switched on or off automatically from the source type and state, and overridable in `park.yml` |

What the SEKI example will not have by Thursday: geology, SNOTEL (issue E1), CA water rights (issue E5), the 3D map, and the tables and figures stage.

Resolved: MORA's SPEI uses the 1980–2012 reference period. CEBR moved SNOTEL to the AWDB API because `soilDB::fetchSCAN()` no longer parses the service response (CEBR commit `038c1f3`).

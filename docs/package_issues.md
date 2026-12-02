# Package issue list (for review)

Status: draft for Kristen's review, 2026-11-10. No package code has been changed.

Package versions checked: `npswavacore` @ `deae42c`, `npswava` @ `10bcc20`, `npswbm` @ `33bc143` (GitHub `main`). Line numbers refer to those commits.

Evidence levels:
- **Confirmed**: I reproduced the error in R on a minimal input.
- **Read**: I found it by reading the code. It has not been run.
- **Untested**: it depends on an outside service and needs a live test.

Once reviewed, each item can become a GitHub issue in its package. Items marked "port" copy code that already works in a park repository.

## A. Bugs

### A1. `select_cfs_deep_dive()`: `id_redundant_gcm()` calls `dplyr::count()` on a vector
- **Package:** npswava, `R/select_cfs_deep_dive.R:242`
- **Evidence:** Confirmed. `dplyr::count(c("a","a","b"))` errors with "no applicable method for 'count' applied to an object of class 'character'". The code also reads `$x` and `$freq`, which are `plyr::count()` columns; `dplyr::count()` returns `n`.
- **When it fails:** only when the PCA picks the same GCM for two climate futures (the "redundant GCM" branch). The park `src/` copies have the same code, so no recent deep dive has gone through this branch.
- **Fix:** `tab <- table(PCA$diagonals); redundant.diag <- names(tab)[tab == 1]`, or use `dplyr::count()` on a data frame and read `n`.
- **Test:** a `testthat` case with a hand-made PCA table where one GCM fills two quadrants.

### A2. `select_cfs_deep_dive()`: `if (missing_quadrants %in% ...)` with more than one missing quadrant
- **Package:** npswava, `R/select_cfs_deep_dive.R:251`
- **Evidence:** Confirmed. In R 4.2 and later, `if()` on a logical vector longer than 1 is an error ("the condition has length > 1"). The package requires R 4.3.
- **When it fails:** when two or more climate-future quadrants have no GCM selected.
- **Fix:** loop over `missing_quadrants`, or use `any()`/`all()` depending on the intent. The next line also assigns `setdiff(...)`, which has the same length problem. **Kristen to confirm the intended behavior.**
- **Test:** a case with two empty quadrants.

### A3. `run_NPS_WBM_points()`: exact floating-point coordinate match
- **Package:** npswbm, `R/run_NPS_WBM_points.R:184-185`
- **Evidence:** Read. `dplyr::filter(x == points_params[i, x], y == points_params[i, y])` compares doubles exactly. If the climate grid and parameter points round differently, the filter returns zero rows and the run continues with an empty data frame.
- **Fix (port from CEBR/MORA `src/NPS_WBM/run_NPS_WBM_points.R`):** compare `round(x, 6)` and `round(y, 6)`, and `stop()` with a message naming the point and GCM when no rows match.
- **Test:** points that differ by 1e-9 should match, and a missing point and GCM combination should stop with the message.

### A4. `load_wbm_rasters()` writes into the global environment
- **Package:** npswbm, `R/load_wbm_rasters.R:37-67`
- **Evidence:** Read. It assigns `dem`, `soil`, `slope`, `aspect` and `jtemp` with `<<-`. Inside a package, `<<-` from a top-level function assigns in the global environment, which `R CMD check` flags. It also means other functions such as `get_nps_wbm_params()` depend on hidden globals.
- **Fix:** return a named list (or a `SpatRaster` stack), and pass it into `get_nps_wbm_params()`. Keep a deprecated wrapper for the old behavior if park Rmds rely on it.
- **Test:** the function returns the five layers and creates no new objects in `globalenv()`.
- **Note:** this changes the API, so it needs a decision before anyone starts. `npswava/R/get_rockd_aoi.R:115-116` also uses `<<-`, but inside a nested function, where it only changes the enclosing function's variables. That is probably fine; check it.

## B. Ports from the park repositories (the park code is newer)

### B1. `get_snotel()`: `soilDB::fetchSCAN()` no longer parses the service response
- **Package:** npswava, `R/get_snotel.R:77`
- **Evidence:** CEBR's `src/getSNOTEL.R` says `fetchSCAN()` "no longer parses the current service response". CEBR commit `038c1f3` ("Fix snotel function - broken") replaced it with direct calls to the NRCS AWDB REST API (`https://wcc.sc.egov.usda.gov/awdbRestApi/services/v1/data`), one site at a time in 5-year chunks with `httr::RETRY`. MORA's `src` copy still uses `fetchSCAN()`. **Untested in the package, but probably broken.**
- **Fix (port from CEBR):** use the CEBR version. Its output keeps the old column layout (`Site`, `Name`, `Date`, `value`, `sensor.id`, `water_year`). Add `httr` and `jsonlite` to Imports.
- **Test:** a recorded or mocked AWDB response for the offline test, plus a live smoke test on Brian Head SNOTEL (CEBR).

### B2. `nps_wbm()`: no rain-on-snow option
- **Package:** npswbm, `R/nps_wbm.R:107`
- **Evidence:** Read. The CEBR and MORA `src/NPS_WBM/nps_wbm.R` versions have `ROS = FALSE`. With `ROS = TRUE` they call `get_melt_ros()`, which raises the Hock factor by `0.0125 × rain` on days when it rains and the snowpack is melting (based on USACE / SNOW-17). Neither deep dive Rmd sets `ROS = TRUE`, so results with the default do not change.
- **Fix (port):** add the `ROS` argument and `get_melt_ros()`. **Kristen to decide whether ROS should be supported or left out.**
- **Test:** `ROS = FALSE` matches the current output exactly; with `ROS = TRUE` and no rain it gives the same melt.

### B3. `KGE()` is missing from npswbm
- **Package:** npswbm, `R/Objective_Functions.R`
- **Evidence:** Read. CEBR and MORA `src/runoff_routing/Objective_Functions.R` define `KGE(obs, sim)` (Kling-Gupta efficiency, returning -9999 when it cannot be computed). The package has NSE, RMSE, PBIAS and the others, but not KGE.
- **Fix (port):** add and export `KGE()`. Consider returning `NA` instead of `-9999` to match the other metrics. **Kristen to choose.**
- **Test:** add a known-value case to the existing `test-objective-functions.R`.

### B4. Unused WBM helpers in the park `src/NPS_WBM/`
- **Evidence:** Read. `get_ablation`, `get_deficit`, `get_runoff`, `get_rh`, `get_w`, `get_w_pet` and `ET_Thorn_monthly` exist in the park `src/NPS_WBM/` folders but not in the package. Nothing in `nps_wbm.R` or the CEBR and MORA Rmds calls them.
- **Proposal:** leave them out of the package unless Kristen knows of a use. No action is needed beyond this note.

## C. Missing retrieval functions

These are data-retrieval functions, so they belong in `npswava`. The analysis functions (SPEI, extremes, tank and others) will go in this template's `R/` first, as decided.

### C1. Groundwater levels from the USGS Water Data API
- **Evidence:** `dataRetrieval::readNWISgwl()` has been retired, so the old template's groundwater chunk fails. CEBR's `nwis_gw` chunk (`CEBR_Deep_Dive.Rmd:748-794`) downloads field measurements from the new Water Data API in long format (parameter 62611 = groundwater elevation, 72019 = depth to water).
- **Proposal:** add a new `get_gw_levels(sites)` to `npswava`, based on CEBR's chunk.

### C2. State water-rights dispatcher
- **Evidence:** CEBR builds a lookup inline that picks `get_pod_<state>()` from the park's state (`CEBR_Deep_Dive.Rmd:826-847`).
- **Proposal:** add `get_pods(aoi, state)`, which calls the right state function and returns a common set of columns. It should give a clear message for states with no function yet (WA, AZ, WY, ID, OR and others).

### C3. `get_noaa()` depends on `rnoaa`
- **Package:** npswava, `R/get_noaa.R`
- **Evidence:** Untested. `rnoaa` is archived on CRAN (the packages install it from GitHub), and its `ncdc` functions use the NOAA v2 web services. NOAA has announced that the v2 services will be retired.
- **Proposal:** run it live on CEBR as part of the smoke test. If it fails, rewrite it on the NOAA Access Data Service (GHCN-Daily).

## D. Package hygiene and tests

### D1. Thin test coverage
- `npswavacore` has 8 `test_that` blocks, `npswava` 7 and `npswbm` 6. They mostly check exports and golden cases, and none calls a network function.
- **Proposal:** add offline unit tests for the pure functions first (`calc_water_year`, `make_ym`, `baseflow_eckhardt`, `select_cfs_deep_dive` on a fixed table, `nps_wbm` on a short synthetic series, `runoff_routing_gw`, the objective functions). Mark the network tests with `skip_on_cran()` and `skip_if_offline()`. The CEBR smoke-test Rmd in this template covers the end-to-end run.

### D2. Pipe style in npswbm
- `npswbm` still uses `%>%` and re-exports it, while `npswavacore` and `npswava` moved to `|>`. This is a style difference, not a bug.
- **Proposal:** convert `npswbm` to `|>` for consistency, keeping the `%>%` re-export for one release so park Rmds that use it still work.

## E. Found by the smoke test (2026-11-10)

`tests/smoke_test.Rmd` was run on CEBR with `run_network = true` and
`run_heavy = false`. Results are in `tests/smoke_output/smoke_results_2026-11-10.csv`, which is gitignored.

| Part | Pass | Fail | Skip |
| --- | --- | --- | --- |
| 1. Help-page examples | 57 | 4 | 6 |
| 2. CEBR workflow | 36 | 6 | 0 |
| 3. Heavy downloads | 0 | 0 | 5 |

The heavy run (`run_heavy = true`) is in E8 and E9: 1 pass, 3 fail and 1 skip in Part 3.

Every `npswavacore` and `npswbm` function passed. The CEBR WBM run (historical, then the future started from the historical end state), both routing functions and `test_model_fit()` all ran on CEBR inputs. `select_cfs_deep_dive()` passed, but this run did not reach the branches in A1 and A2. Nothing was written to the shared data folder.

### E1. `get_snotel()` fails (confirms B1)
- **Evidence:** Confirmed. `soilDB::fetchSCAN()` (soilDB 2.8.13) errors with "replacement has 0 rows" before `get_snotel()` reaches its own code. Both the help-page example and the CEBR call fail. **Port CEBR's AWDB version (B1).**

### E2. `get_xy_watersheds()` fails when the NLDI split-catchment service errors
- **Package:** npswava, `R/get_xy_watersheds.R`
- **Evidence:** Confirmed. `nhdplusTools::get_split_catchment()` (nhdplusTools 1.4.1) gets HTTP 400 from the USGS NLDI processing service ("'NoneType' object has no attribute 'lower'") and returns `NULL`. The function then calls `filter()` on `NULL`. The help-page example (ZION) and the CEBR point both fail, and `get_aoi_source()`'s example fails the same way because it calls this function. A comment in CEBR's Rmd already says this service "currently returns an error".
- **Fix:** check for a `NULL` result and stop with a clear message naming the service. Longer term, offer a fallback, such as `nldi_finder()` for gaged points or the DEM-based `delineate_watershed()` from MORA `src/`.
- **Note:** this may be a temporary USGS outage. Rerun before changing the logic.

### E3. `get_pod_new_mexico()`: the NM OSE ArcGIS layer is gone
- **Package:** npswava, `R/get_pod_new_mexico.R:63`
- **Evidence:** Confirmed. `…/OSE_PODs/FeatureServer/0` now returns `{"error":{"code":400,"message":"Invalid URL"}}`. The NM Office of the State Engineer has moved or renamed the layer.
- **Fix:** find the current OSE points-of-diversion service URL. **Kristen or the NM contact to confirm the new source.**

### E4. `get_pod_nevada()`: its input files are not in the shared data folder
- **Package:** npswava, `R/get_pod_nevada.R:39-42`
- **Evidence:** Confirmed. It reads `all/Water_Rights_Points_of_Diversion.csv` and `all/POD_Permits_All.shp`, and neither file is in the OneDrive `data/all` folder. The help-page example checks only for the `.shp` file.
- **Fix:** add both files to the shared folder, or download them from the Nevada Division of Water Resources. Make the example check for both files.

### E5. `get_pod_california()` needs RSelenium, Java and Firefox
- **Evidence:** Confirmed that it cannot run here. It failed while trying to download PhantomJS from Bitbucket. The function drives a headless Firefox through the CA Water Boards portal, and its example is `\dontrun`.
- **Proposal:** replace it with the Water Boards' public ArcGIS REST service, if one exists. Until then, list it as not testable in the smoke test.

### E6. `get_water_use_utah()` gives an unclear error for a bad ID
- **Evidence:** Confirmed. The help-page example passes. The CEBR call used the first water supplier near CEBR (CEBR has no WRID), and the Utah page could not be opened ("cannot open the connection"). This is a problem with the smoke-test input, not a package bug.
- **Fix (minor):** check the ID and the HTTP status, and stop with a message naming the ID.

### E7. Read while writing the smoke test (not run)
- **`get_wbm_aoi(download = TRUE)`** passes `macas = gcms` to `get_wbm_grids()`, but the argument is named `gcm`, so `gcms` is undefined. Evidence: Read, `npswbm/R/get_wbm_aoi.R`.
- **`getHistoricWBMDayMET()`** fixes the years at `1980:2022` (43 downloads per variable). It also writes to `getwd()/templeod_dataall/` whatever `path` is set to. Evidence: Read. This was left out of the smoke test on purpose.
- **`get_rockd_aoi()`**: the help-page example took 14 minutes. This is not a failure, but the example should use a smaller area.

### E8. The WBM THREDDS server is down: four `npswbm` download functions cannot run
- **Evidence:** Confirmed on 2026-11-10 (heavy run, then checked by hand afterward with the network working). Every URL under `http://www.yellowstone.solutions/thredds/` returns HTTP 404, including the catalog and the historical file that `getHistoricWBMDayMET()` uses. The site's home page ("ClimateAnalyzer Backend") still returns 200, so the web server is up but the THREDDS service behind it is not. `get_wbm_grids()` and `get_future_wbm()` fail with "[rast] file does not exist: /vsicurl/http://www.yellowstone.solutions/thredds/fileServer/daily_or_monthly/gcm/rcp45/CCSM4/V_1_5_2040_CCSM4_rcp45_runoff.nc4". `get_wbm_aoi()` then fails because there are no files to read. `getHistoricWBMDayMET()` would fail too.
- **Not a package bug as far as I can tell.** The CEBR and other park repositories use the same server and paths, so the packages did not get a path wrong. **Uncertain:** whether this is an outage or the server has moved. Ask the WBM maintainers (Tercek / Yellowstone Ecological Research Center) before changing URLs.
- **Fix (if it has moved):** keep the base URL in one internal constant or option (for example `npswbm.thredds_url`) instead of in each function, and have the functions check the status and stop with a clear message.
- **What did work:** `get30yearWBMGridMET()` passed in Part 3 (26 s). It reads from a different host (the `screenedcleanedsummaries` S3 site).

### E9. Heavy run (`run_heavy = true`, 2026-11-10, 13:24–14:06)
- Results: `tests/smoke_output/smoke_results_2026-11-10_heavy.csv` and `smoke_test_heavy.html`.
- **Most new failures came from a network outage during the run, not from the packages.** Around 13:30 DNS lookups failed ("Could not resolve host" for `api.waterdata.usgs.gov`, `irmaservices.nps.gov` and `macrostrat.org`). Thirteen functions that passed two hours earlier failed for this reason: `get_park_boundary`, `get_park_system`, `get_unit_visitation`, `get_buildings`, `get_climate_historic`, `get_climate_future`, `list_nwis`, `map_nhdplus_hr`, `get_rockd`, `get_water_suppliers_utah`, `get_water_use_utah` (example), `select_cfs_deep_dive` and the Part 1 example for `get30yearWBMGridMET`. These are not logged as issues.
- **Minor finding from the outage:** when the gridMET download fails, `get_climate_future()` stops with "'by' must specify a uniquely valid column" instead of reporting the download error. It should check each download and stop with the real cause.
- **`get_pod_california()` leaves a `temp_ewrims` folder in the working directory when it fails** (it is removed only on success). The first run left an empty one in this repository; it has been deleted. The smoke test now runs the state POD functions in `tempdir()`. Fix: create the folder under `tempdir()` and remove it with `on.exit()`.
- **Two files in the shared folder changed during the run, but not because of the test:** `Water_Supply_Systems/NPS_Water_Systems_Database_Joined.xlsx` (13:37) and `Water_Supply_Systems/docket_link/ALL_PARKS_docket_match_summary.xlsx` (13:26). Neither the smoke test nor any package function writes `.xlsx` files, so these came from other work (for example the docket-matching work or an OneDrive sync). Kristen should confirm.

### Not covered yet
- The four THREDDS functions (`get_wbm_grids`, `get_future_wbm`, `get_wbm_aoi`, `getHistoricWBMDayMET`) cannot be tested until the server is back (E8). Rerun with `run_heavy: true` then.
- The timings in Part 2 are short because Part 1 had already loaded the same data or services in the same session.

## F. Found while building the SEKI Lodgepole example (2026-11-30)

### F1. `list_nwis()` (and other buffers in lon/lat) depend on `sf_use_s2(TRUE)`
- **Evidence:** Confirmed. With `sf::sf_use_s2(FALSE)`, `list_nwis(aoi, dist = 50000)` buffers by 50,000 degrees, and the NWIS site service returns HTTP 400. With s2 on (the sf default) it works. The template keeps s2 on.
- **Fix:** buffer in a projected CRS (for example EPSG:5070) inside the function, so it works either way.

### F2. `get_park_boundary()` returns an empty boundary for an unknown unit code
- **Evidence:** Confirmed. `get_park_boundary("SEKI")` returns an sf object with no features and no error. Sequoia and Kings Canyon are `SEQU` and `KICA` in both the boundary layer and the water systems database.
- **Fix:** stop with a message when no feature matches.

### F3. `get_climate_historic(return_grid = TRUE)` writes `aoi_gridmet_grid` to the global environment
- **Evidence:** Read. It calls `assign("aoi_gridmet_grid", ..., envir = .GlobalEnv)`, the same pattern as A4. The template collects it from there.
- **Fix:** return `list(data, grid)` when `return_grid = TRUE`.

### F4. `get_climate_future()` loses every GCM when one MACA request fails
- **Evidence:** Confirmed. A 26-GCM download for the Lodgepole AOI ran 43 minutes, hit "Couldn't connect to server" from the MACA THREDDS server, and stopped with "'by' must specify a uniquely valid column" (see E9). Nothing was kept.
- **Fix:** retry each request, report the real error, and return what downloaded. The template now downloads and caches one GCM at a time (`download_future_climate()` in `R/climate.R`).

### F5. `nldi_finder()` basins can be larger than the gauged area
- **Evidence:** Confirmed. The NLDI basin for 11206820 (Marble Fork Kaweah above Horse Creek) is 32.2 km², but USGS gives the drainage area as 8.4 mi² (21.8 km²). The NLDI basin runs to the outlet of the gauge's reach. The template converts flow to depth with the USGS drainage area.
- **Fix:** document this, or return the USGS drainage area with the basin.

## Order of work (suggested)

1. A1, A2, A3 (small, safe fixes with tests)
2. B1/E1 (SNOTEL is broken and is needed for Hock calibration); ask the WBM maintainers about the THREDDS server (E8), since the deep dives cannot run without it
3. E2, E3, E4, E7 `get_wbm_aoi`, then C1
4. C3 is no longer urgent: `get_noaa()` passed on CEBR
5. B3, C2, D1, E5, E6
6. A4, B2, D2 (these need decisions or change the API)

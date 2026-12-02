# nps_deep_dive_template

A template for a deep dive water supply vulnerability assessment (WSVA) for one
NPS water system, built on the `npswavacore`, `npswava` and `npswbm` packages.

The only input is the water system's ID in the water systems database. Every
other choice (area of interest, calibration gauge, snowmelt coefficient,
routing parameters, climate futures, demand assumptions and which optional
analyses run) is made by a default rule. Each rule's result is written to
`tables/decisions.csv`, and any of them can be overridden in
`config/park.yml`. The rules are listed in `docs/plan.md`, section 7.

## Run it

1. Install the packages (`npswavacore`, `npswava`, `npswbm`) and make the
   shared WaVA data folder available. Either set `WAVA_DATA_DIR`, or set
   `wava_data_dir` in `config/park.yml`. The template only reads from that
   folder.
2. Set `system_id` in `config/park.yml` (for example `SEQU_WS_011`, Lodgepole).
3. Run every stage:

   ```bash
   Rscript run_deep_dive.R
   ```

   Or run `Rscript run_deep_dive.R 4 5 6` to rerun only some stages.

## Step through it in RStudio

This is the easiest way to learn the workflow or walk someone through it.

1. Open `nps_deep_dive_template.Rproj` (so `here::here()` finds the repo).
2. Open a stage in `Reports/`, starting with `01_site_supply.Rmd`.
3. Run the chunks one at a time (Ctrl/Cmd + Shift + Enter on each chunk).
   The `setup` chunk loads the saved outputs of the earlier stages, so any
   stage can be opened on its own once the stages before it have run.

Each stage opens with a box saying what it does, why, what it uses and what
it produces. It then works through numbered steps, each with a short
explanation and a map, plot or table to check. It ends with "Decisions made in
this stage": every choice the template made, the rule behind it, and whether
`park.yml` overrode it. To change a decision, set that value in
`config/park.yml` and rerun the stage and the stages after it.

Outputs go to `data/park/<PARK>/<system_id>/` (gitignored):

| Folder | Contents |
| --- | --- |
| `stages/` | one `.rds` per stage, read by later stages |
| `cache/` | downloads, saved on the first run and reused after that (delete a file to refresh it) |
| `tables/` | CSV tables, including `decisions.csv` |
| `figs/` | PNG figures |
| `html/` | the rendered stage reports |

## Stages

| Stage | What it does |
| --- | --- |
| `01_site_supply` | system, park boundary, supply points, AOI, stream network, calibration gauge, demand share, modules, water rights |
| `02_observations` | gauge discharge and baseflow; NOAA stations and groundwater levels when switched on |
| `03_climate_wbm` | gridMET and MACA climate, Hock coefficient fitted at the gauge, NPS WBM, climate future selection |
| `04_routing` | routing fitted at the gauge and applied to the supply AOI, with a low/high envelope |
| `05_demand` | visitation, its projection under each future, and water demand |
| `06_supply_demand` | annual and monthly demand-to-supply ratios and the tank mass balance |
| `07_hazards` | wildfire, SPEI-6 drought, 3-day extremes and cold days |

## Repository layout

```
config/park.yml      the one file to edit
R/                   template helpers (setup, stage I/O, site, climate, calibration)
Reports/             the stage Rmds
run_deep_dive.R      renders every stage in order
tests/smoke_test.Rmd runs every package function on a test park
docs/                plan.md, package_issues.md, function_renames.md
```

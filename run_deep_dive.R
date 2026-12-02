# Render every stage of the deep dive in order.
#
#   Rscript run_deep_dive.R                 # all stages, config/park.yml
#   Rscript run_deep_dive.R 04 05           # only stages 04 and 05
#   DEEP_DIVE_CONFIG=config/other.yml Rscript run_deep_dive.R
#
# Each stage reads the outputs of the stages before it from
# data/park/<PARK>/<system_id>/stages/, so later stages can be rerun alone.
# HTML reports are written to data/park/<PARK>/<system_id>/html/.

stages <- c("01_site_supply", "02_observations", "03_climate_wbm", "04_routing",
            "05_demand", "06_supply_demand", "07_hazards")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 0) stages <- stages[substr(stages, 1, 2) %in% args]

root <- here::here()
cfg <- yaml::read_yaml(Sys.getenv("DEEP_DIVE_CONFIG", file.path(root, "config", "park.yml")))
if (!identical(cfg$wava_data_dir, "auto") && !is.null(cfg$wava_data_dir)) options(wava.data_dir = cfg$wava_data_dir)
park <- suppressMessages(npswavacore::get_wsd()) |>
  dplyr::filter(wsd_system_id == cfg$system_id) |>
  dplyr::pull(park_unit) |> unique()
html_dir <- file.path(root, cfg$out_dir %||% "data/park", park[1], cfg$system_id, "html")

for (s in stages) {
  message("\n==== ", s, " ====")
  t0 <- Sys.time()
  rmarkdown::render(file.path(root, "Reports", paste0(s, ".Rmd")),
                    output_dir = html_dir, envir = new.env(), quiet = TRUE)
  message(s, " done in ", round(difftime(Sys.time(), t0, units = "mins"), 1), " min")
}
message("\nReports: ", html_dir)

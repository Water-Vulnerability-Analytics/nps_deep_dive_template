# Stage inputs and outputs.
#
# Each stage Rmd saves the objects later stages need to stages/<stage>.rds
# (in place of one large save.image() workspace) and loads earlier stages with
# load_stage(). A stage can be rerun on its own once the stages before it exist.

save_stage <- function(stage, ...) {
  objs <- list(...)
  if (is.null(names(objs)) || any(names(objs) == "")) stop("save_stage(): name every object")
  path <- file.path(stage_dir, paste0(stage, ".rds"))
  saveRDS(objs, path)
  message("Saved ", length(objs), " objects to ", path)
  invisible(path)
}

load_stage <- function(stage, envir = parent.frame()) {
  path <- file.path(stage_dir, paste0(stage, ".rds"))
  if (!file.exists(path)) stop("Stage '", stage, "' has not been run yet (", path, " is missing). Render it first.")
  objs <- readRDS(path)
  list2env(objs, envir = envir)
  invisible(names(objs))
}

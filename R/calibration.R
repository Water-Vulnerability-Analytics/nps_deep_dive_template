# Calibration helpers: fit routing (and the WBM melt coefficient) to a gauge.
#
# The routing model is npswbm::runoff_routing_gw() (IHACRES-type quick and slow
# stores). It is fitted on area-normalized flow (in/day) so the fitted
# parameters can be applied to a supply AOI of a different size.

# Kling-Gupta efficiency (Gupta et al., 2009). Not yet in npswbm (issue B3).
KGE <- function(sim, obs) {
  ok <- is.finite(sim) & is.finite(obs)
  sim <- sim[ok]; obs <- obs[ok]
  if (length(obs) < 30 || sd(obs) == 0 || sd(sim) == 0) return(-9999)
  r <- stats::cor(sim, obs)
  1 - sqrt((r - 1)^2 + (sd(sim) / sd(obs) - 1)^2 + (mean(sim) / mean(obs) - 1)^2)
}

KGE_log <- function(sim, obs) {
  eps <- 0.01 * mean(obs, na.rm = TRUE)
  KGE(log(pmax(sim, 0) + eps), log(obs + eps))
}

# Calibration objective: mean of KGE on flow and KGE on log flow.
objective <- function(sim, obs) 0.5 * KGE(sim, obs) + 0.5 * KGE_log(sim, obs)

fit_stats <- function(sim, obs) {
  ok <- is.finite(sim) & is.finite(obs)
  tibble::tibble(n = sum(ok), KGE = KGE(sim, obs), KGE_log = KGE_log(sim[ok], obs[ok]),
                 NSE = NSE(sim = sim[ok], obs = obs[ok]),
                 PBIAS = 100 * sum(sim[ok] - obs[ok]) / sum(obs[ok]))
}

routing_bounds <- list(lower = c(tau_q = 1, tau_s = 20, vs = 0.05, loss = 0),
                       upper = c(tau_q = 30, tau_s = 365, vs = 0.95, loss = 0.6))

# Route daily runoff (in/day) with one parameter set; returns Q_tot (in/day).
route <- function(df, p, runoff_col = "runoff_in_wbm") {
  runoff_routing_gw(df = df, runoff_col = runoff_col, date_col = "date",
                    tau_q = p[["tau_q"]], tau_s = p[["tau_s"]], vs = p[["vs"]],
                    loss = p[["loss"]], baseflow = 0, delay = 0,
                    slow_only = FALSE, return_components = FALSE)$Q_tot
}

# Split the overlap of WBM and observations into calibration (first two thirds
# of water years) and validation (the rest).
cal_val_split <- function(dates, obs) {
  wy <- calc_water_year(dates)
  full_wy <- tibble::tibble(wy, ok = is.finite(obs)) |>
    dplyr::group_by(wy) |> dplyr::summarize(n = sum(ok), .groups = "drop") |>
    dplyr::filter(n >= 330) |> dplyr::pull(wy)
  n_cal <- ceiling(length(full_wy) * 2 / 3)
  list(cal = full_wy[seq_len(n_cal)], val = full_wy[-seq_len(n_cal)], all = full_wy)
}

# Fit routing parameters to observed flow (both in/day).
#   wbm_df : daily WBM output with date and runoff_in_wbm (one area-weighted series)
#   obs    : data frame with date and q_in (observed, in/day)
# Returns the best parameters, fit statistics, the behavioral sets and the split.
calibrate_routing <- function(wbm_df, obs, n_samples = 300, n_behavioral = 10, seed = 1) {
  df <- wbm_df |> dplyr::select(date, runoff_in_wbm) |> dplyr::arrange(date) |>
    dplyr::left_join(obs |> dplyr::select(date, q_in), by = "date")
  split <- cal_val_split(df$date, df$q_in)
  if (length(split$all) < 3) stop("Fewer than 3 complete water years of observations overlap the WBM run")
  wy <- calc_water_year(df$date)
  cal <- wy %in% split$cal
  # Score on the calibration years; the whole record is routed so storage carries over.
  # The objective averages KGE on flow (peaks) and KGE on log flow (recessions and
  # low flows), because low flows matter most for supply.
  score <- function(p) objective(route(df, p)[cal], df$q_in[cal])

  set.seed(seed)
  lo <- routing_bounds$lower; hi <- routing_bounds$upper
  samples <- as.data.frame(lapply(names(lo), function(n) stats::runif(n_samples, lo[[n]], hi[[n]])))
  names(samples) <- names(lo)
  samples$score <- apply(samples[names(lo)], 1, function(p) score(as.list(p)))

  start <- unlist(samples[which.max(samples$score), names(lo)])
  to_unit <- function(p) (p - lo) / (hi - lo)
  from_unit <- function(u) lo + pmin(pmax(u, 0), 1) * (hi - lo)
  opt <- stats::optim(to_unit(start), function(u) -score(as.list(from_unit(u))),
                      method = "Nelder-Mead", control = list(maxit = 400))
  best <- from_unit(opt$par)

  behavioral <- samples |> dplyr::arrange(dplyr::desc(score)) |> utils::head(n_behavioral - 1) |>
    dplyr::bind_rows(tibble::as_tibble(as.list(best)) |> dplyr::mutate(score = -opt$value))

  sim <- route(df, as.list(best))
  stats <- dplyr::bind_rows(
    fit_stats(sim[cal], df$q_in[cal]) |> dplyr::mutate(period = "calibration", .before = 1),
    fit_stats(sim[wy %in% split$val], df$q_in[wy %in% split$val]) |> dplyr::mutate(period = "validation", .before = 1)
  )
  list(params = as.list(best), stats = stats, behavioral = behavioral, split = split,
       routed = df |> dplyr::mutate(q_sim_in = sim))
}

# Route one runoff series with the best and behavioral sets; returns the
# central flow and the daily min/max envelope of the behavioral sets (in/day).
route_ensemble <- function(df, best, behavioral) {
  df <- dplyr::arrange(df, date)
  central <- route(df, best)
  ens <- sapply(seq_len(nrow(behavioral)), function(i) route(df, as.list(behavioral[i, names(routing_bounds$lower)])))
  tibble::tibble(date = df$date, q_in = central,
                 q_in_low = apply(ens, 1, min), q_in_high = apply(ens, 1, max))
}

# Build-time compile of the sccomp Stan models (run as root during the image build).
#
# Usage: Rscript compile_sccomp_models.R <cache directory>
#
# sccomp:::load_model() compiles each model into the package's own stan/ folder and saves the
# CmdStanModel object as <cache directory>/<sccomp version>/<model>.rds. At run time sccomp reads
# that .rds when the caller passes cache_stan_model = <cache directory> and compiles nothing.
# The model variables are read here (stanc --info) and saved with each object, so that a fit
# at run time starts neither the C++ compiler nor stanc.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1) stop("usage: compile_sccomp_models.R <cache directory>")
cache <- args[1]
options(cmdstanr_verbose = TRUE)  # print every compiler command line into the build log

models <- c("glm_multi_beta_binomial",
            "glm_multi_beta_binomial_generate_data",
            "glm_multi_beta_binomial_simulate_data")

cat("CMDSTAN:", Sys.getenv("CMDSTAN"), "\n")
cat("CmdStan", as.character(cmdstanr::cmdstan_version()), "| cmdstanr",
    as.character(packageVersion("cmdstanr")), "| sccomp", as.character(packageVersion("sccomp")), "\n")

for (m in models) {
  t0 <- Sys.time()
  mod <- suppressWarnings(sccomp:::load_model(m, cache_dir = cache, threads = 1))
  v <- mod$variables()
  rds <- file.path(cache, as.character(packageVersion("sccomp")), paste0(m, ".rds"))
  if (!file.exists(rds)) stop("model object not written: ", rds)
  saveRDS(mod, rds)
  cat(sprintf("compiled %s in %.0f s: executable %s, object %s, %d parameters\n", m,
              as.numeric(difftime(Sys.time(), t0, units = "secs")), mod$exe_file(), rds,
              length(v$parameters)))
}

# Every saved object must carry its variables and point at an existing executable.
for (m in models) {
  rds <- file.path(cache, as.character(packageVersion("sccomp")), paste0(m, ".rds"))
  mod <- readRDS(rds)
  if (!file.exists(mod$exe_file())) stop("executable missing for ", m)
  if (is.null(mod$.__enclos_env__$private$variables_)) stop("variables not cached for ", m)
}
cat("sccomp models ready under", cache, "\n")

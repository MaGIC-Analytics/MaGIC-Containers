# A small sccomp fit from the precompiled models (estimate, outlier removal, test).
#
# Usage: Rscript sccomp_fit.R <output directory>
# Prints the groupB effects and fails unless the cell type made twice as abundant in group B is
# found with a positive effect and FDR below 0.05.

suppressPackageStartupMessages({ library(sccomp); library(dplyr) })
outdir <- commandArgs(trailingOnly = TRUE)[1]
cache <- Sys.getenv("MAGIC_STAN_MODELS")
if (!nzchar(cache)) stop("MAGIC_STAN_MODELS is not set")
set.seed(42)
samples <- sprintf("S%02d", 1:6); grp <- rep(c("A", "B"), each = 3); types <- sprintf("CT%d", 1:5)
base_p <- c(0.35, 0.25, 0.2, 0.12, 0.08)
d <- do.call(rbind, lapply(seq_along(samples), function(i) {
  p <- base_p; if (grp[i] == "B") p[1] <- p[1] * 2; p <- p / sum(p)
  data.frame(sample = samples[i], group = grp[i], cell_group = types,
             count = as.integer(rmultinom(1, 2000, p)))
}))
t0 <- Sys.time()
est <- sccomp_estimate(d, formula_composition = ~ group, sample = "sample", cell_group = "cell_group",
                       abundance = "count", cores = 1, mcmc_seed = 42, verbose = FALSE,
                       output_directory = outdir, cache_stan_model = cache)
est <- sccomp_remove_outliers(est, cores = 1, verbose = FALSE, output_directory = outdir,
                              cache_stan_model = cache)
res <- sccomp_test(est) |> filter(parameter == "groupB") |> select(cell_group, c_effect, c_FDR)
print(as.data.frame(res))
ct1 <- res[res$cell_group == "CT1", ]
if (!(ct1$c_effect > 0 && ct1$c_FDR < 0.05)) stop("CT1 not found enriched in group B")
cat(sprintf("sccomp %s fit, outlier removal and test in %.1f s; CT1 effect %.3f, FDR %.3g\n",
            packageVersion("sccomp"), as.numeric(difftime(Sys.time(), t0, units = "secs")),
            ct1$c_effect, ct1$c_FDR))

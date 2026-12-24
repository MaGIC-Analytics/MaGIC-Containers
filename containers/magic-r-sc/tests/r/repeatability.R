# Seed and thread repeatability of the stochastic and parallel single-cell tools of this image.
#
# Usage: Rscript repeatability.R <output.tsv>
#
# One small synthetic data set (seed 42): 6 samples in 2 groups, 3 cell types, 1,000 genes,
# 600 cells plus 30 artificial doublets, and 2,000 empty droplets for the ambient profile. Each
# tool runs twice at seed 42 with one thread; tools with a parallel back end also run twice with
# four. The table compares the two runs at each thread count and one thread against four.
# Exit status 1 when any tool gives different results in two runs at one thread.

suppressPackageStartupMessages({
  library(Matrix); library(SingleCellExperiment); library(BiocParallel)
  library(scDblFinder); library(SoupX); library(celda); library(sccomp); library(speckle)
  library(slingshot)
})
out_tsv <- commandArgs(trailingOnly = TRUE)[1]
cache <- Sys.getenv("MAGIC_STAN_MODELS", "/opt/magic/stan_models")

# ---- synthetic data --------------------------------------------------------------------------
set.seed(42)
n_genes <- 1000; types <- c("T1", "T2", "T3"); samples <- sprintf("S%d", 1:6)
group <- setNames(rep(c("A", "B"), each = 3), samples)
genes <- sprintf("G%04d", seq_len(n_genes))
base_mu <- rexp(n_genes, 1 / 2)
mu <- sapply(types, function(t) { m <- base_mu; m[sample(n_genes, 60)] <- m[sample(n_genes, 60)] + 15; m })
cell_type <- character(0); cell_sample <- character(0)
for (s in samples) {
  p <- if (group[[s]] == "B") c(0.5, 0.3, 0.2) else c(0.3, 0.4, 0.3)
  ct <- sample(types, 100, replace = TRUE, prob = p)
  cell_type <- c(cell_type, ct); cell_sample <- c(cell_sample, rep(s, 100))
}
counts <- sapply(cell_type, function(t) rnbinom(n_genes, mu = mu[, t] * runif(1, 0.6, 1.4), size = 5))
# 30 doublets: sums of two random cells.
pairs <- matrix(sample(ncol(counts), 60), ncol = 2)
dbl <- counts[, pairs[, 1]] + counts[, pairs[, 2]]
counts <- cbind(counts, dbl)
cell_type <- c(cell_type, cell_type[pairs[, 1]])
cell_sample <- c(cell_sample, cell_sample[pairs[, 1]])
cells <- sprintf("PRJ042_C%04d", seq_len(ncol(counts)))
dimnames(counts) <- list(genes, cells)
counts <- as(counts, "CsparseMatrix")
soup <- rowSums(counts) / sum(rowSums(counts))
empties <- sapply(1:2000, function(i) rmultinom(1, rpois(1, 20), soup))
dimnames(empties) <- list(genes, sprintf("PRJ042_E%04d", 1:2000))
raw <- cbind(counts, as(empties, "CsparseMatrix"))
logn <- log1p(t(t(as.matrix(counts)) / colSums(counts) * 1e4))
pca <- prcomp(t(logn[order(-apply(logn, 1, var))[1:200], ]), rank. = 10)$x

# ---- tools -----------------------------------------------------------------------------------
run_scdblfinder <- function(threads) {
  sce <- SingleCellExperiment(list(counts = counts))
  bp <- if (threads == 1) SerialParam(RNGseed = 42) else MulticoreParam(threads, RNGseed = 42)
  set.seed(42)
  sce <- suppressWarnings(suppressMessages(scDblFinder(sce, samples = cell_sample, BPPARAM = bp)))
  sce$scDblFinder.score
}
run_soupx <- function(threads) {
  set.seed(42)
  sc <- SoupChannel(tod = raw, toc = counts, calcSoupProfile = TRUE)
  sc <- setClusters(sc, setNames(cell_type, cells))
  sc <- setContaminationFraction(sc, 0.1)
  as.numeric(suppressMessages(adjustCounts(sc, roundToInt = TRUE)))
}
run_decontx <- function(threads) {
  set.seed(42)
  res <- suppressWarnings(suppressMessages(decontX(counts, z = cell_type, batch = cell_sample,
                                                   seed = 42, verbose = FALSE)))
  as.numeric(res$contamination)
}
comp_counts <- as.data.frame(table(sample = cell_sample[1:600], cell_group = cell_type[1:600]))
comp_counts$group <- group[as.character(comp_counts$sample)]
names(comp_counts)[names(comp_counts) == "Freq"] <- "count"
comp_counts$count <- as.integer(comp_counts$count)
run_sccomp <- function(threads) {
  od <- file.path(tempdir(), paste0("sccomp_", threads, "_", sample.int(1e6, 1)))
  dir.create(od)
  est <- suppressWarnings(suppressMessages(sccomp_estimate(
    comp_counts, formula_composition = ~ group, sample = "sample", cell_group = "cell_group",
    abundance = "count", cores = threads, mcmc_seed = 42, verbose = FALSE,
    output_directory = od, cache_stan_model = cache)))
  res <- sccomp_test(est)
  res <- res[res$parameter == "groupB", ]
  as.numeric(c(res$c_effect, res$c_FDR))
}
run_propeller <- function(threads) {
  set.seed(42)
  res <- suppressMessages(propeller(clusters = cell_type[1:600], sample = cell_sample[1:600],
                                     group = unname(group[cell_sample[1:600]])))
  as.numeric(as.matrix(res[order(rownames(res)), sapply(res, is.numeric)]))
}
run_slingshot <- function(threads) {
  set.seed(42)
  sl <- slingshot(pca[1:600, 1:2], clusterLabels = cell_type[1:600], start.clus = "T1")
  as.numeric(slingPseudotime(sl))
}

tools <- list(
  scDblFinder = list(fun = run_scdblfinder, parallel = TRUE),
  SoupX = list(fun = run_soupx, parallel = FALSE),
  DecontX = list(fun = run_decontx, parallel = FALSE),
  sccomp = list(fun = run_sccomp, parallel = TRUE),
  propeller = list(fun = run_propeller, parallel = FALSE),
  slingshot = list(fun = run_slingshot, parallel = FALSE)
)
same <- function(a, b) identical(a, b)
maxdiff <- function(a, b) if (length(a) == length(b)) max(abs(a - b), na.rm = TRUE) else NA

rows <- list(); bad <- character(0)
for (nm in names(tools)) {
  f <- tools[[nm]]$fun
  t0 <- Sys.time()
  r1a <- f(1); r1b <- f(1)
  row <- data.frame(tool = nm, values = length(r1a), threads_1_identical = same(r1a, r1b),
                    threads_1_maxdiff = maxdiff(r1a, r1b), threads_4_identical = NA,
                    threads_4_maxdiff = NA, one_vs_four_identical = NA, one_vs_four_maxdiff = NA)
  if (tools[[nm]]$parallel) {
    r4a <- f(4); r4b <- f(4)
    row$threads_4_identical <- same(r4a, r4b); row$threads_4_maxdiff <- maxdiff(r4a, r4b)
    row$one_vs_four_identical <- same(r1a, r4a); row$one_vs_four_maxdiff <- maxdiff(r1a, r4a)
  }
  row$seconds <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1)
  if (!isTRUE(row$threads_1_identical)) bad <- c(bad, nm)
  rows[[nm]] <- row
}
tab <- do.call(rbind, rows)
write.table(tab, out_tsv, sep = "\t", quote = FALSE, row.names = FALSE)
print(tab, row.names = FALSE)
if (length(bad)) { cat("not repeatable at one thread:", bad, "\n"); quit(status = 1) }

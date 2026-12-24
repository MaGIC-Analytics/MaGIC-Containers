#!/usr/bin/env Rscript
# magic-write-celldex-refs.R: write celldex reference datasets as self-contained .rds files that
# SingleR reads from a path (a SummarizedExperiment with the assay "logcounts" in memory and the
# colData columns label.main, label.fine and label.ont).
#
# Part of the magic-r-sc image (magic-containers). This is a data-staging tool, not analysis code:
# it DOWNLOADS the references (celldex fetches them from the Bioconductor data stores), so it runs
# on a machine with network access, never inside a pipeline task. The image bundles none of them.
#
# Usage:
#   magic-write-celldex-refs.R --outdir DIR [--cache_dir DIR] [--refs hpca,blueprint_encode,...]
#                              [--versions name=version,...]
#
#   --outdir     folder for <name>.rds and MANIFEST.json (created; existing files are refused)
#   --cache_dir  download cache for celldex (default: <outdir>/.cache); the user's home is never used
#   --refs       comma-separated reference names (default: the five below)
#   --versions   dataset version per name (default 2024-02-26 for each, the version the celldex
#                1.20.0 accessors HumanPrimaryCellAtlasData() etc. read); recorded in MANIFEST.json
#
# Default references (celldex names): hpca (Human Primary Cell Atlas), blueprint_encode
# (Blueprint/ENCODE), monaco_immune (Monaco immune), immgen (ImmGen), mouse_rnaseq (mouse bulk
# RNA-seq). Each dataset carries its own licence and citation terms; read them in the celldex
# documentation before staging, and record the licence tier where the staged files are named.

suppressPackageStartupMessages({
  library(celldex)
  library(SummarizedExperiment)
  library(jsonlite)
})

DEFAULT_REFS <- c("hpca", "blueprint_encode", "monaco_immune", "immgen", "mouse_rnaseq")
DEFAULT_VERSION <- "2024-02-26"

parse_args <- function(argv) {
  out <- list(outdir = NULL, cache_dir = NULL, refs = DEFAULT_REFS, versions = character(0))
  i <- 1
  while (i <= length(argv)) {
    key <- argv[i]; val <- if (i < length(argv)) argv[i + 1] else NA_character_
    switch(key,
      "--outdir" = out$outdir <- val,
      "--cache_dir" = out$cache_dir <- val,
      "--refs" = out$refs <- strsplit(val, ",", fixed = TRUE)[[1]],
      "--versions" = {
        kv <- strsplit(strsplit(val, ",", fixed = TRUE)[[1]], "=", fixed = TRUE)
        out$versions <- setNames(vapply(kv, `[`, "", 2), vapply(kv, `[`, "", 1))
      },
      stop("unknown argument: ", key))
    i <- i + 2
  }
  if (is.null(out$outdir) || is.na(out$outdir)) stop("--outdir is required")
  out
}

opt <- parse_args(commandArgs(trailingOnly = TRUE))
dir.create(opt$outdir, recursive = TRUE, showWarnings = FALSE)
cache <- if (is.null(opt$cache_dir)) file.path(opt$outdir, ".cache") else opt$cache_dir
dir.create(cache, recursive = TRUE, showWarnings = FALSE)
# Keep every download cache out of the user's home.
Sys.setenv(EXPERIMENT_HUB_CACHE = file.path(cache, "ExperimentHub"),
           ANNOTATION_HUB_CACHE = file.path(cache, "AnnotationHub"))

manifest <- list()
for (name in opt$refs) {
  target <- file.path(opt$outdir, paste0(name, ".rds"))
  if (file.exists(target)) stop("refusing to overwrite ", target)
  version <- if (name %in% names(opt$versions)) opt$versions[[name]] else DEFAULT_VERSION
  message("fetching ", name, " version ", version)
  se <- fetchReference(name, version, cache = file.path(cache, "gypsum"), realize.assays = TRUE)
  # In-memory, self-contained object: no file-backed arrays, no cache paths.
  assays(se) <- list(logcounts = as.matrix(assay(se, "logcounts")))
  for (col in c("label.main", "label.fine")) {
    if (!col %in% colnames(colData(se))) stop(name, ": colData has no ", col)
  }
  saveRDS(se, target, compress = "xz")
  manifest[[name]] <- list(
    file = basename(target), celldex_name = name, celldex_version = version,
    celldex_package = as.character(packageVersion("celldex")),
    n_genes = nrow(se), n_samples = ncol(se),
    n_label_main = length(unique(se$label.main)), n_label_fine = length(unique(se$label.fine)),
    md5 = unname(tools::md5sum(target)), bytes = unname(file.size(target))
  )
  message("wrote ", target)
}
write_json(list(written_by = "magic-write-celldex-refs.R", references = manifest),
           file.path(opt$outdir, "MANIFEST.json"), auto_unbox = TRUE, pretty = TRUE)
message("wrote ", file.path(opt$outdir, "MANIFEST.json"))

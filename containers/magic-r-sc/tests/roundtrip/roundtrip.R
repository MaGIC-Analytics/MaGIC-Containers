# R side of the .h5ad round trip: original.h5ad is read with anndataR as a SingleCellExperiment
# and as a Seurat object, and each is written back to .h5ad with anndataR.
#
# Usage: Rscript roundtrip.R <work directory>
#
# Two variants of each conversion:
#   default  anndataR's default mappings (X becomes an assay or layer named "X")
#   counts   X mapped explicitly to the assay or layer "counts" on read and back to X on write
#            (read_h5ad(..., x_mapping = "counts"), write_h5ad(..., x_mapping = "counts"))
# Writes via_sce_default.h5ad, via_sce_counts.h5ad, via_seurat_default.h5ad,
# via_seurat_counts.h5ad, r_view.tsv (what R holds after each read: one line per slot and
# column, with its R class) and r_versions.txt into the work directory.

suppressPackageStartupMessages({
  library(anndataR); library(SingleCellExperiment); library(SeuratObject); library(Seurat)
})
work <- commandArgs(trailingOnly = TRUE)[1]
src <- file.path(work, "original.h5ad")
rows <- list()
add <- function(object, slot, name, value) {
  rows[[length(rows) + 1]] <<- data.frame(object = object, slot = slot, name = name,
                                         r_class = paste(class(value), collapse = "/"),
                                         n_na = if (is.atomic(value) && is.null(dim(value))) sum(is.na(value)) else NA)
}
view_sce <- function(sce, tag) {
  for (a in assayNames(sce)) add(tag, "assay", a, assay(sce, a))
  for (c in colnames(colData(sce))) add(tag, "colData", c, colData(sce)[[c]])
  for (c in colnames(rowData(sce))) add(tag, "rowData", c, rowData(sce)[[c]])
  for (r in reducedDimNames(sce)) add(tag, "reducedDim", r, reducedDim(sce, r))
  for (m in names(metadata(sce))) add(tag, "metadata", m, metadata(sce)[[m]])
}
view_seurat <- function(seu, tag) {
  for (l in Layers(seu)) add(tag, "layer", l, LayerData(seu, layer = l))
  for (c in colnames(seu[[]])) add(tag, "meta.data", c, seu[[]][[c]])
  fm <- seu[[DefaultAssay(seu)]][[]]
  for (c in colnames(fm)) add(tag, "assay meta.features", c, fm[[c]])
  for (r in Reductions(seu)) add(tag, "reduction", r, Embeddings(seu, r))
  for (m in names(seu@misc)) add(tag, "misc", m, seu@misc[[m]])
}
attempt <- function(expr) tryCatch({ suppressWarnings(expr); "written" },
                                   error = function(e) paste("error:", conditionMessage(e)))

status <- c()
sce <- read_h5ad(src, as = "SingleCellExperiment")
view_sce(sce, "SingleCellExperiment (default)")
status["via_sce_default"] <- attempt(write_h5ad(sce, file.path(work, "via_sce_default.h5ad")))

sce_c <- read_h5ad(src, as = "SingleCellExperiment", x_mapping = "counts")
view_sce(sce_c, "SingleCellExperiment (counts)")
status["via_sce_counts"] <- attempt(write_h5ad(sce_c, file.path(work, "via_sce_counts.h5ad"), x_mapping = "counts"))

seu <- suppressWarnings(read_h5ad(src, as = "Seurat"))
view_seurat(seu, "Seurat (default)")
status["via_seurat_default"] <- attempt(write_h5ad(seu, file.path(work, "via_seurat_default.h5ad")))

seu_c <- suppressWarnings(read_h5ad(src, as = "Seurat", x_mapping = "counts"))
view_seurat(seu_c, "Seurat (counts)")
status["via_seurat_counts"] <- attempt(write_h5ad(seu_c, file.path(work, "via_seurat_counts.h5ad"), x_mapping = "counts"))

write.table(do.call(rbind, rows), file.path(work, "r_view.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
writeLines(c(paste("anndataR", packageVersion("anndataR")), paste("SingleCellExperiment", packageVersion("SingleCellExperiment")),
             paste("Seurat", packageVersion("Seurat")), paste("SeuratObject", packageVersion("SeuratObject")),
             paste(names(status), status, sep = ": "),
             paste("python initialised:", reticulate::py_available(initialize = FALSE))),
           file.path(work, "r_versions.txt"))
cat(readLines(file.path(work, "r_versions.txt")), sep = "\n")
if (any(status != "written")) quit(status = 1)

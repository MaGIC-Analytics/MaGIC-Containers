# Offline annotation and normalisation checks.
#
# Usage: Rscript annotation_offline.R <singler|dsb|transfer> <work directory>
#   singler   celldex loads without writing to HOME; a tiny synthetic SummarizedExperiment
#             reference (label.main, label.fine) is written as .rds, read back from its path and
#             used by SingleR with aggr.ref = TRUE on a tiny synthetic query
#   dsb       dsb::DSBNormalizeProtein on a synthetic ADT matrix with empty droplets
#   transfer  Seurat::FindTransferAnchors and Seurat::MapQuery (SCTransform v2 through glmGamPoi)
#             on a synthetic reference with a UMAP model

args <- commandArgs(trailingOnly = TRUE)
what <- args[1]; work <- args[2]
home_before <- list.files(Sys.getenv("HOME"), all.files = TRUE, recursive = TRUE, no.. = TRUE)

if (what == "singler") {
  t0 <- Sys.time()
  suppressPackageStartupMessages({ library(SingleR); library(celldex); library(SummarizedExperiment)
                                   library(SingleCellExperiment) })
  load_s <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  maps <- list.files(system.file("mapping", package = "celldex"))
  if (length(maps) < 5) stop("celldex mapping tables missing")
  set.seed(42)
  genes <- sprintf("G%03d", 1:200); types <- c("Tcell", "Bcell", "Mono")
  fine <- c(Tcell = "CD4 T", Bcell = "naive B", Mono = "classical Mono")
  mu <- matrix(rexp(600, 1), 200, 3, dimnames = list(genes, types))
  mu[1:20, 1] <- mu[1:20, 1] + 8; mu[21:40, 2] <- mu[21:40, 2] + 8; mu[41:60, 3] <- mu[41:60, 3] + 8
  ref_lab <- rep(types, each = 20)
  rc <- sapply(ref_lab, function(t) rpois(200, mu[, t]))
  dimnames(rc) <- list(genes, sprintf("r%02d", seq_along(ref_lab)))
  ref <- SummarizedExperiment(assays = list(logcounts = log2(rc + 1)),
                              colData = DataFrame(label.main = ref_lab, label.fine = unname(fine[ref_lab])))
  path <- file.path(work, "tiny_reference.rds")
  saveRDS(ref, path)
  ref2 <- readRDS(path)
  q_lab <- rep(types, each = 30)
  qc <- sapply(q_lab, function(t) rpois(200, mu[, t]))
  dimnames(qc) <- list(genes, sprintf("q%02d", seq_along(q_lab)))
  query <- SingleCellExperiment(assays = list(logcounts = log2(qc + 1)))
  main <- SingleR(test = query, ref = ref2, labels = ref2$label.main, aggr.ref = TRUE)
  finel <- SingleR(test = query, ref = ref2, labels = ref2$label.fine, aggr.ref = TRUE)
  acc <- mean(main$labels == q_lab)
  if (acc < 0.95) stop("SingleR accuracy ", acc)
  if (!setequal(unique(finel$labels), unname(fine))) stop("fine labels not recovered")
  msg <- sprintf("celldex %s loaded in %.1f s (%d mapping tables); SingleR %s from %s with aggr.ref = TRUE: main-label accuracy %.3f, %d fine labels",
                 packageVersion("celldex"), load_s, length(maps), packageVersion("SingleR"),
                 basename(path), acc, length(unique(finel$labels)))
} else if (what == "dsb") {
  suppressPackageStartupMessages(library(dsb))
  set.seed(42)
  cells <- matrix(rpois(10 * 300, 30), 10, 300, dimnames = list(sprintf("ADT%d", 1:10), sprintf("c%03d", 1:300)))
  cells[1, 1:100] <- cells[1, 1:100] + 200L
  empty <- matrix(rpois(10 * 1000, 5), 10, 1000, dimnames = list(rownames(cells), sprintf("e%04d", 1:1000)))
  norm <- suppressMessages(DSBNormalizeProtein(cell_protein_matrix = cells, empty_drop_matrix = empty,
                                               denoise.counts = TRUE, use.isotype.control = FALSE))
  if (!all(dim(norm) == dim(cells)) || !all(is.finite(norm))) stop("dsb output malformed")
  if (!(mean(norm[1, 1:100]) > mean(norm[1, 101:300]) + 2)) stop("dsb lost the positive population")
  msg <- sprintf("dsb %s: %d x %d normalised, positive population separated (%.2f vs %.2f)",
                 packageVersion("dsb"), nrow(norm), ncol(norm), mean(norm[1, 1:100]), mean(norm[1, 101:300]))
} else if (what == "transfer") {
  suppressPackageStartupMessages(library(Seurat))
  set.seed(42)
  g <- sprintf("Gene%03d", 1:300); types <- c("A", "B", "C")
  m <- matrix(rexp(900, 0.5), 300, 3, dimnames = list(g, types))
  m[1:30, "A"] <- m[1:30, "A"] + 20; m[31:60, "B"] <- m[31:60, "B"] + 20; m[61:90, "C"] <- m[61:90, "C"] + 20
  mk <- function(lab, pre) {
    x <- sapply(lab, function(t) rpois(300, m[, t]))
    dimnames(x) <- list(g, sprintf("%s%03d", pre, seq_along(lab))); as(x, "CsparseMatrix")
  }
  ref_lab <- rep(types, each = 100); q_lab <- rep(types, each = 40)
  r <- CreateSeuratObject(mk(ref_lab, "ref")); r$celltype <- ref_lab
  out <- capture.output(type = "message", {
    r <- SCTransform(r, verbose = FALSE, seed.use = 42)
    r <- RunPCA(r, npcs = 20, verbose = FALSE, seed.use = 42)
    r <- RunUMAP(r, dims = 1:20, return.model = TRUE, verbose = FALSE, seed.use = 42)
    q <- SCTransform(CreateSeuratObject(mk(q_lab, "qry")), verbose = FALSE, seed.use = 42)
    anc <- FindTransferAnchors(reference = r, query = q, normalization.method = "SCT",
                               reference.reduction = "pca", dims = 1:20, verbose = FALSE)
    q <- MapQuery(anchorset = anc, query = q, reference = r, refdata = list(celltype = "celltype"),
                  reference.reduction = "pca", reduction.model = "umap", verbose = FALSE)
  })
  if (any(grepl("could not find glmGamPoi", out))) stop("SCTransform v2 fell back: glmGamPoi not found")
  acc <- mean(q$predicted.celltype == q_lab)
  if (acc < 0.95) stop("transfer accuracy ", acc)
  msg <- sprintf("Seurat %s with glmGamPoi %s: FindTransferAnchors + MapQuery accuracy %.3f, ref.umap %s",
                 packageVersion("Seurat"), packageVersion("glmGamPoi"), acc,
                 paste(dim(Embeddings(q, "ref.umap")), collapse = " x "))
} else stop("unknown check ", what)

home_after <- list.files(Sys.getenv("HOME"), all.files = TRUE, recursive = TRUE, no.. = TRUE)
new_home <- setdiff(home_after, home_before)
if (length(new_home)) stop("files written to HOME: ", paste(head(new_home, 5), collapse = ", "))
cat("NOTE:", msg, "; nothing written to HOME\n")

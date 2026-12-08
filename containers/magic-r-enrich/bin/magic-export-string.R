#!/usr/bin/env Rscript
# magic-export-string.R: build the STRING gene-level tables (edges.tsv.gz, nodes.tsv.gz) that the
# magic STRING_PPI module reads, from one species' STRING download files. Works offline; does not
# use the STRINGdb package.
#
# Part of the magic-r-enrich image (magic-containers). This is a data-build tool, not analysis
# code. See the image README.md for the table format and ATTRIBUTION.md for the licences.

suppressPackageStartupMessages({
  library(optparse)
  library(data.table)
  library(jsonlite)
})
invisible(Sys.setlocale("LC_COLLATE", "C"))  # comparisons and sorting in C-locale order

.cleanup <- new.env()
.cleanup$paths <- character(0)

die <- function(...) {
  message("magic-export-string.R: ERROR: ", ...)
  unlink(.cleanup$paths)
  quit(save = "no", status = 1)
}

gunzip_to_temp <- function(path) {
  tmp <- tempfile(fileext = ".txt")
  .cleanup$paths <- c(.cleanup$paths, tmp)
  inp <- gzfile(path, "rb")
  out <- file(tmp, "wb")
  on.exit({ close(inp); close(out) })
  repeat {
    buf <- readBin(inp, "raw", 16L * 1024L * 1024L)
    if (length(buf) == 0L) break
    writeBin(buf, out)
  }
  tmp
}

gzip_file <- function(src, dest) {
  inp <- file(src, "rb")
  out <- gzfile(dest, "wb", compression = 9)
  on.exit({ close(inp); close(out) })
  repeat {
    buf <- readBin(inp, "raw", 16L * 1024L * 1024L)
    if (length(buf) == 0L) break
    writeBin(buf, out)
  }
  invisible(dest)
}

# Reads a STRING file (plain or .gz). The header's leading '#' is dropped.
read_string_file <- function(path, sep) {
  if (!file.exists(path)) die("file not found: ", path)
  plain <- if (grepl("\\.gz$", path)) gunzip_to_temp(path) else path
  dt <- fread(plain, sep = sep, quote = "", header = TRUE, colClasses = "character",
              na.strings = NULL, encoding = "UTF-8", showProgress = FALSE)
  if (!identical(plain, path)) unlink(plain)
  setnames(dt, sub("^#", "", names(dt)))
  dt
}

need_cols <- function(dt, cols, what) {
  miss <- setdiff(cols, names(dt))
  if (length(miss)) die(what, " file lacks column(s): ", paste(miss, collapse = ", "),
                        " (found: ", paste(names(dt), collapse = ", "), ")")
}

write_gz_table <- function(dt, target) {
  partial <- file.path(dirname(target), paste0(".", basename(target), ".partial"))
  plain <- tempfile(fileext = ".tsv")
  .cleanup$paths <- c(.cleanup$paths, plain, partial)
  fwrite(dt, plain, sep = "\t", quote = FALSE, na = "", eol = "\n", showProgress = FALSE)
  gzip_file(plain, partial)
  unlink(plain)
  partial
}

description <- paste(
  "Build gene-level STRING tables from one species' STRING download files:",
  "  edges.tsv.gz  ensembl_gene_a, ensembl_gene_b, combined_score (undirected, each gene pair",
  "                once with a < b in C-locale order, no self pairs, score >= --score_floor)",
  "  nodes.tsv.gz  string_id, ensembl_gene, gene_symbol (every STRING protein with an Ensembl",
  "                gene, with or without edges)",
  "Proteins are mapped to genes through the 'Ensembl_gene' rows of the aliases file; gene",
  "symbols are the info file's preferred_name. Edges with an unmapped end are dropped; when",
  "several protein pairs give the same gene pair the highest score is kept.",
  "Works offline from local files (no network, no STRINGdb package). Exits non-zero, writing",
  "nothing, if no edge is left.",
  sep = "\n")

option_list <- list(
  make_option("--links", type = "character",
              help = "<taxon>.protein.links.v12.0.txt.gz (space-separated: protein1 protein2 combined_score)"),
  make_option("--info", type = "character",
              help = "<taxon>.protein.info.v12.0.txt.gz (tab-separated: #string_protein_id preferred_name ...)"),
  make_option("--aliases", type = "character",
              help = "<taxon>.protein.aliases.v12.0.txt.gz (tab-separated: #string_protein_id alias source)"),
  make_option("--score_floor", type = "integer", default = 400L,
              help = "keep edges with combined_score >= this value [default %default]"),
  make_option("--outdir", type = "character",
              help = "output directory; receives edges.tsv.gz and nodes.tsv.gz"),
  make_option("--manifest", type = "character", default = NULL,
              help = "optional MANIFEST.json to create or update with version, floor, sources and counts"),
  make_option("--label", type = "character", default = NULL,
              help = "species key in --manifest [default: basename of --outdir]"),
  make_option("--string_version", type = "character", default = "12.0",
              help = "STRING version recorded in --manifest [default %default]"),
  make_option("--source_url_base", type = "character", default = NULL,
              help = "optional download base URL recorded in --manifest, e.g. https://stringdb-downloads.org/download")
)
parser <- OptionParser(
  usage = "%prog --links FILE --info FILE --aliases FILE --outdir DIR [--score_floor 400] [--manifest FILE]",
  option_list = option_list, description = description)
opt <- parse_args(parser)

for (o in c("links", "info", "aliases", "outdir")) {
  if (is.null(opt[[o]])) die("--", o, " is required (see --help)")
}
if (is.na(opt$score_floor) || opt$score_floor < 0L) die("--score_floor must be a non-negative integer")

# Proteins and their genes.
info <- read_string_file(opt$info, "\t")
need_cols(info, c("string_protein_id", "preferred_name"), "info")
aliases <- read_string_file(opt$aliases, "\t")
need_cols(aliases, c("string_protein_id", "alias", "source"), "aliases")
ens <- unique(aliases[source == "Ensembl_gene", .(string_id = string_protein_id, ensembl_gene = alias)])
rm(aliases); invisible(gc())
multi <- ens[, .N, by = string_id][N > 1L]
if (nrow(multi)) {
  message("magic-export-string.R: note: ", nrow(multi), " protein(s) have several Ensembl_gene ",
          "aliases; the first in C-locale order is used")
  setorder(ens, string_id, ensembl_gene)
  ens <- ens[!duplicated(string_id)]
}
nodes <- merge(info[, .(string_id = string_protein_id, gene_symbol = preferred_name)], ens,
               by = "string_id")
nodes <- nodes[!is.na(ensembl_gene) & ensembl_gene != ""]
setcolorder(nodes, c("string_id", "ensembl_gene", "gene_symbol"))
setorder(nodes, string_id)
n_proteins <- nrow(info)
n_mapped <- nrow(nodes)
taxa <- unique(sub("\\..*$", "", info$string_protein_id))
if (length(taxa) != 1L) die("info file holds several taxa: ", paste(head(taxa), collapse = ", "))

# Edges.
links <- read_string_file(opt$links, " ")
need_cols(links, c("protein1", "protein2", "combined_score"), "links")
links[, combined_score := as.integer(combined_score)]
if (anyNA(links$combined_score)) die("links file has non-integer combined_score values")
n_rows <- nrow(links)
links <- links[combined_score >= opt$score_floor]
n_rows_floor <- nrow(links)
map <- setNames(nodes$ensembl_gene, nodes$string_id)
links[, `:=`(ga = map[protein1], gb = map[protein2])]
unmapped <- is.na(links$ga) | is.na(links$gb)
n_rows_unmapped <- sum(unmapped)
links <- links[!unmapped]
links[, `:=`(a = pmin(ga, gb), b = pmax(ga, gb))]
self <- links$a == links$b
n_rows_self <- sum(self)
links <- links[!self]
edges <- if (nrow(links)) {
  links[, .(combined_score = max(combined_score)), by = .(ensembl_gene_a = a, ensembl_gene_b = b)]
} else {
  data.table(ensembl_gene_a = character(0), ensembl_gene_b = character(0), combined_score = integer(0))
}
rm(links); invisible(gc())
setorder(edges, ensembl_gene_a, ensembl_gene_b)

cat(sprintf("magic-export-string.R: taxon %s: proteins %d, mapped to an Ensembl gene %d, unmapped %d\n",
            taxa, n_proteins, n_mapped, n_proteins - n_mapped))
cat(sprintf("magic-export-string.R: link rows %d; below score floor %d dropped %d; unmapped end dropped %d; self pair dropped %d; gene edges kept %d\n",
            n_rows, opt$score_floor, n_rows - n_rows_floor, n_rows_unmapped, n_rows_self, nrow(edges)))

if (nrow(edges) == 0L) {
  die("no edges left at score floor ", opt$score_floor, " (", n_rows, " link rows read, ",
      n_rows - n_rows_floor, " below the floor, ", n_rows_unmapped, " with an unmapped end); ",
      "nothing was written")
}

dir.create(opt$outdir, showWarnings = FALSE, recursive = TRUE)
p_edges <- write_gz_table(edges, file.path(opt$outdir, "edges.tsv.gz"))
p_nodes <- write_gz_table(nodes, file.path(opt$outdir, "nodes.tsv.gz"))
if (!file.rename(p_edges, file.path(opt$outdir, "edges.tsv.gz")) ||
    !file.rename(p_nodes, file.path(opt$outdir, "nodes.tsv.gz"))) {
  die("could not move the tables into place in ", opt$outdir)
}
cat("magic-export-string.R: wrote ", file.path(opt$outdir, "edges.tsv.gz"), " (", nrow(edges),
    " edges) and ", file.path(opt$outdir, "nodes.tsv.gz"), " (", nrow(nodes), " nodes)\n", sep = "")

if (!is.null(opt$manifest)) {
  label <- if (is.null(opt$label)) basename(normalizePath(opt$outdir)) else opt$label
  src <- lapply(c(links = opt$links, info = opt$info, aliases = opt$aliases), function(p) {
    f <- basename(p)
    entry <- list(file = f, sha256 = unname(tools::sha256sum(p)))
    if (!is.null(opt$source_url_base)) {
      dir <- sub("^[0-9]+\\.(.*)\\.txt\\.gz$", "\\1", f)
      entry <- c(list(url = paste(sub("/+$", "", opt$source_url_base), dir, f, sep = "/")), entry)
    }
    entry
  })
  man <- if (file.exists(opt$manifest)) fromJSON(opt$manifest, simplifyVector = FALSE) else list()
  if (!is.null(man$string_version) && !identical(man$string_version, opt$string_version)) {
    die("manifest records string_version ", man$string_version, ", this export is ", opt$string_version)
  }
  if (!is.null(man$score_floor) && !identical(as.integer(man$score_floor), opt$score_floor)) {
    die("manifest records score_floor ", man$score_floor, ", this export is ", opt$score_floor)
  }
  man$string_version <- opt$string_version
  man$score_floor <- opt$score_floor
  man$build_date <- format(Sys.time(), "%Y-%m-%d", tz = "UTC")
  man$columns <- list(edges = list("ensembl_gene_a", "ensembl_gene_b", "combined_score"),
                      nodes = list("string_id", "ensembl_gene", "gene_symbol"))
  if (is.null(man$species)) man$species <- list()
  man$species[[label]] <- list(
    taxon_id = taxa,
    files = list(edges = paste0(label, "/edges.tsv.gz"), nodes = paste0(label, "/nodes.tsv.gz")),
    sources = unname(src),
    n_proteins = n_proteins,
    n_nodes = nrow(nodes),
    n_edges = nrow(edges),
    n_link_rows = n_rows,
    n_link_rows_below_floor = n_rows - n_rows_floor,
    n_link_rows_unmapped = n_rows_unmapped,
    n_link_rows_self = n_rows_self
  )
  man$species <- man$species[order(names(man$species))]
  man$taxon_ids <- lapply(man$species, function(s) s$taxon_id)
  write_json(man, opt$manifest, auto_unbox = TRUE, pretty = TRUE, digits = NA)
  cat("magic-export-string.R: updated ", opt$manifest, " (species key '", label, "')\n", sep = "")
}

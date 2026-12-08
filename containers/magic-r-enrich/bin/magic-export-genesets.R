#!/usr/bin/env Rscript
# magic-export-genesets.R: export MSigDB gene sets (via msigdbr) as the genesets.tsv.gz table that
# the magic PATHWAY and GSVA modules read, or validate such a table.
#
# Part of the magic-r-enrich image (magic-containers). This is a data-build tool, not analysis
# code. See the image README.md for the table format and ATTRIBUTION.md for the licences.

suppressPackageStartupMessages({
  library(optparse)
  library(data.table)
  library(jsonlite)
})
invisible(Sys.setlocale("LC_COLLATE", "C"))  # comparisons and sorting in C-locale order

# ---------------------------------------------------------------------------------------------
# Constants (the db_key rule of PLAN.md 6.8 / 14.3 / 14.10 item 7)
# ---------------------------------------------------------------------------------------------

# Subcollections stripped from every export because MSigDB distributes them under further
# restrictions (licence decision taken with the user, PLAN.md 14.10 item 7). A later licence
# decision is a one-line change here.
DROPPED_SUBCOLLECTIONS <- c("C2" = "CP:KEGG_LEGACY", "C2" = "CP:BIOCARTA")

# The seven bundled keys, in their documented order.
DB_KEYS <- c("hallmark", "c2", "kegg", "reactome", "go_bp", "go_mf", "go_cc")

# Subcollections of C2 that are kept out of the `c2` key (the two dropped ones and the two that
# have keys of their own).
C2_EXCLUDED <- c(unname(DROPPED_SUBCOLLECTIONS), "CP:KEGG_MEDICUS", "CP:REACTOME")

# Collections a table built by this script may contain (human codes only: the mouse rule maps
# the human collections, so a mouse-native MH/M2/M5 code means the rule was broken).
ALLOWED_COLLECTIONS <- c("H", "C2", "C5")

HEADER <- c("db_key", "collection", "subcollection", "gs_name", "ensembl_gene", "gene_symbol")
DB_KEY_PATTERN <- "^[a-z0-9_]{1,64}$"

# db_key for one (collection, subcollection) pair; NA when the pair is not exported.
db_key_for <- function(collection, subcollection) {
  if (collection == "H") return("hallmark")
  if (collection == "C2") {
    if (subcollection %in% DROPPED_SUBCOLLECTIONS) return(NA_character_)
    if (subcollection == "CP:KEGG_MEDICUS") return("kegg")
    if (subcollection == "CP:REACTOME") return("reactome")
    return("c2")
  }
  if (collection == "C5") {
    return(switch(subcollection, "GO:BP" = "go_bp", "GO:MF" = "go_mf", "GO:CC" = "go_cc",
                  NA_character_))
  }
  NA_character_
}

# Files removed before any exit with an error (quit() does not run on.exit handlers).
.cleanup <- new.env()
.cleanup$paths <- character(0)

die <- function(...) {
  message("magic-export-genesets.R: ERROR: ", ...)
  unlink(.cleanup$paths)
  quit(save = "no", status = 1)
}

# ---------------------------------------------------------------------------------------------
# I/O helpers: gzip through base R (deterministic header, no timestamp), atomic renames
# ---------------------------------------------------------------------------------------------

gunzip_to_temp <- function(path) {
  tmp <- tempfile(fileext = ".tsv")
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

read_table <- function(path) {
  plain <- if (grepl("\\.gz$", path)) gunzip_to_temp(path) else path
  on.exit(if (!identical(plain, path)) unlink(plain))
  first <- readLines(plain, n = 1L, warn = FALSE)
  header <- strsplit(first, "\t", fixed = TRUE)[[1]]
  dt <- fread(plain, sep = "\t", quote = "", header = TRUE, colClasses = "character",
              na.strings = NULL, encoding = "UTF-8", showProgress = FALSE)
  list(header = header, data = dt)
}

# ---------------------------------------------------------------------------------------------
# Validation mode
# ---------------------------------------------------------------------------------------------

validate_table <- function(path) {
  problems <- character(0)
  add <- function(...) problems <<- c(problems, paste0(...))
  if (!file.exists(path)) return(paste0("file not found: ", path))
  tab <- tryCatch(read_table(path), error = function(e) e)
  if (inherits(tab, "error")) return(paste0("cannot read table: ", conditionMessage(tab)))
  if (!identical(tab$header, HEADER)) {
    return(paste0("header is '", paste(tab$header, collapse = "\t"), "', expected '",
                  paste(HEADER, collapse = "\t"), "'"))
  }
  dt <- tab$data
  if (nrow(dt) == 0L) return("table has no rows")
  bad_value <- function(x) is.na(x) | x == "" | x == "NA"
  for (col in c("db_key", "collection", "gs_name", "ensembl_gene", "gene_symbol")) {
    n <- sum(bad_value(dt[[col]]))
    if (n > 0L) add(n, " row(s) with an empty or NA ", col)
  }
  n <- sum(is.na(dt$subcollection) | dt$subcollection == "NA")
  if (n > 0L) add(n, " row(s) with subcollection NA (must be a code or the empty string)")
  keys <- unique(dt$db_key)
  bad_pattern <- keys[!grepl(DB_KEY_PATTERN, keys)]
  if (length(bad_pattern)) add("db_key(s) not matching ", DB_KEY_PATTERN, ": ",
                               paste(bad_pattern, collapse = ", "))
  unknown <- setdiff(keys, DB_KEYS)
  if (length(unknown)) add("db_key(s) outside the seven bundled keys: ", paste(unknown, collapse = ", "))
  for (k in DB_KEYS) if (!any(dt$db_key == k)) add("db_key '", k, "' has no gene sets")
  colls <- setdiff(unique(dt$collection), ALLOWED_COLLECTIONS)
  if (length(colls)) add("collection(s) other than H, C2, C5 (mouse-native code?): ",
                         paste(colls, collapse = ", "))
  n <- sum(dt$subcollection %in% DROPPED_SUBCOLLECTIONS)
  if (n > 0L) add(n, " row(s) with a stripped subcollection (",
                  paste(DROPPED_SUBCOLLECTIONS, collapse = ", "), ")")
  legacy <- unique(dt$gs_name[startsWith(dt$gs_name, "KEGG_") & !startsWith(dt$gs_name, "KEGG_MEDICUS_")])
  if (length(legacy)) add(length(legacy), " set(s) named KEGG_* but not KEGG_MEDICUS_* (KEGG legacy): ",
                          paste(head(legacy, 5), collapse = ", "))
  biocarta <- unique(dt$gs_name[startsWith(dt$gs_name, "BIOCARTA_")])
  if (length(biocarta)) add(length(biocarta), " set(s) named BIOCARTA_*: ",
                            paste(head(biocarta, 5), collapse = ", "))
  kegg <- dt[db_key == "kegg"]
  n <- sum(!startsWith(kegg$gs_name, "KEGG_MEDICUS_"))
  if (n > 0L) add(n, " kegg row(s) whose set name is not KEGG_MEDICUS_*")
  n <- sum(kegg$subcollection != "CP:KEGG_MEDICUS")
  if (n > 0L) add(n, " kegg row(s) whose subcollection is not CP:KEGG_MEDICUS")
  n <- sum(dt[db_key == "reactome"]$subcollection != "CP:REACTOME")
  if (n > 0L) add(n, " reactome row(s) whose subcollection is not CP:REACTOME")
  n <- sum(dt[db_key == "c2"]$subcollection %in% C2_EXCLUDED)
  if (n > 0L) add(n, " c2 row(s) carrying a subcollection kept out of c2 (",
                  paste(C2_EXCLUDED, collapse = ", "), ")")
  n <- sum(duplicated(dt))
  if (n > 0L) add(n, " duplicate row(s)")
  problems
}

run_validate <- function(path) {
  problems <- validate_table(path)
  if (length(problems)) {
    for (p in problems) message("magic-export-genesets.R: INVALID: ", p)
    message("magic-export-genesets.R: validation FAILED for ", path)
    quit(save = "no", status = 1)
  }
  cat("magic-export-genesets.R: validation passed for ", path, "\n", sep = "")
  invisible(TRUE)
}

# ---------------------------------------------------------------------------------------------
# Export mode
# ---------------------------------------------------------------------------------------------

msigdbr_release <- function(cache_dir) {
  Sys.setenv(R_USER_CACHE_DIR = normalizePath(cache_dir, mustWork = TRUE))
  ns <- asNamespace("msigdbr")
  info <- tryCatch(
    suppressMessages(get("check_cache", envir = ns)()),
    error = function(e) {
      die("could not obtain the msigdbr ", format(utils::packageVersion("msigdbr")),
          " gene-set data. This export needs internet access (it downloads the pinned msigdbr ",
          "data file into the cache directory on first use) and a writable --cache_dir. ",
          "Underlying error: ", conditionMessage(e))
    })
  zip_name <- sub("\\?.*$", "", basename(info$zip_url))
  zip_path <- file.path(info$cache_dir, zip_name)
  md5 <- unname(tools::md5sum(zip_path))
  if (!identical(md5, info$zip_md5)) {
    die("cached msigdbr data file ", zip_path, " has md5 ", md5, " but msigdbr ",
        format(utils::packageVersion("msigdbr")), " expects ", info$zip_md5,
        "; remove it from the cache directory and run again")
  }
  list(url = info$zip_url, file = zip_name, md5 = md5,
       sha256 = unname(tools::sha256sum(zip_path)))
}

run_export <- function(opt) {
  if (is.null(opt$species) || is.null(opt$outdir) || is.null(opt$cache_dir)) {
    die("--species, --outdir and --cache_dir are required (see --help)")
  }
  suppressPackageStartupMessages(library(msigdbr))
  species <- opt$species
  known <- msigdbr_species()
  if (!(species %in% c(known$species_name, known$species_common_name))) {
    die("species '", species, "' is not known to msigdbr (see msigdbr::msigdbr_species())")
  }
  dir.create(opt$cache_dir, showWarnings = FALSE, recursive = TRUE)
  if (file.access(opt$cache_dir, 2) != 0) die("--cache_dir ", opt$cache_dir, " is not writable")
  source_info <- msigdbr_release(opt$cache_dir)

  # Codes are read from msigdbr_collections(); the build fails if the rule does not fit them.
  colls <- as.data.table(msigdbr_collections(db_species = "HS"))
  colls[is.na(gs_subcollection), gs_subcollection := ""]
  release <- unique(colls$db_version)
  if (length(release) != 1L) die("msigdbr_collections() reports several db_version values")
  for (j in seq_along(DROPPED_SUBCOLLECTIONS)) {
    want_coll <- names(DROPPED_SUBCOLLECTIONS)[j]
    want_sub <- unname(DROPPED_SUBCOLLECTIONS[j])
    if (!nrow(colls[gs_collection == want_coll & gs_subcollection == want_sub])) {
      die("subcollection ", want_sub, " not found in msigdbr_collections(); ",
          "the stripping rule no longer fits this MSigDB release and needs a decision")
    }
  }
  colls[, db_key := mapply(db_key_for, gs_collection, gs_subcollection)]
  for (k in DB_KEYS) {
    if (!colls[db_key == k, .N]) die("no MSigDB subcollection maps to db_key '", k, "'")
  }
  stripped_codes <- colls[gs_subcollection %in% DROPPED_SUBCOLLECTIONS]
  used <- colls[!is.na(db_key)]

  message("magic-export-genesets.R: MSigDB ", release, ", target species ", species)
  pieces <- list()
  stripped_sets <- list()
  for (coll in unique(used$gs_collection)) {
    mdb <- as.data.table(suppressMessages(
      msigdbr(db_species = "HS", species = species, collection = coll)))
    mdb[is.na(gs_subcollection), gs_subcollection := ""]
    dropped <- mdb[gs_subcollection %in% DROPPED_SUBCOLLECTIONS,
                   .(n_sets = uniqueN(gs_name)), by = gs_subcollection]
    stripped_sets[[coll]] <- dropped
    keymap <- used[gs_collection == coll, .(gs_subcollection, db_key)]
    sel <- merge(mdb, keymap, by = "gs_subcollection")
    pieces[[coll]] <- sel[, .(db_key, collection = gs_collection, subcollection = gs_subcollection,
                              gs_name, ensembl_gene, gene_symbol)]
  }
  dt <- rbindlist(pieces)
  if (!nrow(dt)) die("msigdbr returned no gene sets for species '", species, "'")

  missing <- is.na(dt$ensembl_gene) | dt$ensembl_gene == "" |
             is.na(dt$gene_symbol) | dt$gene_symbol == ""
  n_missing <- dt[missing, .N, by = db_key]
  dt <- dt[!missing]
  n_before <- dt[, .N, by = db_key]
  dt <- unique(dt)
  n_after <- dt[, .N, by = db_key]
  setorderv(dt, HEADER)

  # Write beside the target under a temporary name, validate, then rename: a failed run never
  # leaves a genesets.tsv.gz behind.
  dir.create(opt$outdir, showWarnings = FALSE, recursive = TRUE)
  target <- file.path(opt$outdir, "genesets.tsv.gz")
  partial <- file.path(opt$outdir, ".genesets.tsv.gz.partial")
  plain <- tempfile(fileext = ".tsv")
  .cleanup$paths <- c(plain, partial)
  on.exit(unlink(c(plain, partial)), add = TRUE)
  fwrite(dt, plain, sep = "\t", quote = FALSE, na = "", eol = "\n", showProgress = FALSE)
  gzip_file(plain, partial)
  problems <- validate_table(partial)
  if (length(problems)) {
    for (p in problems) message("magic-export-genesets.R: INVALID: ", p)
    die("the exported table failed validation; nothing was written")
  }
  if (!file.rename(partial, target)) die("could not move the table into place: ", target)

  # Counts per db_key.
  count_of <- function(tab, k) { v <- tab[db_key == k]$N; if (length(v)) v else 0L }
  per_key <- list()
  for (k in DB_KEYS) {
    sub <- dt[db_key == k]
    src <- used[db_key == k, .(collection = gs_collection, subcollection = gs_subcollection)]
    per_key[[k]] <- list(
      db_species = "HS",
      target_species = species,
      sources = src,
      n_sets = uniqueN(sub$gs_name),
      n_genes = uniqueN(sub$ensembl_gene),
      n_rows = nrow(sub),
      n_rows_dropped_missing_id = count_of(n_missing, k),
      n_rows_duplicate_removed = count_of(n_before, k) - count_of(n_after, k)
    )
  }
  stripped_here <- rbindlist(stripped_sets)
  species_entry <- list(
    species = species,
    file = paste0(basename(normalizePath(opt$outdir)), "/genesets.tsv.gz"),
    n_rows = nrow(dt),
    n_sets = uniqueN(dt$gs_name),
    n_rows_dropped_missing_id = sum(n_missing$N),
    n_rows_duplicate_removed = sum(n_before$N) - sum(n_after$N),
    stripped_sets = lapply(unname(DROPPED_SUBCOLLECTIONS), function(s) {
      v <- stripped_here[gs_subcollection == s]$n_sets
      list(subcollection = s, n_sets = if (length(v)) v else 0L)
    }),
    db_keys = per_key
  )
  for (k in DB_KEYS) {
    message(sprintf("  %-9s sets %6d  genes %6d  rows %8d  dropped(missing id) %6d  duplicates removed %6d",
                    k, per_key[[k]]$n_sets, per_key[[k]]$n_genes, per_key[[k]]$n_rows,
                    per_key[[k]]$n_rows_dropped_missing_id, per_key[[k]]$n_rows_duplicate_removed))
  }
  cat("magic-export-genesets.R: wrote ", target, " (", nrow(dt), " rows)\n", sep = "")

  if (!is.null(opt$manifest)) {
    label <- if (is.null(opt$label)) basename(normalizePath(opt$outdir)) else opt$label
    man <- if (file.exists(opt$manifest)) fromJSON(opt$manifest, simplifyVector = FALSE) else list()
    if (!is.null(man$msigdb_release) && !identical(man$msigdb_release, release)) {
      die("manifest ", opt$manifest, " records msigdb_release ", man$msigdb_release,
          ", this export is ", release)
    }
    man$msigdb_release <- release
    man$msigdbr_version <- format(utils::packageVersion("msigdbr"))
    man$babelgene_version <- format(utils::packageVersion("babelgene"))
    man$source <- source_info
    man$build_date <- format(Sys.time(), "%Y-%m-%d", tz = "UTC")
    man$db_species <- "HS"
    man$db_keys <- as.list(DB_KEYS)
    man$db_key_pattern <- DB_KEY_PATTERN
    man$columns <- as.list(HEADER)
    man$stripped_subcollections <- lapply(seq_len(nrow(stripped_codes)), function(i) list(
      collection = stripped_codes$gs_collection[i],
      subcollection = stripped_codes$gs_subcollection[i],
      n_sets = stripped_codes$num_genesets[i]))
    if (is.null(man$species)) man$species <- list()
    man$species[[label]] <- species_entry
    man$species <- man$species[order(names(man$species))]
    write_json(man, opt$manifest, auto_unbox = TRUE, pretty = TRUE, digits = NA)
    cat("magic-export-genesets.R: updated ", opt$manifest, " (species key '", label, "')\n", sep = "")
  }
  invisible(TRUE)
}

# ---------------------------------------------------------------------------------------------
# Command line
# ---------------------------------------------------------------------------------------------

description <- paste(
  "Export MSigDB gene sets with msigdbr as a genesets.tsv.gz table (columns db_key, collection,",
  "subcollection, gs_name, ensembl_gene, gene_symbol; one row per gene per set), or validate",
  "such a table.",
  "",
  "Export always reads the human MSigDB (db_species = \"HS\") and maps it to --species with",
  "msigdbr's ortholog mapping (babelgene). Keys: hallmark = H; kegg = C2 CP:KEGG_MEDICUS;",
  "reactome = C2 CP:REACTOME; c2 = every other C2 subcollection except the stripped ones;",
  "go_bp, go_mf, go_cc = C5 GO:BP, GO:MF, GO:CC. Stripped (never exported): C2 CP:KEGG_LEGACY",
  "and C2 CP:BIOCARTA (MSigDB lists them under further licence restrictions).",
  "",
  "NETWORK: the image does not contain the msigdbr data. On first use the export downloads the",
  "msigdbr data file pinned by the installed msigdbr into --cache_dir, so it needs:",
  "  - internet access, and",
  "  - a writable cache directory (--cache_dir).",
  "Without them it exits non-zero and writes no table.",
  "",
  "Validation (--validate FILE) checks a table built by this script: the six columns in order;",
  "no empty or NA db_key, collection, gs_name, ensembl_gene or gene_symbol (subcollection may be",
  "empty); all seven keys present and no other key; collections H, C2, C5 only; no KEGG legacy",
  "or BioCarta set. It is stricter than the PATHWAY and GSVA modules, which accept a custom table",
  "with fewer keys or other keys, as long as every db_key matches ^[a-z0-9_]{1,64}$.",
  sep = "\n")

option_list <- list(
  make_option("--species", type = "character",
              help = "target species, any name msigdbr::msigdbr_species() accepts (e.g. \"Homo sapiens\", \"Mus musculus\")"),
  make_option("--outdir", type = "character",
              help = "output directory; receives genesets.tsv.gz"),
  make_option("--cache_dir", type = "character",
              help = "writable msigdbr cache directory (used as R_USER_CACHE_DIR; the data file is downloaded here on first use)"),
  make_option("--manifest", type = "character", default = NULL,
              help = "optional MANIFEST.json to create or update with release, sources and counts for this species"),
  make_option("--label", type = "character", default = NULL,
              help = "species key in --manifest [default: basename of --outdir]"),
  make_option("--validate", type = "character", default = NULL, metavar = "FILE",
              help = "validate an existing genesets.tsv.gz and exit (0 = valid)")
)

parser <- OptionParser(usage = "%prog --species NAME --outdir DIR --cache_dir DIR [--manifest FILE]\n       %prog --validate FILE",
                       option_list = option_list, description = description)
opt <- parse_args(parser)

if (!is.null(opt$validate)) {
  run_validate(opt$validate)
} else {
  run_export(opt)
}

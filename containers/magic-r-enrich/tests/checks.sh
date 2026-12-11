#!/usr/bin/env bash
# In-container checks for magic-r-enrich. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                          this tests/ directory, read-only
#   /magic-lock/environment.lock.txt      the image's lock file, read-only
#   current directory                     a fresh writable scratch directory
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed.

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR"

# Libraries that must load. Task 11 (the freeze) extends this list and nowhere else.
LIBRARIES=(
    fgsea clusterProfiler enrichplot GSVA WGCNA igraph ggraph ComplexHeatmap ggplot2 ggrepel
    data.table jsonlite optparse ragg msigdbr babelgene BiocParallel cowplot circlize
)
# Must NOT be installed (PLAN.md 6.9: it contacts string-db.org on every load).
ABSENT_LIBRARIES=(STRINGdb)
DATA="${MAGIC_DATA_DIR:-}"

# Lock export command (identical in README.md, section "Lock export command").
lock_export() {
    micromamba env export -p /opt/conda --explicit --md5
}

failed=0
run_check() { # run_check <name> <function>
    local name="$1" out rc
    out="$("$2" 2>&1)"
    rc=$?
    if [[ $rc -eq 0 ]]; then
        # A check may report one result line on success: "NOTE: <text>".
        local note; note="$(printf '%s\n' "$out" | grep -m1 '^NOTE: ' | cut -c7-)"
        printf 'PASS %s%s\n' "$name" "${note:+ ($note)}"
    else
        printf 'FAIL %s: %s\n' "$name" "$(printf '%s' "$out" | tail -n 15 | tr '\n' ' ')"
        failed=1
    fi
}

# ---------------------------------------------------------------------------------------------
check_path_without_activation() {
    local t p
    for t in R Rscript bash ps micromamba; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ -z "${CONDA_PREFIX:-}" && -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "conda activation variables are set"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    # R from a completely empty environment, by absolute path.
    local v
    v="$(env -i "$(command -v Rscript)" -e 'cat(R.version$major, R.version$minor, sep = ".")')" || return 1
    echo "NOTE: R $v"
    [[ "$v" == 4.5.* ]] || { echo "R is $v, expected 4.5.x"; return 1; }
}

check_libraries_load() {
    Rscript -e '
        libs <- commandArgs(trailingOnly = TRUE)
        bad <- character(0)
        for (l in libs) {
            ok <- tryCatch({ suppressPackageStartupMessages(library(l, character.only = TRUE)); TRUE },
                           error = function(e) { message(l, ": ", conditionMessage(e)); FALSE })
            if (!ok) bad <- c(bad, l)
        }
        cat("loaded", length(libs) - length(bad), "of", length(libs), "\n")
        if (length(bad)) { cat("failed:", bad, "\n"); quit(status = 1) }
    ' "${LIBRARIES[@]}" || return 1
    local a
    for a in "${ABSENT_LIBRARIES[@]}"; do
        if Rscript -e "quit(status = if (requireNamespace(\"$a\", quietly = TRUE)) 0 else 1)" 2>/dev/null; then
            echo "$a is installed but must not be"; return 1
        fi
    done
    echo "absent as required: ${ABSENT_LIBRARIES[*]}"
}

check_read_only_non_root() {
    local uid; uid="$(id -u)"
    [[ "$uid" != 0 ]] || { echo "running as root"; return 1; }
    if touch /opt/magic-write-probe 2>/dev/null || mkdir /opt/conda/magic-write-probe 2>/dev/null; then
        echo "writing under /opt succeeded"; return 1
    fi
    local ww nr
    ww="$(find /opt -xdev -perm -o+w ! -type l 2>/dev/null | head -n 5)"
    [[ -z "$ww" ]] || { echo "world-writable under /opt: $ww"; return 1; }
    nr="$(find /opt -xdev ! -perm -o+r ! -type l 2>/dev/null | head -n 5)"
    [[ -z "$nr" ]] || { echo "not world-readable under /opt: $nr"; return 1; }
    # Ownership is only meaningful under Docker: an unprivileged Apptainer conversion of a
    # docker-daemon: image shows every file as owned by the calling user.
    if [[ "$ENGINE" == docker ]]; then
        nr="$(find /opt -xdev ! -user root 2>/dev/null | head -n 5)"
        [[ -z "$nr" ]] || { echo "not owned by root under /opt: $nr"; return 1; }
    fi
    # R starts with an unwritable HOME.
    HOME=/opt/conda Rscript -e 'cat("R ok with HOME", Sys.getenv("HOME"), "\n")' || return 1
}

check_lock_matches_image() {
    local img lock
    img="$(lock_export)" || { echo "lock export failed"; return 1; }
    img="$(printf '%s\n' "$img" | grep -v '^[#@]' | sort)"
    lock="$(grep -v '^[#@]' "$LOCK" | sort)"
    [[ -n "$lock" ]] || { echo "lock file is empty"; return 1; }
    if [[ "$img" != "$lock" ]]; then
        diff <(printf '%s\n' "$lock") <(printf '%s\n' "$img") | head -n 10
        return 1
    fi
    grep -q '/procps-ng-' <<<"$img" || { echo "procps-ng missing from the image"; return 1; }
    grep -q '/procps-ng-' "$LOCK" || { echo "procps-ng missing from the lock file"; return 1; }
    echo "NOTE: $(wc -l <<<"$img") packages match"
}

check_thread_caps() {
    # Dockerfile ENV (task 15): BLAS and OpenMP single-threaded. The R process must hold one
    # thread after a BLAS call (an uncapped OpenBLAS starts one thread per core).
    local v
    for v in OMP_NUM_THREADS OPENBLAS_NUM_THREADS MKL_NUM_THREADS; do
        [[ "${!v:-}" == 1 ]] || { echo "$v is '${!v:-}', expected 1"; return 1; }
    done
    Rscript -e '
        m <- matrix(stats::runif(1e6), 1000)
        x <- crossprod(m)
        th <- grep("^Threads:", readLines("/proc/self/status"), value = TRUE)
        th <- as.integer(sub("^Threads:[[:space:]]*", "", th))
        cat(sprintf("NOTE: OMP/OPENBLAS/MKL_NUM_THREADS=1, R threads after a BLAS call: %d\n", th))
        if (!identical(th, 1L)) stop("R holds ", th, " threads after a BLAS call, expected 1")
    '
}

check_graphics_headless() {
    local out rc
    out="$(graphics_headless_r 2>&1)"; rc=$?
    printf '%s\n' "$out"
    [[ $rc -eq 0 ]] || return 1
    if grep -qi "fontconfig error\|cannot open display\|no font" <<<"$out"; then
        echo "font or display error on stderr"; return 1
    fi
}

graphics_headless_r() {
    Rscript -e '
        suppressPackageStartupMessages({ library(ggplot2); library(ggrepel); library(ragg); library(ComplexHeatmap) })
        warns <- character(0)
        res <- withCallingHandlers({
            df <- data.frame(x = 1:5, y = c(2, 4, 1, 5, 3), lab = paste0("Gene", 1:5))
            p <- ggplot(df, aes(x, y, label = lab)) + geom_point() + geom_text_repel(seed = 1) +
                 labs(title = "Headless text check")
            agg_png("plot.png", width = 600, height = 400, res = 100); print(p); invisible(dev.off())
            pdf("plot.pdf", width = 6, height = 4); print(p); invisible(dev.off())
            set.seed(1); m <- matrix(rnorm(100), 10, dimnames = list(paste0("g", 1:10), paste0("s", 1:10)))
            agg_png("heatmap.png", width = 600, height = 600, res = 100); draw(Heatmap(m, name = "z")); invisible(dev.off())
            # Text really drawn: a capture holding only a label must differ from a blank one.
            cap <- agg_capture(width = 200, height = 100, background = "white")
            grid::grid.newpage(); grid::grid.text("Label", gp = grid::gpar(fontsize = 30)); txt <- cap(native = FALSE); invisible(dev.off())
            cap <- agg_capture(width = 200, height = 100, background = "white")
            grid::grid.newpage(); blank <- cap(native = FALSE); invisible(dev.off())
            agg_png("text.png", width = 200, height = 100, background = "white"); grid::grid.newpage(); grid::grid.text("Label", gp = grid::gpar(fontsize = 30)); invisible(dev.off())
            agg_png("blank.png", width = 200, height = 100, background = "white"); grid::grid.newpage(); invisible(dev.off())
            list(txt = txt, blank = blank)
        }, warning = function(w) { warns <<- c(warns, conditionMessage(w)); invokeRestart("muffleWarning") })
        sizes <- file.size(c("plot.png", "plot.pdf", "heatmap.png", "text.png", "blank.png"))
        cat("sizes:", sizes, "\n")
        if (any(is.na(sizes) | sizes == 0)) stop("an output file is missing or empty")
        n_ink <- sum(res$txt != "#FFFFFF" & res$txt != "white")
        n_blank <- sum(res$blank != "#FFFFFF" & res$blank != "white")
        cat("non-white pixels: text", n_ink, "blank", n_blank, "\n")
        if (n_blank != 0 || n_ink < 50) stop("text was not drawn")
        if (identical(unname(tools::md5sum("text.png")), unname(tools::md5sum("blank.png")))) stop("text PNG equals blank PNG")
        bad <- grep("font|display|X11|cairo", warns, value = TRUE, ignore.case = TRUE)
        if (length(warns)) cat("warnings:", warns, sep = "\n  ")
        if (length(bad)) stop("font or display warnings")
    '
}

check_enrich_api_probe() {
    Rscript -e '
        suppressPackageStartupMessages({ library(fgsea); library(BiocParallel); library(GSVA)
                                         library(igraph); library(ggraph); library(ggplot2); library(ragg) })
        set.seed(42)
        genes <- paste0("G", 1:1000)
        ranks <- setNames(sort(rnorm(1000), decreasing = TRUE), genes)
        sets <- list(top = genes[1:40], bottom = genes[961:1000], random = sample(genes, 50))
        run <- function() { set.seed(1); fgsea(sets, ranks, minSize = 10, maxSize = 500, BPPARAM = SerialParam()) }
        a <- run(); b <- run()
        a$leadingEdge <- NULL; b$leadingEdge <- NULL
        if (!isTRUE(all.equal(as.data.frame(a), as.data.frame(b)))) stop("fgsea results differ between two seeded runs")
        print(a[, c("pathway", "NES", "padj")])
        if (!exists("gsvaParam", asNamespace("GSVA")) || !exists("ssgseaParam", asNamespace("GSVA"))) stop("GSVA 2.x parameter API missing")
        cat("GSVA", format(packageVersion("GSVA")), "gsvaParam and ssgseaParam present\n")
        g <- make_ring(8) %u% make_star(5, mode = "undirected")
        V(g)$name <- paste0("N", seq_len(vcount(g)))
        p <- ggraph(g, layout = "fr") + geom_edge_link() + geom_node_point() + geom_node_text(aes(label = name))
        set.seed(1); agg_png("network.png", width = 500, height = 500); print(p); invisible(dev.off())
        if (!isTRUE(file.size("network.png") > 0)) stop("network plot not written")
        cat("network.png", file.size("network.png"), "bytes\n")
    '
}

check_data_layout() {
    [[ "$DATA" == /opt/magic/data ]] || { echo "MAGIC_DATA_DIR is '$DATA', expected /opt/magic/data"; return 1; }
    local expected actual
    expected="$(printf '%s\n' ATTRIBUTION.md msigdb/MANIFEST.json msigdb/human/genesets.tsv.gz \
        msigdb/mouse/genesets.tsv.gz string/MANIFEST.json string/human/edges.tsv.gz \
        string/human/nodes.tsv.gz string/mouse/edges.tsv.gz string/mouse/nodes.tsv.gz | sort)"
    actual="$(cd "$DATA" && find . -mindepth 1 \( -type f -o -type l \) | sed 's#^\./##' | sort)"
    if [[ "$expected" != "$actual" ]]; then
        echo "tree differs:"; diff <(echo "$expected") <(echo "$actual"); return 1
    fi
    local nr; nr="$(find "$DATA" ! -perm -o+r | head)"
    [[ -z "$nr" ]] || { echo "not world-readable: $nr"; return 1; }
    nr="$(find "$DATA" -type d ! -perm -o+x | head)"
    [[ -z "$nr" ]] || { echo "directory not world-searchable: $nr"; return 1; }
    Rscript -e '
        suppressPackageStartupMessages(library(jsonlite))
        d <- Sys.getenv("MAGIC_DATA_DIR")
        m <- fromJSON(file.path(d, "msigdb/MANIFEST.json"), simplifyVector = FALSE)
        s <- fromJSON(file.path(d, "string/MANIFEST.json"), simplifyVector = FALSE)
        keys <- c("hallmark", "c2", "kegg", "reactome", "go_bp", "go_mf", "go_cc")
        if (!is.character(m$msigdb_release) || !nzchar(m$msigdb_release)) stop("msigdb_release missing")
        if (!identical(s$string_version, "12.0")) stop("string_version is not \"12.0\"")
        st <- vapply(m$stripped_subcollections, function(x) x$subcollection, "")
        n <- vapply(m$stripped_subcollections, function(x) as.numeric(x$n_sets), 0)
        for (code in c("CP:KEGG_LEGACY", "CP:BIOCARTA")) {
            if (!(code %in% st) || !(n[st == code] > 0)) stop("stripped code ", code, " not recorded with a set count > 0")
        }
        for (sp in c("human", "mouse")) {
            e <- m$species[[sp]]
            if (is.null(e)) stop("msigdb MANIFEST lacks species ", sp)
            for (k in keys) {
                x <- e$db_keys[[k]]
                if (is.null(x)) stop(sp, ": db_key ", k, " missing from MANIFEST")
                if (!identical(x$db_species, "HS")) stop(sp, "/", k, ": db_species is not HS")
                if (!is.character(x$target_species) || !nzchar(x$target_species)) stop(sp, "/", k, ": no target species")
                if (!is.numeric(x$n_rows_dropped_missing_id)) stop(sp, "/", k, ": no dropped-row count")
                if (!is.numeric(x$n_rows_duplicate_removed)) stop(sp, "/", k, ": no duplicate count")
                if (!length(x$sources)) stop(sp, "/", k, ": no source codes")
            }
        }
        if (!identical(m$species$mouse$db_keys$hallmark$target_species, "Mus musculus")) stop("mouse target species wrong")
        for (sp in c("human", "mouse")) if (is.null(s$species[[sp]])) stop("string MANIFEST lacks ", sp)
        cat("msigdb_release", m$msigdb_release, "| string_version", s$string_version, "\n")
    '
}

# Shared R loader for the bundled tables (exact strings, no NA conversion).
R_LOAD='
suppressPackageStartupMessages({ library(data.table); library(jsonlite) })
invisible(Sys.setlocale("LC_COLLATE", "C"))
d <- Sys.getenv("MAGIC_DATA_DIR")
gz_read <- function(p) {
    tmp <- tempfile(); inp <- gzfile(p, "rb"); out <- file(tmp, "wb")
    repeat { b <- readBin(inp, "raw", 1e7); if (!length(b)) break; writeBin(b, out) }
    close(inp); close(out)
    h <- strsplit(readLines(tmp, n = 1), "\t", fixed = TRUE)[[1]]
    x <- fread(tmp, sep = "\t", quote = "", colClasses = "character", na.strings = NULL, showProgress = FALSE)
    unlink(tmp); attr(x, "header") <- h; x
}
keys <- c("hallmark", "c2", "kegg", "reactome", "go_bp", "go_mf", "go_cc")
'

check_genesets_schema() {
    Rscript -e "$R_LOAD"'
        m <- fromJSON(file.path(d, "msigdb/MANIFEST.json"), simplifyVector = FALSE)
        tabs <- list()
        idpat <- c(human = "^ENSG[0-9]{11}$", mouse = "^ENSMUSG[0-9]{11}$")
        hdr <- c("db_key", "collection", "subcollection", "gs_name", "ensembl_gene", "gene_symbol")
        for (sp in c("human", "mouse")) {
            x <- gz_read(file.path(d, "msigdb", sp, "genesets.tsv.gz"))
            if (!identical(attr(x, "header"), hdr)) stop(sp, ": header ", paste(attr(x, "header"), collapse = ","))
            for (col in c("db_key", "collection", "gs_name", "ensembl_gene", "gene_symbol")) {
                if (any(x[[col]] == "" | x[[col]] == "NA")) stop(sp, ": empty or NA ", col)
            }
            if (any(x$subcollection == "NA")) stop(sp, ": literal NA subcollection")
            if (any(x[db_key == "hallmark"]$subcollection != "")) stop(sp, ": hallmark subcollection not empty")
            if (anyDuplicated(x)) stop(sp, ": duplicate rows")
            if (!setequal(unique(x$db_key), keys)) stop(sp, ": keys ", paste(unique(x$db_key), collapse = ","))
            if (!all(grepl("^[a-z0-9_]{1,64}$", unique(x$db_key)))) stop(sp, ": key pattern")
            if (!all(x$collection %in% c("H", "C2", "C5"))) stop(sp, ": collection codes ", paste(setdiff(unique(x$collection), c("H","C2","C5")), collapse = ","))
            nh <- uniqueN(x[db_key == "hallmark"]$gs_name)
            if (nh != 50) stop(sp, ": hallmark has ", nh, " sets")
            badid <- sum(!grepl(idpat[[sp]], x$ensembl_gene))
            if (badid) stop(sp, ": ", badid, " Ensembl IDs not matching ", idpat[[sp]])
            e <- m$species[[sp]]
            if (e$n_rows != nrow(x)) stop(sp, ": row count ", nrow(x), " != MANIFEST ", e$n_rows)
            for (k in keys) {
                xk <- x[db_key == k]
                if (!nrow(xk)) stop(sp, ": key ", k, " empty")
                mk <- e$db_keys[[k]]
                if (mk$n_rows != nrow(xk) || mk$n_sets != uniqueN(xk$gs_name) || mk$n_genes != uniqueN(xk$ensembl_gene))
                    stop(sp, "/", k, ": counts differ from MANIFEST")
            }
            cat(sp, ": rows", nrow(x), " sets", uniqueN(x$gs_name), "\n")
            tabs[[sp]] <- x
        }
        lost <- setdiff(unique(tabs$mouse$gs_name), unique(tabs$human$gs_name))
        if (length(lost)) stop("mouse set names not in human: ", paste(head(lost), collapse = ","))
        for (k in keys) {
            ph <- unique(tabs$human[db_key == k, .(collection, subcollection)])
            pm <- unique(tabs$mouse[db_key == k, .(collection, subcollection)])
            if (!isTRUE(all.equal(ph[order(collection, subcollection)], pm[order(collection, subcollection)], check.attributes = FALSE)))
                stop("mouse rule: (collection, subcollection) pairs differ for ", k)
        }
        cat("mouse set names are a subset of human; per-key code pairs identical\n")
    '
}

check_genesets_key_rules() {
    Rscript -e "$R_LOAD"'
        for (sp in c("human", "mouse")) {
            x <- gz_read(file.path(d, "msigdb", sp, "genesets.tsv.gz"))
            if (any(x$subcollection %in% c("CP:KEGG_LEGACY", "CP:BIOCARTA"))) stop(sp, ": stripped subcollection present")
            if (any(startsWith(x$gs_name, "KEGG_") & !startsWith(x$gs_name, "KEGG_MEDICUS_"))) stop(sp, ": KEGG legacy set present")
            if (any(startsWith(x$gs_name, "BIOCARTA_"))) stop(sp, ": BioCarta set present")
            if (any(x[db_key == "kegg"]$subcollection != "CP:KEGG_MEDICUS")) stop(sp, ": kegg not only CP:KEGG_MEDICUS")
            if (any(!startsWith(x[db_key == "kegg"]$gs_name, "KEGG_MEDICUS_"))) stop(sp, ": kegg set not KEGG_MEDICUS_")
            if (any(x[db_key == "reactome"]$subcollection != "CP:REACTOME")) stop(sp, ": reactome not only CP:REACTOME")
            c2 <- x[db_key == "c2"]
            if (!nrow(c2)) stop(sp, ": c2 empty")
            if (any(c2$subcollection %in% c("CP:KEGG_LEGACY", "CP:BIOCARTA", "CP:KEGG_MEDICUS", "CP:REACTOME"))) stop(sp, ": c2 holds an excluded subcollection")
            sym <- if (sp == "human") "VEGFA" else "Vegfa"
            if (!(sym %in% x[gs_name == "HALLMARK_HYPOXIA"]$gene_symbol)) stop(sp, ": HALLMARK_HYPOXIA lacks ", sym)
            cat(sp, ": key rules hold; c2 subcollections:", paste(sort(unique(c2$subcollection)), collapse = ","), "\n")
        }
    '
}

# Negative validation cases: each variant of the valid fixture carries exactly one defect.
validate_fixture() { # validate_fixture <file>; prints the helper output, returns its status
    magic-export-genesets.R --validate "$1" 2>&1
}

check_genesets_validation_passes_on_valid() {
    validate_fixture "$TESTS/fixtures/genesets_valid.tsv"
}

expect_invalid() { # expect_invalid <label> <file>
    local out rc
    out="$(validate_fixture "$2")"; rc=$?
    echo "$1: rc=$rc $(grep INVALID <<<"$out" | head -n 2 | tr '\n' ' ')"
    [[ $rc -ne 0 ]]
}

check_genesets_validation_fails_on_legacy() {
    local f="$WORK/gs_legacy.tsv"
    { cat "$TESTS/fixtures/genesets_valid.tsv"
      printf 'c2\tC2\tCP:WIKIPATHWAYS\tKEGG_GLYCOLYSIS_GLUCONEOGENESIS\tENSG00000105220\tGPI\n'; } >"$f"
    expect_invalid legacy "$f"
}

check_genesets_validation_fails_on_biocarta() {
    local f1="$WORK/gs_biocarta_code.tsv" f2="$WORK/gs_biocarta_renamed.tsv"
    { cat "$TESTS/fixtures/genesets_valid.tsv"
      printf 'c2\tC2\tCP:BIOCARTA\tBIOCARTA_TOY_PATHWAY\tENSG00000141510\tTP53\n'; } >"$f1"
    { cat "$TESTS/fixtures/genesets_valid.tsv"
      printf 'c2\tC2\tCP\tBIOCARTA_TOY_PATHWAY\tENSG00000141510\tTP53\n'; } >"$f2"
    expect_invalid "biocarta (CP:BIOCARTA)" "$f1" && expect_invalid "biocarta (renamed to CP)" "$f2"
}

check_genesets_validation_fails_on_empty_key() {
    local f="$WORK/gs_no_go_cc.tsv"
    awk -F'\t' '$1 != "go_cc"' "$TESTS/fixtures/genesets_valid.tsv" >"$f"
    expect_invalid "empty go_cc" "$f"
}

check_genesets_validation_fails_on_missing_id() {
    local f1="$WORK/gs_no_ensembl.tsv" f2="$WORK/gs_no_symbol.tsv"
    awk -F'\t' 'BEGIN { OFS = "\t" } NR == 3 { $5 = "" } { print }' "$TESTS/fixtures/genesets_valid.tsv" >"$f1"
    awk -F'\t' 'BEGIN { OFS = "\t" } NR == 3 { $6 = "" } { print }' "$TESTS/fixtures/genesets_valid.tsv" >"$f2"
    expect_invalid "empty ensembl_gene" "$f1" && expect_invalid "empty gene_symbol" "$f2"
}

check_genesets_validation_fails_on_mouse_native() {
    local f="$WORK/gs_mouse_native.tsv"
    awk -F'\t' 'BEGIN { OFS = "\t" } $1 == "hallmark" { $2 = "MH" } { print }' "$TESTS/fixtures/genesets_valid.tsv" >"$f"
    expect_invalid "hallmark as MH" "$f"
}

check_string_schema() {
    Rscript -e "$R_LOAD"'
        s <- fromJSON(file.path(d, "string/MANIFEST.json"), simplifyVector = FALSE)
        if (!identical(as.integer(s$score_floor), 400L)) stop("score floor in MANIFEST is not 400")
        expect <- list(human = c(edges = 929472, nodes = 19699, taxon = "9606"),
                       mouse = c(edges = 818448, nodes = 21840, taxon = "10090"))
        probe <- list(human = c("ENSG00000135679", "ENSG00000141510"),          # MDM2, TP53
                      mouse = c("ENSMUSG00000020184", "ENSMUSG00000059552"))    # Mdm2, Trp53
        for (sp in c("human", "mouse")) {
            e <- gz_read(file.path(d, "string", sp, "edges.tsv.gz"))
            n <- gz_read(file.path(d, "string", sp, "nodes.tsv.gz"))
            if (!identical(attr(e, "header"), c("ensembl_gene_a", "ensembl_gene_b", "combined_score"))) stop(sp, ": edges header")
            if (!identical(attr(n, "header"), c("string_id", "ensembl_gene", "gene_symbol"))) stop(sp, ": nodes header")
            if (!all(e$ensembl_gene_a < e$ensembl_gene_b)) stop(sp, ": a < b violated (or self pair)")
            if (anyDuplicated(e[, .(ensembl_gene_a, ensembl_gene_b)])) stop(sp, ": duplicate pairs")
            sc <- as.integer(e$combined_score)
            if (anyNA(sc) || any(sc < 400 | sc > 1000)) stop(sp, ": scores outside 400..1000")
            if (!all(c(e$ensembl_gene_a, e$ensembl_gene_b) %in% n$ensembl_gene)) stop(sp, ": edge gene missing from nodes")
            m <- s$species[[sp]]
            if (m$n_edges != nrow(e) || m$n_nodes != nrow(n)) stop(sp, ": counts differ from MANIFEST")
            if (nrow(e) != as.numeric(expect[[sp]][["edges"]]) || nrow(n) != as.numeric(expect[[sp]][["nodes"]]))
                stop(sp, ": ", nrow(e), " edges / ", nrow(n), " nodes, expected ", expect[[sp]][["edges"]], " / ", expect[[sp]][["nodes"]])
            if (!identical(as.character(m$taxon_id), expect[[sp]][["taxon"]])) stop(sp, ": taxon ", m$taxon_id)
            if (!nrow(e[ensembl_gene_a == probe[[sp]][1] & ensembl_gene_b == probe[[sp]][2]])) stop(sp, ": TP53-MDM2 edge missing")
            cat(sp, ": edges", nrow(e), "nodes", nrow(n), "\n")
        }
    '
}

check_string_helper_toy() {
    local t="$TESTS/fixtures/string_toy" o="$WORK/string_toy_out" out
    out="$(magic-export-string.R --links "$t/9999.protein.links.v12.0.txt.gz" --info "$t/9999.protein.info.v12.0.txt.gz" \
        --aliases "$t/9999.protein.aliases.v12.0.txt.gz" --outdir "$o" 2>&1)" || { echo "$out"; return 1; }
    echo "$out"
    grep -q "unmapped end dropped 2" <<<"$out" || { echo "unmapped drop count not printed as expected"; return 1; }
    grep -q "below score floor 400 dropped 2" <<<"$out" || { echo "floor drop count not printed as expected"; return 1; }
    diff <(gzip -dc "$o/edges.tsv.gz") "$t/expected_edges.tsv" || return 1
    diff <(gzip -dc "$o/nodes.tsv.gz") "$t/expected_nodes.tsv" || return 1
}

check_string_helper_empty_fails() {
    local t="$TESTS/fixtures/string_toy" o="$WORK/string_toy_empty" out rc
    out="$(magic-export-string.R --links "$t/9999.protein.links.v12.0.txt.gz" --info "$t/9999.protein.info.v12.0.txt.gz" \
        --aliases "$t/9999.protein.aliases.v12.0.txt.gz" --score_floor 1001 --outdir "$o" 2>&1)"; rc=$?
    echo "rc=$rc $(grep ERROR <<<"$out")"
    [[ $rc -ne 0 ]] || return 1
    grep -q "no edges left" <<<"$out" || { echo "message unclear"; return 1; }
    [[ ! -e "$o/edges.tsv.gz" && ! -e "$o/nodes.tsv.gz" ]] || { echo "tables written despite failure"; return 1; }
}

check_helpers_on_path() {
    local h
    for h in magic-export-genesets.R magic-export-string.R; do
        [[ "$(command -v "$h")" == /opt/magic/bin/"$h" ]] || { echo "$h not on PATH"; return 1; }
        "$h" --help >"$WORK/help_$h.txt" 2>&1 || { echo "$h --help failed"; cat "$WORK/help_$h.txt"; return 1; }
    done
    grep -qi "internet access" "$WORK/help_magic-export-genesets.R.txt" || { echo "genesets --help does not mention internet access"; return 1; }
    grep -qi "writable cache directory" "$WORK/help_magic-export-genesets.R.txt" || { echo "genesets --help does not mention a writable cache directory"; return 1; }
    grep -qF '^[a-z0-9_]{1,64}$' "$WORK/help_magic-export-genesets.R.txt" || { echo "genesets --help lacks the db_key pattern"; return 1; }
    echo "both helpers on PATH; --help ok"
}

check_genesets_helper_offline_message() {
    local c="$WORK/offline_cache" o="$WORK/offline_out" out rc
    mkdir -p "$c"
    out="$(magic-export-genesets.R --species "Mus musculus" --outdir "$o" --cache_dir "$c" 2>&1)"; rc=$?
    echo "rc=$rc $(grep ERROR <<<"$out" | cut -c1-200)"
    [[ $rc -ne 0 ]] || return 1
    grep -qi "internet access" <<<"$out" || { echo "message does not say internet access is needed"; return 1; }
    [[ -z "$(find "$o" -name 'genesets.tsv.gz*' 2>/dev/null)" ]] || { echo "a genesets table was left behind"; return 1; }
    [[ -z "$(find "$o" -name '.genesets*' 2>/dev/null)" ]] || { echo "a partial file was left behind"; return 1; }
}

check_no_raw_downloads_left() {
    local hits
    hits="$(find / -xdev \( -path /proc -o -path /sys -o -path /magic-tests -o -path /magic-lock -o -path "$WORK" -o -path /scratch -o -path /tmp \) -prune -o \
        \( -name 'msigdb.2026.1*' -o -name '*.protein.*.v12.0.txt.gz' \) -print 2>/dev/null | head)"
    [[ -z "$hits" ]] || { echo "raw downloads found: $hits"; return 1; }
    echo "no msigdb.2026.1* and no *.protein.*.v12.0.txt.gz in the image"
}

check_attribution_present() {
    local f="$DATA/ATTRIBUTION.md"
    [[ -r "$f" ]] || { echo "$f missing"; return 1; }
    grep -q "MSigDB" "$f" || { echo "no MSigDB entry"; return 1; }
    grep -q "KEGG MEDICUS" "$f" && grep -q "CC BY-SA 4.0" "$f" || { echo "no KEGG MEDICUS / CC BY-SA 4.0"; return 1; }
    grep -q "STRING v12.0" "$f" && grep -q "CC BY 4.0" "$f" || { echo "no STRING / CC BY 4.0"; return 1; }
    grep -q "no KEGG legacy and no BioCarta content" "$f" || { echo "exclusion statement missing"; return 1; }
    grep -q "CP:KEGG_LEGACY" "$f" && grep -q "CP:BIOCARTA" "$f" || { echo "excluded codes not named"; return 1; }
    echo "attribution entries present"
}

check_bundled_data_budget() {
    local mb; mb="$(du -sm "$DATA" | cut -f1)"
    echo "NOTE: bundled data ${mb} MB, budget 500 MB"
    [[ "$mb" -lt 500 ]]
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-r-enrich (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check thread_caps check_thread_caps
run_check graphics_headless check_graphics_headless
run_check enrich_api_probe check_enrich_api_probe
run_check data_layout check_data_layout
run_check genesets_schema check_genesets_schema
run_check genesets_key_rules check_genesets_key_rules
run_check genesets_validation_passes_on_valid check_genesets_validation_passes_on_valid
run_check genesets_validation_fails_on_legacy check_genesets_validation_fails_on_legacy
run_check genesets_validation_fails_on_biocarta check_genesets_validation_fails_on_biocarta
run_check genesets_validation_fails_on_empty_key check_genesets_validation_fails_on_empty_key
run_check genesets_validation_fails_on_missing_id check_genesets_validation_fails_on_missing_id
run_check genesets_validation_fails_on_mouse_native check_genesets_validation_fails_on_mouse_native
run_check string_schema check_string_schema
run_check string_helper_toy check_string_helper_toy
run_check string_helper_empty_fails check_string_helper_empty_fails
run_check helpers_on_path check_helpers_on_path
if [[ "$ENGINE" == docker ]]; then
    # Docker only: the Apptainer run is not cut off from the network.
    run_check genesets_helper_offline_message check_genesets_helper_offline_message
fi
run_check no_raw_downloads_left check_no_raw_downloads_left
run_check attribution_present check_attribution_present
run_check bundled_data_budget check_bundled_data_budget
exit "$failed"

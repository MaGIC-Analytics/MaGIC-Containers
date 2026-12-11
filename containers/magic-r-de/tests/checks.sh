#!/usr/bin/env bash
# In-container checks for magic-r-de. Run by tests/smoke.sh (Docker) and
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
    tximport DESeq2 apeglm ashr limma ComplexHeatmap circlize ggplot2 ggrepel ggVennDiagram
    UpSetR data.table jsonlite optparse RColorBrewer scales ragg SummarizedExperiment S4Vectors
    BiocParallel
)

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
    ' "${LIBRARIES[@]}"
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

check_deseq2_micro_run() {
    Rscript -e '
        suppressPackageStartupMessages({ library(DESeq2) })
        set.seed(1)
        dds <- makeExampleDESeqDataSet(n = 500, m = 6)
        dds <- DESeq(dds, quiet = TRUE)
        rn <- resultsNames(dds)[2]
        sa <- lfcShrink(dds, coef = rn, type = "ashr", quiet = TRUE)
        sp <- lfcShrink(dds, coef = rn, type = "apeglm", quiet = TRUE)
        stopifnot(nrow(sa) == 500, nrow(sp) == 500)
        # Small-matrix fallbacks (PLAN.md 14.6 item 3).
        g <- estimateSizeFactors(dds)
        g <- estimateDispersionsGeneEst(g)
        dispersions(g) <- mcols(g)$dispGeneEst
        vs <- varianceStabilizingTransformation(dds, blind = FALSE)
        stopifnot(all(dim(assay(vs)) == c(500, 6)))
        # Design ~ 1 after sample drops (PLAN.md 14.11 item 1).
        d1 <- dds
        design(d1) <- ~ 1
        d1 <- estimateSizeFactors(d1)
        nc <- counts(d1, normalized = TRUE)
        v1 <- varianceStabilizingTransformation(d1, blind = FALSE)
        stopifnot(all(dim(nc) == c(500, 6)), all(dim(assay(v1)) == c(500, 6)))
        cat("DESeq2", format(packageVersion("DESeq2")), "micro run complete\n")
    '
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-r-de (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check thread_caps check_thread_caps
run_check graphics_headless check_graphics_headless
run_check deseq2_micro_run check_deseq2_micro_run
exit "$failed"

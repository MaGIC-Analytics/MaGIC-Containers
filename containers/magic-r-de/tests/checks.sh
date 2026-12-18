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

# Libraries that must load. Extend this list when a package is added to environment.yml (it
# lives nowhere else).
LIBRARIES=(
    tximport DESeq2 apeglm ashr limma ComplexHeatmap circlize ggplot2 ggrepel ggVennDiagram
    UpSetR data.table jsonlite optparse RColorBrewer scales ragg SummarizedExperiment S4Vectors
    BiocParallel IRkernel knitr rmarkdown yaml htmltools base64enc DT plotly
)
QUARTO_EXPECT=1.11.9
KERNEL_NAME=magic-r-de         # the kernel_name of the connection file in irkernel_starts
NOTEBOOK=notebook_r           # tests/notebook_r.qmd and tests/notebook_r.params.yml
WIDGETS=notebook_widgets      # tests/notebook_widgets.qmd and tests/notebook_widgets.params.yml
# Strings the self-contained HTML of quarto_render_r must hold.
RENDER_EXPECT=("data:image/png;base64," "MAGIC-NOTEBOOK-GENES 500" "Extend this analysis")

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
    for t in R Rscript bash ps micromamba quarto; do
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
    # Dockerfile ENV: BLAS and OpenMP single-threaded. The R process must hold one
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
        # Small-matrix fallbacks: gene-wise dispersions only, VST without a fitted trend.
        g <- estimateSizeFactors(dds)
        g <- estimateDispersionsGeneEst(g)
        dispersions(g) <- mcols(g)$dispGeneEst
        vs <- varianceStabilizingTransformation(dds, blind = FALSE)
        stopifnot(all(dim(assay(vs)) == c(500, 6)))
        # Design ~ 1, as after sample drops leave a single group.
        d1 <- dds
        design(d1) <- ~ 1
        d1 <- estimateSizeFactors(d1)
        nc <- counts(d1, normalized = TRUE)
        v1 <- varianceStabilizingTransformation(d1, blind = FALSE)
        stopifnot(all(dim(nc) == c(500, 6)), all(dim(assay(v1)) == c(500, 6)))
        cat("DESeq2", format(packageVersion("DESeq2")), "micro run complete\n")
    '
}

check_quarto_version() {
    local v1 v2
    v1="$(env -i /opt/quarto/bin/quarto --version 2>&1)" || { echo "quarto failed with an empty environment: $v1"; return 1; }
    v2="$(quarto --version 2>&1)" || { echo "quarto on PATH failed: $v2"; return 1; }
    echo "empty environment: $v1; on PATH ($(command -v quarto)): $v2"
    [[ "$v1" == "$QUARTO_EXPECT" && "$v2" == "$QUARTO_EXPECT" ]] || return 1
    # The standalone release, not a conda package, and no QUARTO_* variable.
    [[ "$(readlink -f "$(command -v quarto)")" == /opt/quarto/bin/quarto ]] || { echo "quarto is not the standalone release"; return 1; }
    [[ "${PATH%%:*}" == /opt/quarto/bin ]] || { echo "/opt/quarto/bin is not first on PATH ($PATH)"; return 1; }
    if grep -qE '/quarto-[0-9]' "$LOCK"; then echo "the lock file holds a conda quarto package"; return 1; fi
    local qv; qv="$(env | grep '^QUARTO_' || true)"
    [[ -z "$qv" ]] || { echo "image sets QUARTO_* variables: $qv"; return 1; }
    echo "NOTE: standalone Quarto $v2 at /opt/quarto, first on PATH"
}

check_no_python() {
    local t p bad=0
    for t in python python3 jupyter; do
        if p="$(command -v "$t")"; then echo "$t on PATH: $p"; bad=1; fi
    done
    local found
    found="$(find /opt/conda/bin -maxdepth 1 \( -name 'python*' -o -name 'jupyter*' \) 2>/dev/null | head -n 5)"
    [[ -z "$found" ]] || { echo "under /opt/conda/bin: $found"; bad=1; }
    if grep -qE '/python-[0-9]' "$LOCK"; then echo "the lock file holds a python package"; bad=1; fi
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: no python, python3 or jupyter on PATH or under /opt/conda/bin"
}

# Five free loopback TCP ports: a port is free when a connect to it is refused.
free_ports() {
    local n=0 p
    while [[ $n -lt 5 ]]; do
        p=$(( 40000 + RANDOM % 20000 ))
        if ! (exec 3<>"/dev/tcp/127.0.0.1/$p") 2>/dev/null; then
            [[ " ${PORTS[*]:-} " == *" $p "* ]] && continue
            PORTS+=("$p"); n=$(( n + 1 ))
        fi
    done
}

check_irkernel_starts() {
    local d="$WORK/irkernel" conn pid key alive=no greeting="" rc
    mkdir -p "$d/home"
    PORTS=(); free_ports
    key="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
    conn="$d/connection.json"
    printf '{"shell_port": %s, "iopub_port": %s, "stdin_port": %s, "control_port": %s, "hb_port": %s, "ip": "127.0.0.1", "key": "%s", "transport": "tcp", "signature_scheme": "hmac-sha256", "kernel_name": "%s"}\n' \
        "${PORTS[@]}" "$key" "$KERNEL_NAME" >"$conn"
    HOME="$d/home" R --slave -e "IRkernel::main()" --args "$conn" >"$d/kernel.log" 2>&1 &
    pid=$!
    for _ in $(seq 1 60); do
        kill -0 "$pid" 2>/dev/null || break
        if (exec 3<>"/dev/tcp/127.0.0.1/${PORTS[0]}") 2>/dev/null; then alive=yes; break; fi
        sleep 0.5
    done
    if [[ $alive == yes ]]; then
        # A ZeroMQ (ZMTP 3) peer opens with a 10-byte signature that starts with 0xff and ends
        # with 0x7f.
        greeting="$(timeout 5 bash -c 'exec 3<>"/dev/tcp/127.0.0.1/$1"; head -c 10 <&3' _ "${PORTS[0]}" | od -An -tx1 | tr -d ' \n')"
        kill -0 "$pid" 2>/dev/null || alive=no
    fi
    kill -TERM "$pid" 2>/dev/null
    for _ in $(seq 1 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
    if kill -0 "$pid" 2>/dev/null; then
        kill -KILL "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
        echo "kernel did not stop on SIGTERM"; return 1
    fi
    wait "$pid" 2>/dev/null; rc=$?
    [[ $alive == yes ]] || { echo "kernel not listening on shell port ${PORTS[0]}"; tail -n 10 "$d/kernel.log"; return 1; }
    [[ "$greeting" == ff*7f ]] || { echo "shell port did not answer with a ZMTP signature (got '$greeting')"; return 1; }
    if (exec 3<>"/dev/tcp/127.0.0.1/${PORTS[0]}") 2>/dev/null; then echo "shell port still open after stop"; return 1; fi
    echo "NOTE: IRkernel from a connection file alone: listening on shell port ${PORTS[0]} (ZMTP signature $greeting), stopped by SIGTERM (exit $rc)"
}

# The Quarto guardrail environment of a stage render: HOME, TMPDIR and the XDG directories in
# the render directory, under hidden names.
guardrail_env() {
    export HOME="$PWD"
    export TMPDIR="$PWD/.tmp"
    export XDG_CACHE_HOME="$PWD/.cache"
    export XDG_DATA_HOME="$PWD/.local/share"
    export XDG_RUNTIME_DIR="$PWD/.run"
    mkdir -p "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_RUNTIME_DIR"
    unset QUARTO_PYTHON RETICULATE_PYTHON
}

# Stand-in python, python3 and jupyter commands, first on PATH, that record any call: a knitr
# render must never run one.
python_sentinels() { # python_sentinels <directory>
    local dir="$1" t
    mkdir -p "$dir/bin"
    for t in python python3 jupyter; do
        printf '#!/bin/sh\necho "%s $*" >>"%s/called"\nexit 1\n' "$t" "$dir" >"$dir/bin/$t"
        chmod +x "$dir/bin/$t"
    done
    export PATH="$dir/bin:$PATH"
}

stage_notebook() { # stage_notebook <directory> <notebook>: the notebook and its params file
    mkdir -p "$1" && cd "$1" || return 1
    cp -L "$TESTS/$2.qmd" "$2.qmd"
    cp -L "$TESTS/$2.params.yml" "$2.params.yml"
}

# A <script>, <link> or <img> element that loads from the network.
REMOTE_TAG='<(script|link|img)[^>]*(src|href)="(https?:)?//'

check_quarto_render_r() {
    local d="$WORK/render_r" rc h bad=0 p
    (
        stage_notebook "$d" "$NOTEBOOK" || exit 1
        guardrail_env
        python_sentinels "$d/.sentinel"
        printf 'project:\n  type: default\n' >_quarto.yml
        quarto render "$NOTEBOOK.qmd" -M embed-resources:true >render.log 2>&1
    ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    if [[ -e "$d/.sentinel/called" ]]; then echo "the render ran: $(tr '\n' ';' <"$d/.sentinel/called")"; bad=1; fi
    if grep -qiE 'python|jupyter kernel' "$d/render.log"; then echo "render log mentions Python or Jupyter:"; grep -iE 'python|jupyter kernel' "$d/render.log" | head -n 3; bad=1; fi
    local htmls; htmls="$(find "$d" -maxdepth 1 -name '*.html' | wc -l)"
    [[ "$htmls" -eq 1 && -s "$d/$NOTEBOOK.html" ]] || { echo "expected exactly one HTML file ($NOTEBOOK.html), found $htmls"; return 1; }
    [[ ! -e "$d/${NOTEBOOK}_files" ]] || { echo "${NOTEBOOK}_files/ directory was created"; bad=1; }
    h="$d/$NOTEBOOK.html"
    for p in "${RENDER_EXPECT[@]}"; do
        grep -qF -- "$p" "$h" || { echo "missing in HTML: $p"; bad=1; }
    done
    if grep -qF "${NOTEBOOK}_files/" "$h"; then echo "HTML references ${NOTEBOOK}_files/"; bad=1; fi
    if grep -qE "$REMOTE_TAG" "$h"; then
        echo "remote resource:"; grep -oE "$REMOTE_TAG"'[^"]*"' "$h" | head -n 3; bad=1
    fi
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: knitr engine, one self-contained HTML ($(wc -c <"$h") bytes), no Python or Jupyter called"
}

check_freeze_written() {
    local d="$WORK/render_freeze" rc j src_md5 hash
    (
        stage_notebook "$d" "$NOTEBOOK" || exit 1
        guardrail_env
        python_sentinels "$d/.sentinel"
        printf 'project:\n  type: default\nexecute:\n  freeze: true\n' >_quarto.yml
        quarto render "$NOTEBOOK.qmd" >render.log 2>&1
    ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    if [[ -e "$d/.sentinel/called" ]]; then echo "the render ran: $(tr '\n' ';' <"$d/.sentinel/called")"; return 1; fi
    j="$d/_freeze/$NOTEBOOK/execute-results/html.json"
    [[ -s "$j" ]] || { echo "missing $j"; find "$d/_freeze" 2>/dev/null | head; return 1; }
    [[ -d "$d/_freeze/$NOTEBOOK/figure-html" ]] || { echo "missing _freeze/$NOTEBOOK/figure-html/"; return 1; }
    hash="$(Rscript -e 'cat(jsonlite::fromJSON(commandArgs(trailingOnly = TRUE)[1])$hash)' "$j")" || return 1
    src_md5="$(md5sum "$d/$NOTEBOOK.qmd" | cut -d' ' -f1)"
    echo "hash in html.json: $hash; md5 of $NOTEBOOK.qmd: $src_md5"
    [[ -n "$hash" && "$hash" == "$src_md5" ]] || { echo "hash differs from the md5 of the source"; return 1; }
    echo "NOTE: _freeze/$NOTEBOOK/execute-results/html.json hash = md5 of the source ($hash)"
}

# A knitr stage with one plotly figure and one DT table, rendered in a freeze project: the freeze
# entry must carry the widget libraries in _freeze/<stage>/libs/, every script and stylesheet
# the entry names must be one of those files, and nothing may load from the network.
check_widgets_freeze() {
    local nb="$WIDGETS" d="$WORK/render_widgets" rc fz j h hash src_md5 refs ref lib n=0 bad=0
    (
        stage_notebook "$d" "$nb" || exit 1
        guardrail_env
        python_sentinels "$d/.sentinel"
        printf 'project:\n  type: default\nexecute:\n  freeze: true\n  plotly-connected: false\n' >_quarto.yml
        quarto render "$nb.qmd" >render.log 2>&1
    ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    if [[ -e "$d/.sentinel/called" ]]; then echo "the render ran: $(tr '\n' ';' <"$d/.sentinel/called")"; return 1; fi
    fz="$d/_freeze/$nb"; j="$fz/execute-results/html.json"
    [[ -s "$j" ]] || { echo "missing $j"; find "$d/_freeze" 2>/dev/null | head; return 1; }
    hash="$(Rscript -e 'cat(jsonlite::fromJSON(commandArgs(trailingOnly = TRUE)[1])$hash)' "$j")" || return 1
    src_md5="$(md5sum "$d/$nb.qmd" | cut -d' ' -f1)"
    [[ -n "$hash" && "$hash" == "$src_md5" ]] || { echo "hash $hash differs from the md5 of the source $src_md5"; bad=1; }
    for lib in htmlwidgets plotly-binding plotly-main datatables-binding dt-core crosstalk jquery; do
        compgen -G "$fz/libs/$lib-*" >/dev/null || { echo "missing _freeze/$nb/libs/$lib-*"; bad=1; }
    done
    # The scripts and stylesheets the freeze entry names (its includes), one per line; the
    # entry's markdown must hold both widgets.
    refs="$(Rscript -e '
        r <- jsonlite::fromJSON(commandArgs(trailingOnly = TRUE)[1], simplifyVector = FALSE)$result
        q <- intToUtf8(34)    # a double quote; Rscript -e would rewrite backslash escapes
        inc <- unlist(r$includes, use.names = FALSE)
        m <- unlist(regmatches(inc, gregexpr(paste0("(src|href)=", q, "[^", q, "]*", q), inc)))
        cat(gsub(q, "", sub("^(src|href)=", "", m), fixed = TRUE), sep = "\n")
        for (w in c("plotly", "datatables"))
            if (!grepl(paste0("class=", q, w, " html-widget"), r$markdown, fixed = TRUE)) stop("markdown holds no ", w, " widget")
    ' "$j")" || { echo "$refs"; return 1; }
    while read -r ref; do
        [[ -n "$ref" ]] || continue
        case "$ref" in
            http:*|https:*|//*) echo "html.json loads from the network: $ref"; bad=1 ;;
            "${nb}_files/libs/"*)
                n=$(( n + 1 ))
                [[ -f "$fz/libs/${ref#"${nb}_files/libs/"}" ]] || { echo "not in _freeze/$nb/libs/: $ref"; bad=1; } ;;
            *) echo "html.json names a file outside ${nb}_files/libs/: $ref"; bad=1 ;;
        esac
    done <<<"$refs"
    [[ $n -gt 0 ]] || { echo "html.json names no widget library"; bad=1; }
    h="$d/$nb.html"
    [[ -s "$h" ]] || { echo "missing $nb.html"; return 1; }
    if grep -qE "$REMOTE_TAG" "$h"; then
        echo "remote resource in $nb.html:"; grep -oE "$REMOTE_TAG"'[^"]*"' "$h" | head -n 3; bad=1
    fi
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: _freeze/$nb/libs/ holds $(find "$fz/libs" -mindepth 1 -maxdepth 1 -type d | wc -l) widget libraries ($(du -sk "$fz/libs" | cut -f1) kB); html.json names $n local scripts and stylesheets, all present; no remote script or stylesheet"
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
run_check quarto_version check_quarto_version
run_check no_python check_no_python
run_check irkernel_starts check_irkernel_starts
run_check quarto_render_r check_quarto_render_r
run_check freeze_written check_freeze_written
run_check widgets_freeze check_widgets_freeze
exit "$failed"

#!/usr/bin/env bash
# In-container checks for magic-r-sc. Run by tests/smoke.sh (Docker) and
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
    anndataR rhdf5 IRkernel knitr rmarkdown ggplot2 yaml jsonlite
    SingleCellExperiment SummarizedExperiment S4Vectors BiocParallel Matrix data.table
    scDblFinder SoupX celda limma mclust magrittr dsb
    SingleR scrapper celldex Seurat SeuratObject BPCells glmGamPoi
    sccomp cmdstanr instantiate speckle edgeR
    monocle3 slingshot
    ComplexHeatmap ggrepel htmltools base64enc DT plotly
)
QUARTO_EXPECT=1.11.9
KERNEL_NAME=magic-r-sc        # the kernel_name of the connection file in irkernel_starts
IMAGE_LIBRARY=/opt/conda/lib/R/library
NOTEBOOK=notebook_r           # tests/notebook_r.qmd and tests/notebook_r.params.yml
WIDGETS=notebook_widgets      # tests/notebook_widgets.qmd and tests/notebook_widgets.params.yml
SCCOMP_STAN=/opt/conda/lib/R/library/sccomp/stan
# Strings the self-contained HTML of quarto_render_r must hold.
RENDER_EXPECT=("data:image/png;base64," "MAGIC-NOTEBOOK-CELLS 20" "MAGIC-NOTEBOOK-PYTHON FALSE" "Extend this analysis")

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
        vers <- character(0)
        for (l in libs) {
            ok <- tryCatch({ suppressPackageStartupMessages(library(l, character.only = TRUE)); TRUE },
                           error = function(e) { message(l, ": ", conditionMessage(e)); FALSE })
            if (ok) vers <- c(vers, paste(l, as.character(packageVersion(l)))) else bad <- c(bad, l)
        }
        cat("loaded", length(libs) - length(bad), "of", length(libs), "\n")
        if (length(bad)) { cat("failed:", bad, "\n"); quit(status = 1) }
        cat(paste0("NOTE: ", length(vers), " libraries: ", paste(vers, collapse = ", "), "\n"))
    ' "${LIBRARIES[@]}"
}

check_read_only_non_root() {
    local uid; uid="$(id -u)"
    [[ "$uid" != 0 ]] || { echo "running as root"; return 1; }
    if touch /opt/magic-write-probe 2>/dev/null || mkdir /opt/conda/magic-write-probe 2>/dev/null \
        || touch /opt/magic/stan_models/magic-write-probe 2>/dev/null || touch "$SCCOMP_STAN/magic-write-probe" 2>/dev/null; then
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
    echo "NOTE: non-root (uid $uid); /opt unwritable, nothing world-writable, everything world-readable"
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

# Python is in the image (a dependency of monocle3 and celldex) and must never start: every
# library of LIBRARIES is loaded in one session, then reticulate is asked without initialising.
check_python_never_started() {
    Rscript -e '
        for (l in commandArgs(trailingOnly = TRUE))
            suppressPackageStartupMessages(library(l, character.only = TRUE))
        py <- reticulate::py_available(initialize = FALSE)
        cat("reticulate::py_available(initialize = FALSE):", py, "\n")
        if (!identical(py, FALSE)) quit(status = 1)
        cat("NOTE: all", length(commandArgs(trailingOnly = TRUE)), "libraries loaded; reticulate::py_available(initialize = FALSE) is FALSE\n")
    ' "${LIBRARIES[@]}"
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

# A home directory holding an installed package in R's default per-user library, a .Rprofile
# and a .Renviron: none of them may reach an R session.
check_user_library_blocked() {
    local home="$WORK/userlib_home" src="$WORK/userlib_src/magicplanted" userlib
    [[ "${R_LIBS_USER:-}" == /.Rlibs ]] || { echo "R_LIBS_USER is '${R_LIBS_USER:-}', expected /.Rlibs"; return 1; }
    [[ ! -e /.Rlibs ]] || { echo "/.Rlibs exists"; return 1; }
    mkdir -p "$home" "$src/R"
    userlib="$(HOME="$home" Rscript -e 'cat(file.path(Sys.getenv("HOME"), "R", paste0(R.version$platform, "-library"), paste(R.version$major, sub("[.].*", "", R.version$minor), sep = ".")))')" || return 1
    mkdir -p "$userlib"
    printf 'Package: magicplanted\nVersion: 0.0.1\nTitle: Planted package\nDescription: Must stay invisible.\nLicense: MIT\nAuthors@R: person("Test", "Fixture", role = c("aut", "cre"), email = "test@example.org")\n' >"$src/DESCRIPTION"
    printf 'export(planted)\n' >"$src/NAMESPACE"
    printf 'planted <- function() "planted"\n' >"$src/R/planted.R"
    R CMD INSTALL --no-test-load -l "$userlib" "$src" >"$WORK/userlib_install.log" 2>&1 || { tail -n 5 "$WORK/userlib_install.log"; return 1; }
    printf 'options(magic.planted.rprofile = TRUE)\n' >"$home/.Rprofile"
    printf 'MAGIC_PLANTED_RENVIRON=1\n' >"$home/.Renviron"
    HOME="$home" Rscript -e '
        image_lib <- commandArgs(trailingOnly = TRUE)[1]
        user_lib <- commandArgs(trailingOnly = TRUE)[2]
        lp <- normalizePath(.libPaths())
        cat("libPaths:", lp, "\n")
        ok <- TRUE
        if (!identical(lp, normalizePath(image_lib))) { cat("libPaths is not only the image library\n"); ok <- FALSE }
        if (requireNamespace("magicplanted", quietly = TRUE)) { cat("planted package was found\n"); ok <- FALSE }
        # Positive control: the planted package is valid when its library is named explicitly.
        if (!requireNamespace("magicplanted", lib.loc = user_lib, quietly = TRUE)) { cat("planted package is not loadable even by path\n"); ok <- FALSE }
        if (isTRUE(getOption("magic.planted.rprofile"))) { cat("~/.Rprofile was read\n"); ok <- FALSE }
        if (nzchar(Sys.getenv("MAGIC_PLANTED_RENVIRON"))) { cat("~/.Renviron was read\n"); ok <- FALSE }
        if (!ok) quit(status = 1)
        cat("NOTE: libPaths", lp, "only; installed package planted under ~/R, ~/.Rprofile and ~/.Renviron ignored\n")
    ' "$IMAGE_LIBRARY" "$userlib"
}

# Reads tests/fixtures/mock.h5ad (written by Python anndata) with anndataR as InMemoryAnnData,
# SingleCellExperiment and Seurat, and compares it with tests/fixtures/mock_expected.json.
check_read_h5ad_native() {
    Rscript -e '
        suppressPackageStartupMessages({ library(anndataR); library(Matrix) })
        h5ad <- commandArgs(trailingOnly = TRUE)[1]
        ex <- jsonlite::fromJSON(commandArgs(trailingOnly = TRUE)[2])
        bad <- character(0)
        expect <- function(what, ok) if (!isTRUE(ok)) bad <<- c(bad, what)
        check_object <- function(tag, n_obs, n_vars, obs_names, var_names, X, obs, var, umap) {
            expect(paste(tag, "n_obs"), n_obs == ex$n_obs)
            expect(paste(tag, "n_vars"), n_vars == ex$n_vars)
            expect(paste(tag, "obs_names"), obs_names[1] == ex$obs_names_first)
            expect(paste(tag, "var_names"), tail(var_names, 1) == ex$var_names_last)
            expect(paste(tag, "obs cell_type values"), identical(as.character(obs$cell_type), ex$obs_cell_type))
            expect(paste(tag, "obs cell_type factor levels"), is.factor(obs$cell_type) && identical(levels(obs$cell_type), ex$obs_cell_type_levels))
            expect(paste(tag, "obs n_counts"), isTRUE(all.equal(as.numeric(obs$n_counts), as.numeric(ex$obs_n_counts))))
            expect(paste(tag, "var gene_symbol"), identical(as.character(var$gene_symbol), ex$var_gene_symbol))
            expect(paste(tag, "X dim"), identical(as.integer(dim(X)), as.integer(c(ex$n_obs, ex$n_vars))))
            expect(paste(tag, "X nnz"), Matrix::nnzero(X) == ex$X_nnz)
            expect(paste(tag, "X sum"), isTRUE(all.equal(sum(X), ex$X_sum)))
            for (i in seq_len(nrow(ex$X_cells))) {
                r <- ex$X_cells$row[i]; c <- ex$X_cells$col[i]
                expect(sprintf("%s X[%d,%d]", tag, r, c), isTRUE(all.equal(as.numeric(X[r, c]), ex$X_cells$value[i])))
            }
            expect(paste(tag, "obsm X_umap dim"), identical(as.integer(dim(umap)), as.integer(ex$obsm_X_umap_dim)))
            expect(paste(tag, "obsm X_umap values"), isTRUE(all.equal(unname(c(umap[1, 1], umap[20, 2])), c(ex$obsm_X_umap_1_1, ex$obsm_X_umap_20_2), tolerance = 1e-12)))
        }

        ad <- read_h5ad(h5ad, as = "InMemoryAnnData")
        check_object("InMemoryAnnData", ad$n_obs(), ad$n_vars(), ad$obs_names, ad$var_names,
                     ad$X, ad$obs, ad$var, ad$obsm$X_umap)
        sce <- read_h5ad(h5ad, as = "SingleCellExperiment")
        check_object("SingleCellExperiment", ncol(sce), nrow(sce), colnames(sce), rownames(sce),
                     Matrix::t(SummarizedExperiment::assay(sce, 1)),
                     as.data.frame(SummarizedExperiment::colData(sce)),
                     as.data.frame(SummarizedExperiment::rowData(sce)),
                     SingleCellExperiment::reducedDim(sce, "X_umap"))
        seu <- suppressWarnings(read_h5ad(h5ad, as = "Seurat"))
        expect("Seurat dims", identical(as.integer(dim(seu)), as.integer(c(ex$n_vars, ex$n_obs))))

        # anndataR imports reticulate, so its namespace may be loaded; Python must not start.
        ns <- if ("reticulate" %in% loadedNamespaces()) "loaded" else "not loaded"
        py <- reticulate::py_available(initialize = FALSE)
        expect("reticulate::py_available(initialize = FALSE) is FALSE", identical(py, FALSE))
        if (length(bad)) { cat("mismatch:", paste(bad, collapse = "; "), "\n"); quit(status = 1) }
        cat(sprintf("NOTE: anndata %s file read by anndataR %s as InMemoryAnnData, SingleCellExperiment and Seurat (dims); dims, names, obs, var, X cells, obsm match; reticulate namespace %s, Python initialised: %s\n",
                    ex$anndata_version, as.character(packageVersion("anndataR")), ns, py))
    ' "$TESTS/fixtures/mock.h5ad" "$TESTS/fixtures/mock_expected.json"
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
    echo "NOTE: IRkernel from a connection file alone (kernel_name $KERNEL_NAME): listening on shell port ${PORTS[0]} (ZMTP signature $greeting), stopped by SIGTERM (exit $rc)"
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

# Stand-in commands, first on PATH, that record any call and fail: python, python3 and jupyter
# for a render (knitr must never run one), and make and the compilers for the sccomp check.
sentinels() { # sentinels <directory> <command>...
    local dir="$1" t; shift
    mkdir -p "$dir/bin"
    for t in "$@"; do
        printf '#!/bin/sh\necho "%s $*" >>"%s/called"\nexit 1\n' "$t" "$dir" >"$dir/bin/$t"
        chmod +x "$dir/bin/$t"
    done
    export PATH="$dir/bin:$PATH"
}
python_sentinels() { sentinels "$1" python python3 jupyter; }

stage_notebook() { # stage_notebook <directory> <notebook>: the notebook, its params file and the fixture
    mkdir -p "$1" && cd "$1" || return 1
    cp -L "$TESTS/$2.qmd" "$2.qmd"
    cp -L "$TESTS/$2.params.yml" "$2.params.yml"
    cp -L "$TESTS/fixtures/mock.h5ad" mock.h5ad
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
    grep -qF "MAGIC-WIDGETS-CELLS 300" "$h" || { echo "missing in HTML: MAGIC-WIDGETS-CELLS 300"; bad=1; }
    if grep -qE "$REMOTE_TAG" "$h"; then
        echo "remote resource in $nb.html:"; grep -oE "$REMOTE_TAG"'[^"]*"' "$h" | head -n 3; bad=1
    fi
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: _freeze/$nb/libs/ holds $(find "$fz/libs" -mindepth 1 -maxdepth 1 -type d | wc -l) widget libraries ($(du -sk "$fz/libs" | cut -f1) kB); html.json names $n local scripts and stylesheets, all present; no remote script or stylesheet"
}

# What the image sets for sccomp, CmdStan, GDAL, PROJ and udunits, and the empty data folder.
check_environment_contract() {
    local bad=0 n
    [[ "${CMDSTAN:-}" == /opt/conda/bin/cmdstan && -x "$CMDSTAN/bin/stanc" ]] || { echo "CMDSTAN is '${CMDSTAN:-}'"; bad=1; }
    [[ "${MAGIC_STAN_MODELS:-}" == /opt/magic/stan_models ]] || { echo "MAGIC_STAN_MODELS is '${MAGIC_STAN_MODELS:-}'"; bad=1; }
    n="$(find /opt/magic/stan_models -name '*.rds' | wc -l)"
    [[ "$n" -eq 3 ]] || { echo "expected 3 model objects under /opt/magic/stan_models, found $n"; bad=1; }
    for m in glm_multi_beta_binomial glm_multi_beta_binomial_generate_data glm_multi_beta_binomial_simulate_data; do
        [[ -x "$SCCOMP_STAN/$m" ]] || { echo "missing executable $SCCOMP_STAN/$m"; bad=1; }
    done
    [[ -d /opt/magic/data && -z "$(ls -A /opt/magic/data)" ]] || { echo "/opt/magic/data missing or not empty"; bad=1; }
    [[ -x /opt/magic/bin/magic-write-celldex-refs.R ]] || { echo "magic-write-celldex-refs.R missing"; bad=1; }
    [[ -f "$PROJ_DATA/proj.db" && -d "$GDAL_DATA" && -f "$UDUNITS2_XML_PATH" ]] || { echo "PROJ_DATA, GDAL_DATA or UDUNITS2_XML_PATH wrong"; bad=1; }
    Rscript -e '
        suppressPackageStartupMessages(library(sf))
        p <- sf::st_transform(sf::st_sfc(sf::st_point(c(10, 50)), crs = 4326), 3857)
        x <- sf::st_coordinates(p)[1, 1]
        if (abs(x - 1113194.9) > 1) stop("CRS transform wrong: ", x)
        cat("sf", format(packageVersion("sf")), "CRS transform offline ok\n")
        mod <- readRDS(file.path(Sys.getenv("MAGIC_STAN_MODELS"), as.character(packageVersion("sccomp")), "glm_multi_beta_binomial.rds"))
        if (is.null(mod$.__enclos_env__$private$variables_)) stop("model variables not cached in the model object")
    ' || bad=1
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: CMDSTAN and MAGIC_STAN_MODELS set; 3 model objects with cached variables and 3 executables; /opt/magic/data empty; PROJ, GDAL and udunits data found (sf transform offline)"
}

# The compiled models use x86-64-v3 instructions (AVX2, FMA) and no AVX-512; make/local names
# no native CPU target.
check_stan_models_portable() {
    local exe dis ymm fma zmm out=""
    grep -q -- '-march=x86-64-v3' "$CMDSTAN/make/local" || { echo "make/local does not set -march=x86-64-v3"; return 1; }
    if grep -q 'native' "$CMDSTAN/make/local"; then echo "make/local names a native target"; return 1; fi
    for exe in "$SCCOMP_STAN"/glm_multi_beta_binomial "$SCCOMP_STAN"/glm_multi_beta_binomial_generate_data "$SCCOMP_STAN"/glm_multi_beta_binomial_simulate_data; do
        dis="$(x86_64-conda-linux-gnu-objdump -d --no-show-raw-insn "$exe")" || return 1
        ymm="$(grep -c '%ymm' <<<"$dis")"; fma="$(grep -c 'vfmadd' <<<"$dis")"; zmm="$(grep -c '%zmm' <<<"$dis")"
        out+="$(basename "$exe"): ymm $ymm, vfmadd $fma, zmm $zmm; "
        [[ "$zmm" -eq 0 && "$ymm" -gt 0 ]] || { echo "unexpected instruction mix: $out"; return 1; }
    done
    grep -q 'avx2' /proc/cpuinfo || { echo "this CPU has no AVX2: the models cannot run here"; return 1; }
    echo "NOTE: $out make/local: -march=x86-64-v3 -mtune=generic"
}

# A small sccomp fit from the precompiled models starts no compiler, no make and no stanc and
# writes only into its own task folder: stand-in make and compiler commands first on PATH, a
# process sampler for compiler and stanc processes, and checksums of every model file.
check_sccomp_no_compiler() {
    local d="$WORK/sccomp" sampler rc before after procs extra
    mkdir -p "$d/home" "$d/tmp" "$d/out"
    before="$(find /opt/magic/stan_models "$SCCOMP_STAN" "$CMDSTAN/bin" -type f -exec md5sum {} + | sort)"
    touch "$d/start.marker"
    (
        while :; do
            for p in /proc/[0-9]*; do
                c="$(cat "$p/comm" 2>/dev/null)" || continue
                case "$c" in
                    cc1plus|cc1|collect2|ld|as|make|stanc|*-c++|*-g++|*-gcc|g++|gcc|c++)
                        echo "$c: $(tr '\0' ' ' <"$p/cmdline" 2>/dev/null)" >>"$d/procs" ;;
                esac
            done
            sleep 0.05
        done
    ) &
    sampler=$!
    (
        sentinels "$d/.sentinel" make c++ g++ gcc cc x86_64-conda-linux-gnu-c++ x86_64-conda-linux-gnu-g++ x86_64-conda-linux-gnu-gcc stanc
        HOME="$d/home" TMPDIR="$d/tmp" Rscript "$TESTS/r/sccomp_fit.R" "$d/out"
    ) >"$d/fit.log" 2>&1; rc=$?
    kill "$sampler" 2>/dev/null; wait "$sampler" 2>/dev/null
    after="$(find /opt/magic/stan_models "$SCCOMP_STAN" "$CMDSTAN/bin" -type f -exec md5sum {} + | sort)"
    [[ $rc -eq 0 ]] || { echo "fit failed:"; tail -n 15 "$d/fit.log"; return 1; }
    [[ ! -e "$d/.sentinel/called" ]] || { echo "build tools called: $(tr '\n' ';' <"$d/.sentinel/called")"; return 1; }
    procs="$(sort -u "$d/procs" 2>/dev/null)"
    [[ -z "$procs" ]] || { echo "compiler or stanc processes seen: $procs"; return 1; }
    [[ "$before" == "$after" ]] || { echo "model or CmdStan files changed"; return 1; }
    # Writes outside the task folder: the image root (read-only) and /tmp, which Apptainer binds
    # from the host by default; only files of this uid that a Stan run would leave are counted.
    extra="$(find / -xdev -newer "$d/start.marker" -type f ! -path '/proc/*' ! -path '/sys/*' ! -path '/dev/*' ! -path "$WORK/*" 2>/dev/null | head -n 5)"
    extra+="$(find /tmp -maxdepth 3 -newer "$d/start.marker" -user "$(id -u)" \( -name 'Rtmp*' -o -name '*.csv' -o -iname '*stan*' -o -iname '*sccomp*' \) 2>/dev/null | grep -v "^$WORK" | head -n 5)"
    [[ -z "$extra" ]] || { echo "files written outside the task folder: $extra"; return 1; }
    echo "NOTE: $(grep -m1 '^sccomp [0-9]' "$d/fit.log"); no make, compiler or stanc started (sentinels and process sampler), model files unchanged, nothing written outside the task folder"
}

check_singler_rds_offline() {
    local d="$WORK/singler"; mkdir -p "$d/home"
    HOME="$d/home" Rscript "$TESTS/r/annotation_offline.R" singler "$d"
}

check_dsb_normalise() {
    local d="$WORK/dsb"; mkdir -p "$d/home"
    HOME="$d/home" Rscript "$TESTS/r/annotation_offline.R" dsb "$d"
}

check_transfer_anchors() {
    local d="$WORK/transfer"; mkdir -p "$d/home"
    HOME="$d/home" Rscript "$TESTS/r/annotation_offline.R" transfer "$d"
}

# Each stochastic or parallel tool twice at seed 42 with one thread (must be identical), and
# with four threads where it has a parallel back end (reported).
check_repeatability_seed42() {
    local d="$WORK/repeat" rc; mkdir -p "$d/home" "$d/tmp"
    HOME="$d/home" TMPDIR="$d/tmp" Rscript "$TESTS/r/repeatability.R" "$d/repeatability.tsv"; rc=$?
    [[ $rc -eq 0 ]] || return 1
    echo "NOTE: $(awk -F'\t' 'NR > 1 { printf "%s 1t:%s 4t:%s 1v4:%s; ", $1, $3, ($5 == "NA" ? "-" : $5), ($7 == "NA" ? "-" : $7) }' "$d/repeatability.tsv")"
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-r-sc (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check quarto_version check_quarto_version
run_check python_never_started check_python_never_started
run_check thread_caps check_thread_caps
run_check user_library_blocked check_user_library_blocked
run_check read_h5ad_native check_read_h5ad_native
run_check irkernel_starts check_irkernel_starts
run_check quarto_render_r check_quarto_render_r
run_check freeze_written check_freeze_written
run_check widgets_freeze check_widgets_freeze
run_check environment_contract check_environment_contract
run_check stan_models_portable check_stan_models_portable
run_check sccomp_no_compiler check_sccomp_no_compiler
run_check singler_rds_offline check_singler_rds_offline
run_check dsb_normalise check_dsb_normalise
run_check transfer_anchors check_transfer_anchors
run_check repeatability_seed42 check_repeatability_seed42
exit "$failed"

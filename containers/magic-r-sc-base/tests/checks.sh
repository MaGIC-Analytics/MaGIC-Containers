#!/usr/bin/env bash
# In-container checks for magic-r-sc-base. Run by tests/smoke.sh (Docker) and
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

# Libraries that must load. Extend this list when a package is added to environment.yml.
LIBRARIES=(
    anndataR rhdf5 IRkernel knitr rmarkdown ggplot2 yaml jsonlite
)
QUARTO_EXPECT=1.11.9
IMAGE_LIBRARY=/opt/conda/lib/R/library
NOTEBOOK=notebook_r        # tests/notebook_r.qmd and tests/notebook_r.params.yml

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
        cat(paste0("NOTE: ", paste(vers, collapse = ", "), "\n"))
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

check_quarto_version() {
    local v1 v2
    v1="$(env -i /opt/quarto/bin/quarto --version 2>&1)" || { echo "quarto failed with an empty environment: $v1"; return 1; }
    v2="$(quarto --version 2>&1)" || { echo "quarto on PATH failed: $v2"; return 1; }
    echo "empty environment: $v1; on PATH ($(command -v quarto)): $v2"
    [[ "$v1" == "$QUARTO_EXPECT" && "$v2" == "$QUARTO_EXPECT" ]] || return 1
    # The standalone release, not a conda package, and no QUARTO_* variable.
    [[ "$(readlink -f "$(command -v quarto)")" == /opt/quarto/bin/quarto ]] || { echo "quarto is not the standalone release"; return 1; }
    if grep -qE '/quarto-[0-9]' "$LOCK"; then echo "the lock file holds a conda quarto package"; return 1; fi
    local qv; qv="$(env | grep '^QUARTO_' || true)"
    [[ -z "$qv" ]] || { echo "image sets QUARTO_* variables: $qv"; return 1; }
    echo "NOTE: standalone Quarto $v2 at /opt/quarto"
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

check_thread_caps() {
    local v bad=0
    for v in OMP_NUM_THREADS OPENBLAS_NUM_THREADS MKL_NUM_THREADS; do
        echo "$v=${!v:-<unset>}"
        [[ "${!v:-}" == 1 ]] || bad=1
    done
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: OMP_NUM_THREADS, OPENBLAS_NUM_THREADS and MKL_NUM_THREADS are 1"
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

# Reads tests/fixtures/mock.h5ad (written by Python anndata) with anndataR and compares it with
# tests/fixtures/mock_expected.json. Python must not be initialised by the read.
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
        targets <- paste0("InMemoryAnnData (X ", class(ad$X)[1], ")")
        if (requireNamespace("SingleCellExperiment", quietly = TRUE)) {
            sce <- read_h5ad(h5ad, as = "SingleCellExperiment")
            check_object("SingleCellExperiment", ncol(sce), nrow(sce), colnames(sce), rownames(sce),
                         Matrix::t(SummarizedExperiment::assay(sce, 1)),
                         as.data.frame(SummarizedExperiment::colData(sce)),
                         as.data.frame(SummarizedExperiment::rowData(sce)),
                         SingleCellExperiment::reducedDim(sce, "X_umap"))
            targets <- c(targets, "SingleCellExperiment")
        } else targets <- c(targets, "SingleCellExperiment not installed")
        if (requireNamespace("Seurat", quietly = TRUE)) {
            seu <- read_h5ad(h5ad, as = "Seurat")
            expect("Seurat dims", identical(as.integer(dim(seu)), as.integer(c(ex$n_vars, ex$n_obs))))
            targets <- c(targets, "Seurat (dims only)")
        } else targets <- c(targets, "Seurat not installed")

        # anndataR imports reticulate, so its namespace may be loaded; Python must not start.
        ns <- if ("reticulate" %in% loadedNamespaces()) "loaded" else "not loaded"
        py <- reticulate::py_available(initialize = FALSE)
        expect("reticulate::py_available(initialize = FALSE) is FALSE", identical(py, FALSE))
        if (length(bad)) { cat("mismatch:", paste(bad, collapse = "; "), "\n"); quit(status = 1) }
        cat(sprintf("NOTE: anndata %s file read by anndataR %s as %s; dims, names, obs (factor, integer), var, X cells, obsm match; reticulate namespace %s, Python initialised: %s\n",
                    ex$anndata_version, as.character(packageVersion("anndataR")),
                    paste(targets, collapse = ", "), ns, py))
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
    printf '{"shell_port": %s, "iopub_port": %s, "stdin_port": %s, "control_port": %s, "hb_port": %s, "ip": "127.0.0.1", "key": "%s", "transport": "tcp", "signature_scheme": "hmac-sha256", "kernel_name": "magic-r-sc-base"}\n' \
        "${PORTS[@]}" "$key" >"$conn"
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

# Stand-in python, python3 and jupyter commands, first on PATH, that record any call: the render
# must never run one.
python_sentinels() { # python_sentinels <directory>
    local dir="$1" t
    mkdir -p "$dir/bin"
    for t in python python3 jupyter; do
        printf '#!/bin/sh\necho "%s $*" >>"%s/called"\nexit 1\n' "$t" "$dir" >"$dir/bin/$t"
        chmod +x "$dir/bin/$t"
    done
    export PATH="$dir/bin:$PATH"
}

stage_notebook() { # stage_notebook <directory>: the notebook, its params file and the fixture
    mkdir -p "$1" && cd "$1" || return 1
    cp -L "$TESTS/$NOTEBOOK.qmd" "$NOTEBOOK.qmd"
    cp -L "$TESTS/$NOTEBOOK.params.yml" "$NOTEBOOK.params.yml"
    cp -L "$TESTS/fixtures/mock.h5ad" mock.h5ad
}

check_quarto_render_r() {
    local d="$WORK/render_r" rc h bad=0 p
    (
        stage_notebook "$d" || exit 1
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
    for p in "data:image/png;base64," "MAGIC-NOTEBOOK-CELLS 20" "MAGIC-NOTEBOOK-PYTHON FALSE" "Extend this analysis"; do
        grep -qF -- "$p" "$h" || { echo "missing in HTML: $p"; bad=1; }
    done
    if grep -qF "${NOTEBOOK}_files/" "$h"; then echo "HTML references ${NOTEBOOK}_files/"; bad=1; fi
    if grep -qE '<(script|link|img)[^>]*(src|href)="(https?:)?//' "$h"; then
        echo "remote resource:"; grep -oE '<(script|link|img)[^>]*(src|href)="(https?:)?//[^"]*"' "$h" | head -n 3; bad=1
    fi
    [[ $bad -eq 0 ]] || return 1
    echo "NOTE: knitr engine, one self-contained HTML ($(wc -c <"$h") bytes), no Python or Jupyter called"
}

check_freeze_written() {
    local d="$WORK/render_freeze" rc j src_md5 hash
    (
        stage_notebook "$d" || exit 1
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

# ---------------------------------------------------------------------------------------------
echo "checks: magic-r-sc-base (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check quarto_version check_quarto_version
run_check no_python check_no_python
run_check thread_caps check_thread_caps
run_check user_library_blocked check_user_library_blocked
run_check read_h5ad_native check_read_h5ad_native
run_check irkernel_starts check_irkernel_starts
run_check quarto_render_r check_quarto_render_r
run_check freeze_written check_freeze_written
exit "$failed"

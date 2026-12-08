#!/usr/bin/env bash
# In-container checks for magic-r-report. Run by tests/smoke.sh (Docker) and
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
    knitr rmarkdown DT plotly htmltools jsonlite data.table ggplot2 base64enc
)
QUARTO_EXPECT=1.11.9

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

check_quarto_version() {
    local v1 v2
    v1="$(env -i /opt/quarto/bin/quarto --version 2>&1)" || { echo "quarto failed with an empty environment: $v1"; return 1; }
    v2="$(quarto --version 2>&1)" || { echo "quarto on PATH failed: $v2"; return 1; }
    echo "empty environment: $v1; on PATH ($(command -v quarto)): $v2"
    [[ "$v1" == "$QUARTO_EXPECT" && "$v2" == "$QUARTO_EXPECT" ]]
}

# Render exactly as the QUARTO_REPORT module will (PLAN.md 7.6 and 14.9 items 2 and 3).
render_doc() { # render_doc <qmd in tests/> <directory>; leaves render.log and the html there
    local qmd="$1" dir="$2"
    mkdir -p "$dir" && cd "$dir" || return 1
    export HOME="$PWD"
    export TMPDIR="$PWD/tmp"
    export XDG_CACHE_HOME="$PWD/.cache"
    export XDG_DATA_HOME="$PWD/.local/share"
    export XDG_RUNTIME_DIR="$PWD/.run"
    mkdir -p "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_RUNTIME_DIR"
    cp -L "$TESTS/$qmd" report.qmd
    printf 'project:\n  type: default\n' > _quarto.yml
    mkdir -p bundles
    printf '{"answer": 42}\n' > bundles/probe.json
    printf 'title: "MAGIC Smoke Title"\nsubtitle: "MAGIC smoke subtitle"\nbundles_dir: "bundles"\n' > params.yml
    quarto render report.qmd --execute-params params.yml -M embed-resources:true >render.log 2>&1
}

check_render_self_contained() {
    local d="$WORK/render_ok" rc h htmls
    ( render_doc smoke.qmd "$d" ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    htmls="$(find "$d" -maxdepth 1 -name '*.html' | wc -l)"
    [[ "$htmls" -eq 1 && -s "$d/report.html" ]] || { echo "expected exactly one HTML file (report.html), found $htmls"; return 1; }
    [[ ! -e "$d/report_files" ]] || { echo "report_files/ directory was created"; return 1; }
    h="$d/report.html"
    local bad=0 p
    for p in "MAGIC Smoke Title" "data:image/png;base64," "MAGICDTGENEA" "MAGICPLOTLYTRACE" "MAGIC-JSON-VALUE: 42" \
             'data-magic-module="probe_module"' 'data-magic-status="ok"' 'data-magic-artifact="probe_module.scatter.png"'; do
        grep -qF -- "$p" "$h" || { echo "missing in HTML: $p"; bad=1; }
    done
    grep -q 'class="datatables' "$h" || grep -q 'htmlwidget' "$h" || { echo "no DT widget"; bad=1; }
    grep -q 'plotly' "$h" || { echo "no plotly content"; bad=1; }
    if grep -qF 'report_files/' "$h"; then echo "HTML references report_files/"; bad=1; fi
    if grep -qE '<(script|link)[^>]*(src|href)="(https?:)?//' "$h"; then
        echo "remote script or stylesheet:"; grep -oE '<(script|link)[^>]*(src|href)="(https?:)?//[^"]*"' "$h" | head -n 3; bad=1
    fi
    # Callouts and the warning hook.
    grep -q 'callout-warning' "$h" || { echo "no callout-warning element"; bad=1; }
    grep -qF 'MAGIC-CALLOUT-ONE' "$h" && grep -qF 'MAGIC-CALLOUT-TWO' "$h" || { echo "callout text missing"; bad=1; }
    local on_callout=no on_wrapper=no
    grep -qE '<div[^>]*class="[^"]*callout-warning[^"]*"[^>]*data-magic-warning="probe_on_callout"' "$h" && on_callout=yes
    grep -qE '<div[^>]*data-magic-warning="probe_on_callout"[^>]*class="[^"]*callout-warning' "$h" && on_callout=yes
    if grep -qE '<div data-magic-warning="probe_on_wrapper">' "$h"; then
        # The wrapper must enclose a callout-warning: the next element after it is the callout
        # (Pandoc writes it on the following line).
        grep -A 1 -E '<div data-magic-warning="probe_on_wrapper">' "$h" | tail -n 1 \
            | grep -qE '^<div[^>]*class="[^"]*callout-warning' && on_wrapper=yes
    fi
    echo "NOTE: data-magic-warning on the callout itself: $on_callout; on a wrapping div: $on_wrapper"
    [[ $on_callout == yes || $on_wrapper == yes ]] || { echo "data-magic-warning lost in both forms"; bad=1; }
    local probe
    for probe in fenced htmltools rawhtml; do
        if grep -qF "data-magic-probe=\"$probe\"" "$h"; then echo "attribute form $probe: survives"; else echo "attribute form $probe: lost"; fi
    done
    # Every data-magic-warning comes before the first data-magic-module (PLAN.md 14.11 item 15).
    local first_module last_warning
    first_module="$(grep -ob 'data-magic-module=' "$h" | head -n 1 | cut -d: -f1)"
    last_warning="$(grep -ob 'data-magic-warning=' "$h" | tail -n 1 | cut -d: -f1)"
    if [[ -z "$first_module" || -z "$last_warning" || "$last_warning" -ge "$first_module" ]]; then
        echo "order: last data-magic-warning at ${last_warning:-none}, first data-magic-module at ${first_module:-none}"; bad=1
    else
        echo "order ok: warnings end at byte $last_warning, module starts at byte $first_module"
    fi
    echo "report.html $(wc -c <"$h") bytes"
    [[ $bad -eq 0 ]] && touch "$WORK/.render_self_contained_passed"
    return "$bad"
}

check_quarto_route() {
    if grep -qE '/quarto-[0-9]' "$LOCK"; then echo "the lock file holds a conda quarto package"; return 1; fi
    if micromamba env export -p /opt/conda --explicit 2>/dev/null | grep -qE '/quarto-[0-9]'; then
        echo "a conda quarto package is installed"; return 1
    fi
    local qv; qv="$(env | grep '^QUARTO_' || true)"
    [[ -z "$qv" ]] || { echo "image sets QUARTO_* variables: $qv"; return 1; }
    [[ "$(readlink -f "$(command -v quarto)")" == /opt/quarto/bin/quarto ]] || { echo "quarto is not the standalone release"; return 1; }
    [[ -e "$WORK/.render_self_contained_passed" ]] || { echo "render_self_contained did not pass"; return 1; }
    echo "NOTE: standalone Quarto at /opt/quarto; no conda quarto; no QUARTO_* variable; render passed"
}

check_render_failure_propagates() {
    local d="$WORK/render_fail" rc
    ( render_doc smoke_fail.qmd "$d" ); rc=$?
    echo "quarto render exit status: $rc"
    [[ $rc -ne 0 ]] || { tail -n 5 "$d/render.log"; return 1; }
    grep -q "MAGIC intentional failure" "$d/render.log" || { echo "the R error is not in the log"; return 1; }
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-r-report (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check quarto_version check_quarto_version
run_check render_self_contained check_render_self_contained
run_check quarto_route check_quarto_route
run_check render_failure_propagates check_render_failure_propagates
exit "$failed"

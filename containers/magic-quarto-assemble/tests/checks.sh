#!/usr/bin/env bash
# In-container checks for magic-quarto-assemble. Run by tests/smoke.sh (Docker) and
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
FIXTURES="$TESTS/fixtures"
LOCK=/magic-lock/environment.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/.tmp"
mkdir -p "$TMPDIR"

QUARTO_EXPECT=1.11.9
# Stages of the frozen fixture project, and the text that only their frozen results contain
# (the sources compute it, so it never appears in the source code shown on the page).
STAGES=(stage_knitr stage_python)
declare -A MARKER=(
    [stage_knitr]=MaGIC_frozen_knitr_42
    [stage_python]=MaGIC_frozen_python_42
)
# What the missing-freeze render must complain about: the engine it would have needed.
declare -A NEEDED_ENGINE=(
    [stage_knitr]=Rscript
    [stage_python]=python3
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

# Render environment: HOME, temporary files and the XDG folders all inside the project directory
# under hidden names, so the render writes nowhere else and leaves no visible scratch folder.
guardrail_env() {
    export HOME="$PWD"
    export TMPDIR="$PWD/.tmp"
    export XDG_CACHE_HOME="$PWD/.cache"
    export XDG_DATA_HOME="$PWD/.local/share"
    export XDG_RUNTIME_DIR="$PWD/.run"
    mkdir -p "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_RUNTIME_DIR"
}

# render_project <fixture directory name> <work directory> [stage whose freeze entry is removed]
# Copies the fixture (never rendered in place: the fixture is mounted read-only), applies the
# guardrail environment and renders the whole project. Leaves render.log in the work directory.
render_project() {
    local fixture="$1" dir="$2" drop="${3:-}"
    rm -rf "$dir"
    cp -r "$FIXTURES/$fixture" "$dir" || return 1
    chmod -R u+w "$dir"
    cd "$dir" || return 1
    if [[ -n "$drop" ]]; then
        rm -rf "_freeze/$drop"
    fi
    guardrail_env
    quarto render >render.log 2>&1
}

# Self-containment of one rendered page: no local or remote resource is referenced. Allowed
# src/href targets are data: URIs, in-page anchors and links to other .html pages of the site
# (the navbar). CSS that Pandoc embedded as data:text/css URIs is decoded (percent- or
# base64-encoded) and searched for remote url() and @import references as well.
check_page_self_contained() { # check_page_self_contained <html>
    local h="$1" bad=0 refs css payload decoded
    refs="$(grep -oE '(src|href)="[^"]*"' "$h" | sed -E 's/^(src|href)="//; s/"$//' \
            | grep -vE '^(data:|#|(\./)?[A-Za-z0-9_.-]+\.html(#.*)?$)' | sort -u | head -n 5)"
    [[ -z "$refs" ]] || { echo "$(basename "$h") references resources: $refs"; bad=1; }
    if grep -qF 'site_libs/' "$h"; then echo "$(basename "$h") references site_libs/"; bad=1; fi
    css="$(grep -oE "<style[^>]*>" "$h" | wc -l) inline style blocks"
    while IFS= read -r payload; do
        [[ -n "$payload" ]] || continue
        if [[ "$payload" == data:text/css\;base64,* ]]; then
            decoded="$(printf '%s' "${payload#*,}" | base64 -d 2>/dev/null)"
        else
            # Percent-decoding: %XX becomes \xXX, which printf %b expands (sed is used for the
            # substitution because bash pattern substitution is slow on CSS of several 100 kB).
            decoded="$(printf '%s' "${payload#*,}" | sed 's/%/\\x/g' | { IFS= read -r -d '' s; printf '%b' "$s"; })"
        fi
        if grep -qE "(url\(\s*[\"']?|@import\s+[\"'])(https?:)?//" <<<"$decoded"; then
            echo "$(basename "$h"): embedded CSS references a remote resource:"
            grep -oE "(url\(\s*[\"']?|@import\s+[\"'])(https?:)?//[^)\"']*" <<<"$decoded" | head -n 3
            bad=1
        fi
    done < <(grep -oE 'data:text/css(;base64)?,[^"]*' "$h")
    # Remote references written directly into the HTML: tags and inline CSS.
    if grep -qE '<(script|link|img|iframe)[^>]*(src|href)="(https?:)?//' "$h"; then
        echo "$(basename "$h"): remote tag reference:"
        grep -oE '<(script|link|img|iframe)[^>]*(src|href)="(https?:)?//[^"]*"' "$h" | head -n 3; bad=1
    fi
    if grep -qE "(url\(\s*[\"']?|@import\s+[\"'])(https?:)?//" "$h"; then
        echo "$(basename "$h"): remote CSS reference:"
        grep -oE "(url\(\s*[\"']?|@import\s+[\"'])(https?:)?//[^)\"']*" "$h" | head -n 3; bad=1
    fi
    echo "$(basename "$h"): $(wc -c <"$h") bytes, $(grep -oE 'data:text/css(;base64)?,' "$h" | wc -l) CSS data URIs, $css"
    return "$bad"
}

# ---------------------------------------------------------------------------------------------
check_path_without_activation() {
    local t p
    for t in quarto bash ps jq md5sum; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ -z "${CONDA_PREFIX:-}" && -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "conda activation variables are set"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    [[ "$(printf '{"a":[1,2]}' | jq -r '.a[1]')" == 2 ]] || { echo "jq does not work"; return 1; }
    # Quarto from a completely empty environment, by absolute path.
    local v
    v="$(env -i /opt/quarto/bin/quarto --version 2>&1)" || { echo "quarto failed with an empty environment: $v"; return 1; }
    echo "NOTE: quarto $v from an empty environment; $(jq --version)"
}

check_no_engines() {
    local t bad=0 p
    for t in R Rscript python python3 jupyter; do
        if p="$(command -v "$t")"; then echo "$t resolves on PATH: $p"; bad=1; fi
    done
    for p in /opt/conda/bin/R /opt/conda/bin/Rscript /opt/conda/bin/python* /opt/conda/bin/jupyter*; do
        if [[ -e "$p" ]]; then echo "present: $p"; bad=1; fi
    done
    [[ $bad -eq 0 ]] && echo "NOTE: no R, Rscript, python, python3 or jupyter on PATH or in /opt/conda/bin"
    return "$bad"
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
    # Quarto starts with an unwritable HOME.
    HOME=/opt/conda quarto --version >/dev/null || { echo "quarto fails with an unwritable HOME"; return 1; }
}

check_lock_matches_image() {
    local img lock p
    img="$(lock_export)" || { echo "lock export failed"; return 1; }
    img="$(printf '%s\n' "$img" | grep -v '^[#@]' | sort)"
    lock="$(grep -v '^[#@]' "$LOCK" | sort)"
    [[ -n "$lock" ]] || { echo "lock file is empty"; return 1; }
    if [[ "$img" != "$lock" ]]; then
        diff <(printf '%s\n' "$lock") <(printf '%s\n' "$img") | head -n 10
        return 1
    fi
    for p in procps-ng jq; do
        grep -q "/$p-[0-9]" <<<"$img" || { echo "$p missing from the image"; return 1; }
        grep -q "/$p-[0-9]" "$LOCK" || { echo "$p missing from the lock file"; return 1; }
    done
    if grep -qE '/(r-base|python|quarto|jupyter[a-z_-]*|ipykernel)-[0-9]' <<<"$img"; then
        echo "an engine or a conda quarto package is installed"; return 1
    fi
    echo "NOTE: $(wc -l <<<"$img") packages match"
}

check_quarto_version() {
    local v1 v2 qv
    v1="$(env -i /opt/quarto/bin/quarto --version 2>&1)" || { echo "quarto failed with an empty environment: $v1"; return 1; }
    v2="$(quarto --version 2>&1)" || { echo "quarto on PATH failed: $v2"; return 1; }
    echo "empty environment: $v1; on PATH ($(command -v quarto)): $v2"
    [[ "$(readlink -f "$(command -v quarto)")" == /opt/quarto/bin/quarto ]] || { echo "quarto is not the standalone release"; return 1; }
    qv="$(env | grep '^QUARTO_' || true)"
    [[ -z "$qv" ]] || { echo "image sets QUARTO_* variables: $qv"; return 1; }
    [[ "$v1" == "$QUARTO_EXPECT" && "$v2" == "$QUARTO_EXPECT" ]]
}

check_render_markdown_site() {
    local d="$WORK/markdown_site" rc htmls bad=0 h
    ( render_project markdown_site "$d" ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    htmls="$(find "$d/_site" -maxdepth 1 -name '*.html' | sort | xargs -n1 basename | tr '\n' ' ')"
    [[ "$htmls" == "index.html second.html " ]] || { echo "expected index.html and second.html in _site/, found: $htmls"; return 1; }
    grep -qF 'MAGIC-MARKDOWN-PAGE-ONE' "$d/_site/index.html" || { echo "page one text missing"; bad=1; }
    grep -qF 'MAGIC-MARKDOWN-PAGE-TWO' "$d/_site/second.html" || { echo "page two text missing"; bad=1; }
    grep -qE 'href="(\./)?second\.html"' "$d/_site/index.html" || { echo "navbar link to second.html missing"; bad=1; }
    for h in "$d/_site/index.html" "$d/_site/second.html"; do
        check_page_self_contained "$h" || bad=1
    done
    [[ ! -e "$d/tmp" ]] || { echo "a visible tmp/ folder was created"; bad=1; }
    [[ $bad -eq 0 ]] && echo "NOTE: 2 pages, each one self-contained HTML; only navbar links between pages"
    return "$bad"
}

check_assemble_frozen() {
    local d="$WORK/frozen_site" rc bad=0 s h before after
    before="$(cd "$FIXTURES/frozen_site" && find _freeze -type f -print0 | sort -z | xargs -0 md5sum)"
    ( render_project frozen_site "$d" ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    for s in "${STAGES[@]}"; do
        h="$d/_site/$s.html"
        [[ -s "$h" ]] || { echo "$s.html not rendered"; bad=1; continue; }
        grep -qF "${MARKER[$s]}" "$h" || { echo "$s.html lacks the frozen marker ${MARKER[$s]}"; bad=1; }
        grep -qF 'data:image/png;base64,' "$h" || { echo "$s.html has no embedded PNG figure"; bad=1; }
        grep -qF "${s}_files/" "$h" && { echo "$s.html references ${s}_files/"; bad=1; }
        check_page_self_contained "$h" || bad=1
    done
    [[ -s "$d/_site/index.html" ]] || { echo "index.html not rendered"; bad=1; }
    # Nothing was executed: no kernel started, no chunk run, and the freeze entries are unchanged.
    if grep -qE "Starting .* kernel|Executing '|processing file:" "$d/render.log"; then
        echo "the render executed code:"; grep -E "Starting .* kernel|Executing '|processing file:" "$d/render.log" | head -n 3; bad=1
    fi
    after="$(cd "$d" && find _freeze -type f ! -path '_freeze/site_libs/*' -print0 | sort -z | xargs -0 md5sum)"
    [[ "$before" == "$after" ]] || { echo "freeze entries changed during the render"; diff <(echo "$before") <(echo "$after") | head -n 6; bad=1; }
    [[ $bad -eq 0 ]] && echo "NOTE: ${#STAGES[@]} frozen stages (knitr and Jupyter) assembled with no engine; markers and figures present; nothing executed"
    return "$bad"
}

check_missing_freeze_fails() {
    local s d rc bad=0 out=()
    for s in "${STAGES[@]}"; do
        d="$WORK/missing_$s"
        ( render_project frozen_site "$d" "$s" ); rc=$?
        if [[ $rc -eq 0 ]]; then
            echo "render without _freeze/$s exited 0"; tail -n 5 "$d/render.log"; bad=1; continue
        fi
        if ! grep -qF "${NEEDED_ENGINE[$s]}" "$d/render.log"; then
            echo "render without _freeze/$s failed (exit $rc) for another reason than the missing ${NEEDED_ENGINE[$s]}:"
            tail -n 5 "$d/render.log"; bad=1; continue
        fi
        out+=("$s: exit $rc, asks for ${NEEDED_ENGINE[$s]}")
    done
    [[ $bad -eq 0 ]] && echo "NOTE: $(IFS=';'; echo "${out[*]}" | sed 's/;/; /g')"
    return "$bad"
}

check_hash_matches() {
    local s j h m bad=0 found
    found="$(cd "$FIXTURES/frozen_site/_freeze" && find . -mindepth 1 -maxdepth 1 -type d ! -name site_libs | sed 's|^\./||' | sort | tr '\n' ' ')"
    [[ "$found" == "$(printf '%s ' "${STAGES[@]}")" ]] || { echo "freeze entries in the fixture: $found; expected: ${STAGES[*]}"; return 1; }
    for s in "${STAGES[@]}"; do
        j="$FIXTURES/frozen_site/_freeze/$s/execute-results/html.json"
        h="$(jq -r .hash "$j")" || { echo "cannot read hash from $s html.json"; bad=1; continue; }
        m="$(md5sum <"$FIXTURES/frozen_site/$s.qmd" | cut -d' ' -f1)"
        echo "$s: html.json hash $h, md5 of $s.qmd $m"
        [[ "$h" == "$m" ]] || { echo "$s: the freeze entry does not match the source"; bad=1; }
    done
    [[ $bad -eq 0 ]] && echo "NOTE: ${#STAGES[@]} freeze hashes equal the md5 of their .qmd"
    return "$bad"
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-quarto-assemble (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check no_engines check_no_engines
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check quarto_version check_quarto_version
run_check render_markdown_site check_render_markdown_site
run_check assemble_frozen check_assemble_frozen
run_check missing_freeze_fails check_missing_freeze_fails
run_check hash_matches check_hash_matches
exit "$failed"

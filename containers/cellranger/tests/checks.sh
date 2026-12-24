#!/usr/bin/env bash
# In-container checks for cellranger. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks. Both run the
# container without network.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                          this tests/ directory, read-only
#   /magic-lock/environment.lock.txt      the image's lock file, read-only
#   current directory                     a fresh writable scratch directory
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed. MAGIC_SKIP_TESTRUN=1 skips the bundled test run (about one minute on 2 cores).

set -uo pipefail

ENGINE="${1:-docker}"
LOCK=/magic-lock/environment.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/.tmp"
mkdir -p "$TMPDIR"

CR_HOME=/opt/cellranger-11.0.0
CR_VERSION_EXPECT="cellranger 11.0.0"
# Size in bytes of the release archive: no file of this size may exist in the image.
CR_ARCHIVE_BYTES=1125017472
# sha256 of the LICENSE file shipped in the release.
CR_LICENCE_SHA256=50acea93d2e850ff5ad8429882b90635ac7ff17083dce48872045b31a7faee16
# Commands a pipeline calls, as "<words>"; each must print its help with exit status 0.
HELP_COMMANDS=("count" "buildref gex" "buildref vdj" "buildref gtf" "telemetry")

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
    for t in cellranger bash ps; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ "$(command -v cellranger)" == "$CR_HOME/bin/cellranger" ]] || { echo "cellranger is not $CR_HOME/bin/cellranger"; return 1; }
    [[ -z "${CONDA_PREFIX:-}" && -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "conda activation variables are set"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    echo "NOTE: cellranger, bash and ps resolve; ps works"
}

check_read_only_non_root() {
    local uid ww nr
    uid="$(id -u)"
    [[ "$uid" != 0 ]] || { echo "running as root"; return 1; }
    if touch /opt/magic-write-probe 2>/dev/null || touch "$CR_HOME/magic-write-probe" 2>/dev/null; then
        echo "writing under /opt succeeded"; return 1
    fi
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
    echo "NOTE: uid $uid; /opt read-only, world-readable, not world-writable"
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
    grep -q '/procps-ng-[0-9]' <<<"$img" || { echo "procps-ng missing"; return 1; }
    echo "NOTE: $(wc -l <<<"$img") packages match"
}

check_version() {
    local v
    v="$(cellranger --version 2>&1)" || { echo "cellranger --version failed: $v"; return 1; }
    [[ "$v" == "$CR_VERSION_EXPECT" ]] || { echo "version: '$v', expected '$CR_VERSION_EXPECT'"; return 1; }
    [[ "$(tr -d '[:space:]' <"$CR_HOME/.version")" == 11.0.0 ]] || { echo ".version is not 11.0.0"; return 1; }
    echo "NOTE: $v"
}

check_telemetry_disabled() {
    local v out
    for v in TENX_DISABLE_TELEMETRY TENX_DISABLE_TELEMETRY_UPLOAD TENX_DISABLE_TELEMETRY_UPDATE; do
        [[ "${!v:-}" == 1 ]] || { echo "$v is '${!v:-}', expected 1"; return 1; }
    done
    out="$(HOME="$WORK/home_telemetry" cellranger telemetry check 2>&1)" || { echo "telemetry check failed: $out"; return 1; }
    [[ "$out" == "Telemetry collection is disabled." ]] || { echo "telemetry check printed: $out"; return 1; }
    if [[ -e "$WORK/home_telemetry" ]] && [[ -n "$(find "$WORK/home_telemetry" -mindepth 1 2>/dev/null | head -n 1)" ]]; then
        echo "telemetry check wrote under HOME"; return 1
    fi
    echo "NOTE: $out"
}

check_command_help() {
    local c out bad=0
    for c in "${HELP_COMMANDS[@]}"; do
        # shellcheck disable=SC2086
        out="$(HOME="$WORK/home_help" cellranger $c --help 2>&1)" || { echo "cellranger $c --help failed: $(printf '%s' "$out" | tail -n 3)"; bad=1; continue; }
        grep -qE '^Usage: ' <<<"$out" || { echo "cellranger $c --help printed no Usage line"; bad=1; }
    done
    out="$(cellranger multi --help 2>&1)"
    grep -qF 'cellranger multi is obsolete' <<<"$out" || { echo "cellranger multi is not reported obsolete: $out"; bad=1; }
    [[ $bad -eq 0 ]] && echo "NOTE: ${#HELP_COMMANDS[@]} commands print their help; multi is obsolete"
    return "$bad"
}

check_cpu_flags() {
    local f missing=()
    for f in sse4_2 popcnt avx2; do
        grep -qw "$f" /proc/cpuinfo || missing+=("$f")
    done
    [[ ${#missing[@]} -eq 0 ]] || { echo "this CPU lacks: ${missing[*]} (Cell Ranger requires SSE4.2, POPCNT and AVX2)"; return 1; }
    echo "NOTE: sse4_2, popcnt, avx2 present$(grep -qw avx512f /proc/cpuinfo && echo '; avx512f present')"
}

check_no_vendor_archive() {
    local hits
    hits="$(find / -xdev \( -name 'cellranger-*.tar*' -o -size "${CR_ARCHIVE_BYTES}c" \) -print 2>/dev/null | grep -vE '^/(proc|sys|dev|magic-tests|magic-lock)(/|$)' | head -n 5)"
    [[ -z "$hits" ]] || { echo "release archive found in the image: $hits"; return 1; }
    echo "NOTE: no file named cellranger-*.tar* and none of ${CR_ARCHIVE_BYTES} bytes"
}

check_licence_present() {
    # The vendor's licence file of the release, unchanged, in the unpacked tree.
    local f="$CR_HOME/LICENSE" sum
    [[ -f "$f" && -r "$f" ]] || { echo "$f missing or not readable"; return 1; }
    sum="$(sha256sum "$f" | cut -c1-64)"
    [[ "$sum" == "$CR_LICENCE_SHA256" ]] || { echo "$f sha256 $sum, expected $CR_LICENCE_SHA256"; return 1; }
    grep -qF 'support.10xgenomics.com/license' "$f" || { echo "$f does not name the licence terms"; return 1; }
    [[ -s "$CR_HOME/THIRD-PARTY-LICENSES.cellranger.txt" ]] || { echo "THIRD-PARTY-LICENSES.cellranger.txt missing"; return 1; }
    echo "NOTE: $f ($(stat -c %s "$f") bytes, sha256 as in the release) and THIRD-PARTY-LICENSES.cellranger.txt"
}

check_testrun() {
    if [[ "${MAGIC_SKIP_TESTRUN:-0}" == 1 ]]; then echo "NOTE: skipped (MAGIC_SKIP_TESTRUN=1)"; return 0; fi
    local d="$WORK/testrun" id=smoke_testrun rc o
    rm -rf "$d"; mkdir -p "$d/home"
    cd "$d" || return 1
    HOME="$d/home" cellranger testrun --id="$id" --localcores=2 --localmem=8 --disable-ui >testrun.log 2>&1
    rc=$?
    [[ $rc -eq 0 ]] || { echo "testrun exited $rc"; tail -n 20 testrun.log; return 1; }
    for o in outs/filtered_feature_bc_matrix.h5 outs/raw_feature_bc_matrix.h5 \
             outs/filtered_feature_bc_matrix/matrix.mtx.gz outs/qc_report.html \
             "outs/per_sample_outs/$id/web_summary.html" "outs/per_sample_outs/$id/metrics_summary.csv" \
             "outs/per_sample_outs/$id/sample_alignments.bam"; do
        [[ -s "$id/$o" ]] || { echo "missing output: $id/$o"; return 1; }
    done
    grep -q '\[environ\] TENX_DISABLE_TELEMETRY=1' "$id/_log" || { echo "_log does not record TENX_DISABLE_TELEMETRY=1"; return 1; }
    if grep -qiE 'telemetry data has been collected' testrun.log; then echo "telemetry banner printed"; return 1; fi
    [[ -z "$(find "$d/home" -mindepth 1 | head -n 1)" ]] || { echo "files written under HOME: $(find "$d/home" -mindepth 1 | head -n 5)"; return 1; }
    echo "NOTE: exit 0; matrices, qc_report.html, per-sample web_summary.html and metrics present; nothing written under HOME; _log records TENX_DISABLE_TELEMETRY=1"
}

# ---------------------------------------------------------------------------------------------
echo "checks: cellranger (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check version check_version
run_check telemetry_disabled check_telemetry_disabled
run_check command_help check_command_help
run_check cpu_flags check_cpu_flags
run_check no_vendor_archive check_no_vendor_archive
run_check licence_present check_licence_present
run_check testrun check_testrun
exit "$failed"

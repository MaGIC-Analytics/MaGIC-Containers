#!/usr/bin/env bash
# Workstation acceptance tests for the nfx wrapper (A01 to A16). Needs the host Docker daemon,
# the built magic-devtools image and the network. Never run in CI.
#
# Usage: tests/acceptance.sh [CASE_ID...]      e.g. tests/acceptance.sh A03 A11
#   Prints one PASS/FAIL line per case and 'acceptance: <n> passed, <m> failed'.
#   Exit status 0 only when no case failed. A16 (hygiene) always runs last.
#
# Each case works in $WS/.nfx-home/scratch/task_00/<case>/ (emptied at the start; everything is
# removed after a fully successful run, kept after a failure). nf-test work directories are
# $WS/.nfx-home/nft/task_00*.

set -uo pipefail

here="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd -P)"
D="$(dirname -- "$here")"
NFX="$D/nfx"
WS="$(cd -- "$D/../../.." && pwd -P)"
FIX="$here/fixtures"
NFXH="$WS/.nfx-home"
SCR="$NFXH/scratch/task_00"
NFTB="$NFXH/nft"
MY_UID="$(id -u)"
MY_GID="$(id -g)"
MY_LOGIN="$(id -un)"
SOCK_GID="$(stat -c %g /var/run/docker.sock)"
NXF_EXPECT="26.10.5"
NFT_EXPECT="0.9.5"
NFCORE_EXPECT="4.2.2"
TASK_PY="3.14.5"
ALL_CASES=(A01 A02 A03 A04 A05 A06 A07 A08 A09 A10 A11 A12 A13 A14 A15 A16)

# Inherited state that must not influence the cases; tokens are never printed.
unset NFT_WORKDIR NXF_WORK NXF_CACHE_DIR NXF_LOG_FILE NXF_VER GH_TOKEN GITHUB_TOKEN
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL MAGIC_TESTDATA_BASE MAGIC_WS
export NFT_WORKDIR="$NFTB/task_00"

# ---------------------------------------------------------------- helpers
safe_rm() {
    local p
    for p in "$@"; do
        case "$p" in
            "$NFXH"/?*) rm -rf -- "$p" ;;
            *) echo "acceptance: refusing to delete $p (not under $NFXH/)" >&2; return 1 ;;
        esac
    done
}

CASE_ERRS=()
err() { CASE_ERRS+=("$*"); }
CASE_DIR=""
INFO=()
info() { INFO+=("$*"); }

new_case_dir() { # new_case_dir <id>
    CASE_DIR="$SCR/$1"
    safe_rm "$CASE_DIR"
    mkdir -p "$CASE_DIR"
}

log_to() { # log_to <name> <text>  (diagnostics, kept only after a failure)
    printf '%s\n' "$2" >"$CASE_DIR/_$1.log"
}

foreign_owned() { # prints paths under the arguments not owned by the caller's uid/gid
    find "$@" \( ! -uid "$MY_UID" -o ! -gid "$MY_GID" \) -print 2>/dev/null
}

copy_fixture() { # copy_fixture <fixture> <dest>
    mkdir -p "$2" && cp -r "$FIX/$1/." "$2/"
}

nfx_in() { # nfx_in <dir> <nfx args...>   (stdout+stderr combined)
    local dir="$1"; shift
    (cd "$dir" && "$NFX" "$@" 2>&1 </dev/null)
}

kv() { # kv <key> <text>: value of the first 'key=value' line
    printf '%s\n' "$2" | sed -n "s/^$1=//p" | head -1
}

sha_of() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }

git_state() { git -C "$WS/$1" status --porcelain --ignored 2>&1; }

make_fake_docker() { # make_fake_docker <bindir> <callslog>
    mkdir -p "$1"
    cat >"$1/docker" <<EOF
#!/usr/bin/env bash
# Fake docker for the acceptance tests: records every call, one argument per line.
{ echo "--- call"; printf '%s\n' "\$@"; } >>"$2"
if [[ "\${1:-}" == image && "\${2:-}" == inspect && -n "\${FAKE_DOCKER_INSPECT_FAIL:-}" ]]; then
    echo "Error: No such image" >&2
    exit 1
fi
exit 0
EOF
    chmod 755 "$1/docker"
}

# ---------------------------------------------------------------- A01
case_A01() {
    local out rc
    out="$(nfx_in "$CASE_DIR" nextflow -version)"; rc=$?
    [[ $rc -eq 0 && "$out" == *"$NXF_EXPECT"* ]] || err "nextflow -version (rc=$rc) lacks $NXF_EXPECT"
    out="$(nfx_in "$CASE_DIR" nf-test version)"; rc=$?
    [[ $rc -eq 0 && "$out" == *"$NFT_EXPECT"* ]] || err "nf-test version (rc=$rc) lacks $NFT_EXPECT"
    out="$(nfx_in "$CASE_DIR" nf-core --version)"; rc=$?
    [[ $rc -eq 0 && "$out" == *"$NFCORE_EXPECT"* ]] || err "nf-core --version (rc=$rc) lacks $NFCORE_EXPECT"
    out="$(nfx_in "$CASE_DIR" shell -c 'docker version --format "client={{.Client.Version}} server={{.Server.Version}}"')"; rc=$?
    [[ $rc -eq 0 && "$out" =~ client=[0-9][0-9.]*\ server=[0-9][0-9.]* ]] ||
        err "docker version through nfx (rc=$rc) lacks a client and a server version: $out"
    [[ ! -e "$NFXH/.nextflow/framework" ]] || err "$NFXH/.nextflow/framework exists (Nextflow was downloaded)"
}

# ---------------------------------------------------------------- A02
A02_PROBE='
echo "uid=$(id -u)"; echo "gid=$(id -g)"; echo "groups= $(id -G) "
echo "user=${USER-}"; echo "logname=${LOGNAME-}"; echo "pwd=$(pwd)"
echo "home=${HOME-}"; echo "nxf_home=${NXF_HOME-}"; echo "xdg_config=${XDG_CONFIG_HOME-}"
echo "xdg_cache=${XDG_CACHE_HOME-}"; echo "xdg_data=${XDG_DATA_HOME-<unset>}"
echo "nxf_dist=${NXF_DIST-}"; echo "tmpdir=${TMPDIR-}"; echo "nxf_temp=${NXF_TEMP-}"
if [ -d "${TMPDIR-}" ] && touch "$TMPDIR/.probe" && rm "$TMPDIR/.probe"; then echo "tmp_ok=yes"; fi
echo "nft_java_args=${NFT_JAVA_ARGS-}"; echo "magic_ws=${MAGIC_WS-}"; echo "magic_tdb=${MAGIC_TESTDATA_BASE-}"
echo "nxf_probe=${NXF_ZZ_PROBE-<unset>}"; echo "nft_probe=${NFT_ZZ_PROBE-<unset>}"
echo "magic_probe=${MAGIC_ZZ_PROBE-<unset>}"; echo "unrelated=${ZZ_UNRELATED-<unset>}"
echo "gh_sha=$(printf %s "${GH_TOKEN-}" | sha256sum | cut -d" " -f1)"
echo "github_sha=$(printf %s "${GITHUB_TOKEN-}" | sha256sum | cut -d" " -f1)"
echo "git_author_name=${GIT_AUTHOR_NAME-<unset>}"; echo "git_committer_name=${GIT_COMMITTER_NAME-<unset>}"
echo "git_author_email=${GIT_AUTHOR_EMAIL-<unset>}"
'

case_A02() {
    local out rc tmp sub host_name host_email dummy_gh dummy_ghub
    sub="$CASE_DIR/sub/deeper"
    mkdir -p "$sub"
    dummy_gh="nfx-dummy-gh-$RANDOM$RANDOM"
    dummy_ghub="nfx-dummy-github-$RANDOM$RANDOM"

    out="$(cd "$CASE_DIR" && NXF_ZZ_PROBE=nxf-probe NFT_ZZ_PROBE=nft-probe MAGIC_ZZ_PROBE=magic-probe \
        ZZ_UNRELATED=unrelated GH_TOKEN="$dummy_gh" GITHUB_TOKEN="$dummy_ghub" \
        "$NFX" shell -c "$A02_PROBE" 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 ]] || err "probe rc=$rc"
    [[ "$(kv uid "$out")" == "$MY_UID" ]] || err "uid $(kv uid "$out") != $MY_UID"
    [[ "$(kv gid "$out")" == "$MY_GID" ]] || err "gid $(kv gid "$out") != $MY_GID"
    [[ "$(kv groups "$out")" == *" $SOCK_GID "* ]] || err "id -G lacks socket gid $SOCK_GID: $(kv groups "$out")"
    [[ "$(kv user "$out")" == "$MY_LOGIN" ]] || err "USER=$(kv user "$out") != $MY_LOGIN"
    [[ "$(kv logname "$out")" == "$MY_LOGIN" ]] || err "LOGNAME=$(kv logname "$out") != $MY_LOGIN"
    [[ "$(kv pwd "$out")" == "$CASE_DIR" ]] || err "pwd $(kv pwd "$out") != $CASE_DIR"
    [[ "$(kv home "$out")" == "$NFXH" ]] || err "HOME=$(kv home "$out")"
    [[ "$(kv nxf_home "$out")" == "$NFXH/.nextflow" ]] || err "NXF_HOME=$(kv nxf_home "$out")"
    [[ "$(kv xdg_config "$out")" == "$NFXH/.config" ]] || err "XDG_CONFIG_HOME=$(kv xdg_config "$out")"
    [[ "$(kv xdg_cache "$out")" == "$NFXH/.cache" ]] || err "XDG_CACHE_HOME=$(kv xdg_cache "$out")"
    tmp="$(kv tmpdir "$out")"
    [[ "$tmp" =~ ^"$NFXH"/tmp/[0-9]+$ ]] || err "TMPDIR=$tmp does not match $NFXH/tmp/<number>"
    [[ "$(kv nxf_temp "$out")" == "$tmp" ]] || err "NXF_TEMP=$(kv nxf_temp "$out") != TMPDIR=$tmp"
    [[ "$(kv tmp_ok "$out")" == yes ]] || err "TMPDIR missing or not writable inside"
    [[ -n "$tmp" && ! -e "$tmp" ]] || err "TMPDIR $tmp still exists on the host after nfx returned"
    [[ "$(kv nft_java_args "$out")" == *"-Djava.io.tmpdir=$tmp"* ]] || err "NFT_JAVA_ARGS lacks $tmp: $(kv nft_java_args "$out")"
    [[ "$(kv magic_ws "$out")" == "$WS" ]] || err "MAGIC_WS=$(kv magic_ws "$out")"
    [[ "$(kv magic_tdb "$out")" == "$WS/magic-testdata" ]] || err "MAGIC_TESTDATA_BASE=$(kv magic_tdb "$out")"
    [[ "$(kv nxf_probe "$out")" == nxf-probe ]] || err "NXF_ZZ_PROBE not passed through"
    [[ "$(kv nft_probe "$out")" == nft-probe ]] || err "NFT_ZZ_PROBE not passed through"
    [[ "$(kv magic_probe "$out")" == magic-probe ]] || err "MAGIC_ZZ_PROBE not passed through"
    [[ "$(kv unrelated "$out")" == "<unset>" ]] || err "ZZ_UNRELATED leaked into the container"
    [[ "$(kv gh_sha "$out")" == "$(sha_of "$dummy_gh")" ]] || err "GH_TOKEN not passed through unchanged"
    [[ "$(kv github_sha "$out")" == "$(sha_of "$dummy_ghub")" ]] || err "GITHUB_TOKEN not passed through unchanged"

    host_name="$(cd "$CASE_DIR" && git config --get user.name 2>/dev/null || true)"
    host_email="$(cd "$CASE_DIR" && git config --get user.email 2>/dev/null || true)"
    if [[ -n "$host_name" ]]; then
        [[ "$(kv git_author_name "$out")" == "$host_name" ]] || err "GIT_AUTHOR_NAME is not the host user.name"
        [[ "$(kv git_committer_name "$out")" == "$host_name" ]] || err "GIT_COMMITTER_NAME is not the host user.name"
        info "A02: host git user.name is configured; forwarded as GIT_AUTHOR_NAME/GIT_COMMITTER_NAME"
    else
        [[ "$(kv git_author_name "$out")" == "<unset>" ]] || err "GIT_AUTHOR_NAME set although host user.name is not"
        info "A02: host git user.name is NOT configured; the host-identity path was not exercised"
    fi
    if [[ -n "$host_email" ]]; then
        [[ "$(kv git_author_email "$out")" == "$host_email" ]] || err "GIT_AUTHOR_EMAIL is not the host user.email"
    fi

    # Caller-set values win.
    out="$(cd "$CASE_DIR" && GIT_AUTHOR_NAME=nfx-test MAGIC_TESTDATA_BASE="$CASE_DIR/custom_tdb" \
        "$NFX" shell -c "$A02_PROBE" 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 && "$(kv git_author_name "$out")" == nfx-test ]] || err "caller GIT_AUTHOR_NAME did not win"
    [[ "$(kv magic_tdb "$out")" == "$CASE_DIR/custom_tdb" ]] || err "caller MAGIC_TESTDATA_BASE did not survive"

    # Working directory from a subdirectory.
    out="$(nfx_in "$sub" shell -c 'pwd')"; rc=$?
    [[ $rc -eq 0 && "$out" == "$sub" ]] || err "pwd from subdirectory: $out"

    # Hostile host values do not get through.
    out="$(cd "$CASE_DIR" && NXF_HOME=/tmp/x NXF_DIST=/tmp/x XDG_CONFIG_HOME=/tmp/x XDG_CACHE_HOME=/tmp/x \
        XDG_DATA_HOME=/tmp/x TMPDIR=/tmp NXF_TEMP=/tmp "$NFX" shell -c "$A02_PROBE" 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 ]] || err "probe with hostile values rc=$rc"
    local k
    for k in nxf_home nxf_dist xdg_config xdg_cache xdg_data; do
        [[ "$(kv $k "$out")" != /tmp/x ]] || err "hostile value reached $k"
    done
    for k in tmpdir nxf_temp; do
        [[ "$(kv $k "$out")" != /tmp ]] || err "hostile value reached $k"
    done
    [[ "$(kv nxf_dist "$out")" == /opt/nextflow/framework ]] || err "NXF_DIST=$(kv nxf_dist "$out")"
    out="$(cd "$CASE_DIR" && NXF_HOME=/tmp/x NXF_DIST=/tmp/x XDG_CONFIG_HOME=/tmp/x XDG_CACHE_HOME=/tmp/x \
        XDG_DATA_HOME=/tmp/x TMPDIR=/tmp NXF_TEMP=/tmp "$NFX" nextflow -version 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 && "$out" == *"$NXF_EXPECT"* ]] || err "nextflow -version with hostile values (rc=$rc)"

    out="$(cd "$CASE_DIR" && NXF_VER="$NXF_EXPECT" "$NFX" nextflow -version 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 && "$out" == *"$NXF_EXPECT"* ]] || err "NXF_VER=$NXF_EXPECT refused or wrong version (rc=$rc)"

    out="$("$NFX" --help 2>&1)"; rc=$?
    [[ $rc -eq 0 && "$out" == *Usage* ]] || err "--help rc=$rc"
    out="$("$NFX" -h 2>&1)"; rc=$?
    [[ $rc -eq 0 && "$out" == *Usage* ]] || err "-h rc=$rc"
}

# ---------------------------------------------------------------- A03
case_A03() {
    local out rc p="$CASE_DIR/pipeline"
    copy_fixture pipeline "$p"
    out="$(nfx_in "$p" nextflow run main.nf --outdir "$p/results")"; rc=$?
    log_to run "$out"
    [[ $rc -eq 0 ]] || err "nextflow run rc=$rc"
    local probe="$p/results/probe/PRJ000_S01.probe.txt"
    [[ -f "$probe" ]] || err "published probe file missing"
    grep -qx "python=$TASK_PY" "$probe" 2>/dev/null || err "task did not report Python $TASK_PY"
    [[ -d "$p/work" && -d "$p/.nextflow" && -f "$p/.nextflow.log" ]] || err "work/.nextflow/.nextflow.log missing"
    local bad
    bad="$(foreign_owned "$CASE_DIR")"
    [[ -z "$bad" ]] || err "not caller-owned: $(echo "$bad" | head -5 | tr '\n' ' ')"
}

# ---------------------------------------------------------------- A04
case_A04() {
    local out rc p="$CASE_DIR/pipeline" probe
    copy_fixture pipeline "$p"
    mkdir -p "$p/a" "$p/b"
    # (a) a file made with mktemp inside the wrapper, passed as --staged_file
    out="$(nfx_in "$p/a" shell -c 'f="$(mktemp)" && echo staged-through-mktemp >"$f" && echo "mktemp=$f" &&
        nextflow run ../main.nf --staged_file "$f" --outdir "$PWD/results"')"; rc=$?
    log_to a "$out"
    [[ $rc -eq 0 ]] || err "(a) rc=$rc"
    [[ "$(kv mktemp "$out")" == "$NFXH/tmp/"* ]] || err "(a) mktemp gave $(kv mktemp "$out"), not under $NFXH/tmp/"
    probe="$p/a/results/probe/PRJ000_S01.probe.txt"
    grep -qx 'content=staged-through-mktemp' "$probe" 2>/dev/null || err "(a) task did not see the staged content"
    [[ "$(kv realpath "$(cat "$probe" 2>/dev/null)")" == "$NFXH/tmp/"* ]] || err "(a) real path not under $NFXH/tmp/"
    grep -qx "python=$TASK_PY" "$probe" 2>/dev/null || err "(a) task did not report Python $TASK_PY"
    # (b) the workflow writes its input into the JVM temp directory
    out="$(nfx_in "$p/b" nextflow run ../main.nf --outdir "$p/b/results")"; rc=$?
    log_to b "$out"
    [[ $rc -eq 0 ]] || err "(b) rc=$rc"
    probe="$p/b/results/probe/PRJ000_S01.probe.txt"
    grep -qx 'content=created-in-jvm-tmpdir' "$probe" 2>/dev/null || err "(b) task did not see the JVM-temp file content"
    [[ "$(kv realpath "$(cat "$probe" 2>/dev/null)")" == "$NFXH/tmp/"* ]] || err "(b) real path not under $NFXH/tmp/"
}

# ---------------------------------------------------------------- A05
nft_case_checks() { # nft_case_checks <label> <copy> <workdir> <output> <rc>
    local label="$1" copy="$2" wd="$3" out="$4" rc="$5" probe bad
    [[ $rc -eq 0 ]] || err "$label: nf-test rc=$rc"
    [[ "$out" == *"SUCCESS: "*"Executed 3 tests"* ]] || err "$label: nf-test did not report 3 executed tests passing"
    [[ "$out" != *FAILED* ]] || err "$label: a test FAILED"
    [[ "$out" == *"'stub run'"*PASSED* ]] || err "$label: stub case did not pass"
    [[ -d "$wd/tests" ]] || err "$label: $wd holds no run files (workDir line not honoured)"
    probe="$(find "$wd" -name 'PRJ000_S01.probe.txt' -path '*/output/*' 2>/dev/null | head -1)"
    [[ -z "$probe" ]] && probe="$(find "$wd" -name 'PRJ000_S01.probe.txt' 2>/dev/null | head -1)"
    grep -qx "python=$TASK_PY" "$probe" 2>/dev/null || err "$label: Docker case did not report Python $TASK_PY"
    local entries
    entries="$(ls -A "$copy/.nf-test" 2>/dev/null | tr '\n' ' ')"
    [[ "$entries" == "plugins " ]] || err "$label: copy's .nf-test/ holds '$entries', expected only plugins"
    bad="$(foreign_owned "$wd" "$CASE_DIR")"
    [[ -z "$bad" ]] || err "$label: not caller-owned: $(echo "$bad" | head -5 | tr '\n' ' ')"
}

case_A05() {
    local out rc c1="$CASE_DIR/nft" c2="$CASE_DIR/nft_eq" wd1="$NFTB/task_00" wd2="$NFTB/task_00_eq" jar
    safe_rm "$wd1" "$wd2"
    copy_fixture nft "$c1"
    out="$(cd "$c1" && NFT_WORKDIR="$wd1" MAGIC_T00_LICENSE_SHA256="$(sha256sum "$WS/magic-testdata/LICENSE" | cut -d' ' -f1)" \
        "$NFX" nf-test test tests/main.nf.test 2>&1 </dev/null)"; rc=$?
    log_to run_method_form "$out"
    nft_case_checks "method form" "$c1" "$wd1" "$out" "$rc"
    jar="$(find "$c1/.nf-test" "$wd1" "$NFXH/.nf-test" -name '*.jar' 2>/dev/null | sed "s|^$c1/|<copy>/|" | tr '\n' ' ')"
    info "A05: nft-utils plugin jar location(s): ${jar:-none found}"

    copy_fixture nft "$c2"
    sed -i 's|^\( *\)workDir System.getenv("NFT_WORKDIR") ?: ".nf-test"$|\1workDir = System.getenv("NFT_WORKDIR") ?: ".nf-test"|' "$c2/nf-test.config"
    grep -q 'workDir = System.getenv("NFT_WORKDIR") ?: ".nf-test"' "$c2/nf-test.config" || err "could not write the assignment form"
    out="$(cd "$c2" && NFT_WORKDIR="$wd2" "$NFX" nf-test test tests/main.nf.test 2>&1 </dev/null)"; rc=$?
    log_to run_assignment_form "$out"
    nft_case_checks "assignment form" "$c2" "$wd2" "$out" "$rc"
}

# ---------------------------------------------------------------- A06
case_A06() {
    local out rc c="$CASE_DIR/nft" wd="$NFTB/task_00_a06" host_sha probe
    safe_rm "$wd"
    copy_fixture nft "$c"
    host_sha="$(sha256sum "$WS/magic-testdata/LICENSE" | cut -d' ' -f1)"
    out="$(cd "$c" && NFT_WORKDIR="$wd" MAGIC_T00_LICENSE_SHA256="$host_sha" \
        "$NFX" nf-test test tests/main.nf.test 2>&1 </dev/null)"; rc=$?
    log_to run "$out"
    [[ "$out" == *"'docker task reads sibling test data'"*PASSED* ]] || err "sibling test data case did not pass (rc=$rc)"
    probe="$(find "$wd" -name 'PRJ000_S02.probe.txt' 2>/dev/null | head -1)"
    grep -qx "sha256=$host_sha" "$probe" 2>/dev/null || err "task SHA-256 differs from host sha256sum ($host_sha)"
    grep -qx "realpath=$WS/magic-testdata/LICENSE" "$probe" 2>/dev/null ||
        info "A06: task saw the LICENSE through Nextflow's staging link: $(kv realpath "$(cat "$probe" 2>/dev/null)")"
}

# ---------------------------------------------------------------- A07
# Two cold simultaneous runs collide in .nf-test/plugins (both download nft-utils; the loser fails
# with "FileNotFoundException: .nf-test/plugins/nft-utils/2.0.0/nft-utils-2.0.0.jar (Is a
# directory)"; 4 of 4 cold attempts on 2026-12-08). As PLAN.md 14.2 item 4 provides, one
# priming run precedes the simultaneous runs.
case_A07() {
    local c="$CASE_DIR/nft" wp="$NFTB/task_00_prime" wa="$NFTB/task_00_a" wb="$NFTB/task_00_b" pa pb ra rb oa ob rp
    safe_rm "$wp" "$wa" "$wb"
    copy_fixture nft "$c"
    [[ ! -e "$c/.nf-test" ]] || err "copy is not cold"
    (cd "$c" && NFT_WORKDIR="$wp" "$NFX" nf-test test tests/main.nf.test >"$CASE_DIR/_prime.log" 2>&1 </dev/null); rp=$?
    [[ $rp -eq 0 ]] || err "priming run rc=$rp"
    [[ -n "$(find "$c/.nf-test/plugins" -name '*.jar' 2>/dev/null)" ]] || err "priming run left no plugin jar"
    (cd "$c" && NFT_WORKDIR="$wa" "$NFX" nf-test test tests/main.nf.test >"$CASE_DIR/_a.log" 2>&1 </dev/null) &
    pa=$!
    (cd "$c" && NFT_WORKDIR="$wb" "$NFX" nf-test test tests/main.nf.test >"$CASE_DIR/_b.log" 2>&1 </dev/null) &
    pb=$!
    wait "$pa"; ra=$?
    wait "$pb"; rb=$?
    oa="$(cat "$CASE_DIR/_a.log")"
    ob="$(cat "$CASE_DIR/_b.log")"
    [[ $ra -eq 0 && "$oa" == *"SUCCESS: "*"Executed 3 tests"* ]] || err "run a rc=$ra: $(grep -iE 'error|exception|FAILED' <<<"$oa" | head -3 | tr '\n' ' ')"
    [[ $rb -eq 0 && "$ob" == *"SUCCESS: "*"Executed 3 tests"* ]] || err "run b rc=$rb: $(grep -iE 'error|exception|FAILED' <<<"$ob" | head -3 | tr '\n' ' ')"
    [[ -n "$(find "$wa" -name 'PRJ000_S01.probe.txt' 2>/dev/null)" ]] || err "$wa not populated"
    [[ -n "$(find "$wb" -name 'PRJ000_S01.probe.txt' 2>/dev/null)" ]] || err "$wb not populated"
    [[ -z "$(grep -rIl "nft/task_00_b" "$wa" 2>/dev/null)" ]] || err "$wa contains files of run b"
    [[ -z "$(grep -rIl "nft/task_00_a" "$wb" 2>/dev/null)" ]] || err "$wb contains files of run a"
}

# ---------------------------------------------------------------- A08
case_A08() {
    local out rc p="$CASE_DIR/pipeline" mm_before mm_after mc_before mc_after r tag
    copy_fixture pipeline "$p"
    mm_before="$(git_state magic-modules)"
    mc_before="$(git_state magic-containers)"
    for r in magic-containers magic-modules; do
        tag="${r#magic-}"
        out="$(cd "$WS/$r" && NXF_WORK="$CASE_DIR/work_$tag" NXF_CACHE_DIR="$CASE_DIR/cache_$tag" \
            NXF_LOG_FILE="$CASE_DIR/nextflow_$tag.log" \
            "$NFX" nextflow run "$p/main.nf" --outdir "$CASE_DIR/results_$tag" 2>&1 </dev/null)"; rc=$?
        log_to "run_$tag" "$out"
        [[ $rc -eq 0 ]] || err "run from $r rc=$rc"
        grep -qx "python=$TASK_PY" "$CASE_DIR/results_$tag/probe/PRJ000_S01.probe.txt" 2>/dev/null ||
            err "run from $r: task did not report Python $TASK_PY"
        [[ -d "$CASE_DIR/work_$tag" && -d "$CASE_DIR/cache_$tag" && -f "$CASE_DIR/nextflow_$tag.log" ]] ||
            err "run from $r: NXF_WORK/NXF_CACHE_DIR/NXF_LOG_FILE not honoured"
    done
    out="$(cd "$WS/magic-containers" && env -u NFT_WORKDIR "$NFX" shell -c 'echo "$NFT_WORKDIR"' 2>&1 </dev/null)"
    [[ "$out" == "$NFTB/magic-containers" ]] || err "default NFT_WORKDIR from magic-containers: $out"
    out="$(cd "$WS/magic-modules" && env -u NFT_WORKDIR ../magic-containers/containers/magic-devtools/nfx shell -c 'echo "$NFT_WORKDIR"' 2>&1 </dev/null)"
    [[ "$out" == "$NFTB/magic-modules" ]] || err "default NFT_WORKDIR from magic-modules: $out"
    out="$(cd "$WS/magic-modules/modules" && env -u NFT_WORKDIR ../../magic-containers/containers/magic-devtools/nfx shell -c 'echo "$NFT_WORKDIR"' 2>&1 </dev/null)"
    [[ "$out" == "$NFTB/magic-modules_modules" ]] || err "default NFT_WORKDIR from magic-modules/modules: $out"
    mm_after="$(git_state magic-modules)"
    mc_after="$(git_state magic-containers)"
    [[ "$mm_before" == "$mm_after" ]] || err "magic-modules git status changed: $(diff <(echo "$mm_before") <(echo "$mm_after") | tr '\n' ' ')"
    [[ "$mc_before" == "$mc_after" ]] || err "magic-containers git status changed: $(diff <(echo "$mc_before") <(echo "$mc_after") | tr '\n' ' ')"
    local bad
    bad="$(foreign_owned "$CASE_DIR")"
    [[ -z "$bad" ]] || err "not caller-owned: $(echo "$bad" | head -5 | tr '\n' ' ')"
}

# ---------------------------------------------------------------- A09 / A10
create_pipeline() { # create_pipeline <dir>: nf-core pipelines create in <dir>; output in CREATE_OUT
    cp "$FIX/create/template.yml" "$1/template.yml"
    CREATE_OUT="$(cd "$1" && GIT_AUTHOR_NAME=nfx-test GIT_AUTHOR_EMAIL=nfx-test@example.invalid \
        GIT_COMMITTER_NAME=nfx-test GIT_COMMITTER_EMAIL=nfx-test@example.invalid \
        "$NFX" nf-core pipelines create -t template.yml 2>&1 </dev/null)"
}

case_A09() {
    local rc pl="$CASE_DIR/magic-nfxsmoke" branches default_branch bad
    if git -C "$CASE_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        err "scratch is inside a git work tree; refusing to run nf-core pipelines create"
        return
    fi
    create_pipeline "$CASE_DIR"; rc=$?
    log_to create "$CREATE_OUT"
    [[ $rc -eq 0 ]] || err "nf-core pipelines create rc=$rc"
    [[ -f "$pl/nextflow.config" && -f "$pl/.nf-core.yml" ]] || err "nextflow.config or .nf-core.yml missing"
    git -C "$pl" log --all --format='%an' 2>/dev/null | grep -qx nfx-test || err "no commit authored by nfx-test"
    branches="$(git -C "$pl" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null | tr '\n' ' ')"
    [[ " $branches" == *" TEMPLATE "* ]] || err "no TEMPLATE branch (branches: $branches)"
    default_branch="$(grep -E '^\s*defaultBranch' "$pl/nextflow.config" 2>/dev/null | head -1 | sed 's/^ *//')"
    info "A09: branches: ${branches}; manifest: ${default_branch:-<no defaultBranch line>}"
    bad="$(foreign_owned "$CASE_DIR")"
    [[ -z "$bad" ]] || err "not caller-owned: $(echo "$bad" | head -5 | tr '\n' ' ')"
}

case_A10() {
    local rc out pl="$CASE_DIR/magic-nfxsmoke" clone bad attempt
    if git -C "$CASE_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        err "scratch is inside a git work tree"
        return
    fi
    create_pipeline "$CASE_DIR"; rc=$?
    log_to create "$CREATE_OUT"
    [[ $rc -eq 0 && -f "$pl/modules.json" ]] || { err "pipeline creation for A10 failed (rc=$rc)"; return; }
    ! grep -q '"gunzip"' "$pl/modules.json" || err "gunzip already in modules.json"
    for attempt in 1 2 3; do
        out="$(nfx_in "$pl" nf-core modules install gunzip)"; rc=$?
        [[ $rc -ne 0 && "$out" == *[Ll]ock* ]] || break
        info "A10: lock error on attempt $attempt; retrying"
        sleep 20
    done
    log_to install "$out"
    [[ $rc -eq 0 ]] || err "nf-core modules install gunzip rc=$rc: $(tail -3 <<<"$out" | tr '\n' ' ')"
    [[ -f "$pl/modules/nf-core/gunzip/main.nf" ]] || err "modules/nf-core/gunzip/main.nf missing"
    clone="$(find "$NFXH/.config/nfcore" -maxdepth 4 -type d -name .git 2>/dev/null | head -1)"
    if [[ -n "$clone" ]]; then
        clone="$(dirname "$clone")"
        info "A10: nf-core/modules clone: $clone"
        bad="$(foreign_owned "$clone")"
        [[ -z "$bad" ]] || err "clone not caller-owned: $(echo "$bad" | head -3 | tr '\n' ' ')"
    else
        err "no nf-core/modules clone under $NFXH/.config/nfcore/"
    fi
    bad="$(foreign_owned "$CASE_DIR")"
    [[ -z "$bad" ]] || err "not caller-owned: $(echo "$bad" | head -5 | tr '\n' ' ')"
}

# ---------------------------------------------------------------- A11
case_A11() {
    local fb="$CASE_DIR/fakebin" calls="$CASE_DIR/calls.log" errf="$CASE_DIR/stderr.txt" rc out p
    make_fake_docker "$fb" "$calls"
    local refused_paths=(/tmp/nfx_out "$WS/../outside" "${WS}-other")
    for p in "${refused_paths[@]}"; do
        [[ ! -e "$p" ]] || err "precondition: $p already exists, cannot prove it is not created"
    done

    refusal() { # refusal <label> <dir> <env assignments...> -- <nfx args...>
        local label="$1" dir="$2"; shift 2
        local envs=()
        while [[ $# -gt 0 && "$1" != -- ]]; do envs+=("$1"); shift; done
        shift
        rm -f "$calls" "$errf"
        (cd "$dir" && env "${envs[@]}" PATH="$fb:$PATH" "$NFX" "$@" >/dev/null 2>"$errf" </dev/null); rc=$?
        [[ $rc -eq 2 ]] || err "$label: rc=$rc, expected 2"
        [[ "$(wc -l <"$errf")" -eq 1 && "$(head -c 5 "$errf")" == "nfx: " ]] ||
            err "$label: stderr is not one 'nfx: ' line: $(tr '\n' ' ' <"$errf")"
        [[ ! -e "$calls" ]] || err "$label: docker was called: $(tr '\n' ' ' <"$calls")"
    }
    refusal "NFT_WORKDIR=/tmp/nfx_out" "$CASE_DIR" NFT_WORKDIR=/tmp/nfx_out -- shell -c true
    refusal "NFT_WORKDIR=\$WS/../outside" "$CASE_DIR" NFT_WORKDIR="$WS/../outside" -- shell -c true
    refusal "NFT_WORKDIR=\${WS}-other/x" "$CASE_DIR" NFT_WORKDIR="${WS}-other/x" -- shell -c true
    refusal "NXF_WORK=/tmp/nfx_out" "$CASE_DIR" NXF_WORK=/tmp/nfx_out -- nextflow -version
    refusal "current directory /" / -- shell -c true
    refusal "NXF_VER=25.10.4" "$CASE_DIR" NXF_VER=25.10.4 -- nextflow -version
    refusal "no arguments" "$CASE_DIR" --
    refusal "unknown subcommand" "$CASE_DIR" -- frobnicate --version

    # Image not built: the first docker call fails; no run or pull follows.
    rm -f "$calls" "$errf"
    (cd "$CASE_DIR" && FAKE_DOCKER_INSPECT_FAIL=1 PATH="$fb:$PATH" "$NFX" shell -c true >/dev/null 2>"$errf" </dev/null); rc=$?
    [[ $rc -eq 2 ]] || err "image not built: rc=$rc, expected 2"
    [[ "$(head -c 5 "$errf")" == "nfx: " ]] && grep -q 'docker build --network host' "$errf" ||
        err "image not built: message lacks 'docker build --network host': $(tr '\n' ' ' <"$errf")"
    awk '/^--- call$/{getline; print}' "$calls" 2>/dev/null | grep -qE '^(run|pull)$' &&
        err "image not built: a run or pull call was recorded"

    for p in "${refused_paths[@]}"; do
        [[ ! -e "$p" ]] || err "refused path $p was created"
    done

    # A relative NFT_WORKDIR is accepted and arrives as an absolute path.
    out="$(cd "$CASE_DIR" && NFT_WORKDIR=.nf-test "$NFX" shell -c 'echo "$NFT_WORKDIR"' 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 && "$out" == "$CASE_DIR/.nf-test" ]] || err "relative NFT_WORKDIR: rc=$rc, arrived as '$out'"
}

# ---------------------------------------------------------------- A12
run_bg() { # run_bg <dir> <nfx args...>: sets BG_RC, BG_PID, BG_OUT
    local dir="$1"; shift
    (cd "$dir" && exec "$NFX" "$@" >"$CASE_DIR/_bg.out" 2>&1 </dev/null) &
    BG_PID=$!
    wait "$BG_PID"; BG_RC=$?
    BG_OUT="$(cat "$CASE_DIR/_bg.out")"
}

case_A12() {
    local p="$CASE_DIR/pipeline" c="$CASE_DIR/nft"
    copy_fixture pipeline "$p"
    copy_fixture nft "$c"
    tmp_gone() { [[ ! -e "$NFXH/tmp/$BG_PID" ]] || err "$1: $NFXH/tmp/$BG_PID left behind"; }

    run_bg "$CASE_DIR" shell -c 'echo "tmp=$TMPDIR"; exit 7'
    [[ $BG_RC -eq 7 ]] || err "shell exit 7 returned $BG_RC"
    [[ "$(kv tmp "$BG_OUT")" == "$NFXH/tmp/$BG_PID" ]] || err "TMPDIR $(kv tmp "$BG_OUT") is not $NFXH/tmp/<nfx pid $BG_PID>"
    tmp_gone "exit 7"
    run_bg "$CASE_DIR" shell -c 'exit 0'
    [[ $BG_RC -eq 0 ]] || err "shell exit 0 returned $BG_RC"
    tmp_gone "exit 0"
    run_bg "$p" nextflow run main.nf --fail --outdir "$p/results"
    log_to pipeline_fail "$BG_OUT"
    [[ $BG_RC -ne 0 ]] || err "pipeline with --fail returned 0"
    [[ "$BG_OUT" == *"exit status (3)"* || "$BG_OUT" == *"exit: 3"* || "$BG_OUT" == *"status 3"* ]] ||
        info "A12: pipeline failure output did not quote exit status 3 verbatim"
    tmp_gone "pipeline --fail"
    NFT_WORKDIR="$NFTB/task_00_fail" run_bg "$c" nf-test test tests/fail.nf.test
    log_to nftest_fail "$BG_OUT"
    [[ $BG_RC -ne 0 ]] || err "nf-test fail.nf.test returned 0"
    [[ "$BG_OUT" == *FAILED* ]] || err "nf-test fail.nf.test did not report FAILED"
    tmp_gone "nf-test fail"
    run_bg "$CASE_DIR" nf-core no-such-command
    [[ $BG_RC -ne 0 ]] || err "nf-core no-such-command returned 0"
    tmp_gone "nf-core no-such-command"
}

# ---------------------------------------------------------------- A13
case_A13() {
    local pid i up=0 start elapsed rc left
    (cd "$CASE_DIR" && exec "$NFX" shell -c 'sleep 300' >"$CASE_DIR/_a13.out" 2>&1 </dev/null) &
    pid=$!
    for i in $(seq 1 60); do
        if [[ -n "$(docker ps -q --filter "name=^nfx-$pid-")" ]]; then up=1; break; fi
        sleep 0.5
    done
    [[ $up -eq 1 ]] || err "container nfx-$pid-* never appeared"
    start=$(date +%s)
    kill -TERM "$pid"
    for i in $(seq 1 60); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.5
    done
    elapsed=$(($(date +%s) - start))
    if kill -0 "$pid" 2>/dev/null; then
        err "nfx still running ${elapsed}s after SIGTERM"
        kill -KILL "$pid" 2>/dev/null
    fi
    wait "$pid"; rc=$?
    [[ $rc -ne 0 ]] || err "nfx exited 0 after SIGTERM"
    left="$(docker ps --filter "name=^nfx-$pid-" --format '{{.Names}}')"
    if [[ -n "$left" ]]; then
        err "container still running after SIGTERM: $left"
        docker stop --time 1 "$left" >/dev/null 2>&1
    fi
    [[ ! -e "$NFXH/tmp/$pid" ]] || err "$NFXH/tmp/$pid left behind"
    info "A13: nfx exited with status $rc ${elapsed}s after SIGTERM"
}

# ---------------------------------------------------------------- A14
case_A14() {
    local out rc f
    for f in pipeline nft; do
        copy_fixture "$f" "$CASE_DIR/$f"
        out="$(nfx_in "$CASE_DIR/$f" nextflow lint .)"; rc=$?
        log_to "lint_$f" "$out"
        [[ $rc -eq 0 ]] || err "lint $f rc=$rc"
        [[ "$out" == *"had no errors"* && "$out" != *"had errors"* ]] || err "lint $f reported errors: $(tail -3 <<<"$out" | tr '\n' ' ')"
    done
}

# ---------------------------------------------------------------- A15
case_A15() {
    local dummy out rc marker fb="$CASE_DIR/fakebin" calls="$CASE_DIR/calls.txt" had_gitconfig=0 had_gitdir=0 hits
    dummy="nfx-dummy-$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    [[ -e "$NFXH/.gitconfig" ]] && had_gitconfig=1
    [[ -e "$NFXH/.config/git" ]] && had_gitdir=1
    marker="$CASE_DIR/.start"
    touch "$marker"
    sleep 1

    # (a) github.com gets the token from the helper; no config value holds it.
    out="$(cd "$CASE_DIR" && GH_TOKEN="$dummy" "$NFX" shell -c '
        printf "protocol=https\nhost=github.com\n\n" | git credential fill; echo "fill_rc=$?"
        echo "count=${GIT_CONFIG_COUNT-unset}"
        i=0; while [ "$i" -lt "${GIT_CONFIG_COUNT:-0}" ]; do
            eval "v=\${GIT_CONFIG_VALUE_$i-}"; case "$v" in *"$GH_TOKEN"*) echo "leak=$i";; esac; i=$((i+1)); done
        ' 2>&1 </dev/null)"; rc=$?
    [[ $rc -eq 0 && "$(kv fill_rc "$out")" == 0 ]] || err "(a) git credential fill failed (rc=$rc)"
    grep -qx 'username=x-access-token' <<<"$out" || err "(a) no username=x-access-token"
    grep -qxF "password=$dummy" <<<"$out" || err "(a) password is not the dummy token"
    [[ "$(kv count "$out")" =~ ^[1-9][0-9]*$ ]] || err "(a) GIT_CONFIG_COUNT is not a positive number"
    grep -q '^leak=' <<<"$out" && err "(a) a GIT_CONFIG_VALUE_<n> contains the token"

    # (b) another host gets nothing from the helper.
    out="$(cd "$CASE_DIR" && GH_TOKEN="$dummy" "$NFX" shell -c '
        printf "protocol=https\nhost=example.invalid\n\n" | GIT_TERMINAL_PROMPT=0 git credential fill' 2>&1 </dev/null)"
    [[ "$out" != *"$dummy"* ]] || err "(b) the helper answered for example.invalid"

    # (c) no helper without GH_TOKEN, and none with GITHUB_TOKEN alone.
    local probe='echo "count=${GIT_CONFIG_COUNT-unset}"; echo "helper=$(git config --get credential.https://github.com.helper)"'
    out="$(cd "$CASE_DIR" && env -u GH_TOKEN -u GITHUB_TOKEN "$NFX" shell -c "$probe" 2>&1 </dev/null)"
    [[ "$(kv count "$out")" == unset && -z "$(kv helper "$out")" ]] || err "(c) helper configured without any token"
    out="$(cd "$CASE_DIR" && env -u GH_TOKEN GITHUB_TOKEN="$dummy" "$NFX" shell -c "$probe" 2>&1 </dev/null)"
    [[ "$(kv count "$out")" == unset && -z "$(kv helper "$out")" ]] || err "(c) helper configured with GITHUB_TOKEN alone"

    # (e) the token is never on the docker command line.
    make_fake_docker "$fb" "$calls"
    (cd "$CASE_DIR" && GH_TOKEN="$dummy" PATH="$fb:$PATH" "$NFX" shell -c true >/dev/null 2>&1 </dev/null); rc=$?
    [[ $rc -eq 0 ]] || err "(e) nfx with fake docker rc=$rc"
    local runargs
    runargs="$(awk '/^--- call$/{c++; next} {a[c]=a[c] $0 "\n"} END{for(i=1;i<=c;i++) if (a[i] ~ /^run\n/) printf "%s", a[i]}' "$calls" 2>/dev/null)"
    [[ -n "$runargs" ]] || err "(e) no run call recorded"
    local n
    for n in GH_TOKEN GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1; do
        grep -qx "$n" <<<"$runargs" || err "(e) run call does not name $n by itself"
    done
    grep -q '^GIT_CONFIG_[A-Z_0-9]*=' <<<"$runargs" && err "(e) a GIT_CONFIG_* variable is passed with a value"
    grep -q '^GH_TOKEN=' <<<"$runargs" && err "(e) GH_TOKEN is passed with a value"
    grep -qF "$dummy" "$calls" 2>/dev/null && err "(e) the token occurs in a recorded docker argument"

    # (d) nothing on disk.
    hits="$(find "$NFXH" -type f -newer "$marker" -exec grep -lF "$dummy" {} + 2>/dev/null | head -3)"
    [[ -z "$hits" ]] || err "(d) token found on disk: $hits"
    [[ $had_gitconfig -eq 1 || ! -e "$NFXH/.gitconfig" ]] || err "(d) $NFXH/.gitconfig was created"
    [[ $had_gitdir -eq 1 || ! -e "$NFXH/.config/git" ]] || err "(d) $NFXH/.config/git was created"
}

# ---------------------------------------------------------------- A16
case_A16() {
    local running bad r now new
    running="$(docker ps --filter name=nfx- --format '{{.Names}}')"
    [[ -z "$running" ]] || err "nfx containers still running: $(tr '\n' ' ' <<<"$running")"
    bad="$(foreign_owned "$NFXH")"
    [[ -z "$bad" ]] || err "foreign-owned under $NFXH: $(echo "$bad" | head -5 | tr '\n' ' ')"
    now="$(ls -A "$NFXH/tmp" 2>/dev/null | sort)"
    new="$(comm -13 <(printf '%s\n' "$TMP_AT_START") <(printf '%s\n' "$now") | grep -v '^$')"
    [[ -z "$new" ]] || err "directories left in $NFXH/tmp by this run: $(tr '\n' ' ' <<<"$new")"
    for r in magic-modules magic-testdata; do
        [[ "$(git_state "$r")" == "${GIT_AT_START[$r]}" ]] ||
            err "$r git status changed: $(diff <(echo "${GIT_AT_START[$r]}") <(git_state "$r") | tr '\n' ' ')"
    done
}

# ---------------------------------------------------------------- main
selected=()
if [[ $# -gt 0 ]]; then
    for a in "$@"; do
        found=0
        for c in "${ALL_CASES[@]}"; do [[ "$a" == "$c" ]] && found=1; done
        [[ $found -eq 1 ]] || { echo "acceptance: unknown case '$a'" >&2; exit 2; }
    done
    for c in "${ALL_CASES[@]}"; do
        for a in "$@"; do [[ "$a" == "$c" ]] && selected+=("$c"); done
    done
else
    selected=("${ALL_CASES[@]}")
fi

[[ -x "$NFX" ]] || { echo "acceptance: $NFX is not executable" >&2; exit 2; }
if ! docker image inspect "ghcr.io/magic-analytics/magic-devtools:$(tr -d '[:space:]' <"$D/VERSION")" >/dev/null 2>&1; then
    echo "acceptance: image not built; run: docker build --network host -t ghcr.io/magic-analytics/magic-devtools:$(tr -d '[:space:]' <"$D/VERSION") $D" >&2
    exit 2
fi

declare -A GIT_AT_START
for r in magic-modules magic-testdata; do GIT_AT_START[$r]="$(git_state "$r")"; done
TMP_AT_START="$(ls -A "$NFXH/tmp" 2>/dev/null | sort)"

run_start=$(date +%s)
passed=0
failed=0
for id in "${selected[@]}"; do
    CASE_ERRS=()
    new_case_dir "$id"
    t0=$(date +%s)
    "case_$id"
    dt=$(($(date +%s) - t0))
    if [[ ${#CASE_ERRS[@]} -eq 0 ]]; then
        printf 'PASS %s (%ss)\n' "$id" "$dt"
        passed=$((passed + 1))
    else
        printf 'FAIL %s (%ss) %s\n' "$id" "$dt" "$(printf '%s; ' "${CASE_ERRS[@]}")"
        failed=$((failed + 1))
    fi
done

for line in "${INFO[@]}"; do printf 'INFO %s\n' "$line"; done
echo "acceptance: elapsed $(($(date +%s) - run_start))s"

if [[ $failed -eq 0 ]]; then
    safe_rm "$SCR"
    for wd in "$NFTB"/task_00*; do [[ -e "$wd" ]] && safe_rm "$wd"; done
else
    echo "acceptance: scratch kept for diagnosis under $SCR"
fi
echo "acceptance: ${passed} passed, ${failed} failed"
[[ $failed -eq 0 ]]

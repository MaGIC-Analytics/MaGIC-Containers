#!/usr/bin/env bash
# In-container checks for magic-py-tidesurf. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                                this tests/ directory, read-only
#   /magic-lock/environment.lock.txt            the image's conda lock file, read-only
#   /magic-lock/requirements.pip.lock.txt       the image's PyPI lock file, read-only
#   current directory                           a fresh writable scratch directory
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed.
#
# HOME is left as the engine sets it (read-only under both smoke scripts): tidesurf needs no
# writable home and no cache variable.

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
PIP_LOCK=/magic-lock/requirements.pip.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/.tmp"
mkdir -p "$TMPDIR"

# Python modules that must import (import names). Extend this list when a package is added.
LIBRARIES=(tidesurf pysam anndata numpy scipy polars tqdm Cython)
PYTHON_EXPECT=3.13
TIDESURF_EXPECT=0.4.0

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
    for t in python tidesurf bash ps micromamba; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ "${CONDA_PREFIX:-}" == /opt/conda ]] || { echo "CONDA_PREFIX is '${CONDA_PREFIX:-}', expected /opt/conda"; return 1; }
    [[ -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "CONDA_DEFAULT_ENV is set: conda activation leaked in"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    local v
    v="$(env -i /opt/conda/bin/python -c 'import sys, tidesurf, pysam; print("%d.%d.%d" % sys.version_info[:3])')" || return 1
    [[ "$v" == "$PYTHON_EXPECT".* ]] || { echo "Python is $v, expected $PYTHON_EXPECT.x"; return 1; }
    local tv; tv="$(tidesurf --version 2>&1 | tail -n 1)"
    [[ "$tv" == "tidesurf $TIDESURF_EXPECT" ]] || { echo "tidesurf --version: '$tv', expected tidesurf $TIDESURF_EXPECT"; return 1; }
    echo "NOTE: Python $v from an empty environment; $tv"
}

check_libraries_load() {
    python - "${LIBRARIES[@]}" <<'EOF'
import importlib
import importlib.metadata as md
import sys

libs = sys.argv[1:]
bad = []
for name in libs:
    try:
        importlib.import_module(name)
    except Exception as err:  # report every failure, not only the first
        print(f"{name}: {type(err).__name__}: {err}")
        bad.append(name)
print(f"loaded {len(libs) - len(bad)} of {len(libs)}")
if bad:
    print("failed:", " ".join(bad))
    sys.exit(1)
versions = ", ".join(f"{d} {md.version(d)}" for d in ("tidesurf", "pysam", "anndata", "numpy", "scipy", "polars"))
print(f"NOTE: python {sys.version.split()[0]}, {versions}")
EOF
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
    local home_w=no
    [[ -w "${HOME:-/nonexistent}" ]] && home_w=yes
    echo "NOTE: uid $uid, /opt read-only and world-readable (the PyPI files too); HOME ${HOME:-unset} writable: $home_w"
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
    echo "NOTE: $(wc -l <<<"$img") conda packages match"
}

# The distributions pip installed are exactly the pins of requirements.pip.lock.txt.
check_pip_lock_matches_image() {
    python - "$PIP_LOCK" <<'EOF'
import importlib.metadata as md
import re
import sys

want = {}
for line in open(sys.argv[1]):
    m = re.match(r"^([A-Za-z0-9_.-]+)==(\S+)\s", line)
    if m:
        want[re.sub(r"[-_.]+", "-", m.group(1)).lower()] = m.group(2)
have = {re.sub(r"[-_.]+", "-", d.metadata["Name"]).lower(): d.version
        for d in md.distributions() if (d.read_text("INSTALLER") or "").strip() == "pip"}
if not want:
    print("no pins in", sys.argv[1]); sys.exit(1)
if want != have:
    print("lock:", want); print("image:", have); sys.exit(1)
print("NOTE: pip installed exactly " + ", ".join(f"{k}=={v}" for k, v in sorted(have.items())))
EOF
}

check_pip_check() {
    local out
    out="$(PIP_NO_CACHE_DIR=1 python -m pip check --disable-pip-version-check 2>&1)" || { echo "$out"; return 1; }
    echo "NOTE: $out"
}

# Every entry point of every distribution pip installed loads (the rule for PyPI packages: a
# dependency the conda lock does not supply fails here).
check_pip_entry_points() {
    python - <<'EOF'
import importlib.metadata as md
import sys

loaded, bad = [], []
for d in md.distributions():
    if (d.read_text("INSTALLER") or "").strip() != "pip":
        continue
    for ep in d.entry_points:
        try:
            ep.load()
            loaded.append(f"{ep.name} = {ep.value}")
        except Exception as err:
            bad.append(f"{ep.name}: {type(err).__name__}: {err}")
if bad or not loaded:
    print("failed:", bad or "no entry point found"); sys.exit(1)
print("NOTE: loaded " + "; ".join(loaded))
EOF
}

check_thread_caps() {
    local v
    for v in OMP_NUM_THREADS OPENBLAS_NUM_THREADS MKL_NUM_THREADS; do
        [[ "${!v:-}" == 1 ]] || { echo "$v is '${!v:-}', expected 1"; return 1; }
    done
    echo "NOTE: thread variables 1"
}

check_user_site_blocked() {
    local home="$WORK/planted_home" site
    site="$home/.local/lib/python3.13/site-packages"
    mkdir -p "$site" || return 1
    printf 'MARK = "planted"\n' > "$site/magic_user_site_probe.py"
    [[ "${PYTHONNOUSERSITE:-}" == 1 ]] || { echo "PYTHONNOUSERSITE is '${PYTHONNOUSERSITE:-}', expected 1"; return 1; }
    if HOME="$home" python -c 'import magic_user_site_probe' 2>/dev/null; then
        echo "a module under $site is importable"; return 1
    fi
    HOME="$home" env -u PYTHONNOUSERSITE python -c 'import magic_user_site_probe' 2>/dev/null \
        || { echo "control failed: the planted module is not importable even without PYTHONNOUSERSITE"; return 1; }
    echo "NOTE: planted module ignored with PYTHONNOUSERSITE=1, found without it"
}

# The full GPL-3.0 text ships twice, unchanged: in tidesurf's dist-info (where the wheel's RECORD
# lists its hash) and as a copy under /opt/magic/LICENSES/. The text of "GNU GENERAL PUBLIC
# LICENSE, Version 3, 29 June 2007" as the FSF publishes it is 35,149 bytes with the sha256 below.
check_licence_text() {
    local dist=/opt/conda/lib/python3.13/site-packages/tidesurf-0.4.0.dist-info
    local copy=/opt/magic/LICENSES/tidesurf-0.4.0.GPL-3.0.txt
    local want=3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986 f
    for f in "$dist/licenses/LICENSE" "$copy"; do
        [[ -s "$f" ]] || { echo "missing: $f"; return 1; }
        [[ "$(wc -c <"$f")" -eq 35149 ]] || { echo "$f is $(wc -c <"$f") bytes, expected 35149"; return 1; }
        [[ "$(sha256sum "$f" | cut -d' ' -f1)" == "$want" ]] || { echo "$f differs from the GPL-3.0 text"; return 1; }
        [[ "$(sed -n 1p "$f" | tr -s ' ')" == " GNU GENERAL PUBLIC LICENSE" ]] || { echo "$f: unexpected first line"; return 1; }
        grep -q 'Version 3, 29 June 2007' "$f" || { echo "$f: no version line"; return 1; }
        grep -Eq '^ *END OF TERMS AND CONDITIONS *$' "$f" || { echo "$f: truncated (no END OF TERMS AND CONDITIONS)"; return 1; }
    done
    grep -q '^License-Expression: GPL-3.0-only$' "$dist/METADATA" || { echo "METADATA names another licence"; return 1; }
    python - "$dist" <<'EOF' || return 1
import base64
import hashlib
import sys

d = sys.argv[1]
digest = base64.urlsafe_b64encode(hashlib.sha256(open(f"{d}/licenses/LICENSE", "rb").read()).digest()).rstrip(b"=").decode()
entry = [line for line in open(f"{d}/RECORD") if line.startswith("tidesurf-0.4.0.dist-info/licenses/LICENSE,")]
if not entry or f"sha256={digest}," not in entry[0]:
    print("licence text does not match the wheel's RECORD:", entry)
    sys.exit(1)
EOF
    echo "NOTE: GPL-3.0 text (35,149 bytes, sha256 ${want:0:12}...) intact in dist-info and in $copy"
}

# tidesurf on the synthetic BAM of tests/synthetic_bam.py: per cell 6 spliced and 3 unspliced
# molecules, no ambiguous ones.
check_tidesurf_synthetic_bam() {
    local d="$WORK/tidesurf"
    mkdir -p "$d" && cd "$d" || return 1
    python "$TESTS/synthetic_bam.py" in >/dev/null || return 1
    tidesurf --orientation sense --no_filter_cells -o out --bam_path in/possorted_genome_bam.bam \
        -- in in/genes.gtf >tidesurf.out 2>&1 || { echo "tidesurf failed"; tail -n 15 tidesurf.out; return 1; }
    python - out <<'EOF'
import glob
import sys

import anndata as ad
import numpy as np

files = glob.glob(f"{sys.argv[1]}/*.h5ad")
if len(files) != 1:
    print("expected one .h5ad, found", files); sys.exit(1)
a = ad.read_h5ad(files[0])
per_cell = {k: np.asarray(a.layers[k].sum(axis=1)).ravel().tolist() for k in ("spliced", "unspliced", "ambiguous")}
print(a.shape, per_cell)
if a.shape != (3, 1) or per_cell != {"spliced": [6, 6, 6], "unspliced": [3, 3, 3], "ambiguous": [0, 0, 0]}:
    sys.exit(1)
print(f"NOTE: 3 cells x 1 gene; per cell spliced 6, unspliced 3, ambiguous 0 (as simulated)")
EOF
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-py-tidesurf (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check pip_lock_matches_image check_pip_lock_matches_image
run_check pip_check check_pip_check
run_check pip_entry_points check_pip_entry_points
run_check thread_caps check_thread_caps
run_check user_site_blocked check_user_site_blocked
run_check licence_text check_licence_text
run_check tidesurf_synthetic_bam check_tidesurf_synthetic_bam
exit "$failed"

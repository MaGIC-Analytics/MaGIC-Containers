#!/usr/bin/env bash
# In-container checks for magic-py-cellbender. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                          this tests/ directory, read-only
#   /magic-lock/environment.lock.txt      the image's lock file, read-only
#   current directory                     a fresh writable scratch directory
#   MAGIC_EXPECT_GPU=1                    the caller gave the container a GPU: check gpu runs
#                                         CellBender on CUDA and fails when no device is visible
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed.
#
# HOME is left as the engine sets it (read-only under both smoke scripts). The image sets no
# cache variable; the CellBender run sets what a caller must export (README.md, "What a caller
# exports").

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/.tmp"
mkdir -p "$TMPDIR"

# Python modules that must import (import names). Extend this list when a package is added.
LIBRARIES=(
    cellbender torch pyro anndata numpy scipy pandas tables h5py matplotlib
    nbconvert nbformat ipykernel jupyter_client psutil dill
)
PYTHON_EXPECT=3.13
CELLBENDER_EXPECT=0.4.0
TORCH_CUDA_EXPECT=12.9
# GPU architectures PyTorch must carry kernels for: A100 (sm_80), RTX 5080 (sm_120). L40S
# (compute capability 8.9) runs the sm_86 kernels.
ARCH_EXPECT="sm_80 sm_86 sm_120"

# Lock export command (identical in README.md, section "Lock export command").
lock_export() {
    micromamba env export -p /opt/conda --explicit --md5
}

# What a caller exports before running CellBender (README.md, "What a caller exports"):
# Matplotlib's config and cache folder, and the Jupyter and IPython folders of the report step
# (CellBender runs its report notebook through nbconvert, and Jupyter creates its config folder
# at start-up). With any of them unwritable the run still succeeds but writes no report.
caller_env() {
    export MPLCONFIGDIR="$1/.mpl"
    export JUPYTER_CONFIG_DIR="$1/.jupyter"
    export JUPYTER_DATA_DIR="$1/.jupyter/data"
    export JUPYTER_RUNTIME_DIR="$1/.jupyter/runtime"
    export IPYTHONDIR="$1/.ipython"
    mkdir -p "$MPLCONFIGDIR" "$JUPYTER_CONFIG_DIR" "$JUPYTER_DATA_DIR" "$JUPYTER_RUNTIME_DIR" "$IPYTHONDIR"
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
    for t in python cellbender bash ps micromamba; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ "${CONDA_PREFIX:-}" == /opt/conda ]] || { echo "CONDA_PREFIX is '${CONDA_PREFIX:-}', expected /opt/conda"; return 1; }
    [[ -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "CONDA_DEFAULT_ENV is set: conda activation leaked in"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    local v
    v="$(env -i /opt/conda/bin/python -c 'import sys, torch, cellbender; print("%d.%d.%d" % sys.version_info[:3])')" || return 1
    [[ "$v" == "$PYTHON_EXPECT".* ]] || { echo "Python is $v, expected $PYTHON_EXPECT.x"; return 1; }
    local cv; cv="$(cellbender --version 2>&1 | tail -n 1)"
    [[ "$cv" == "$CELLBENDER_EXPECT" ]] || { echo "cellbender --version: '$cv', expected $CELLBENDER_EXPECT"; return 1; }
    echo "NOTE: Python $v from an empty environment; cellbender $cv"
}

check_libraries_load() {
    python - "$TORCH_CUDA_EXPECT" "$ARCH_EXPECT" "${LIBRARIES[@]}" <<'EOF'
import importlib
import sys

torch_cuda_expect, arch_expect, libs = sys.argv[1], sys.argv[2].split(), sys.argv[3:]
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
import importlib.metadata as md
import anndata, numpy, torch
# The compiled architecture list, read without a device (torch.cuda.get_arch_list() returns
# the same list, but only when a device is visible).
arch = torch._C._cuda_getArchFlags().split()
print(f"NOTE: python {sys.version.split()[0]}, cellbender {md.version('cellbender')}, torch "
      f"{torch.__version__} (CUDA {torch.version.cuda}, cuDNN {torch.backends.cudnn.version()}), "
      f"pyro {md.version('pyro-ppl')}, anndata {anndata.__version__}, numpy {numpy.__version__}; "
      f"kernels for {' '.join(arch)}")
if torch.version.cuda != torch_cuda_expect:
    print(f"torch is built for CUDA {torch.version.cuda}, expected {torch_cuda_expect}")
    sys.exit(1)
missing = [a for a in arch_expect if a not in arch]
if missing:
    print("torch has no kernels for", " ".join(missing))
    sys.exit(1)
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
    echo "NOTE: uid $uid, /opt read-only and world-readable; HOME ${HOME:-unset} writable: $home_w"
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
    echo "NOTE: $(wc -l <<<"$img") packages match"
}

check_pip_check() {
    local out
    out="$(PIP_NO_CACHE_DIR=1 python -m pip check --disable-pip-version-check 2>&1)" || { echo "$out"; return 1; }
    local n
    n="$(python -c 'import importlib.metadata as m; print(sum(1 for d in m.distributions() if (d.read_text("INSTALLER") or "").strip() == "pip"))')"
    [[ "$n" == 0 ]] || { echo "$n distributions were installed by pip; this image has none"; return 1; }
    echo "NOTE: $out; no distribution installed by pip"
}

check_thread_caps() {
    local v
    for v in OMP_NUM_THREADS OPENBLAS_NUM_THREADS MKL_NUM_THREADS; do
        [[ "${!v:-}" == 1 ]] || { echo "$v is '${!v:-}', expected 1"; return 1; }
    done
    local n; n="$(python -c 'import torch; print(torch.get_num_threads())')" || return 1
    [[ "$n" == 1 ]] || { echo "torch uses $n threads, expected 1"; return 1; }
    echo "NOTE: thread variables 1, torch intra-op threads $n"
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
    # Control: without PYTHONNOUSERSITE the planted module is found, so the probe is real.
    HOME="$home" env -u PYTHONNOUSERSITE python -c 'import magic_user_site_probe' 2>/dev/null \
        || { echo "control failed: the planted module is not importable even without PYTHONNOUSERSITE"; return 1; }
    echo "NOTE: planted module ignored with PYTHONNOUSERSITE=1, found without it"
}

# CellBender on the synthetic matrix (tests/synthetic_raw_matrix.py: 200 cells, 2,800 empty
# droplets), 5 epochs. Passes when the run succeeds, the called cells are the simulated ones (at
# least 95 % of 200, no more than 10 % extra) and the report is written. <device> is cpu or cuda.
cellbender_run() { # cellbender_run <dir> <cpu|cuda>
    local dir="$1" device="$2" extra=()
    mkdir -p "$dir" && cd "$dir" || return 1
    caller_env "$dir"
    [[ "$device" == cuda ]] && extra=(--cuda)
    python "$TESTS/synthetic_raw_matrix.py" raw.h5ad >/dev/null || return 1
    local s rc; s=$(date +%s)
    cellbender remove-background --input raw.h5ad --output out.h5 --expected-cells 200 \
        --total-droplets-included 1200 --epochs 5 --cpu-threads 1 "${extra[@]}" >cellbender.out 2>&1
    rc=$?
    local secs=$(( $(date +%s) - s ))
    if [[ $rc -ne 0 ]]; then echo "cellbender exited $rc after ${secs}s"; tail -n 20 cellbender.out; return 1; fi
    [[ -s out_report.html ]] || { echo "no out_report.html"; return 1; }
    python - out_filtered.h5 "$secs" "$device" <<'EOF'
import sys

import h5py

with h5py.File(sys.argv[1]) as f:
    barcodes = [b.decode() for b in f["matrix/barcodes"][:]]
true_cells = {f"BC{i:05d}-1" for i in range(200)}
hit = len(true_cells.intersection(barcodes))
extra = len(barcodes) - hit
print(f"called {len(barcodes)} cells, {hit} of 200 simulated cells, {extra} others")
if hit < 190 or extra > 20:
    sys.exit(1)
print(f"NOTE: {sys.argv[3]}: {len(barcodes)} cells called ({hit} of 200 simulated) in {sys.argv[2]}s, report written")
EOF
}

check_cellbender_cpu() {
    ( cellbender_run "$WORK/cellbender_cpu" cpu )
}

check_gpu() {
    if [[ "${MAGIC_EXPECT_GPU:-0}" != 1 ]]; then
        python -c '
import torch
assert not torch.cuda.is_available(), "a CUDA device is visible although no GPU was requested"
print("NOTE: no GPU requested; torch.cuda.is_available() is False")'
        return
    fi
    local dev run
    dev="$(python "$TESTS/gpu_check.py")" || { echo "$dev"; return 1; }
    run="$( ( cellbender_run "$WORK/cellbender_cuda" cuda ) 2>&1)" || { echo "$run"; return 1; }
    echo "NOTE: $(grep -m1 '^NOTE: ' <<<"$dev" | cut -c7-); CellBender $(grep -m1 '^NOTE: ' <<<"$run" | cut -c7-)"
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-py-cellbender (engine: $ENGINE, uid $(id -u), cwd $WORK, GPU expected: ${MAGIC_EXPECT_GPU:-0})"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check pip_check check_pip_check
run_check thread_caps check_thread_caps
run_check user_site_blocked check_user_site_blocked
run_check cellbender_cpu check_cellbender_cpu
run_check gpu check_gpu
exit "$failed"

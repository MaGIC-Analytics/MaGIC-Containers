#!/usr/bin/env bash
# In-container checks for magic-py-gpu-base. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                          this tests/ directory, read-only
#   /magic-lock/environment.lock.txt      the image's lock file, read-only
#   current directory                     a fresh writable scratch directory
#   MAGIC_EXPECT_GPU=1                    the caller gave the container a GPU: check gpu fails
#                                         when no device is visible
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed.

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/tmp"
# A fresh writable HOME, as every caller of this image provides one (an interactive user's home
# directory, or the task directory of a pipeline step). CuPy creates its kernel cache directory
# (~/.cupy/kernel_cache, or CUPY_CACHE_DIR) when it is imported, and anndata imports cupy;
# check read_only_non_root covers an unwritable HOME.
export HOME="$WORK/home"
mkdir -p "$TMPDIR" "$HOME"

KERNEL=magic-py-gpu-base
KERNEL_DISPLAY="MaGIC Python GPU (magic-py-gpu-base)"
# Python modules that must import (import names). Extend this list when a package is added.
LIBRARIES=(
    cupy torch numpy pandas scipy anndata h5py matplotlib yaml
    ipykernel nbclient nbformat jupyter_client jupyter_core
)
PYTHON_EXPECT=3.13
TORCH_CUDA_EXPECT=12.9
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
    for t in python quarto bash ps micromamba jupyter; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ "${CONDA_PREFIX:-}" == /opt/conda ]] || { echo "CONDA_PREFIX is '${CONDA_PREFIX:-}', expected /opt/conda"; return 1; }
    [[ -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "CONDA_DEFAULT_ENV is set: conda activation leaked in"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    # Python from a completely empty environment, by absolute path. (cupy and anndata are left
    # out here: with no HOME they have no kernel cache directory, see read_only_non_root.)
    local v
    v="$(env -i /opt/conda/bin/python -c 'import sys, numpy, pandas, torch; print("%d.%d.%d" % sys.version_info[:3])')" || return 1
    echo "NOTE: Python $v from an empty environment"
    [[ "$v" == "$PYTHON_EXPECT".* ]] || { echo "Python is $v, expected $PYTHON_EXPECT.x"; return 1; }
}

check_libraries_load() {
    python - "$TORCH_CUDA_EXPECT" "${LIBRARIES[@]}" <<'EOF'
import importlib
import sys

torch_cuda_expect, libs = sys.argv[1], sys.argv[2:]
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
import anndata, cupy, numpy, torch
print(f"NOTE: python {sys.version.split()[0]}, cupy {cupy.__version__}, torch {torch.__version__} "
      f"(CUDA {torch.version.cuda}), anndata {anndata.__version__}, numpy {numpy.__version__}")
if torch.version.cuda != torch_cuda_expect:
    print(f"torch is built for CUDA {torch.version.cuda}, expected {torch_cuda_expect}")
    sys.exit(1)
rt = cupy.cuda.runtime.runtimeGetVersion()
if f"{rt // 1000}.{rt % 1000 // 10}" != torch_cuda_expect:
    print(f"CuPy loads CUDA runtime {rt}, expected {torch_cuda_expect}")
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
    # With an unwritable HOME and no XDG directories: every library imports and Matplotlib
    # draws (it falls back to a temporary cache directory under TMPDIR), and the fontconfig
    # cache built into the image is used without a write. CuPy creates its kernel cache
    # directory when it is imported (anndata imports cupy when it is installed), so a caller
    # without a writable HOME points CUPY_CACHE_DIR at a writable directory.
    local out
    out="$(env -u XDG_CACHE_HOME -u XDG_CONFIG_HOME -u MPLCONFIGDIR HOME=/opt/conda \
           CUPY_CACHE_DIR="$WORK/cupy_cache" python - "$WORK/ro_home.png" "${LIBRARIES[@]}" <<'EOF' 2>&1
import importlib
import sys
for name in sys.argv[2:]:
    importlib.import_module(name)
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
fig, ax = plt.subplots()
ax.plot([0, 1], [0, 1])
fig.savefig(sys.argv[1])
print(f"{len(sys.argv) - 2} libraries import and Matplotlib draws with HOME=/opt/conda")
EOF
)" || { echo "$out"; return 1; }
    echo "$out" | tail -n 1
    [[ -s "$WORK/ro_home.png" ]] || { echo "no figure written with an unwritable HOME"; return 1; }
    if grep -q 'Fontconfig error' <<<"$out"; then echo "fontconfig needs a writable cache: $out"; return 1; fi
    local plain=yes
    HOME=/opt/conda python -c 'import cupy' >/dev/null 2>&1 || plain=no
    echo "NOTE: unwritable HOME: all libraries load with CUPY_CACHE_DIR set; import cupy without it: $plain"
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

check_thread_caps() {
    local v
    for v in OMP_NUM_THREADS OPENBLAS_NUM_THREADS MKL_NUM_THREADS; do
        [[ "${!v:-}" == 1 ]] || { echo "$v is '${!v:-}', expected 1"; return 1; }
    done
    python - <<'EOF'
import ctypes
import re
import sys

import numpy  # loads the BLAS behind numpy (libcblas -> MKL or OpenBLAS)

libs = sorted({line.split()[-1] for line in open("/proc/self/maps")
               if re.search(r"/lib(mkl_rt|openblas)[^/]*\.so", line)})
threads = None
for path in libs:
    lib = ctypes.CDLL(path)
    if "mkl_rt" in path:
        threads, blas = lib.MKL_Get_Max_Threads(), f"MKL ({path})"
    else:
        threads, blas = lib.openblas_get_num_threads(), f"OpenBLAS ({path})"
    break
if threads is None:
    print("no MKL or OpenBLAS library is loaded by numpy:", libs)
    sys.exit(1)
import torch
print(f"NOTE: numpy BLAS {blas} reports {threads} thread(s); torch intra-op threads {torch.get_num_threads()}")
if threads != 1 or torch.get_num_threads() != 1:
    sys.exit(1)
EOF
}

check_user_site_blocked() {
    local site="$HOME/.local/lib/python3.13/site-packages"
    mkdir -p "$site" || return 1
    printf 'MARK = "planted"\n' > "$site/magic_user_site_probe.py"
    [[ "${PYTHONNOUSERSITE:-}" == 1 ]] || { echo "PYTHONNOUSERSITE is '${PYTHONNOUSERSITE:-}', expected 1"; return 1; }
    if python -c 'import magic_user_site_probe' 2>/dev/null; then
        echo "a module under $site is importable"; return 1
    fi
    python -c 'import site, sys; sys.exit(0 if site.ENABLE_USER_SITE is False else 1)' \
        || { echo "site.ENABLE_USER_SITE is not False"; return 1; }
    # Control: without PYTHONNOUSERSITE the planted module is found, so the probe is real.
    env -u PYTHONNOUSERSITE python -c 'import magic_user_site_probe' 2>/dev/null \
        || { echo "control failed: the planted module is not importable even without PYTHONNOUSERSITE"; return 1; }
    echo "NOTE: planted module ignored with PYTHONNOUSERSITE=1, found without it"
}

check_kernelspec_registered() {
    jupyter kernelspec list --json >"$WORK/kernelspecs.json" || { echo "jupyter kernelspec list failed"; return 1; }
    python - "$KERNEL" "$KERNEL_DISPLAY" "$WORK/kernelspecs.json" <<'EOF'
import json
import sys

name, display = sys.argv[1], sys.argv[2]
with open(sys.argv[3]) as fh:
    specs = json.load(fh)["kernelspecs"]
print("kernelspecs:", ", ".join(sorted(specs)))
if name not in specs:
    sys.exit(1)
entry = specs[name]
spec = entry["spec"]
ok = True
if entry["resource_dir"] != f"/opt/conda/share/jupyter/kernels/{name}":
    print("resource_dir:", entry["resource_dir"]); ok = False
if spec["display_name"] != display:
    print("display_name:", spec["display_name"]); ok = False
if spec["language"] != "python" or spec["argv"][0] != "/opt/conda/bin/python":
    print("language/argv:", spec["language"], spec["argv"]); ok = False
if ok:
    print(f"NOTE: {name} in {entry['resource_dir']} ({spec['display_name']})")
sys.exit(0 if ok else 1)
EOF
}

check_kernel_executes() {
    python - "$KERNEL" <<'EOF'
import sys

from jupyter_client.manager import start_new_kernel

results = []


def keep_result(msg):
    if msg["msg_type"] == "execute_result":
        results.append(msg["content"]["data"]["text/plain"])


km, kc = start_new_kernel(kernel_name=sys.argv[1], startup_timeout=120)
try:
    reply = kc.execute_interactive("1 + 1", timeout=60, output_hook=keep_result)
    status = reply["content"]["status"]
    result = results[0] if results else None
    print(f"kernel {km.kernel_name}: status {status}, result {result!r}")
    if status != "ok" or result != "2":
        sys.exit(1)
    print(f"NOTE: kernel {km.kernel_name} executed 1 + 1 = {result}")
finally:
    kc.stop_channels()
    km.shutdown_kernel(now=True)
EOF
}

check_anndata_roundtrip() {
    python - "$WORK/roundtrip.h5ad" <<'EOF'
import sys

import anndata
import numpy as np
import pandas as pd

path = sys.argv[1]
rng = np.random.default_rng(42)
obs = pd.DataFrame({"group": pd.Categorical(["a", "b", "a", "c", "b"]),
                    "depth": rng.integers(100, 1000, 5)},
                   index=[f"PRJ042_S01_cell{i}" for i in range(5)])
var = pd.DataFrame({"symbol": [f"GENE{i}" for i in range(4)]}, index=[f"g{i}" for i in range(4)])
ad = anndata.AnnData(X=rng.random((5, 4), dtype=np.float32), obs=obs, var=var)
ad.layers["counts"] = rng.integers(0, 50, (5, 4)).astype(np.int32)
ad.obsm["X_pca"] = rng.random((5, 2))
ad.uns["probe"] = {"answer": 42}
ad.write_h5ad(path)
back = anndata.read_h5ad(path)
checks = {
    "X": np.array_equal(back.X, ad.X) and back.X.dtype == ad.X.dtype,
    "obs": back.obs.equals(ad.obs),
    "var": back.var.equals(ad.var),
    "layers": np.array_equal(back.layers["counts"], ad.layers["counts"]),
    "obsm": np.array_equal(back.obsm["X_pca"], ad.obsm["X_pca"]),
    "uns": int(back.uns["probe"]["answer"]) == 42,
}
bad = [k for k, v in checks.items() if not v]
if bad:
    print("differs after the round trip:", ", ".join(bad))
    sys.exit(1)
print(f"NOTE: {back.n_obs} x {back.n_vars} AnnData with layers, obsm and uns read back equal")
EOF
}

# Render as a pipeline step does: the Quarto guardrail environment (HOME, a hidden TMPDIR and
# the three XDG directories inside the working directory), a minimal project file, then
# `quarto render <doc>.qmd`.
render_doc() { # render_doc <qmd in tests/> <directory>; leaves render.log and the html there
    local qmd="$1" dir="$2"
    mkdir -p "$dir" && cd "$dir" || return 1
    export HOME="$PWD"
    export TMPDIR="$PWD/.tmp"
    export XDG_CACHE_HOME="$PWD/.cache"
    export XDG_DATA_HOME="$PWD/.local/share"
    export XDG_RUNTIME_DIR="$PWD/.run"
    mkdir -p "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_RUNTIME_DIR"
    cp -L "$TESTS/$qmd" report.qmd
    printf 'project:\n  type: default\n' > _quarto.yml
    quarto render report.qmd >render.log 2>&1
}

check_quarto_render_python() {
    local d="$WORK/render_python" rc h htmls bad=0 p
    ( render_doc smoke.qmd "$d" ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    htmls="$(find "$d" -maxdepth 1 -name '*.html' | wc -l)"
    [[ "$htmls" -eq 1 && -s "$d/report.html" ]] || { echo "expected exactly one HTML file (report.html), found $htmls"; return 1; }
    [[ ! -e "$d/report_files" ]] || { echo "report_files/ directory was created"; return 1; }
    h="$d/report.html"
    for p in "MaGIC Python GPU smoke test" "MAGIC-PY-EXECUTABLE: /opt/conda/bin/python" "MAGIC-PY-SUM: 45" \
             "MAGIC-FIGURE-CAPTION" "data:image/png;base64,"; do
        grep -qF -- "$p" "$h" || { echo "missing in HTML: $p"; bad=1; }
    done
    grep -qE "Starting $KERNEL kernel" "$d/render.log" || { echo "render.log does not show the $KERNEL kernel starting"; bad=1; }
    if grep -qF 'report_files/' "$h"; then echo "HTML references report_files/"; bad=1; fi
    if grep -qE '<(script|link|img)[^>]*(src|href)="(https?:)?//' "$h"; then
        echo "remote resource:"; grep -oE '<(script|link|img)[^>]*(src|href)="(https?:)?//[^"]*"' "$h" | head -n 3; bad=1
    fi
    if grep -qE 'Matplotlib created a temporary|Fontconfig error|is not a writable directory' "$d/render.log"; then
        echo "cache warning in render.log:"; grep -E 'Matplotlib created a temporary|Fontconfig error|is not a writable directory' "$d/render.log" | head -n 3; bad=1
    fi
    # No kernel started for this render may outlive it (its connection file lives under the
    # render directory; other processes on a shared host are not considered).
    local procs; procs="$(ps -eo args)"
    if grep -F -- "$d/" <<<"$procs" | grep ipykernel_launcher >/dev/null; then
        echo "a kernel process is still running after the render"; bad=1
    fi
    grep -oE 'MAGIC-PY-VERSIONS:[^<]*' "$h" | head -n 1
    [[ $bad -eq 0 ]] && echo "NOTE: report.html $(wc -c <"$h") bytes, self-contained, figure embedded, kernel $KERNEL"
    return "$bad"
}

check_gpu() {
    python "$TESTS/gpu_check.py"
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-py-gpu-base (engine: $ENGINE, uid $(id -u), cwd $WORK, GPU expected: ${MAGIC_EXPECT_GPU:-0})"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check quarto_version check_quarto_version
run_check thread_caps check_thread_caps
run_check user_site_blocked check_user_site_blocked
run_check kernelspec_registered check_kernelspec_registered
run_check kernel_executes check_kernel_executes
run_check anndata_roundtrip check_anndata_roundtrip
run_check quarto_render_python check_quarto_render_python
run_check gpu check_gpu
exit "$failed"

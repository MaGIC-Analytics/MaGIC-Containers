#!/usr/bin/env bash
# In-container checks for magic-py-sc-downstream. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks. The checks of
# the base image's tier contract (magic-py-gpu-base) are carried over and run against this
# image, under this image's kernel name.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                                this tests/ directory, read-only
#   /magic-lock/environment.lock.txt            the image's conda lock file, read-only
#   /magic-lock/requirements.pip.lock.txt       the image's PyPI lock file, read-only
#   current directory                           a fresh writable scratch directory
#   MAGIC_EXPECT_GPU=1                          the caller gave the container a GPU: check gpu
#                                               runs the GPU work and fails when no device is
#                                               visible, and check no_driver_library is skipped
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed.

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
PIP_LOCK=/magic-lock/requirements.pip.lock.txt
DATA=/opt/magic/data
WORK="$PWD"
export TMPDIR="$WORK/tmp"
# A fresh writable HOME, as every caller of this image provides one (an interactive user's home
# directory, or the task directory of a pipeline step); check caller_cache_variables covers an
# unwritable HOME.
export HOME="$WORK/home"
# The cache folders a caller exports (README.md, "What a caller exports"); the image sets none.
# CELLTYPIST_FOLDER has no effect here (no CellTypist in this image); it is exported because a
# pipeline step exports the same four for every Python tier.
export NUMBA_CACHE_DIR="$WORK/cache/numba"
export CELLTYPIST_FOLDER="$WORK/cache/celltypist"
export MPLCONFIGDIR="$WORK/cache/matplotlib"
export CUPY_CACHE_DIR="$WORK/cache/cupy"
mkdir -p "$TMPDIR" "$HOME" "$NUMBA_CACHE_DIR" "$CELLTYPIST_FOLDER" "$MPLCONFIGDIR" "$CUPY_CACHE_DIR"

IMAGE=magic-py-sc-downstream
KERNEL=magic-py-sc-downstream
KERNEL_DISPLAY="MaGIC Python scRNA-seq downstream (magic-py-sc-downstream)"
INHERITED_KERNEL=magic-py-gpu-base
# Python modules that must import with no GPU (import names). Extend this list when a package is
# added.
LIBRARIES=(
    cupy torch numpy pandas scipy anndata h5py matplotlib yaml
    ipykernel nbclient nbformat jupyter_client jupyter_core
    scanpy mudata decoupler liana scvelo cellrank pygpcca infercnvpy scirpy dandelion
    airr changeo presto packcircles pyllist distance pybiomart
    plotly itables seaborn plotnine marsilea logomaker awkward numba leidenalg igraph
    Levenshtein Bio sklearn
)
PYTHON_EXPECT=3.13
TORCH_CUDA_EXPECT=12.9
QUARTO_EXPECT=1.11.9
SCANPY_EXPECT=1.12.5
ANNDATA_EXPECT=0.14.0
# GPU architectures PyTorch must carry kernels for: A100 (sm_80), RTX 5080 (sm_120). L40S
# (compute capability 8.9) runs the sm_86 kernels.
ARCH_EXPECT="sm_80 sm_86 sm_120"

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
# Checks of the base tier contract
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
    local v
    v="$(env -i /opt/conda/bin/python -c 'import sys, numpy, pandas, torch; print("%d.%d.%d" % sys.version_info[:3])')" || return 1
    echo "NOTE: Python $v from an empty environment"
    [[ "$v" == "$PYTHON_EXPECT".* ]] || { echo "Python is $v, expected $PYTHON_EXPECT.x"; return 1; }
}

# Every library imports, with no network attempt during the imports (audit hook on socket and
# urllib events), and the versions are printed.
check_libraries_load() {
    python - "$TORCH_CUDA_EXPECT" "$ARCH_EXPECT" "$SCANPY_EXPECT" "$ANNDATA_EXPECT" "${LIBRARIES[@]}" <<'EOF'
import importlib
import importlib.util
import sys

net = []

def is_network(ev, args):
    """A name lookup, a URL request, or a connection to an address that is not loopback."""
    if ev.startswith(("urllib.", "socket.getaddrinfo", "socket.gethostbyname", "socket.gethostbyaddr")):
        return True
    if ev in ("socket.connect", "socket.sendto"):
        addr = args[1] if len(args) > 1 else None
        host = addr[0] if isinstance(addr, tuple) and addr else addr
        return not (isinstance(host, str) and (host in ("::1", "localhost") or host.startswith("127.")
                                               or host.startswith("/")))
    return False

sys.addaudithook(lambda ev, args: net.append((ev, args)) if is_network(ev, args) else None)
torch_cuda_expect, arch_expect, scanpy_expect, anndata_expect = sys.argv[1:5]
libs = sys.argv[5:]
bad = []
for name in libs:
    try:
        importlib.import_module(name)
    except Exception as err:  # report every failure, not only the first
        print(f"{name}: {type(err).__name__}: {err}")
        bad.append(name)
print(f"loaded {len(libs) - len(bad)} of {len(libs)}")
if bad:
    print("failed:", " ".join(bad)); sys.exit(1)
if net:
    print("network attempts during the imports:", net[:5]); sys.exit(1)
import importlib.metadata as md
import anndata, cupy, numpy, pandas, scanpy, torch
v = {d: md.version(d) for d in ["decoupler", "liana", "scvelo", "cellrank", "infercnvpy", "scirpy",
                                "sc-dandelion", "airr", "changeo", "presto", "mudata", "plotly",
                                "itables", "seaborn", "numba", "scikit-learn"]}
arch = torch._C._cuda_getArchFlags().split()
print(f"NOTE: python {sys.version.split()[0]}, numpy {numpy.__version__}, pandas {pandas.__version__}, "
      f"anndata {anndata.__version__}, scanpy {scanpy.__version__}, torch {torch.__version__} "
      f"(CUDA {torch.version.cuda}; kernels {' '.join(arch)}), cupy {cupy.__version__}, "
      + ", ".join(f"{k} {x}" for k, x in v.items()) + f"; {len(libs)} libraries, 0 network attempts")
if torch.version.cuda != torch_cuda_expect:
    print(f"torch is built for CUDA {torch.version.cuda}, expected {torch_cuda_expect}"); sys.exit(1)
rt = cupy.cuda.runtime.runtimeGetVersion()
if f"{rt // 1000}.{rt % 1000 // 10}" != torch_cuda_expect:
    print(f"CuPy loads CUDA runtime {rt}, expected {torch_cuda_expect}"); sys.exit(1)
missing = [a for a in arch_expect.split() if a not in arch]
if missing:
    print("torch has no kernels for", " ".join(missing)); sys.exit(1)
if scanpy.__version__ != scanpy_expect or anndata.__version__ != anndata_expect:
    print(f"scanpy {scanpy.__version__} / anndata {anndata.__version__}, expected {scanpy_expect} / {anndata_expect}")
    sys.exit(1)
for absent in ("cudf", "cuml", "rmm", "rapids_singlecell", "celltypist"):
    if importlib.util.find_spec(absent) is not None:
        print(f"{absent} is installed in this image"); sys.exit(1)
EOF
}

check_read_only_non_root() {
    local uid; uid="$(id -u)"
    [[ "$uid" != 0 ]] || { echo "running as root"; return 1; }
    if touch /opt/magic-write-probe 2>/dev/null || mkdir /opt/conda/magic-write-probe 2>/dev/null \
       || touch "$DATA/magic-write-probe" 2>/dev/null; then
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
    echo "NOTE: uid $uid; /opt (environment, Quarto, bundled data) not writable, world-readable"
}

# With HOME unwritable and no XDG folders, every library imports, Matplotlib draws and scanpy runs
# PCA and neighbours (numba compiles and caches), when the caller exports only the cache folders.
# Without them, the NOTE shows which imports fail.
check_caller_cache_variables() {
    local out d="$WORK/ro_home"
    mkdir -p "$d"
    out="$(env -u XDG_CACHE_HOME -u XDG_CONFIG_HOME HOME=/opt/conda \
           NUMBA_CACHE_DIR="$d/numba" CELLTYPIST_FOLDER="$d/celltypist" MPLCONFIGDIR="$d/mpl" \
           CUPY_CACHE_DIR="$d/cupy" python - "$d/ro_home.png" "${LIBRARIES[@]}" <<'EOF' 2>&1
import importlib
import sys
for name in sys.argv[2:]:
    importlib.import_module(name)
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import scanpy as sc
import anndata
fig, ax = plt.subplots()
ax.plot([0, 1], [0, 1])
fig.savefig(sys.argv[1])
rng = np.random.default_rng(42)
ad = anndata.AnnData(rng.poisson(1.0, (300, 60)).astype(np.float32))
sc.pp.normalize_total(ad)
sc.pp.log1p(ad)
sc.pp.pca(ad, n_comps=10, random_state=42)
sc.pp.neighbors(ad, random_state=42)
sc.tl.leiden(ad, random_state=42, flavor="igraph", n_iterations=2)
print(f"{len(sys.argv) - 2} libraries import, Matplotlib draws, scanpy PCA/neighbours/leiden "
      f"run with HOME=/opt/conda ({ad.obs['leiden'].nunique()} clusters)")
EOF
)" || { echo "$out"; return 1; }
    [[ -s "$d/ro_home.png" ]] || { echo "no figure written with an unwritable HOME"; return 1; }
    if grep -q 'Fontconfig error' <<<"$out"; then echo "fontconfig needs a writable cache: $out"; return 1; fi
    [[ -n "$(find "$d/numba" -type f 2>/dev/null | head -n 1)" ]] || { echo "nothing written to NUMBA_CACHE_DIR"; return 1; }
    local without=() m
    for m in scanpy decoupler cupy; do
        env -u XDG_CACHE_HOME -u XDG_CONFIG_HOME -u NUMBA_CACHE_DIR -u CELLTYPIST_FOLDER -u MPLCONFIGDIR -u CUPY_CACHE_DIR \
            HOME=/opt/conda python -c "import $m" >/dev/null 2>&1 || without+=("$m")
    done
    echo "NOTE: $(tail -n 1 <<<"$out"); without the four variables these imports fail: ${without[*]:-none}"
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

# The base's package lines, as the build found them in the base image, are the first block of
# environment.lock.txt and are all installed unchanged (URL and md5).
check_base_lines_unchanged() {
    local base="/opt/magic/base-environment.lock.txt" n head img missing
    [[ -s "$base" ]] || { echo "$base missing"; return 1; }
    n="$(grep -vc '^[#@]' "$base")"
    head="$(grep -v '^[#@]' "$LOCK" | sed -n "1,${n}p" | sort)"
    [[ "$(grep -v '^[#@]' "$base" | sort)" == "$head" ]] || { echo "the first $n lines of the lock differ from the base's lines"; return 1; }
    img="$(lock_export | grep -v '^[#@]' | sort)"
    missing="$(comm -23 <(grep -v '^[#@]' "$base" | sort) <(printf '%s\n' "$img"))"
    [[ -z "$missing" ]] || { echo "base lines not installed unchanged: $missing" | head -n 5; return 1; }
    echo "NOTE: $n base package lines (md5 of the list $(md5sum <"$base" | cut -c1-12)) installed unchanged; $(( $(wc -l <<<"$img") - n )) lines added"
}

check_quarto_version() {
    local v1 v2
    v1="$(env -i /opt/quarto/bin/quarto --version 2>&1)" || { echo "quarto failed with an empty environment: $v1"; return 1; }
    v2="$(quarto --version 2>&1)" || { echo "quarto on PATH failed: $v2"; return 1; }
    echo "empty environment: $v1; on PATH ($(command -v quarto)): $v2"
    [[ "$v1" == "$QUARTO_EXPECT" && "$v2" == "$QUARTO_EXPECT" ]] && echo "NOTE: Quarto $v1"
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
    env -u PYTHONNOUSERSITE python -c 'import magic_user_site_probe' 2>/dev/null \
        || { echo "control failed: the planted module is not importable even without PYTHONNOUSERSITE"; return 1; }
    echo "NOTE: planted module ignored with PYTHONNOUSERSITE=1, found without it"
}

check_kernelspec_registered() {
    jupyter kernelspec list --json >"$WORK/kernelspecs.json" || { echo "jupyter kernelspec list failed"; return 1; }
    python - "$KERNEL" "$KERNEL_DISPLAY" "$INHERITED_KERNEL" "$WORK/kernelspecs.json" <<'EOF'
import json
import os
import sys

name, display, inherited = sys.argv[1:4]
with open(sys.argv[4]) as fh:
    specs = json.load(fh)["kernelspecs"]
print("kernelspecs:", ", ".join(sorted(specs)))
if name not in specs:
    sys.exit(1)
ok = True
if inherited in specs or os.path.exists(f"/opt/conda/share/jupyter/kernels/{inherited}"):
    print(f"the inherited kernelspec {inherited} is still registered"); ok = False
entry = specs[name]
spec = entry["spec"]
if entry["resource_dir"] != f"/opt/conda/share/jupyter/kernels/{name}":
    print("resource_dir:", entry["resource_dir"]); ok = False
if spec["display_name"] != display:
    print("display_name:", spec["display_name"]); ok = False
if spec["language"] != "python" or spec["argv"][0] != "/opt/conda/bin/python":
    print("language/argv:", spec["language"], spec["argv"]); ok = False
if ok:
    print(f"NOTE: {name} in {entry['resource_dir']} ({spec['display_name']}); {inherited} removed; "
          f"registered: {', '.join(sorted(specs))}")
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
    reply = kc.execute_interactive("import scanpy, sys; sys.executable", timeout=120, output_hook=keep_result)
    status = reply["content"]["status"]
    result = results[0] if results else None
    print(f"kernel {km.kernel_name}: status {status}, result {result!r}")
    if status != "ok" or result != "'/opt/conda/bin/python'":
        sys.exit(1)
    print(f"NOTE: kernel {km.kernel_name} imported scanpy and runs {result}")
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
                    "depth": rng.integers(100, 1000, 5),
                    "label": pd.array(["x", None, "y", "z", "x"], dtype="string"),
                    "flag": pd.array([True, False, None, True, False], dtype="boolean")},
                   index=[f"PRJ042_S01_cell{i}" for i in range(5)])
var = pd.DataFrame({"symbol": [f"GENE{i}" for i in range(4)]}, index=[f"g{i}" for i in range(4)])
ad = anndata.AnnData(X=rng.random((5, 4), dtype=np.float32), obs=obs, var=var)
ad.layers["raw_counts"] = rng.integers(0, 50, (5, 4)).astype(np.int32)
ad.obsm["X_pca"] = rng.random((5, 2))
ad.uns["probe"] = {"answer": 42}
ad.write_h5ad(path)
back = anndata.read_h5ad(path)
def same_values(a, b):
    try:
        pd.testing.assert_frame_equal(a, b, check_dtype=False, check_categorical=False)
        return True
    except AssertionError as err:
        print(err)
        return False


checks = {
    "X": np.array_equal(back.X, ad.X) and back.X.dtype == ad.X.dtype,
    "obs": same_values(back.obs, ad.obs) and str(back.obs["flag"].dtype) == "boolean",
    "var": back.var.equals(ad.var),
    "layers": np.array_equal(back.layers["raw_counts"], ad.layers["raw_counts"]),
    "obsm": np.array_equal(back.obsm["X_pca"], ad.obsm["X_pca"]),
    "uns": int(back.uns["probe"]["answer"]) == 42,
}
bad = [k for k, v in checks.items() if not v]
if bad:
    print("differs after the round trip:", ", ".join(bad))
    sys.exit(1)
print(f"NOTE: anndata {anndata.__version__}: {back.n_obs} x {back.n_vars} with nullable strings and "
      f"Booleans, categoricals, layers, obsm and uns read back with equal values (dtypes: "
      + ", ".join(f"{c} {back.obs[c].dtype}" for c in ("label", "flag")) + ")")
EOF
}

# Render as a pipeline step does: HOME, a hidden TMPDIR and the three XDG folders inside the
# working directory, the four cache folders, a minimal project file, `quarto render <doc>.qmd`.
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

# Remote <script src>, <link href> and CSS url()/@import references in a page (one per line).
remote_refs() {
    python - "$1" <<'EOF'
import re
import sys

html = open(sys.argv[1], encoding="utf-8").read()
refs = re.findall(r'<script\b[^>]*\bsrc="((?:https?:)?//[^"]+)"', html)
refs += [h for tag in re.findall(r"<link\b[^>]*>", html)
         for h in re.findall(r'\bhref="((?:https?:)?//[^"]+)"', tag)]
refs += re.findall(r"@import\s+(?:url\()?['\"]?((?:https?:)?//[^'\")\s;]+)", html)
for r in refs:
    print(r)
EOF
}

# The library bundles a page must embed: plotly.js (inline, by its version banner) and the
# itables DataTables bundle (a 200-character piece from the middle of the installed dt_bundle.js).
embedded_libraries() { # embedded_libraries <html>
    python - "$1" <<'EOF'
import sys

import itables.options
import plotly

html = open(sys.argv[1], encoding="utf-8").read()
from base64 import b64encode
src = b64encode(open(itables.options.dt_bundle, "rb").read()).decode("ascii")
mid = len(src) // 2
piece = src[mid:mid + 200]  # offline mode embeds the bundle base64-encoded
from plotly.offline import get_plotlyjs_version
banner = f"plotly.js v{get_plotlyjs_version()}"
ok = True
if banner not in html:
    print(f"plotly.js is not inline ({banner} not found)"); ok = False
if piece not in html:
    print("the itables DataTables bundle is not embedded"); ok = False
if ok:
    print(f"{banner} inline; itables {itables.__version__} DataTables bundle embedded")
sys.exit(0 if ok else 1)
EOF
}

common_render_asserts() { # common_render_asserts <dir>
    local d="$1" h="$1/report.html" bad=0 p
    htmls="$(find "$d" -maxdepth 1 -name '*.html' | wc -l)"
    [[ "$htmls" -eq 1 && -s "$h" ]] || { echo "expected exactly one HTML file (report.html), found $htmls"; return 1; }
    [[ ! -e "$d/report_files" ]] || { echo "report_files/ directory was created"; bad=1; }
    for p in "MAGIC-PY-EXECUTABLE: /opt/conda/bin/python" "MAGIC-PLOTLY-TITLE" "MAGIC-ITABLES-CELL"; do
        grep -qF -- "$p" "$h" || { echo "missing in HTML: $p"; bad=1; }
    done
    grep -qE "Starting $KERNEL kernel" "$d/render.log" || { echo "render.log does not show the $KERNEL kernel starting"; bad=1; }
    if grep -qE 'Matplotlib created a temporary|Fontconfig error|is not a writable directory' "$d/render.log"; then
        echo "cache warning in render.log"; bad=1
    fi
    local procs; procs="$(ps -eo args)"
    if grep -F -- "$d/" <<<"$procs" | grep ipykernel_launcher >/dev/null; then
        echo "a kernel process is still running after the render"; bad=1
    fi
    return "$bad"
}

# The page a notebook can publish as it is: plotly figure and itables table written into the
# page as raw HTML (plotly.js inline, the DataTables bundle from itables' offline mode), so that
# it names no remote script or style sheet.
check_quarto_render_offline() {
    local d="$WORK/render_offline" rc h refs emb
    ( render_doc smoke.qmd "$d" ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    common_render_asserts "$d" || return 1
    h="$d/report.html"
    refs="$(remote_refs "$h")" || return 1
    [[ -z "$refs" ]] || { echo "remote script or style sheet named in the page:"; echo "$refs"; return 1; }
    emb="$(embedded_libraries "$h")" || { echo "$emb"; return 1; }
    echo "NOTE: report.html $(wc -c <"$h") bytes, no remote script or style sheet; $emb; kernel $KERNEL; $(grep -oE 'MAGIC-PY-VERSIONS:[^<]*' "$h" | head -n 1 | cut -c20-)"
}

# The page as a stage notebook renders it (fig.show() with plotly-connected: false, itables in
# offline mode): libraries inline; the only remote references are the RequireJS and jQuery tags
# Quarto adds for any HTML output and the MathJax tag of plotly's notebook renderer, which the
# report assembly replaces or drops. Any other remote reference fails.
check_quarto_render_stage_style() {
    local d="$WORK/render_stage" rc h refs other emb
    ( render_doc smoke_stage.qmd "$d" ); rc=$?
    if [[ $rc -ne 0 ]]; then echo "quarto render exited $rc"; tail -n 20 "$d/render.log"; return 1; fi
    common_render_asserts "$d" || return 1
    h="$d/report.html"
    refs="$(remote_refs "$h")" || return 1
    other="$(grep -vE '^https://cdn\.jsdelivr\.net/npm/(requirejs@[0-9.]+/require\.min\.js|jquery@[0-9.]+/dist/jquery\.min\.js)$|^https://cdnjs\.cloudflare\.com/ajax/libs/mathjax/[0-9.]+/es5/tex-svg\.min\.js$' <<<"$refs")"
    [[ -z "$other" ]] || { echo "unexpected remote reference:"; echo "$other"; return 1; }
    emb="$(embedded_libraries "$h")" || { echo "$emb"; return 1; }
    echo "NOTE: $emb; remote tags left for the report assembly: $(sed -E 's#.*/(requirejs|jquery|mathjax)[@/].*#\1#' <<<"$refs" | sort -u | tr '\n' ' ')"
}

# ---------------------------------------------------------------------------------------------
# Checks of this image
# ---------------------------------------------------------------------------------------------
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
    [[ "$out" == "No broken requirements found." ]] || { echo "$out"; return 1; }
    echo "NOTE: $out"
}

# Every entry point and every top-level module of every distribution pip installed loads (a
# dependency the conda lock does not supply fails here).
check_pip_entry_points() {
    python - <<'EOF'
import importlib
import importlib.metadata as md
import sys

loaded, modules, bad = [], set(), []
for d in md.distributions():
    if (d.read_text("INSTALLER") or "").strip() != "pip":
        continue
    for ep in d.entry_points:
        try:
            ep.load()
            loaded.append(f"{ep.name} = {ep.value}")
        except Exception as err:
            bad.append(f"{ep.name}: {type(err).__name__}: {err}")
    for f in d.files or []:
        top = f.parts[0]
        if top.endswith((".dist-info", ".data")) or top in ("..", "bin") or top.startswith("__"):
            continue
        name = top[:-3] if top.endswith(".py") else top
        if len(f.parts) == 1 and not top.endswith(".py"):
            continue
        modules.add(name)
for name in sorted(modules):
    try:
        importlib.import_module(name)
    except Exception as err:
        bad.append(f"import {name}: {type(err).__name__}: {err}")
if bad or not modules:
    print("failed:", bad or "no module found"); sys.exit(1)
print(f"NOTE: entry points: {'; '.join(loaded) or 'none'}; modules: {', '.join(sorted(modules))}")
EOF
}

# No CUDA driver library is visible, so that check libraries_load did not pass for the wrong
# reason (this image has no RAPIDS; its libraries need no device to import).
check_no_driver_library() {
    if [[ "${MAGIC_EXPECT_GPU:-0}" == 1 ]]; then
        echo "NOTE: skipped (a GPU was given to the container)"; return 0
    fi
    local found ldc
    found="$(find / -xdev \( -name 'libcuda.so*' -o -name 'libnvidia-ml.so*' \) 2>/dev/null | head -n 5)"
    [[ -z "$found" ]] || { echo "a driver library is in the container: $found"; return 1; }
    ldc="$(/usr/sbin/ldconfig -p 2>/dev/null | grep -cE 'libcuda\.so|libnvidia-ml' || true)"
    [[ "$ldc" == 0 ]] || { echo "ldconfig -p lists $ldc driver libraries"; return 1; }
    python - <<'EOF'
import ctypes
import ctypes.util
import sys

try:
    ctypes.CDLL("libcuda.so.1")
    print("libcuda.so.1 resolves although no driver was given"); sys.exit(1)
except OSError:
    pass
if ctypes.util.find_library("cuda"):
    print("find_library('cuda') finds", ctypes.util.find_library("cuda")); sys.exit(1)
import cupy
import torch
if torch.cuda.is_available() or torch.cuda.device_count():
    print("torch sees a CUDA device"); sys.exit(1)
try:
    cupy.cuda.runtime.getDeviceCount()
    print("CuPy sees a device"); sys.exit(1)
except cupy.cuda.runtime.CUDARuntimeError as err:
    first_use = type(err).__name__
print(f"NOTE: no libcuda (find, ldconfig -p, dlopen); every library of check libraries_load "
      f"imported without a device; torch sees no device; CuPy's first use raises {first_use}")
EOF
}

# A CellTypist model is a pickled dict with the keys 'Model', 'Scaler_' and 'description'
# (celltypist.models.Model.write). No such file is anywhere in the image, nor a model index.
check_no_celltypist_model() {
    python - "$WORK/celltypist" <<'EOF'
import os
import sys

work = sys.argv[1]
os.makedirs(work, exist_ok=True)


def is_celltypist_model(path):
    try:
        with open(path, "rb") as fh:
            head = fh.read(1 << 20)
    except OSError:
        return False
    return head[:1] == b"\x80" and b"Scaler_" in head and b"description" in head and b"Model" in head


skip = ("/proc", "/sys", "/dev", "/magic-tests", "/magic-lock", os.path.realpath(os.getcwd()), os.path.realpath(work))
# Only the image's own file system: folders on another device (bind mounts of the engine and
# of these tests, tmpfs, /proc) are not walked.
root_dev = os.stat("/").st_dev
pkl, models = 0, []
for root, dirs, files in os.walk("/", followlinks=False):
    if root.startswith(skip) or os.path.realpath(root).startswith(skip):
        dirs[:] = []
        continue
    dirs[:] = [d for d in dirs if not os.path.islink(os.path.join(root, d))
               and os.stat(os.path.join(root, d)).st_dev == root_dev]
    for f in files:
        if f.endswith(".pkl"):
            pkl += 1
            p = os.path.join(root, f)
            if is_celltypist_model(p):
                models.append(p)
            if f.startswith(("Immune_All_", "Adult_", "Mouse_", "Human_", "Healthy_")):
                models.append(p)
for d in [os.path.expanduser("~/.celltypist"), os.environ.get("CELLTYPIST_FOLDER", "")]:
    if d and os.path.isdir(d):
        for root, _, files in os.walk(d):
            models += [os.path.join(root, f) for f in files if f.endswith((".pkl", "models.json"))]
if models:
    print("CellTypist model files in the image:", models[:5]); sys.exit(1)

print(f"NOTE: no CellTypist model among {pkl} .pkl files in the image and no model index")
EOF
}

# /opt/magic/data: every file listed in MANIFEST.json with its sha256 and size and nothing else
# (besides MANIFEST.json and ATTRIBUTION.md); every source sha256 is quoted in ATTRIBUTION.md;
# the derived tables have the row counts the manifest records and the content their rules give;
# the germline sets hold immunoglobulin loci only, as ATTRIBUTION.md states.
check_bundled_data() {
    python - "$DATA" <<'EOF'
import csv
import gzip
import hashlib
import json
import os
import sys

data = sys.argv[1]
man = json.load(open(os.path.join(data, "MANIFEST.json")))
attribution = open(os.path.join(data, "ATTRIBUTION.md"), encoding="utf-8").read()
bad, listed = [], {"MANIFEST.json", "ATTRIBUTION.md"}


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for b in iter(lambda: fh.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


for item in man["items"]:
    for s in item["sources"]:
        if s["sha256"] not in attribution:
            bad.append(f"{item['item']}: source sha256 {s['sha256'][:12]} not in ATTRIBUTION.md")
    for f in item["files"]:
        p = os.path.join(data, f["path"])
        listed.add(f["path"])
        if not os.path.isfile(p):
            bad.append(f"missing: {f['path']}"); continue
        if sha(p) != f["sha256"] or os.path.getsize(p) != f["bytes"]:
            bad.append(f"checksum or size differs: {f['path']}")
        if not f["derived"] and f["sha256"] not in {s["sha256"] for s in item["sources"]}:
            bad.append(f"unchanged file {f['path']} does not match its source")
present = {os.path.relpath(os.path.join(r, f), data) for r, _, fs in os.walk(data) for f in fs}
if present - listed:
    bad.append(f"files not in MANIFEST.json: {sorted(present - listed)[:5]}")
items = {i["item"] for i in man["items"]}
expect = {"progeny_human", "progeny_mouse", "collectri", "msigdb", "ogrdb_human", "ogrdb_mouse",
          "hcop_human_mouse"}
if items != expect:
    bad.append(f"items {sorted(items)}, expected {sorted(expect)}")
t = man["tables"]


def tsv(rel):
    opener = gzip.open if rel.endswith(".gz") else open
    with opener(os.path.join(data, rel), "rt", encoding="utf-8", newline="") as fh:
        return list(csv.DictReader(fh, delimiter="\t"))


for sp in ("human", "mouse"):
    rows = tsv(f"progeny/progeny_{sp}.tsv.gz")
    if len(rows) != t[f"progeny_{sp}.tsv.gz"]["rows"] or len({r["source"] for r in rows}) != 14:
        bad.append(f"progeny {sp}: {len(rows)} rows, {len({r['source'] for r in rows})} pathways")
    rows = tsv(f"msigdb/msigdb_hallmark_{sp}.tsv.gz")
    names = {r["gs_name"] for r in rows}
    if len(names) != 50 or not all(n.startswith("HALLMARK_") for n in names):
        bad.append(f"hallmark {sp}: {len(names)} sets")
if sha(os.path.join(data, "progeny/LICENSE-Apache-2.0.txt")) != "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30":
    bad.append("progeny/LICENSE-Apache-2.0.txt is not the Apache License 2.0 text")
with open(os.path.join(data, "collectri/CollecTRI_regulons.csv"), encoding="utf-8", newline="") as fh:
    ct = list(csv.DictReader(fh))
if len(ct) != t["CollecTRI_regulons.csv"]["rows"] or list(ct[0])[:3] != ["source", "target", "weight"]:
    bad.append("CollecTRI table")
# Germline sets: immunoglobulin loci only.
loci = set()
n_fasta = 0
for sp in ("human", "mouse"):
    for f in sorted(os.listdir(os.path.join(data, "ogrdb", sp))):
        n_fasta += 1
        with open(os.path.join(data, "ogrdb", sp, f), encoding="utf-8") as fh:
            for line in fh:
                if line.startswith(">"):
                    loci.add(line[1:4])
if not loci or loci - {"IGH", "IGK", "IGL"}:
    bad.append(f"germline loci {sorted(loci)}: expected immunoglobulin loci only")
if bad:
    print("\n".join(bad)); sys.exit(1)
print(f"NOTE: {len(listed) - 2} files match MANIFEST.json ({sum(os.path.getsize(os.path.join(data, p)) for p in listed)} bytes); "
      f"PROGENy human {t['progeny_human.tsv.gz']['rows']} / mouse {t['progeny_mouse.tsv.gz']['rows']} rows (14 pathways each), "
      f"hallmark 50 + 50 sets, CollecTRI {len(ct)} rows, {n_fasta} germline FASTA files with loci {', '.join(sorted(loci))} only; "
      f"every source sha256 quoted in ATTRIBUTION.md")
EOF
}

# No MSigDB set under further restrictions is anywhere in the image: no "CP:KEGG_LEGACY" or
# "CP:BIOCARTA" collection code, no BioCarta set name and none of six KEGG legacy set names in
# any file (gzip files decompressed), and no MSigDB archive or R data file.
check_restricted_gene_sets_absent() {
    python - <<'EOF'
import gzip
import os
import re
import sys
import zipfile

# Collection codes, any BioCarta set name, and six KEGG legacy set names as sentinels (a bare
# "KEGG_" prefix also matches unrelated code, such as Biopython's KEGG parser).
pattern = re.compile(rb"CP:KEGG_LEGACY|CP:BIOCARTA|\bBIOCARTA_[A-Z0-9_]+_PATHWAY\b|\bKEGG_(?:"
                     rb"GLYCOLYSIS_GLUCONEOGENESIS|CITRATE_CYCLE_TCA_CYCLE|RIBOSOME|CELL_CYCLE|"
                     rb"APOPTOSIS|MAPK_SIGNALING_PATHWAY)\b")
skip = ("/proc", "/sys", "/dev", "/magic-tests", "/magic-lock", os.path.realpath(os.getcwd()))
hits, archives, scanned, bytes_read = [], [], 0, 0
# Only the image's own file system: folders on another device (bind mounts of the engine and
# of these tests, tmpfs, /proc) are not walked.
root_dev = os.stat("/").st_dev
for root, dirs, files in os.walk("/", followlinks=False):
    if root.startswith(skip):
        dirs[:] = []
        continue
    dirs[:] = [d for d in dirs if not os.path.islink(os.path.join(root, d))
               and os.stat(os.path.join(root, d)).st_dev == root_dev]
    for f in files:
        p = os.path.join(root, f)
        if os.path.islink(p) or not os.path.isfile(p):
            continue
        low = f.lower()
        if "msigdb" in low and low.endswith((".zip", ".rds", ".rda", ".gmt", ".db")):
            archives.append(p)
        try:
            if low.endswith(".zip"):
                with zipfile.ZipFile(p) as z:
                    archives += [f"{p}:{n}" for n in z.namelist() if "msigdb" in n.lower()]
            opener = gzip.open if low.endswith(".gz") else open
            with opener(p, "rb") as fh:
                tail = b""
                while True:
                    block = fh.read(1 << 24)
                    if not block:
                        break
                    bytes_read += len(block)
                    m = pattern.search(tail + block)
                    if m:
                        hits.append(f"{p}: {m.group(0).decode(errors='replace')}")
                        break
                    tail = block[-256:]
        except Exception:
            continue
        scanned += 1
if hits or archives:
    print("restricted MSigDB content:", hits[:10], archives[:5]); sys.exit(1)
print(f"NOTE: {scanned} files ({bytes_read / 1e9:.1f} GB, gzip files decompressed) searched: no CP:KEGG_LEGACY, "
      f"CP:BIOCARTA, BioCarta or KEGG legacy set name, and no MSigDB archive")
EOF
}

# The LIANA+ resource file is the one the pinned liana wheel installs, unchanged, and its
# resources are those ATTRIBUTION.md lists; the consensus resource loads with no network attempt.
check_liana_resource() {
    python - "$DATA/ATTRIBUTION.md" <<'EOF'
import collections
import csv
import hashlib
import importlib.util
import os
import sys

net = []
sys.addaudithook(lambda ev, args: net.append(ev) if ev.startswith(("urllib.", "socket.getaddrinfo", "socket.connect")) else None)
spec = importlib.util.find_spec("liana")
path = os.path.join(os.path.dirname(spec.origin), "resource", "omni_resource.csv")
digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
expect = "65e46a428818c0600de66c1574c94ff2f5dc80859998321c03a956d330dd67fb"
bad = []
if digest != expect or os.path.getsize(path) != 2004367:
    bad.append(f"{path}: sha256 {digest}, {os.path.getsize(path)} bytes")
with open(path, newline="") as fh:
    counts = collections.Counter(r["resource"] for r in csv.DictReader(fh))
attribution = open(sys.argv[1], encoding="utf-8").read()
missing = [f"| {r} | {n:,} |" for r, n in sorted(counts.items()) if f"| {r} | {n:,} |" not in attribution]
if missing:
    bad.append(f"resources not listed with their row counts in ATTRIBUTION.md: {missing}")
import liana as li
consensus = li.rs.select_resource("consensus")
if len(consensus) != counts["consensus"] or net:
    bad.append(f"consensus rows {len(consensus)}, network attempts {net[:3]}")
if bad:
    print("\n".join(bad)); sys.exit(1)
print(f"NOTE: {path} unchanged (sha256 {digest[:12]}, 2,004,367 bytes); {len(counts)} resources, all listed in "
      f"ATTRIBUTION.md; consensus {len(consensus)} rows loaded offline")
EOF
}

# decoupler runs offline on the bundled networks: ulm with PROGENy (padj < 0.05, decoupler's
# default), CollecTRI and the hallmark sets on a synthetic matrix of human gene symbols.
check_decoupler_bundled_networks() {
    python - "$DATA" <<'EOF'
import sys

import anndata
import decoupler as dc
import numpy as np
import pandas as pd

data = sys.argv[1]
progeny = pd.read_csv(f"{data}/progeny/progeny_human.tsv.gz", sep="\t")
progeny = progeny[progeny["padj"] < 0.05]
collectri = pd.read_csv(f"{data}/collectri/CollecTRI_regulons.csv")[["source", "target", "weight"]]
hallmark = pd.read_csv(f"{data}/msigdb/msigdb_hallmark_human.tsv.gz", sep="\t")
hallmark = hallmark.rename(columns={"gs_name": "source", "gene_symbol": "target"})[["source", "target"]].drop_duplicates()
genes = sorted(set(progeny["target"]) | set(collectri["target"]) | set(hallmark["target"]))
rng = np.random.default_rng(42)
ad = anndata.AnnData(rng.normal(size=(50, len(genes))).astype(np.float32))
ad.var_names = genes
out = []
for name, net in (("progeny", progeny), ("collectri", collectri), ("hallmark", hallmark)):
    dc.mt.ulm(ad, net, tmin=5, verbose=False)
    scores = ad.obsm["score_ulm"]
    if scores.shape[0] != 50 or scores.shape[1] == 0:
        print(f"{name}: no scores"); sys.exit(1)
    out.append(f"{name} {scores.shape[1]} sources")
print(f"NOTE: decoupler {dc.__version__} ulm offline on 50 cells: " + ", ".join(out))
EOF
}

# The VDJ tools run, and IgBLAST annotates offline against a database made from the bundled
# OGRDB human IGH set: a query assembled from one V, D and J gene of the set gets that V gene.
check_igblast_ogrdb_offline() {
    local d="$WORK/igblast" v
    mkdir -p "$d" && cd "$d" || return 1
    v="igblastn $(igblastn -version 2>&1 | grep -oE 'igblast [0-9.]+' | head -n 1 | cut -d' ' -f2); blastn $(blastn -version 2>&1 | head -n 1 | awk '{print $2}'); makeblastdb $(makeblastdb -version 2>&1 | head -n 1 | awk '{print $2}')"
    AssignGenes.py --version >/dev/null 2>&1 || { echo "AssignGenes.py --version failed"; return 1; }
    MakeDb.py --version >/dev/null 2>&1 || { echo "MakeDb.py --version failed"; return 1; }
    python - "$DATA/ogrdb/human/Homo_sapiens_IGH_VDJ_rev_10_ungapped.fasta" <<'EOF' || return 1
import sys

seqs, name = {}, None
for line in open(sys.argv[1]):
    line = line.strip()
    if line.startswith(">"):
        name = line[1:].split()[0]
        seqs[name] = ""
    elif name:
        seqs[name] += line.upper()
for seg in ("V", "D", "J"):
    with open(f"IGH{seg}.fasta", "w") as fh:
        for n, s in seqs.items():
            if n.startswith(f"IGH{seg}"):
                fh.write(f">{n}\n{s}\n")
v = sorted(n for n in seqs if n.startswith("IGHV"))[0]
dd = sorted(n for n in seqs if n.startswith("IGHD"))[0]
j = sorted(n for n in seqs if n.startswith("IGHJ"))[0]
with open("query.fasta", "w") as fh:
    fh.write(f">PRJ042_S01_contig1\n{seqs[v]}{seqs[dd]}{seqs[j]}\n")
open("expected_v.txt", "w").write(v)
EOF
    local s
    for s in V D J; do
        makeblastdb -parse_seqids -dbtype nucl -in "IGH$s.fasta" -out "IGH$s" >/dev/null 2>&1 || { echo "makeblastdb IGH$s failed"; return 1; }
    done
    IGDATA=/opt/conda/share/igblast igblastn -germline_db_V IGHV -germline_db_D IGHD -germline_db_J IGHJ \
        -organism human -ig_seqtype Ig -query query.fasta -outfmt 19 -out airr.tsv >igblast.log 2>&1 \
        || { echo "igblastn failed"; tail -n 5 igblast.log; return 1; }
    python - <<'EOF'
import csv
import sys

row = next(csv.DictReader(open("airr.tsv"), delimiter="\t"))
want = open("expected_v.txt").read().strip()
got = row["v_call"].split(",")[0]
if got != want:
    print(f"v_call {row['v_call']}, expected {want}"); sys.exit(1)
print(f"v_call {got}, d_call {row['d_call']}, j_call {row['j_call']}")
EOF
    [[ $? -eq 0 ]] || return 1
    echo "NOTE: $v; AssignGenes.py and MakeDb.py run; igblastn with a database made from the bundled OGRDB IGH set called $(cat expected_v.txt) for a query built from it"
}

check_gpu() {
    if [[ "${MAGIC_EXPECT_GPU:-0}" != 1 ]]; then
        python -c '
import torch
assert not torch.cuda.is_available(), "a CUDA device is visible although no GPU was requested"
print("NOTE: no GPU requested; torch.cuda.is_available() is False")'
        return
    fi
    python "$TESTS/gpu_check.py"
}

# ---------------------------------------------------------------------------------------------
echo "checks: $IMAGE (engine: $ENGINE, uid $(id -u), cwd $WORK, GPU expected: ${MAGIC_EXPECT_GPU:-0})"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check caller_cache_variables check_caller_cache_variables
run_check lock_matches_image check_lock_matches_image
run_check base_lines_unchanged check_base_lines_unchanged
run_check pip_lock_matches_image check_pip_lock_matches_image
run_check pip_check check_pip_check
run_check pip_entry_points check_pip_entry_points
run_check quarto_version check_quarto_version
run_check thread_caps check_thread_caps
run_check user_site_blocked check_user_site_blocked
run_check kernelspec_registered check_kernelspec_registered
run_check kernel_executes check_kernel_executes
run_check anndata_roundtrip check_anndata_roundtrip
run_check no_driver_library check_no_driver_library
run_check no_celltypist_model check_no_celltypist_model
run_check bundled_data check_bundled_data
run_check restricted_gene_sets_absent check_restricted_gene_sets_absent
run_check liana_resource check_liana_resource
run_check decoupler_bundled_networks check_decoupler_bundled_networks
run_check igblast_ogrdb_offline check_igblast_ogrdb_offline
run_check quarto_render_offline check_quarto_render_offline
run_check quarto_render_stage_style check_quarto_render_stage_style
run_check gpu check_gpu
exit "$failed"

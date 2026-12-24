"""`pip check` for magic-py-sc-core, filtered through an explicit map of the RAPIDS wheel names.

The RAPIDS Python packages come from conda (rapidsai channel). Their Python metadata declares
the PyPI wheel names of their native libraries (libcudf, librmm, cupy-cuda12x, ...), which conda
provides as conda packages without Python metadata, so `pip check` reports them as "not
installed". Each such report is accepted only when it is in RAPIDS_WHEEL_MAP below (requiring
distribution and wheel name, exactly) and the conda package that provides the wheel is in the
lock file and installed in the image. Any other line of `pip check`, and any mapped conda
package missing from the lock or the image, fails.

Usage: python pip_check_filtered.py <environment.lock.txt>
Exit status 0 on success; prints one summary line starting with "NOTE: ".
"""

import json
import os
import re
import subprocess
import sys

# (distribution that declares the requirement, wheel name it declares) -> conda package
RAPIDS_WHEEL_MAP = {
    ("cudf", "cupy-cuda12x"): "cupy",
    ("cudf", "libcudf"): "libcudf",
    ("cugraph", "cupy-cuda12x"): "cupy",
    ("cugraph", "libcugraph"): "libcugraph",
    ("cuml", "cupy-cuda12x"): "cupy",
    ("cuml", "libcuml"): "libcuml",
    ("cuvs", "libcuvs"): "libcuvs",
    ("dask-cudf", "cupy-cuda12x"): "cupy",
    ("nvforest", "cupy-cuda12x"): "cupy",
    ("nvforest", "libnvforest"): "libnvforest",
    ("pylibcudf", "libcudf"): "libcudf",
    ("pylibcugraph", "cupy-cuda12x"): "cupy",
    ("pylibcugraph", "libcugraph"): "libcugraph",
    ("pylibraft", "libraft"): "libraft",
    ("raft-dask", "libraft"): "libraft",
    ("rmm", "librmm"): "librmm",
    ("ucxx", "libucxx"): "libucxx",
}

LINE = re.compile(r"^(\S+) (\S+) requires (\S+), which is not installed\.$")


def lock_packages(path):
    """Conda package names in an explicit lock file (from the file name of each URL)."""
    names = set()
    with open(path) as fh:
        for line in fh:
            if line.startswith(("#", "@")) or not line.strip():
                continue
            fname = line.strip().split("#")[0].rsplit("/", 1)[-1]
            fname = re.sub(r"\.(conda|tar\.bz2)$", "", fname)
            names.add(fname.rsplit("-", 2)[0])
    return names


def installed_packages(prefix="/opt/conda"):
    names = set()
    for f in os.listdir(os.path.join(prefix, "conda-meta")):
        if f.endswith(".json"):
            with open(os.path.join(prefix, "conda-meta", f)) as fh:
                names.add(json.load(fh)["name"])
    return names


def main():
    lock = lock_packages(sys.argv[1])
    installed = installed_packages()
    bad = []
    for pkg in sorted(set(RAPIDS_WHEEL_MAP.values())):
        if pkg not in lock:
            bad.append(f"mapped conda package {pkg} is not in the lock file")
        if pkg not in installed:
            bad.append(f"mapped conda package {pkg} is not installed")
    env = dict(os.environ, PIP_NO_CACHE_DIR="1")
    proc = subprocess.run([sys.executable, "-m", "pip", "check", "--disable-pip-version-check"],
                          capture_output=True, text=True, env=env)
    lines = [l for l in proc.stdout.splitlines() + proc.stderr.splitlines() if l.strip()]
    accepted = set()
    for line in lines:
        if line == "No broken requirements found.":
            continue
        m = LINE.match(line)
        key = (m.group(1).lower(), m.group(3).lower()) if m else None
        if key in RAPIDS_WHEEL_MAP:
            accepted.add(key)
        else:
            bad.append(f"pip check: {line}")
    if proc.returncode not in (0, 1):
        bad.append(f"pip check exited {proc.returncode}")
    if bad:
        print("\n".join(bad))
        return 1
    names = sorted({w for _, w in accepted})
    print(f"NOTE: pip check: {len(accepted)} lines, all in the map of {len(RAPIDS_WHEEL_MAP)} "
          f"RAPIDS wheel requirements ({len(names)} wheel names: {', '.join(names)}), each "
          f"provided by a conda package in the lock and the image; no other line")
    return 0


if __name__ == "__main__":
    sys.exit(main())

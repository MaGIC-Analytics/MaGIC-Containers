"""Keep the files of the base image's packages unchanged while packages are added on top.

A conda package may install a file at a path that a package of the base already owns (for
example a stray LICENSE at the root of the environment); linking it would replace the base's
file. This helper runs in the image build around the install of the added packages:

    python -I base_files.py save <dir>      before the install: record the base packages and
                                            copy every regular file at the top level of the
                                            environment into <dir>
    python -I base_files.py restore <dir>   after the install: find the paths that an added
                                            package and a base package both list, put the base's
                                            file back from <dir>, and fail if such a path was
                                            not saved (the build must then be looked at)

Standard library only. Environment: /opt/conda.
"""

import hashlib
import json
import os
import shutil
import sys

PREFIX = "/opt/conda"
META = os.path.join(PREFIX, "conda-meta")


def package_files():
    """conda-meta file name -> list of paths (relative to the prefix) the package installed."""
    out = {}
    for name in sorted(os.listdir(META)):
        if name.endswith(".json"):
            with open(os.path.join(META, name)) as fh:
                out[name] = json.load(fh).get("files", [])
    return out


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def save(directory):
    top = os.path.join(directory, "top")
    os.makedirs(top, exist_ok=True)
    with open(os.path.join(directory, "base_packages.json"), "w") as fh:
        json.dump(sorted(package_files()), fh)
    n = 0
    for name in sorted(os.listdir(PREFIX)):
        src = os.path.join(PREFIX, name)
        if os.path.isfile(src) and not os.path.islink(src):
            shutil.copy2(src, os.path.join(top, name))
            n += 1
    print(f"saved the base package list and {n} top-level file(s)")


def restore(directory):
    with open(os.path.join(directory, "base_packages.json")) as fh:
        base_names = set(json.load(fh))
    files = package_files()
    base_paths, added_paths = set(), set()
    for name, paths in files.items():
        (base_paths if name in base_names else added_paths).update(paths)
    shared = sorted(base_paths & added_paths)
    missing = []
    for rel in shared:
        saved = os.path.join(directory, "top", rel)
        if "/" in rel or not os.path.isfile(saved):
            missing.append(rel)
            continue
        target = os.path.join(PREFIX, rel)
        if os.path.exists(target) and sha256(target) == sha256(saved):
            print(f"unchanged: {rel}")
            continue
        if os.path.lexists(target):
            os.remove(target)
        shutil.copy2(saved, target)
        print(f"restored the base's file: {rel} (sha256 {sha256(target)})")
    if missing:
        print("added packages install these paths of base packages, which were not saved:",
              file=sys.stderr)
        for rel in missing:
            print(f"  {rel}", file=sys.stderr)
        sys.exit(1)
    print(f"paths shared by base and added packages: {len(shared)}; all hold the base's file")


if __name__ == "__main__":
    cmd, directory = sys.argv[1], sys.argv[2]
    {"save": save, "restore": restore}[cmd](directory)

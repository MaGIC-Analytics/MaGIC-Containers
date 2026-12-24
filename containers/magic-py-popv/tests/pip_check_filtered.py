"""`pip check` for magic-py-popv, filtered through an explicit map with one entry.

popV declares `tensorflow<2.18`. The image installs TensorFlow's CPU-only wheel, whose
distribution is named `tensorflow-cpu` (same modules, no CUDA libraries), so `pip check` reports
`popv ... requires tensorflow, which is not installed`. That line is accepted only when it is in
WHEEL_MAP below (requiring distribution and requirement name, exactly), the mapped distribution
is installed, is pinned in the pip lock at the installed version, and its version satisfies the
specifier the requiring distribution declares. Any other line of `pip check` fails.

Usage: python pip_check_filtered.py <requirements.pip.lock.txt>
Exit status 0 on success; prints one summary line starting with "NOTE: ".
"""

import importlib.metadata as md
import os
import re
import subprocess
import sys

from packaging.requirements import Requirement
from packaging.utils import canonicalize_name

# (distribution that declares the requirement, requirement name) -> distribution that provides it
WHEEL_MAP = {
    ("popv", "tensorflow"): "tensorflow-cpu",
}

LINE = re.compile(r"^(\S+) (\S+) requires (\S+), which is not installed\.$")


def pip_lock_pins(path):
    """name -> version of every `name==version` line of a hash-pinned requirements file."""
    pins = {}
    with open(path) as fh:
        for line in fh:
            line = line.split("#", 1)[0].strip()
            m = re.match(r"^([A-Za-z0-9_.-]+)==(\S+)", line)
            if m:
                pins[canonicalize_name(m.group(1))] = m.group(2)
    return pins


def declared_specifier(dist, req_name):
    for raw in md.requires(dist) or []:
        req = Requirement(raw)
        if canonicalize_name(req.name) == canonicalize_name(req_name) and (
            req.marker is None or req.marker.evaluate({"extra": ""})
        ):
            return req.specifier
    return None


def main():
    pins = pip_lock_pins(sys.argv[1])
    bad = []
    for (dist, req_name), provider in WHEEL_MAP.items():
        try:
            have = md.version(provider)
        except md.PackageNotFoundError:
            bad.append(f"mapped distribution {provider} is not installed")
            continue
        if pins.get(canonicalize_name(provider)) != have:
            bad.append(f"{provider} {have} is not pinned at that version in the pip lock")
        spec = declared_specifier(dist, req_name)
        if spec is None:
            bad.append(f"{dist} declares no requirement on {req_name}; the map entry is stale")
        elif not spec.contains(have, prereleases=True):
            bad.append(f"{provider} {have} does not satisfy {dist}'s requirement {req_name}{spec}")
    env = dict(os.environ, PIP_NO_CACHE_DIR="1")
    proc = subprocess.run([sys.executable, "-m", "pip", "check", "--disable-pip-version-check"],
                          capture_output=True, text=True, env=env)
    lines = [l for l in proc.stdout.splitlines() + proc.stderr.splitlines() if l.strip()]
    accepted = []
    for line in lines:
        if line == "No broken requirements found.":
            continue
        m = LINE.match(line)
        key = (canonicalize_name(m.group(1)), canonicalize_name(m.group(3))) if m else None
        if key in WHEEL_MAP:
            accepted.append(line)
        else:
            bad.append(f"pip check: {line}")
    if proc.returncode not in (0, 1):
        bad.append(f"pip check exited {proc.returncode}")
    if bad:
        print("\n".join(bad))
        return 1
    mapped = ", ".join(f"{r} -> {p} {md.version(p)}" for (_, r), p in WHEEL_MAP.items())
    print(f"NOTE: pip check: {len(accepted)} line(s), all in the map ({mapped}, pinned in the pip "
          f"lock and within the declared range); no other line")
    return 0


if __name__ == "__main__":
    sys.exit(main())

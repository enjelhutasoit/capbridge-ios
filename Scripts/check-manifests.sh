#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
python3 - <<'PY'
import json
import subprocess
from pathlib import Path

names = ["CXBridgeCore", "CXAuthAndScopeKit", "CXTelemetryAndStability"]
def check(directory, expected):
    raw = subprocess.check_output(["swift", "package", "--package-path", str(directory), "dump-package"])
    manifest = json.loads(raw)
    assert manifest["swiftLanguageVersions"] == ["6"], directory
    assert manifest["toolsVersion"]["_version"] == "6.0.0", directory
    assert {p["platformName"]: p["version"] for p in manifest["platforms"]} == {"ios": "17.0", "macos": "13.0"}, directory
    assert manifest["dependencies"] == [], directory
    assert {p["name"]: (p["targets"], p["type"]) for p in manifest["products"]} == {n: ([n], {"library": ["automatic"]}) for n in expected}, directory
    libraries = {t["name"]: t for t in manifest["targets"] if t["type"] == "regular"}
    assert set(libraries) == set(expected), directory
    for n, target in libraries.items():
        source = Path("Packages") / n / "Sources" / n
        assert (directory / target["path"]).resolve() == source.resolve() and source.is_dir(), source

check(Path("."), names)
for name in names:
    check(Path("Packages") / name, [name])
print("Verified all four manifests")
PY

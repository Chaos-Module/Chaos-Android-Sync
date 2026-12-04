"""Bundle first-party module images pinned by a built Chaos Core probe."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil


TARGET = "p67-3.101.043"
PROBE_PATHS = {
    "catalog": "/data/chaos/p2.catalog",
    "request": "/data/chaos/p2.request",
    "result": "/data/chaos/p2.result",
}
CORE_MODULE_ID = re.compile(r"[a-z][a-z0-9_]{0,30}")


def bundle(core: Path, destination: Path) -> None:
    probe = core / "dist" / TARGET / "p2-probe"
    report = json.loads((probe / "build-report.json").read_text(encoding="utf-8"))
    delivery = report["p2_probe"]
    fingerprint = delivery["ap_sha256"]
    if (report["target_id"] != TARGET or delivery["protocol"] not in (1, 2)
            or not re.fullmatch(r"[0-9a-f]{64}", fingerprint)
            or any(delivery[name] != path for name, path in PROBE_PATHS.items())):
        raise ValueError("Core probe target or delivery protocol does not match the app")

    modules = {}
    for entry in delivery["modules"]:
        module_id = entry["id"]
        if entry.get("origin") != "official":
            continue
        name = f"p2-{module_id}.ko"
        if (not CORE_MODULE_ID.fullmatch(module_id) or module_id in modules
                or entry["artifact"] != name or entry["sdk_abi"] != 2
                or entry["inbox"] != f"/data/chaos/{name}.incoming"):
            raise ValueError(f"Invalid manifest entry for {module_id!r}")
        image = (probe / name).read_bytes()
        if (not image or len(image) != entry["size_bytes"]
                or hashlib.sha256(image).hexdigest() != entry["sha256"]):
            raise ValueError(f"Module image does not match the Core report: {name}")
        modules[module_id] = (entry, image)
    if not modules:
        raise ValueError("No first-party business modules in the report")

    destination.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(core / "LICENSE", destination / "LICENSE")
    for entry, image in modules.values():
        (destination / entry["artifact"]).write_bytes(image)
    manifest = {
        "target_id": TARGET,
        "p2_probe": {
            "protocol": delivery["protocol"],
            "ap_sha256": fingerprint,
            **PROBE_PATHS,
            "modules": [entry for entry, _ in modules.values()],
        },
    }
    (destination / "build-report.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("core", type=Path, help="Core checkout after build.py --p2-probe")
    args = parser.parse_args()
    bundle(args.core, Path(__file__).resolve().parents[1] / "assets" / "core_modules")

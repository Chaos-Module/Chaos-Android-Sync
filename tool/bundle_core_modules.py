"""Bundle reviewed first-party packages pinned by a Chaos Core build."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil


TARGET = "p67-3.101.043"
CUBE_TARGETS = ("p67-3.101.043", "n67-3.1.190")
CUBE_LIMIT = 4 * 1024 * 1024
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


def bundle_cube(core: Path, destination: Path, target: str, module_ids: list[str]) -> None:
    output = core / "dist" / target / "cube-intake"
    report = json.loads((output / "build-report.json").read_text(encoding="utf-8"))
    intake = report["cube_intake"]
    if (report["target_id"] != target or intake["protocol"] != 1
            or intake["catalog"] != "/data/chaos/cube.catalog"):
        raise ValueError("Core build report does not describe native Cube delivery")

    packages = {entry["id"]: entry for entry in intake["packages"]}
    assets = {}
    for module_id in module_ids:
        if not CORE_MODULE_ID.fullmatch(module_id) or module_id not in packages:
            raise ValueError(f"Module is missing from the approved catalog: {module_id!r}")
        package = packages[module_id]
        filename = f"{module_id}.cube"
        if package["artifact"] != filename:
            raise ValueError(f"Unexpected package filename for {module_id!r}")
        source = output / filename
        size = source.stat().st_size
        if size != package["size_bytes"] or not 0 < size <= CUBE_LIMIT:
            raise ValueError(f"Unexpected package size: {filename}")
        contents = source.read_bytes()
        if hashlib.sha256(contents).hexdigest() != package["package_sha256"]:
            raise ValueError(f"Package digest differs from the approved catalog: {filename}")
        assets[f"{target}-{filename}"] = contents

    destination.mkdir(parents=True, exist_ok=True)
    for filename, contents in assets.items():
        (destination / filename).write_bytes(contents)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("core", type=Path, help="Core checkout with the matching build outputs")
    parser.add_argument("--target", choices=CUBE_TARGETS, help="Bundle native Cube packages for this Core target")
    parser.add_argument("--module", action="append", default=[], help="A reviewed first-party module ID")
    args = parser.parse_args()
    destination = Path(__file__).resolve().parents[1] / "assets" / "core_modules"
    if args.target and args.module:
        bundle_cube(args.core, destination, args.target, args.module)
    elif args.target or args.module:
        parser.error("Specify both --target and at least one --module for native Cube packages")
    else:
        bundle(args.core, destination)

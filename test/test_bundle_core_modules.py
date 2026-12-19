"""Pair the Android assets with one exact full Core release."""

import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from tool.bundle_core_modules import TARGET, bundle_release


def digest(data):
    return hashlib.sha256(data).hexdigest()


class BundlingTest(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.core = Path(temporary.name)
        self.assets = self.core / "assets"
        self.base = self.core / "dist" / "release" / TARGET
        self.report_path = self.core / "build" / TARGET / "release" / "full" / "build-report.json"
        self.report_path.parent.mkdir(parents=True)
        (self.base / "core").mkdir(parents=True)
        (self.base / "core" / "chaos-full.bin").write_bytes(b"full")
        self.release = {
            "target": TARGET, "ap_sha256": "b" * 64,
            "installers": {"chaos-full.bin": digest(b"full")}, "modules": [],
        }
        self.intake = {
            "protocol": 1, "catalog": "/data/chaos/cube.catalog",
            "packages": [], "detached": [{"id": "feature_pack"}],
        }
        self.report = {
            "target_id": TARGET, "firmware_ap_sha256": "b" * 64,
            "installer": {"sha256": digest(b"full")}, "cube_intake": self.intake,
        }
        for name in ["One", "Two"]:
            module_id = name.lower()
            repo = "Chaos-Module-" + name
            data = name.encode()
            (self.base / "cube" / repo).mkdir(parents=True)
            (self.base / "cube" / repo / f"{repo}.cube").write_bytes(data)
            self.release["modules"].append({"id": module_id, "repository": repo, "sha256": digest(data)})
            self.intake["packages"].append({
                "id": module_id, "core_target": TARGET, "ap_sha256": "b" * 64, "abi": 1,
                "bundled_asset": f"cube-{module_id}.bin", "size_bytes": len(data),
                "package_sha256": digest(data),
            })

    def stage(self):
        self.report_path.write_text(json.dumps(self.report), encoding="utf-8")
        (self.base / "manifest.json").write_text(json.dumps(self.release), encoding="utf-8")
        bundle_release(self.core, self.assets, TARGET)

    def test_pairs_all_archives_without_detached_slot(self):
        self.stage()
        self.assertEqual({p.name: p.read_bytes() for p in self.assets.iterdir()},
                         {f"{TARGET}-one.cube": b"One", f"{TARGET}-two.cube": b"Two"})

    def test_rejects_incomplete_duplicate_or_private_manifest(self):
        modules = self.release["modules"]
        for entries in [modules[:1], [*modules, modules[1]], [dict(modules[0], id="feature_pack")],
                        [dict(modules[0], repository="../other")]]:
            self.release["modules"] = entries
            with self.assertRaises(ValueError):
                self.stage()
            self.assertFalse(self.assets.exists())

    def test_does_not_partially_stage_corrupt_data(self):
        folder = self.base / "cube" / "Chaos-Module-Two"
        (folder / "Chaos-Module-Two.cube").write_bytes(b"Bad")
        with self.assertRaisesRegex(ValueError, "digest"):
            self.stage()
        self.assertFalse(self.assets.exists())

    def test_rejects_different_firmware_installer_or_stale_assets(self):
        self.assets.mkdir()
        old = self.assets / f"{TARGET}-old.cube"
        old.write_bytes(b"old")
        with self.assertRaisesRegex(ValueError, "Unapproved"):
            self.stage()
        self.assertEqual(old.read_bytes(), b"old")
        self.report["firmware_ap_sha256"] = "a" * 64
        with self.assertRaisesRegex(ValueError, "installer"):
            self.stage()
        self.report["firmware_ap_sha256"] = "b" * 64
        self.report["installer"]["sha256"] = digest(b"old")
        with self.assertRaisesRegex(ValueError, "installer"):
            self.stage()


if __name__ == "__main__":
    unittest.main()

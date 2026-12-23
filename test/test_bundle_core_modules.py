"""Pair the Android assets with one exact pair of Little and Full installers."""

import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import warnings
import zipfile

from tool.bundle_core_modules import TARGET, P67_AP, bundle_release, verify_apk, native_installers, verify_native_installers


DEVICE_SUFFIX = "10pro"
FULL_INSTALLER = f"chaos-full-{DEVICE_SUFFIX}.bin"
LITTLE_INSTALLER = f"chaos-little-{DEVICE_SUFFIX}.bin"


def digest(data):
    return hashlib.sha256(data).hexdigest()


class BundlingTest(unittest.TestCase):
    def test_native_approval_and_apk(self):
        self.release["ap_sha256"] = P67_AP
        for edition in ("Full", "Little"):
            raw = bytearray(256)
            raw[:4] = bytes.fromhex("5aa53412")
            raw[40:52] = b"979820260926"
            title = f"Chaos {edition} {TARGET}".encode()
            raw[104:104+len(title)] = title
            name = f"chaos-{edition.lower()}-{DEVICE_SUFFIX}.bin"
            (self.base / "core" / name).write_bytes(raw)
            self.release["installers"][name] = digest(raw)
        (self.base / "manifest.json").write_text(json.dumps(self.release))
        expected = native_installers(self.core)
        apk = self.core / "test.apk"
        with zipfile.ZipFile(apk, "w") as z:
            for name, contents in expected.items():
                z.writestr("assets/chaos/" + name, contents)
            z.writestr("classes.dex", b"com.chaosstudio.sync/miwear")
        with self.assertRaisesRegex(ValueError, "channel"):
            verify_native_installers(apk, expected)
        with zipfile.ZipFile(apk, "a") as z:
            z.writestr("lib/arm64-v8a/libapp.so",
                       b"Chaos Mi Wear Native Install v1 com.chaosstudio.sync/miwear")
        verify_native_installers(apk, expected)
        with zipfile.ZipFile(apk, "a") as z:
            z.writestr("assets/chaos/extra.bin", b"extra")
        with self.assertRaises(ValueError):
            verify_native_installers(apk, expected)
        (self.base / "core" / FULL_INSTALLER).write_bytes(expected["chaos-little.bin"])
        with self.assertRaises(ValueError):
            native_installers(self.core)

    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.core = Path(temporary.name)
        self.assets = self.core / "assets"
        self.base = self.core / "dist" / "release" / TARGET
        self.report_path = self.core / "build" / TARGET / "release" / "full" / "build-report.json"
        self.report_path.parent.mkdir(parents=True)
        (self.base / "core").mkdir(parents=True)
        (self.base / "core" / FULL_INSTALLER).write_bytes(b"full")
        self.release = {
            "target": TARGET, "ap_sha256": "b" * 64,
            "installers": {FULL_INSTALLER: digest(b"full")}, "modules": [],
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

        self.little = self.report_path.parent.parent / "core" / "build-report.json"
        self.little.parent.mkdir()
        (self.base / "core" / LITTLE_INSTALLER).write_bytes(b"little")
        self.release["installers"][LITTLE_INSTALLER] = digest(b"little")
        report = json.loads(json.dumps(self.report))
        report["installer"]["sha256"] = digest(b"little")
        for entry in report["cube_intake"]["packages"]:
            entry["bundled_asset"] = None
        self.little.write_text(json.dumps(report), encoding="utf-8")

    def test_rejects_stale_little_approvals(self):
        report = json.loads(self.little.read_text(encoding="utf-8"))
        report["cube_intake"]["packages"][0]["package_sha256"] = "0" * 64
        self.little.write_text(json.dumps(report), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Little"):
            self.stage()
        self.assertFalse(self.assets.exists())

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


class ReleaseTests(unittest.TestCase):
    def test_final_apk_contains_only_the_matching_approved_archives(self):
        name = f"{TARGET}-brightness.cube"
        other = f"{TARGET}-file_management.cube"
        expected = {name: b"abc", other: b"def"}
        with TemporaryDirectory() as folder:
            apk = Path(folder) / "release.apk"

            def write(entries):
                with zipfile.ZipFile(apk, "w") as z, warnings.catch_warnings():
                    warnings.filterwarnings("ignore", message="Duplicate name")
                    for asset, data in entries:
                        z.writestr("assets/flutter_assets/assets/core_modules/" + asset, data)

            original = list(expected.items())
            write(original)
            verify_apk(apk, TARGET, expected)
            for entries in (
                [(name, b"ABC"), (other, b"def")],
                original[:-1],
                original + [(other, b"def")],
                original + [(f"{TARGET}-feature_pack.cube", b"extra")],
            ):
                with self.subTest(files=entries):
                    write(entries)
                    with self.assertRaises(ValueError):
                        verify_apk(apk, TARGET, expected)


if __name__ == "__main__":
    unittest.main()

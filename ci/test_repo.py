import json
import io
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import update
import verify


class RepositoryTests(unittest.TestCase):
    def test_discovery_keeps_successful_candidates(self):
        def get(path, select, allow_404=False):
            if "broken" in path:
                raise OSError("API unavailable")
            if "/commits/" in path:
                return "a" * 40
            if "/releases/" in path:
                return None
            return "main"

        with tempfile.TemporaryDirectory() as tree:
            site = Path(tree)
            catalog = {name: {"repo": f"test/{name}", "head": "nix"} for name in ("broken", "good")}
            with patch.object(update, "CATALOG", catalog), patch.object(update.GitHub, "get", side_effect=get), \
                    patch.object(update, "run", return_value="recipe"), patch.object(update, "write"):
                candidates, failed = update.plan(site, None, False)
            self.assertTrue(failed)
            self.assertEqual([entry["name"] for entry in candidates], ["good"])

    def test_runtime_warning_fails_verification(self):
        def smoke(candidate, outputs, *, stderr):
            print("WARNING: startup failed", file=stderr)

        spec = {"mainProgram": "test"}
        result = subprocess.CompletedProcess([], 0, json.dumps([{"outputs": {"out": "/test"}}]), "")
        with patch.dict(verify.CATALOG, {"test": spec}), patch.object(subprocess, "run", return_value=result), \
                patch.object(verify, "smoke", side_effect=smoke), patch("sys.stderr", new_callable=io.StringIO):
            with self.assertRaisesRegex(ValueError, "warning"):
                verify.verify_package("/test", {"name": "test"})

    def test_faf_preserves_preferences(self):
        for existing, commit in ((True, True), (False, False), (False, True)):
            with self.subTest(existing=existing, commit=commit), tempfile.TemporaryDirectory() as tree:
                home = Path(tree)
                data = home / ".local/share"
                config = home / ".config"
                steam = data / "Steam/steamapps"
                game = steam / "common/Supreme Commander Forged Alliance"
                game.mkdir(parents=True)
                (game / "game.exe").touch()
                runtime = steam / "common/SteamLinuxRuntime_sniper"
                runtime.mkdir()
                (runtime / "_v2-entry-point").touch()
                proton = steam / "common/Proton"
                proton.mkdir()
                (proton / "proton").touch()
                prefix = steam / "compatdata/9420"
                prefs = prefix / "pfx/drive_c/users/steamuser/AppData/Local/Gas Powered Games/Supreme Commander Forged Alliance/Game.prefs"
                prefs.parent.mkdir(parents=True)
                prefs.write_text("original preferences")
                (prefix / "config_info").write_text(f"{proton}/files/lib\n")
                (steam / "libraryfolders.vdf").touch()
                target = config / "Gas Powered Games/Supreme Commander Forged Alliance/Game.prefs"
                if existing:
                    target.parent.mkdir(parents=True)
                    target.write_text("other preferences")

                libraries = {"libraryfolders": {"0": {"path": str(steam.parent), "apps": {"9420": "1", "16283507": "1"}}}}
                modules = {
                    "vdf": SimpleNamespace(load=lambda _: libraries),
                    "xdg": SimpleNamespace(xdg_data_home=lambda: str(data), xdg_config_home=lambda: str(config),
                                           xdg_cache_home=lambda: str(home / ".cache")),
                }

                def answer(question):
                    if question.startswith("Use the new setup wizard"):
                        return "n"
                    if question.startswith("Commit"):
                        return "y" if commit else "n"
                    return ""

                with patch.dict(os.environ, {"HOME": str(home)}), patch.dict("sys.modules", modules), \
                        patch("builtins.input", side_effect=answer), patch("builtins.print"):
                    runpy.run_path("packages/faf-client-bin/faf-client-setup.py")
                self.assertEqual(prefs.read_text(), "original preferences")
                self.assertEqual(prefs.is_symlink(), commit and not existing)
                if existing:
                    self.assertEqual(target.read_text(), "other preferences")
                if not commit:
                    self.assertFalse(target.exists())


if __name__ == "__main__":
    unittest.main()

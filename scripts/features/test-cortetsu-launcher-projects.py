#!/usr/bin/env python3
"""Launcher ">proy": recent projects of VS Code, a VSCodium-like variant and JetBrains.

A temporary HOME holds VS Code's state.vscdb (history.recentlyOpenedPathsList,
real sqlite3) where 1.151 keeps it and where older builds did, a storage.json, a corrupt storage.json of another variant and
two JetBrains recentProjects.xml. PATH holds doubles for `code` and `datagrip`
only: PhpStorm and VSCodium have no executable, so their projects stay out.
Projects whose folder is gone stay out. The real Projects service runs in
Quickshell; a second run without any editor must list nothing.
"""
import json
import os
import shutil
import sqlite3
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="cortetsu-launcher-projects-") as temporary:
        home = Path(temporary) / "h"
        runtime = Path(temporary) / "r"
        runtime.mkdir()
        for name in ("alfa", "beta space", "gamma", "delta", "epsilon", "zeta"):
            (home / "work" / name).mkdir(parents=True)
        (home / "work/ws.code-workspace").write_text("{}", encoding="utf-8")
        config = home / ".config"
        code = config / "Code/User/globalStorage"
        code.mkdir(parents=True)
        entries = [
            {"folderUri": f"file://{home}/work/alfa"},
            {"folderUri": f"file://{home}/work/beta%20space"},
            {"folderUri": f"file://{home}/work/gone"},
            {"folderUri": "vscode-remote://ssh-remote%2Bx/srv/app"},
            {"workspace": {"id": "1", "configPath": f"file://{home}/work/ws.code-workspace"}},
        ]
        shared = home / ".vscode-shared/sharedStorage"
        shared.mkdir(parents=True)
        for folder, listed in ((code, entries), (shared, [{"folderUri": f"file://{home}/work/zeta"}, entries[0]])):
            database = sqlite3.connect(folder / "state.vscdb")
            database.execute("create table ItemTable (key text unique, value blob)")
            database.execute("insert into ItemTable values ('history.recentlyOpenedPathsList', ?)",
                             (json.dumps({"entries": listed}),))
            database.commit()
            database.close()
        (code / "storage.json").write_text(json.dumps({
            "backupWorkspaces": {"workspaces": [], "folders": [{"folderUri": f"file://{home}/work/gamma"}]}}),
            encoding="utf-8")
        oss = config / "VSCodium/User/globalStorage"
        oss.mkdir(parents=True)
        (oss / "storage.json").write_text("{ corrupt", encoding="utf-8")
        for product, projects in (("DataGrip2026.2", ["delta", "epsilon"]), ("PhpStorm2026.2", ["alfa"])):
            options = config / "JetBrains" / product / "options"
            options.mkdir(parents=True)
            rows = "".join(
                f'<entry key="$USER_HOME$/work/{name}"><value><RecentProjectMetaInfo>'
                f'<option name="activationTimestamp" value="{100 + index}" /></RecentProjectMetaInfo></value></entry>'
                for index, name in enumerate(projects))
            (options / "recentProjects.xml").write_text(
                f'<application><component name="RecentProjectsManager"><option name="additionalInfo"><map>{rows}'
                "</map></option></component></application>", encoding="utf-8")
        # Dotfile managers link the files: DataGrip's list is a symlink.
        linked = config / "JetBrains/DataGrip2026.2/options/recentProjects.xml"
        target = Path(temporary) / "dotfiles-recentProjects.xml"
        linked.rename(target)
        linked.symlink_to(target)
        bin_dir = Path(temporary) / "bin"
        bin_dir.mkdir()
        for editor in ("code", "datagrip"):
            (bin_dir / editor).write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            (bin_dir / editor).chmod(0o755)

        def run(expect: dict, path: str) -> str:
            environment = {**{k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"}, "HOME": str(home), "XDG_CONFIG_HOME": str(config), "XDG_RUNTIME_DIR": str(runtime),
                           "PATH": path, "PROJECTS_EXPECT": json.dumps(expect), "QT_QPA_PLATFORM": "offscreen"}
            return subprocess.run([shutil.which("qs"), "-p", str(ROOT / "LauncherProjectsFixture.qml"), "--no-color"],
                                  env=environment, capture_output=True, text=True, timeout=30).stdout

        # VS Code (state.vscdb, then storage.json) first, DataGrip by newest
        # activation; the PhpStorm project and the corrupt VSCodium file
        # contribute nothing, and /work/gone is skipped.
        expect = {"": ["zeta", "alfa", "beta space", "ws.code-workspace", "gamma", "epsilon", "delta"],
                  "BETA": ["beta space"], "work/e": ["epsilon"], "datagrip": ["epsilon", "delta"], "zzz": []}
        output = run(expect, f"{bin_dir}:/usr/bin:/bin")
        assert "LAUNCHER_PROJECTS_PASS" in output and "FAIL" not in output, output[-2000:]
        # No editor on PATH: every source is read and none is listed.
        empty = Path(temporary) / "empty"
        empty.mkdir()
        for tool in ("which", "find", "tail", "sqlite3"):
            (empty / tool).symlink_to(subprocess.run(["which", tool], capture_output=True, text=True).stdout.strip())
        output = run({"": [], "alfa": []}, str(empty))
        assert "LAUNCHER_PROJECTS_PASS" in output and "FAIL" not in output, output[-2000:]
    print("PASS: launcher projects read VS Code, JetBrains and survive corrupt or missing sources")


if __name__ == "__main__":
    main()

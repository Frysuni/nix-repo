#!/usr/bin/env python3
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

from update import CATALOG, NOW, PUBLISHED, public_status, read, run, write

REPO = os.environ.get("GITHUB_REPOSITORY", "Frysuni/nix-repo")


def commit(*files, message, repo=Path("."), destination):
    run("git", "-C", str(repo), "add", "--", *map(str, files))
    if subprocess.run(["git", "-C", str(repo), "diff", "--cached", "--quiet"]).returncode == 0:
        return
    run("git", "-C", str(repo), "commit", "-m", message)
    run("git", "-C", str(repo), "pull", "--rebase", "origin", destination)
    run("git", "-C", str(repo), "push", "origin", f"HEAD:refs/heads/{destination}")


def mirror_asset(result, entry, source):
    name = entry["name"]
    archive = entry["archive"]
    if Path(archive).name != archive or archive in ("", ".", "..", "package.json"):
        raise ValueError(f"Unexpected archive filename {archive}")
    asset = result / archive
    size = asset.stat().st_size
    if not 0 < size < 2 * 1024**3:
        raise ValueError("Invalid GitHub Release asset size")
    with asset.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256")
    tag = f"{name}-{source['version']}-{entry['fingerprint']}-{digest.hexdigest()[:12]}"
    release_url = f"https://github.com/{REPO}/releases/tag/{tag}"
    asset_url = f"https://github.com/{REPO}/releases/download/{tag}/{archive}"

    # A previous attempt may have uploaded the asset before verification failed.
    previous = subprocess.run(
        ["gh", "release", "view", tag, "--repo", REPO, "--json", "isDraft,assets"],
        capture_output=True, text=True,
    )
    if previous.returncode:
        run("gh", "release", "create", tag, "--repo", REPO,
            "--draft", "--latest=false",
            "--title", f"{name} {source['version']}",
            "--notes", (
                f"Upstream: https://github.com/{entry['repo']}/tree/{source['sha']}\n"
                f"Corresponding upstream source: https://github.com/{entry['repo']}/archive/{source['sha']}.tar.gz\n"
                f"Packaging and build files: https://github.com/{REPO}/tree/{os.environ['GITHUB_SHA']}"
                f"/packages/{entry['directory']}\n"
                f"Packaged from: {source['url']}\n"
            ))
        old = {"isDraft": True, "assets": []}
    else:
        old = json.loads(previous.stdout)
    uploaded = {item["name"]: item["size"] for item in old["assets"]}
    if old["isDraft"]:
        if uploaded.get(archive) != size:
            run("gh", "release", "upload", tag, "--repo", REPO, "--clobber", str(asset))
        run("gh", "release", "edit", tag, "--repo", REPO, "--draft=false", "--latest=false")
    elif uploaded.get(archive) != size:
        raise ValueError(f"Published release {tag} has a different asset")

    return asset_url, release_url, digest.digest()


def stage_package(result, candidate):
    name = candidate["name"]
    source = candidate["source"]
    entry = candidate
    if candidate.get("mirror", True):
        entry = json.loads((result / "package.json").read_text())
        if entry["name"] != name or entry["fingerprint"] != candidate["fingerprint"]:
            raise ValueError(f"Unexpected candidate {entry['name']}")
        asset_url, release_url, digest = mirror_asset(result, entry, source)
    else:
        checksum = re.fullmatch(r"sha256:([0-9a-fA-F]{64})", source.get("digest") or "")
        if source["kind"] != "release" or not checksum:
            raise ValueError("Direct upstream asset requires a release SHA-256")
        asset_url = source["url"]
        release_url = f"https://github.com/{candidate['repo']}/releases/tag/{source['tag']}"
        digest = bytes.fromhex(checksum[1])

    return {
        "name": name,
        "version": source["version"],
        "repo": entry["repo"],
        "sha": source["sha"],
        "kind": source["kind"],
        "fingerprint": entry["fingerprint"],
        "archive": {
            "url": asset_url,
            "hash": "sha256-" + base64.b64encode(digest).decode(),
            **({"python": entry["python"]} if candidate["headMode"] == "python-archive" else {}),
        },
        "publishedAt": NOW.isoformat(),
        "releaseUrl": release_url,
        **({"mainProgram": entry["mainProgram"]} if "mainProgram" in entry else {}),
    }


def stage(site, results):
    state = read(site / ".state.json", {"packages": {}, "http": {}})
    staged = []
    built = {
        json.loads(result.read_text())["name"]: result.parent
        for result in results.rglob("package.json")
    }
    shutil.copyfile("ci/status.html", site / "index.html")
    for candidate in read(Path("plan.json"), []):
        name = candidate["name"]
        row = state["packages"].setdefault(name, {})
        if candidate.get("mirror", True) and name not in built:
            row.update(status="error", message="Build failed")
            continue
        try:
            staged.append(stage_package(built.get(name), candidate))
            row["status"] = "verifying"
        except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
            row.update(status="error", message="Release staging failed")
            print(f"{name}: {error}", flush=True)
    write(Path("staged.json"), staged)
    public_status(site, state)


def promote(site, staged_path, report_path, catalog_repo):
    state = read(site / ".state.json", {"packages": {}, "http": {}})
    catalog = catalog_repo / PUBLISHED
    published = {name: entry for name, entry in read(catalog, {}).items() if name in CATALOG}
    verdicts = json.loads(report_path.read_text())
    failed = False
    for entry in read(staged_path, []):
        name = entry["name"]
        row = state["packages"].setdefault(name, {})
        error = verdicts.get(name, "No installation check result")
        if error:
            row.update(status="error", message=error)
            failed = True
            continue
        published[name] = {key: value for key, value in entry.items() if key != "name"}
        row.update(status="distributing", message="", published={
            key: entry[key] for key in ("version", "publishedAt", "releaseUrl")
        })
    write(catalog, published)
    commit(PUBLISHED, message="Publish verified packages", repo=catalog_repo, destination=os.environ["GITHUB_REF_NAME"])
    public_status(site, state)
    return 1 if failed else 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("stage", "promote"))
    parser.add_argument("site", type=Path)
    parser.add_argument("input", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--catalog-repo", type=Path)
    args = parser.parse_args()
    if args.command == "stage":
        stage(args.site, args.input)
    else:
        if args.report is None or args.catalog_repo is None:
            parser.error("promote requires --report and --catalog-repo")
        raise SystemExit(promote(args.site, args.input, args.report, args.catalog_repo))

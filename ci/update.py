#!/usr/bin/env python3
import argparse
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request

CATALOG = json.loads(Path("catalog.json").read_text())
PUBLISHED = Path("published.json")
NOW = datetime.now(timezone.utc).replace(microsecond=0)


def read(path, default):
    return path.exists() and json.loads(path.read_text()) or default


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def run(*args):
    return subprocess.run(args, text=True, check=True, stdout=subprocess.PIPE).stdout.strip()


def public_status(site, state):
    write(site / "status.json", {name: row for name, row in state["packages"].items() if name in CATALOG})
    write(site / ".state.json", state)
    for name, row in state["packages"].items():
        if name not in CATALOG:
            continue
        published = row.get("published", {})
        upstream = row.get("upstream", {})
        short_time = lambda value: value[5:16].replace("T", " ") + " UTC" if value else "pending"
        status = row["status"]
        color = {"distributing": "success", "building": "blue", "error": "critical"}.get(status, "lightgrey")
        write(site / "badges" / f"{name}.json", {
            "schemaVersion": 1,
            "label": status,
            "message": f"{published.get('version', '—')} · {short_time(published.get('publishedAt'))}",
            "color": color,
        })
        write(site / "badges" / f"{name}-upstream.json", {
            "schemaVersion": 1,
            "label": upstream.get("release") or "HEAD",
            "message": f"{(upstream.get('head') or '')[:8]} · {short_time(row.get('checkedAt'))}",
            "color": "blue" if row.get("checkedAt") else "lightgrey",
        })


class GitHub:
    def __init__(self, saved):
        self.saved = saved
        self.responses = {}

    def get(self, path, select, allow_404=False):
        if path in self.responses:
            return self.responses[path]
        # Only retain the metadata needed across runs, including bounded tag/HEAD lookups.
        old = self.saved.get(path, {})
        headers = {"Accept": "application/vnd.github+json", "User-Agent": "Frysuni-nix-repo"}
        if token := os.environ.get("GH_TOKEN"):
            headers["Authorization"] = f"Bearer {token}"
        if old.get("etag"):
            headers["If-None-Match"] = old["etag"]
        request = urllib.request.Request("https://api.github.com/" + path, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                result = select(json.load(response))
                self.saved[path] = {"etag": response.headers.get("ETag"), "result": result}
        except urllib.error.HTTPError as error:
            if error.code == 304:
                result = old["result"]
            elif error.code == 404 and allow_404:
                result = None
            else:
                raise
        self.responses[path] = result
        return result


def asset_list(release):
    return {
        "tag": release["tag_name"],
        "date": release["published_at"],
        "assets": [
            {"name": a["name"], "url": a["browser_download_url"], "digest": a.get("digest")}
            for a in release["assets"]
        ],
    }


def choose(spec, release, head, release_sha, ahead):
    use_head = spec.get("head") and (not release or not spec.get("asset") or (ahead or 0) > 5)
    if use_head:
        return {
            "kind": "head",
            "sha": head,
            "version": f"unstable-{head[:12]}",
            "url": f"https://github.com/{spec['repo']}/archive/{head}.tar.gz",
        }

    if not release or not release_sha:
        raise ValueError("No eligible upstream release")

    matches = [asset for asset in release["assets"] if re.fullmatch(spec["asset"], asset["name"])]
    if len(matches) != 1:
        raise ValueError(f"{release['tag']} has {len(matches)} matching release assets")
    asset = matches[0]
    return {
        "kind": "release",
        "sha": release_sha,
        "tag": release["tag"],
        "version": release["tag"].removeprefix("v"),
        "url": asset["url"],
        "digest": asset["digest"],
    }


def quote(ref):
    return urllib.parse.quote(ref, safe="")


def plan(site, selected, force):
    state = read(site / ".state.json", {"packages": {}, "http": {}})
    state["http"] = {k: v for k, v in state["http"].items() if "/compare/" not in k}
    # Comparison pairs are immutable. Keep only pairs needed by the current poll.
    github = GitHub(state["http"])
    published = read(PUBLISHED, {})
    candidates = []
    failed = False
    run_url = os.environ.get("GITHUB_SERVER_URL", "https://github.com") + "/" + os.environ.get(
        "GITHUB_REPOSITORY", "Frysuni/nix-repo"
    ) + "/actions/runs/" + os.environ.get("GITHUB_RUN_ID", "")
    for name, spec in CATALOG.items():
        if selected and name != selected:
            continue
        row = state["packages"].setdefault(name, {})
        current = published.get(name, {})
        row["published"] = {key: val for key, val in current.items() if key in ("version", "publishedAt", "releaseUrl")}
        row["attemptedAt"] = NOW.isoformat()
        if row.get("status") in ("building", "verifying"):
            row["status"] = "error"
            row["message"] = "Previous workflow ended before publication"
        try:
            repo = "repos/" + spec["repo"]
            branch = spec.get("branch") or github.get(repo, lambda value: value["default_branch"])
            head = github.get(f"{repo}/commits/{quote(branch)}", lambda value: value["sha"])
            if spec.get("channel") == "nightly":
                release = github.get(
                    f"{repo}/releases?per_page=30",
                    lambda values: next((
                        asset_list(value) for value in values
                        if value["prerelease"] and value["tag_name"].endswith("-nightly")
                    ), None),
                )
            else:
                release = github.get(f"{repo}/releases/latest", asset_list, allow_404=True)
            tag = release["tag"] if release else None
            release_sha = github.get(f"{repo}/commits/{quote(tag)}", lambda value: value["sha"]) if tag else None
            ahead = None
            if release_sha and spec.get("integration") != "steam":
                comparison = github.get(
                    f"{repo}/compare/{release_sha}...{head}?per_page=1",
                    lambda value: (value["ahead_by"], value["behind_by"]), allow_404=True,
                )
                ahead = comparison[0] if comparison and comparison[1] == 0 else None
            row["upstream"] = {"repo": spec["repo"], "release": tag, "head": head, "ahead": ahead, "branch": branch}
            row["checkedAt"] = NOW.isoformat()
            source = choose(spec, release, head, release_sha, ahead)
            directory = spec.get("directory", name)
            recipe = run("git", "ls-tree", "-r", "HEAD", "flake.nix", "flake.lock", "lib", f"packages/{directory}")
            recipe = "\n".join(line for line in recipe.splitlines() if not line.endswith("/source.json"))
            builder = {
                "python-archive": "ci/build-serena.py",
                "nix-bundle": "ci/build-nix-bundle.py",
            }.get(spec.get("head"), "ci/build.py")
            # Pin the immutable upstream source and the recipe as separate inputs.
            identity = {
                "source": source, "recipe": recipe, "spec": spec,
                **({"builder": run("git", "hash-object", builder)}
                   if spec.get("mirror", True) else {"mirror": False}),
                **({"appimageBuilder": run("git", "hash-object", "ci/build-codex-appimage.sh")}
                   if source["kind"] == "head" and spec.get("head") == "appimage" else {}),
                **({"gradleBuilder": run("git", "hash-object", "ci/build-faf-client.sh")}
                   if source["kind"] == "head" and spec.get("head") == "gradle" else {}),
            }
            fingerprint = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()[:20]
            if not force and current.get("fingerprint") == fingerprint:
                row.update(status="distributing", message="")
                continue
            if not force and current.get("kind") == "head" and source["kind"] == "release" and current.get("sha") != release_sha:
                monotonic = github.get(
                    f"{repo}/compare/{current['sha']}...{release_sha}?per_page=1",
                    lambda value: not value["behind_by"], allow_404=True,
                )
                if not monotonic:
                    row.update(status="distributing", message="Waiting for a release containing the published revision")
                    continue
            last_build = row.get("lastBuildAt")
            if not force and last_build:
                age = NOW - datetime.fromisoformat(last_build)
                if (source["kind"] == "head" or row.get("fingerprint") == fingerprint) and age < timedelta(hours=2):
                    continue
            row.update(status="building", message="", fingerprint=fingerprint, lastBuildAt=NOW.isoformat(), runUrl=run_url)
            candidates.append({
                "name": name,
                "directory": directory,
                "source": source,
                "headMode": spec.get("head"),
                "repo": spec["repo"],
                "fingerprint": fingerprint,
                **{key: spec[key] for key in ("mainProgram", "integration", "args", "mirror") if key in spec},
            })
        except (OSError, subprocess.CalledProcessError, ValueError, KeyError) as error:
            row.update(status="error", message=str(error), runUrl=run_url)
            failed = True
            print(f"{name}: {error}", flush=True)

    # Prevent a growing lookup cache from accumulating one entry per historical tag.
    state["http"] = {k: v for k, v in state["http"].items() if k in github.responses or "/commits/" not in k}
    public_status(site, state)
    write(Path("plan.json"), candidates)
    return candidates, failed


def self_test():
    spec = {"repo": "example/app", "asset": r"^app\.tgz$", "head": "nix"}
    release = {"tag": "v1.2.3", "assets": [{"name": "app.tgz", "url": "https://example.org/app.tgz", "digest": "sha256:123"}]}
    assert choose(spec, release, "head", "tag", 5)["kind"] == "release"
    assert choose(spec, release, "head", "tag", 6)["kind"] == "head"
    assert choose({**spec, "head": None}, release, "head", "tag", 99)["kind"] == "release"
    assert choose({"repo": "test/serena", "head": "upstream"}, release, "head", "tag", 0)["sha"] == "head"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--site", type=Path, default=Path("site"))
    parser.add_argument("--package", choices=CATALOG)
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    self_test()
    if not args.self_test:
        candidates, failed = plan(args.site, args.package, args.force)
        print(json.dumps(candidates, separators=(",", ":")))
        raise SystemExit(1 if failed else 0)

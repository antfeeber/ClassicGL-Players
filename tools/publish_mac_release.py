#!/usr/bin/env python3
"""Publish a verified ClassicGL Mac player archive, without shell substitution."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

REPO = "antfeeber/ClassicGL-Players"
TAG = "mac-crossplay-test"
ARCHES = dict(arm64="Apple-Silicon", x86_64="Intel")
NOTES = ("Native Apple Silicon and Intel player packages are added after their "
         "compilation and package checks pass. These are ad-hoc signed, not "
         "notarized. Real Mac gameplay and Windows crossplay still require hardware testing.")

def gh(*args, check=True, capture=False):
    return subprocess.run(["gh", "release", *args, "--repo", REPO],
                          check=check, capture_output=capture, text=True)

def release_assets():
    result = gh("view", TAG, "--json", "assets", check=False, capture=True)
    if result.returncode:
        return None
    data = json.loads(result.stdout)
    return dict((a["name"], a) for a in data["assets"])

def ensure_release():
    if release_assets() is not None:
        return
    gh("create", TAG, "--prerelease", "--latest=false", "--title",
       "ClassicGL macOS preview", "--notes", NOTES, check=False)
    if release_assets() is None:
        raise RuntimeError("Cannot read or create the public Mac preview release")

def hash_file(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def match_archive(path, size, sha):
    if path.stat().st_size != size or hash_file(path) != sha:
        raise RuntimeError("Verified archive length or SHA-256 mismatch")

def download(name, directory):
    path = directory / name
    path.unlink(missing_ok=True)
    gh("download", TAG, "--pattern", name, "--dir", str(directory))
    if not path.is_file():
        raise RuntimeError("Expected downloaded asset is missing: " + name)
    return path

def publish(directory, arch, expected_commit):
    feed = directory / ("mac-update-" + arch + ".json")
    data = json.loads(feed.read_text(encoding="utf-8"))
    version = data["version"]
    digest = data["sha256"]
    size = data["bytes"]
    name = "ClassicGL-Mac-%s-%s.zip" % (arch, version)
    alias_name = "ClassicGL-Mac-%s.zip" % ARCHES[arch]
    if (data["schema"] != 1 or data["platform"] != "macos-" + arch
        or not isinstance(version, str) or not re.fullmatch(r"[1-9][0-9]{0,15}", version)
        or not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest)
        or not isinstance(size, int) or not 0 < size <= 512 * 1024 * 1024
        or data["commit"] != expected_commit or data["filename"] != name):
        raise ValueError("Invalid verified Mac update manifest")
    archive = directory / name
    match_archive(archive, size, digest)
    with tempfile.TemporaryDirectory(prefix="classicgl-publish-") as temp:
        tmp = Path(temp)
        alias = directory / alias_name
        if alias.is_file():
            match_archive(alias, size, digest)
        else:
            alias = tmp / alias_name
            shutil.copyfile(archive, alias)
            match_archive(alias, size, digest)
        ensure_release()
        assets = release_assets()
        if assets is None:
            raise RuntimeError("Cannot enumerate Mac release assets")
        if feed.name in assets:
            old = json.loads(download(feed.name, tmp).read_text(encoding="utf-8"))["version"]
            if not isinstance(old, str) or not re.fullmatch(r"[1-9][0-9]{0,15}", old):
                raise ValueError("Invalid existing update feed")
            if int(old) > int(version):
                raise RuntimeError("Refusing to downgrade the current Mac update feed")
        # Immutable versioned ZIP first. A retry may find an already-uploaded ZIP.
        if name in assets:
            match_archive(download(name, tmp), size, digest)
        else:
            gh("upload", TAG, str(archive))
        # Update the stable alias and feed only after the immutable ZIP exists.
        gh("upload", TAG, str(alias), "--clobber")
        gh("upload", TAG, str(feed), "--clobber")
        final_assets = release_assets()
        if final_assets is None:
            raise RuntimeError("Cannot confirm publication")
        for item, expected_size in ((name, size), (alias_name, size), (feed.name, feed.stat().st_size)):
            if item not in final_assets or final_assets[item]["size"] != expected_size:
                raise RuntimeError("Missing or incorrectly sized release asset: " + item)
        # Check the public feed, including the exact immutable URL/hash.
        if download(feed.name, tmp).read_bytes() != feed.read_bytes():
            raise RuntimeError("Published update manifest differs from verified manifest")
    print("Verified public download: " + alias_name, flush=True)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("distribution", type=Path)
    ap.add_argument("--arch", choices=ARCHES, required=True)
    ap.add_argument("--commit", required=True)
    args = ap.parse_args()
    if not re.fullmatch(r"[a-f0-9]{40}", args.commit):
        ap.error("invalid private source revision")
    if not os.environ.get("GH_TOKEN"):
        ap.error("missing repository release token")
    # Recover from brief GitHub API/upload failures in the existing runner.
    for attempt in range(3):
        try:
            publish(args.distribution.resolve(), args.arch, args.commit)
            return
        except (subprocess.CalledProcessError, RuntimeError) as exc:
            if attempt == 2:
                raise
            print("Publication attempt failed; retrying in the same runner: " + str(exc), flush=True)
            time.sleep(5 * (attempt + 1))

if __name__ == "__main__":
    main()

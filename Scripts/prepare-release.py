"""Prepare the macOS bundle version and release notes in an Actions checkout."""

import argparse
import os
import plistlib
import re
import subprocess
from pathlib import Path


VERSION = r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"
SWIFT_VERSION = re.compile(r'^([ \t]*static let current = ")(' + VERSION + r')(")$', re.MULTILINE)


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def version_of_tag(tag):
    match = re.fullmatch("v" + VERSION, tag)
    return tuple(map(int, match.groups())) if match else None


def is_ancestor(ancestor, descendant):
    status = subprocess.run(["git", "merge-base", "--is-ancestor", ancestor, descendant]).returncode
    if status not in (0, 1):
        raise RuntimeError(f"Could not compare {ancestor} and {descendant}")
    return status == 0


def release_notes(tag, previous_tag):
    changelog = Path("CHANGELOG.md").read_text(encoding="utf-8")
    heading = re.compile(rf"^##[ \t]+{re.escape(tag)}[ \t]*\n(.*?)(?=^##[ \t]+|\Z)", re.MULTILINE | re.DOTALL)
    entry = heading.search(changelog)
    if entry and entry[1].strip():
        return entry[1].strip()

    history = f"{previous_tag}..HEAD" if previous_tag else "HEAD"
    changes = git("log", "--format=- %s (`%h`)", history)
    return f"### Alterações\n\n{changes}"


def main(published_tags):
    swift_path = Path("Sources/AnotAI/Support/AppVersion.swift")
    plist_path = Path("Support/Info.plist")
    swift_source = swift_path.read_text(encoding="utf-8")
    plist = plistlib.loads(plist_path.read_bytes())

    match = SWIFT_VERSION.search(swift_source)
    if not match or plist["CFBundleShortVersionString"] != match[2]:
        raise ValueError("AppVersion.current and CFBundleShortVersionString must match.")
    source_version = tuple(map(int, match[2].split(".")))

    tags = {
        tag: version for tag in git("tag", "--list", "v*").splitlines()
        if (version := version_of_tag(tag)) is not None
    }
    current_tags = git("tag", "--points-at", "HEAD", "v*").splitlines()
    existing_version = max((tags[tag] for tag in current_tags if tag in tags), default=None)
    highest = max(tags.values(), default=None)
    if existing_version is not None:
        version = existing_version
    elif highest is not None and highest >= source_version:
        version = (*highest[:2], highest[2] + 1)
    else:
        version = source_version
    version = ".".join(map(str, version))
    tag = f"v{version}"

    published = [t for t in set(published_tags) if t in tags and t != tag]
    previous_tag = max(
        (t for t in published if is_ancestor(t, "HEAD")),
        key=tags.get, default=None
    )
    # A delayed run can still publish its build, while Latest stays on newer code.
    latest = not any(is_ancestor("HEAD", t) and not is_ancestor(t, "HEAD") for t in published)

    swift_path.write_text(SWIFT_VERSION.sub(lambda m: f'{m[1]}{version}"', swift_source, count=1), encoding="utf-8")
    plist["CFBundleShortVersionString"] = version
    plist["CFBundleVersion"] = str(int(plist["CFBundleVersion"]) + int(os.environ["GITHUB_RUN_NUMBER"]))
    plist_path.write_bytes(plistlib.dumps(plist, sort_keys=False))

    notes = Path("build/release-notes.md")
    notes.parent.mkdir(exist_ok=True)
    notes.write_text(release_notes(tag, previous_tag) + "\n", encoding="utf-8")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as outputs:
        print(f"tag={tag}", file=outputs)
        print(f"asset=anotAI-{tag}.zip", file=outputs)
        print(f"latest={str(latest).lower()}", file=outputs)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("published_tags", type=Path)
    args = parser.parse_args()
    main(args.published_tags.read_text(encoding="utf-8").splitlines())

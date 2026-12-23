#!/usr/bin/env python3
# [MISE] description="Check the editor extension pins against the marketplace"
# [USAGE] flag "--write" help="Raise each pin that is behind, instead of failing"

"""Check the development container's extension pins against the marketplace.

`.devcontainer/devcontainer.json` pins every VS Code extension it installs,
so that two developers on one commit run the same linters. A pin with no
updater is a freeze, and Renovate cannot be that updater: it has no datasource
for the Visual Studio Marketplace, and its custom datasources send only GET
requests, which the marketplace's extension query does not accept. Open VSX
answers GET requests but does not carry Microsoft's extensions.

So this asks the marketplace itself, in one query, for every pinned
extension's versions, and compares each pin with the newest release that is
not marked as a pre-release. It fails when a pin is behind, when a pin names a
version the marketplace does not list as a stable release, when an extension
is missing from the answer, and when the marketplace cannot be reached or
answers in a shape this does not recognise: a check that could not look has
not passed.

With --write it raises each pin that is behind in place, and still fails on
everything else.

The scheduled `extensions` job of `.github/workflows/devcontainer.yml` runs
it.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.request
from typing import Any

# The file's own location, not MISE_PROJECT_ROOT, which every child inherits.
ROOT = pathlib.Path(__file__).resolve().parents[3]
CONFIG = ROOT / ".devcontainer" / "devcontainer.json"

# The marketplace's extension query. EXTENSIONS_QUERY_URL replaces it for the
# tests, which answer from a local server.
QUERY_URL = os.environ.get(
    "EXTENSIONS_QUERY_URL",
    "https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery",
)
# filterType 7 matches an extension by its full name. Flags 1 and 16 ask for
# every version and each version's properties, which is where the pre-release
# marker is.
FILTER_BY_NAME = 7
FLAGS = 1 | 16
PRE_RELEASE = "Microsoft.VisualStudio.Code.PreRelease"

# A pin is "publisher.name@major.minor.patch" inside a JSON string.
PIN = re.compile(r'"(?P<id>[A-Za-z0-9][\w-]*\.[A-Za-z0-9][\w.-]*)@(?P<version>[^"]+)"')
VERSION = re.compile(r"\d+(?:\.\d+)*")


def extensions_block(text: str) -> str:
    """Return the text of the `extensions` array, or exit when there is none."""
    match = re.search(r'"extensions"\s*:\s*\[(?P<body>[^\]]*)\]', text)
    if match is None:
        sys.exit(f"FAIL: {CONFIG.relative_to(ROOT)} declares no extensions array to check")
    return match.group("body")


def pins(text: str) -> list[tuple[str, str]]:
    """Return each pinned extension and its version, in file order."""
    body = extensions_block(text)
    entries = re.findall(r'"[^"]*"', body)
    found = [(m.group("id"), m.group("version")) for m in PIN.finditer(body)]
    if len(found) != len(entries):
        unpinned = [e for e in entries if PIN.fullmatch(e) is None]
        sys.exit(f"FAIL: extensions without an exact pin: {', '.join(unpinned)}")
    return found


def version_key(version: str) -> tuple[int, ...] | None:
    """Return a version as a tuple of integers, or None when it is not one."""
    if VERSION.fullmatch(version) is None:
        return None
    return tuple(int(part) for part in version.split("."))


def query(identifiers: list[str]) -> list[dict[str, Any]]:
    """Ask the marketplace for every version of each extension, or exit."""
    payload = {
        "filters": [
            {
                "criteria": [{"filterType": FILTER_BY_NAME, "value": i} for i in identifiers],
                "pageSize": len(identifiers),
            },
        ],
        "flags": FLAGS,
    }
    request = urllib.request.Request(
        QUERY_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Accept": "application/json;api-version=7.2-preview.1",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            body: bytes = response.read()
    except (urllib.error.URLError, OSError) as error:
        sys.exit(f"FAIL: the marketplace could not be reached, so no pin was checked: {error}")
    try:
        answer = json.loads(body)
        found: list[dict[str, Any]] = answer["results"][0]["extensions"]
    except (ValueError, KeyError, IndexError, TypeError) as error:
        sys.exit(f"FAIL: the marketplace answered in a shape this does not recognise: {error!r}")
    return found


def stable_versions(extension: dict[str, Any]) -> list[str]:
    """Return the extension's versions that are not marked as pre-releases."""
    stable: list[str] = []
    for entry in extension.get("versions", []):
        properties = entry.get("properties") or []
        marked = any(p.get("key") == PRE_RELEASE and p.get("value") == "true" for p in properties)
        version = str(entry.get("version", ""))
        if not marked and version_key(version) is not None:
            stable.append(version)
    return stable


def identifier(extension: dict[str, Any]) -> str:
    """Return the extension's full name, publisher first, in lower case."""
    publisher = extension.get("publisher", {}).get("publisherName", "")
    return f"{publisher}.{extension.get('extensionName', '')}".lower()


def classify(
    pinned: list[tuple[str, str]], answers: dict[str, dict[str, Any]]
) -> tuple[int, list[tuple[str, str, str]], list[str]]:
    """Sort the pins into current, behind (with the release to move to), and defects."""
    failures: list[str] = []
    behind: list[tuple[str, str, str]] = []
    current = 0
    for ext_id, version in pinned:
        extension = answers.get(ext_id.lower())
        if extension is None:
            failures.append(f"{ext_id}: the marketplace does not list it")
            continue
        stable = stable_versions(extension)
        if not stable:
            failures.append(f"{ext_id}: the marketplace lists no stable release")
            continue
        latest = max(stable, key=lambda v: version_key(v) or ())
        if version not in stable:
            failures.append(f"{ext_id}@{version}: not a stable release the marketplace lists")
        elif version_key(version) == version_key(latest):
            current += 1
        else:
            behind.append((ext_id, version, latest))
    return current, behind, failures


def main() -> int:
    """Compare every pin with its latest stable release; raise them with --write."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="raise each pin that is behind")
    args = parser.parse_args()

    text = CONFIG.read_text(encoding="utf-8")
    pinned = pins(text)
    if not pinned:
        sys.exit(f"FAIL: {CONFIG.relative_to(ROOT)} pins no extensions; there is nothing to check")

    answers = {identifier(e): e for e in query([i for i, _ in pinned])}
    current, behind, failures = classify(pinned, answers)

    if args.write:
        for ext_id, version, latest in behind:
            text = text.replace(f'"{ext_id}@{version}"', f'"{ext_id}@{latest}"', 1)
            print(f"raised {ext_id} from {version} to {latest}")
        if behind:
            CONFIG.write_text(text, encoding="utf-8")
        current += len(behind)
    else:
        failures.extend(
            f"{e}@{v}: behind its latest stable release, {latest}" for e, v, latest in behind
        )

    for failure in failures:
        print(f"  {failure}", file=sys.stderr)
    total = len(pinned)
    if failures or current != total:
        print(
            f"FAIL: {current} of {total} extension pin(s) are at their latest stable release; "
            "run: mise run devcontainer:extensions --write",
            file=sys.stderr,
        )
        return 1
    print(f"OK: all {total} extension pin(s) are at their latest stable marketplace release")
    return 0


if __name__ == "__main__":
    sys.exit(main())

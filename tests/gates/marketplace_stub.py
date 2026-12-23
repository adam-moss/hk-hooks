#!/usr/bin/env python3
"""A stand-in for the Visual Studio Marketplace's extension query, for the tests.

It answers the one POST that devcontainer:extensions sends, for the extensions
named in a devcontainer.json: each is listed at the version it is pinned to
and no other, except the one named by --newer, which also has a later stable
release and a later pre-release. The port it chose is written to the file
named by --port-file once it is listening, and it runs until it is killed.
"""

from __future__ import annotations

import argparse
import http.server
import json
import pathlib
import re

PIN = re.compile(r'"(?P<id>[A-Za-z0-9][\w-]*\.[A-Za-z0-9][\w.-]*)@(?P<version>\d+(?:\.\d+)*)"')
PRE_RELEASE = "Microsoft.VisualStudio.Code.PreRelease"


def bump(version: str) -> str:
    """Return the version with its last number raised by one."""
    parts = version.split(".")
    parts[-1] = str(int(parts[-1]) + 1)
    return ".".join(parts)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    parser.add_argument("--port-file", required=True)
    parser.add_argument("--newer", default="")
    args = parser.parse_args()

    pins = {m["id"]: m["version"] for m in PIN.finditer(pathlib.Path(args.config).read_text())}

    def extension(ext_id: str, version: str) -> dict[str, object]:
        publisher, name = ext_id.split(".", 1)
        versions: list[dict[str, object]] = [{"version": version, "properties": []}]
        if ext_id.lower() == args.newer.lower():
            versions.insert(0, {"version": bump(version), "properties": []})
            versions.insert(
                0,
                {
                    "version": bump(bump(version)),
                    "properties": [{"key": PRE_RELEASE, "value": "true"}],
                },
            )
        return {
            "publisher": {"publisherName": publisher},
            "extensionName": name,
            "versions": versions,
        }

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self) -> None:  # the name http.server looks for
            length = int(self.headers.get("Content-Length", "0"))
            asked = json.loads(self.rfile.read(length))
            wanted = {c["value"].lower() for c in asked["filters"][0]["criteria"]}
            found = [extension(i, v) for i, v in pins.items() if i.lower() in wanted]
            body = json.dumps({"results": [{"extensions": found}]}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format: str, *args: object) -> None:
            return

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    pathlib.Path(args.port_file).write_text(str(server.server_address[1]))
    server.serve_forever()


if __name__ == "__main__":
    main()

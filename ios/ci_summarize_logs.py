#!/usr/bin/env python3
"""Summarize iOS CI build logs after a failed workflow step."""
from pathlib import Path
import os
import re

LOGS = ["moltenvk-dependencies.log", "moltenvk-ios.log", "moltenvk-iossim.log", "configure.log", "launcher-build.log", "runtime-build.log", "device-configure.log", "device-build.log", "configure-simulator.log", "launcher-simulator.log", "runtime-simulator.log", "launcher-device.log"]
PATTERNS = [
    re.compile(r"(?:^|\s)(?:fatal error:|error:|CMake Error|FAILED:|undefined symbols?\s*:|ld: error:|clang: error:)", re.I),
    re.compile(r"\b(?:FAILURE|FAILED|BUILD FAILED)\b", re.I),
    re.compile(r"Undefined symbols for architecture", re.I),
    re.compile(r"Error Domain=", re.I),
]

def main():
    lines_out = ["# iOS CI failure diagnostics", ""]
    found = 0
    for filename in LOGS:
        path = Path(filename)
        if not path.exists():
            continue
        lines = path.read_text(errors="replace").splitlines()
        hits = [i for i, line in enumerate(lines) if any(p.search(line) for p in PATTERNS)]
        if not hits:
            continue
        lines_out.extend([f"## {filename} ({len(hits)} matches)", ""])
        selected = set()
        for index in hits:
            selected.update(range(max(0, index - 2), min(len(lines), index + 3)))
        previous = -2
        for index in sorted(selected):
            if index > previous + 1:
                lines_out.append("...")
            lines_out.append(f"{index + 1}: {lines[index]}")
            previous = index
            found += 1
        lines_out.append("")
    if not found:
        lines_out += ["No matching compiler/linker/CMake error lines were found in available logs.", "", "Check the failed GitHub Actions step and its exit code; failure may be outside these log files."]
    report = "\n".join(lines_out)
    Path("ci-diagnostics.txt").write_text(report + "\n")
    Path(os.environ.get("GITHUB_STEP_SUMMARY", "ci-diagnostics-summary.md")).write_text(report + "\n")
    print(report)

if __name__ == "__main__":
    main()

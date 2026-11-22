#!/usr/bin/env python3
"""Summarize iOS CI compiler, linker, CMake, and warning diagnostics."""
from pathlib import Path
import os
import re

LOGS = [
    "moltenvk-dependencies.log",
    "moltenvk-ios.log",
    "moltenvk-iossim.log",
    "configure.log",
    "launcher-build.log",
    "runtime-build.log",
    "device-configure.log",
    "device-build.log",
    "configure-simulator.log",
    "launcher-simulator.log",
    "runtime-simulator.log",
    "launcher-device.log",
]

ERROR_PATTERNS = [
    re.compile(r"(?:fatal error:|error:|CMake Error|ld: error:)", re.I),
    re.compile(
        r"(?:Undefined symbols for architecture|undefined symbols?\s*:|"
        r"undefined reference|undefined symbol|ld: symbol\(s\) not found)",
        re.I,
    ),
    re.compile(r"^\s*(?:FAILED:|FAILURE:|The following build commands failed:)", re.I),
    re.compile(r"\bBUILD FAILED\b", re.I),
    re.compile(r"Error Domain=", re.I),
]

WARNING_PATTERNS = [
    re.compile(r"\bwarning:", re.I),
    re.compile(r"##\[warning\]", re.I),
    re.compile(r"\bDeprecationWarning:", re.I),
]


def matching_indices(lines, patterns):
    """Return line indices matching any pattern, once per line."""
    return [
        index
        for index, line in enumerate(lines)
        if any(pattern.search(line) for pattern in patterns)
    ]


def render_error_context(lines, hits):
    """Render merged context, preserving complete linker undefined-symbol blocks."""
    selected = set()
    for index in hits:
        selected.update(range(max(0, index - 2), min(len(lines), index + 4)))
        if "Undefined symbols for architecture" in lines[index]:
            end = index + 1
            while end < len(lines) and not re.search(
                r"ld: symbol\(s\) not found|clang\+\+: error: linker command failed",
                lines[end],
                re.I,
            ):
                end += 1
            selected.update(range(index, min(len(lines), end + 1)))

    output = []
    previous = -2
    for index in sorted(selected):
        if index > previous + 1:
            output.append("...")
        output.append(f"{index + 1}: {lines[index]}")
        previous = index
    return output


def collect_diagnostics(lines):
    """Return (error_indices, warning_indices) for a log."""
    return (
        matching_indices(lines, ERROR_PATTERNS),
        matching_indices(lines, WARNING_PATTERNS),
    )


def main():
    report = ["# iOS CI diagnostics", ""]
    total_errors = 0
    total_warnings = 0

    for filename in LOGS:
        path = Path(filename)
        if not path.exists():
            continue

        lines = path.read_text(errors="replace").splitlines()
        errors, warnings = collect_diagnostics(lines)
        total_errors += len(errors)
        total_warnings += len(warnings)

        if errors:
            report.extend([f"## Errors: {filename} ({len(errors)} matches)", ""])
            report.extend(render_error_context(lines, errors))
            report.append("")

        if warnings:
            report.extend([f"## Warnings: {filename} ({len(warnings)} matches)", ""])
            report.extend(f"{index + 1}: {lines[index]}" for index in warnings)
            report.append("")

    report[1:1] = [
        f"Error matches: {total_errors}",
        f"Warning matches: {total_warnings}",
        "",
    ]

    if total_errors == 0:
        report.extend(
            [
                "No matching compiler/linker/CMake error lines were found in available logs.",
                "Check the failed workflow step and exit code; failure may be outside these logs.",
                "",
            ]
        )
    if total_warnings == 0:
        report.extend(["No warning lines were found in available logs.", ""])

    output = "\n".join(report)
    Path("ci-diagnostics.txt").write_text(output + "\n")
    Path(os.environ.get("GITHUB_STEP_SUMMARY", "ci-diagnostics-summary.md")).write_text(
        output + "\n"
    )
    print(output)


if __name__ == "__main__":
    main()

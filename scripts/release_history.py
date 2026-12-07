#!/usr/bin/env python3

import json
import sys
from pathlib import Path


HISTORY_LIMIT = 50


def update_history(history, version, changelog):
    if not isinstance(history, list):
        raise ValueError("Release history must be a list")
    if not isinstance(version, str) or not version.isascii() or not version.isdigit():
        raise ValueError("Release version must contain only ASCII digits")

    seen = set()
    for entry in history:
        if (
            not isinstance(entry, dict)
            or not isinstance(entry.get("version"), str)
            or not entry["version"].isascii()
            or not entry["version"].isdigit()
            or not isinstance(entry.get("changelog"), str)
            or entry["version"] in seen
        ):
            raise ValueError("Invalid or duplicate release history entry")
        seen.add(entry["version"])

    return (
        [{"version": version, "changelog": changelog}]
        + [entry for entry in history if entry["version"] != version]
    )[:HISTORY_LIMIT]


def render_history(history):
    return "\n\n".join(
        f"## Build No. {entry['version']}\n\n{entry['changelog'].strip()}"
        for entry in history
    ).rstrip() + "\n"


def main():
    if len(sys.argv) != 6:
        raise SystemExit("Usage: release_history.py HISTORY VERSION CHANGELOG OUTPUT NEXT_HISTORY")
    history_path = Path(sys.argv[1])
    version = sys.argv[2]
    changelog_path, output_path, next_history_path = map(Path, sys.argv[3:])
    try:
        history = update_history(
            json.loads(history_path.read_text(encoding="utf-8")),
            version,
            changelog_path.read_text(encoding="utf-8"),
        )
        output_path.write_text(render_history(history), encoding="utf-8")
        next_history_path.write_text(
            json.dumps(history, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
    except (OSError, ValueError) as error:
        raise SystemExit(f"Failed to prepare release history: {error}") from error


if __name__ == "__main__":
    main()

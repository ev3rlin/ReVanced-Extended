#!/usr/bin/env python3

import json
import re
import sys
from datetime import date
from pathlib import Path


DRAFT_HEADER = re.compile(r"## (\d{4}-\d{2}-\d{2})")
PUBLISHED_HEADER = re.compile(r"## Build No\. ([0-9]+) \((\d{4}-\d{2}-\d{2})\)")


def prepare(notes, version):
    if not version.isascii() or not version.isdigit():
        raise ValueError("Release version must contain only ASCII digits")

    updated = []
    new_entries = []
    body = []
    draft_date = None
    has_header = False

    def finish_entry():
        if draft_date is not None:
            text = "".join(body).strip()
            if not text:
                raise ValueError(f"Release note for {draft_date} has no text")
            new_entries.append(text)

    for line in notes.splitlines(keepends=True):
        header = line.rstrip("\r\n")
        if header.startswith("##") and not header.startswith("###"):
            finish_entry()
            draft = DRAFT_HEADER.fullmatch(header)
            published = PUBLISHED_HEADER.fullmatch(header)
            if not draft and not published:
                raise ValueError(f"Invalid release note header: {header}")
            entry_date = draft.group(1) if draft else published.group(2)
            try:
                date.fromisoformat(entry_date)
            except ValueError as error:
                raise ValueError(f"Invalid release note date: {entry_date}") from error
            draft_date = entry_date if draft else None
            body = []
            has_header = True
            if draft:
                line = f"## Build No. {version} ({entry_date})" + line[len(header):]
        elif not has_header:
            if line.strip():
                raise ValueError("Release note text must follow a dated header")
        elif draft_date is not None:
            body.append(line)
        updated.append(line)
    finish_entry()

    new_text = "\n".join(
        line for entry in new_entries for line in entry.splitlines() if line.strip()
    )
    return (new_text + "\n" if new_text else "", "".join(updated))


def main():
    if len(sys.argv) != 6:
        raise SystemExit("Usage: release_notes.py NOTES VERSION OUTPUT UPDATED GUARD")
    notes_path = Path(sys.argv[1])
    version = sys.argv[2]
    output_path, updated_path, guard_path = map(Path, sys.argv[3:])
    try:
        notes = notes_path.read_text(encoding="utf-8")
        text, updated = prepare(notes, version)
        output_path.write_text(text, encoding="utf-8")
        updated_path.write_text(updated, encoding="utf-8")
        guard_path.write_text(
            json.dumps(
                {"version": version, "original": notes, "published": updated},
                ensure_ascii=False,
                indent=2,
            ) + "\n",
            encoding="utf-8",
        )
    except (OSError, ValueError) as error:
        raise SystemExit(f"Failed to prepare release notes: {error}") from error


if __name__ == "__main__":
    main()

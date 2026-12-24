#!/usr/bin/env python3
"""Fail closed when asset sources are not documented in the license register."""
import argparse
import json
import sys
from pathlib import Path
from urllib.parse import urlparse

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--sources", required=True)
    parser.add_argument("--licenses", required=True)
    args = parser.parse_args()
    try:
        entries = json.loads(Path(args.sources).read_text(encoding="utf-8"))
        licenses = Path(args.licenses).read_text(encoding="utf-8").lower()
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read asset metadata: {exc}")
        return 2
    if not isinstance(entries, list) or not entries:
        print("ERROR: asset source manifest must be a non-empty JSON array")
        return 2
    errors, seen = [], set()
    for entry in entries:
        if not isinstance(entry, list) or len(entry) != 2:
            errors.append(f"invalid source record: {entry!r}")
            continue
        path, url = entry
        if not isinstance(path, str) or not isinstance(url, str):
            errors.append(f"non-string path or URL: {entry!r}")
            continue
        if path in seen:
            errors.append(f"duplicate destination: {path}")
        seen.add(path)
        parsed = urlparse(url)
        if parsed.scheme != "https" or not parsed.netloc:
            errors.append(f"{path}: source must be HTTPS")
        name = Path(path).stem.lower().removeprefix("polyhaven_").replace("_", " ")
        if name not in licenses:
            errors.append(f"{path}: missing named entry in ASSET_LICENSES.md")
    if errors:
        print("ASSET VALIDATION FAILED")
        for error in errors:
            print(f" - {error}")
        return 1
    print(f"Validated {len(entries)} HTTPS asset source records.")
    print("Manual review is still required to confirm downloaded bytes match the named licensed asset.")
    return 0

if __name__ == "__main__":
    sys.exit(main())

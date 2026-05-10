#!/usr/bin/env python3
import json
import os
import sys
import tempfile
from pathlib import Path


def read_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def atomic_write(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(dir=path.parent, prefix=path.name, suffix=".tmp")
    try:
      with os.fdopen(fd, "w", encoding="utf-8") as handle:
          json.dump(payload, handle, indent=2, sort_keys=True)
          handle.write("\n")
      os.replace(tmp_path, path)
    finally:
      if os.path.exists(tmp_path):
          os.unlink(tmp_path)


def parse_value(raw: str):
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return raw


def cmd_get(path: Path, key: str) -> int:
    print(read_json(path).get(key, ""))
    return 0


def cmd_update(path: Path, key: str, raw_value: str) -> int:
    payload = read_json(path)
    payload[key] = parse_value(raw_value)
    atomic_write(path, payload)
    return 0


def cmd_create(path: Path, raw_payload: str) -> int:
    atomic_write(path, json.loads(raw_payload))
    return 0


def main(argv: list[str]) -> int:
    command = argv[1]
    path = Path(argv[2])
    if command == "get":
        return cmd_get(path, argv[3])
    if command == "update":
        return cmd_update(path, argv[3], argv[4])
    if command == "create":
        return cmd_create(path, argv[3])
    raise SystemExit(f"Unsupported command: {command}")


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))


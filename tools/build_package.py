#!/usr/bin/env python3
"""Build a deterministic Merlin Clash offline package from the current source."""

from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import tarfile
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[1]
SOURCE_ROOT = REPO_ROOT / "src" / "merlinclash"


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def executable_mode(relative: Path) -> bool:
    posix = relative.as_posix()
    return (
        relative.suffix == ".sh"
        or posix in {"bin/clash", "bin/subconverter"}
    )


def tar_info(name: str, *, directory: bool, size: int = 0, mode: int = 0o644) -> tarfile.TarInfo:
    info = tarfile.TarInfo(name + ("/" if directory and not name.endswith("/") else ""))
    info.type = tarfile.DIRTYPE if directory else tarfile.REGTYPE
    info.mode = 0o755 if directory else mode
    info.uid = 0
    info.gid = 0
    info.uname = "root"
    info.gname = "root"
    info.mtime = 0
    info.size = 0 if directory else size
    return info


def build(output: Path) -> None:
    if not SOURCE_ROOT.is_dir():
        raise SystemExit(f"source directory not found: {SOURCE_ROOT}")
    output = output.resolve()
    if output.exists():
        raise SystemExit(f"refusing to overwrite existing file: {output}")
    output.parent.mkdir(parents=True, exist_ok=True)

    directories = sorted(
        (path for path in SOURCE_ROOT.rglob("*") if path.is_dir()),
        key=lambda path: path.relative_to(SOURCE_ROOT).as_posix(),
    )
    files = sorted(
        (path for path in SOURCE_ROOT.rglob("*") if path.is_file()),
        key=lambda path: path.relative_to(SOURCE_ROOT).as_posix(),
    )

    with output.open("xb") as raw_output:
        with gzip.GzipFile(
            filename="",
            mode="wb",
            fileobj=raw_output,
            compresslevel=9,
            mtime=0,
        ) as gzip_output:
            with tarfile.open(fileobj=gzip_output, mode="w", format=tarfile.GNU_FORMAT) as archive:
                archive.addfile(tar_info("merlinclash", directory=True))
                for path in directories:
                    relative = path.relative_to(SOURCE_ROOT)
                    archive.addfile(tar_info(f"merlinclash/{relative.as_posix()}", directory=True))
                for path in files:
                    relative = path.relative_to(SOURCE_ROOT)
                    payload = path.read_bytes()
                    mode = 0o755 if executable_mode(relative) else 0o644
                    info = tar_info(
                        f"merlinclash/{relative.as_posix()}",
                        directory=False,
                        size=len(payload),
                        mode=mode,
                    )
                    archive.addfile(info, io.BytesIO(payload))

    print(f"package={output}")
    print(f"bytes={output.stat().st_size}")
    print(f"sha256={sha256_file(output)}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    build(args.output)


if __name__ == "__main__":
    main()


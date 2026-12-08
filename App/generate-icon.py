#!/usr/bin/env python3
from pathlib import Path
from struct import pack
from subprocess import check_output
from tempfile import TemporaryDirectory

ASSET_DIR = Path(__file__).resolve().parent

# The macOS ICNS container uses different tags for 1x and Retina representations.
REPRESENTATIONS = (
    (b"icp4", 16), (b"ic11", 32),
    (b"icp5", 32), (b"ic12", 64),
    (b"ic07", 128), (b"ic13", 256),
    (b"ic08", 256), (b"ic14", 512),
    (b"ic09", 512), (b"ic10", 1024),
)


def main():
    images = {
        size: check_output(["rsvg-convert", "-w", str(size), "-h", str(size), ASSET_DIR / "AppIcon.svg"])
        for size in sorted({size for _, size in REPRESENTATIONS})
    }
    chunks = b"".join(
        pack(">4sI", tag, len(images[size]) + 8) + images[size]
        for tag, size in REPRESENTATIONS
    )
    with TemporaryDirectory(dir=ASSET_DIR) as scratch:
        output = Path(scratch) / "AppIcon.icns"
        output.write_bytes(pack(">4sI", b"icns", len(chunks) + 8) + chunks)
        output.replace(ASSET_DIR / output.name)


if __name__ == "__main__":
    main()

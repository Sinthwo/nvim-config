"""Check bundled images or the contents of a custom wallpaper folder."""

import argparse
from pathlib import Path
import struct
import zlib


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def verify_png(data):
    if not data.startswith(PNG_SIGNATURE):
        raise ValueError("expected PNG signature")

    offset = len(PNG_SIGNATURE)
    while offset + 12 <= len(data):
        size, kind = struct.unpack_from(">I4s", data, offset)
        if offset == len(PNG_SIGNATURE) and (kind != b"IHDR" or size != 13):
            raise ValueError("invalid PNG header")
        crc_offset = offset + 8 + size
        if crc_offset + 4 > len(data):
            raise ValueError("truncated PNG chunk")

        expected_crc = struct.unpack_from(">I", data, crc_offset)[0]
        if zlib.crc32(data[offset + 4:crc_offset]) != expected_crc:
            raise ValueError(f"invalid PNG checksum for {kind!r}")

        offset = crc_offset + 4
        if kind == b"IEND":
            if size != 0 or offset != len(data):
                raise ValueError("invalid PNG end")
            return

    raise ValueError("missing PNG end")


def verify_jpeg(data):
    if not data.startswith(b"\xff\xd8\xff"):
        raise ValueError("expected JPEG signature")
    if not data.endswith(b"\xff\xd9"):
        raise ValueError("missing JPEG end marker")


def verify_gif(data):
    if len(data) < 14 or data[:6] not in (b"GIF87a", b"GIF89a"):
        raise ValueError("expected a GIF header")
    if 0 in struct.unpack_from("<HH", data, 6) or data[-1:] != b";":
        raise ValueError("invalid GIF dimensions or trailer")


def verify_bmp(data):
    if len(data) < 26 or not data.startswith(b"BM"):
        raise ValueError("expected a BMP header")
    size, offset = struct.unpack_from("<IxxxxI", data, 2)
    if size != len(data) or not 26 <= offset < size:
        raise ValueError("invalid BMP file size or pixel offset")


def verify_webp(data):
    if len(data) < 20 or data[:4] != b"RIFF" or data[8:12] != b"WEBP":
        raise ValueError("expected a WebP container")
    if struct.unpack_from("<I", data, 4)[0] + 8 != len(data):
        raise ValueError("invalid WebP container size")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", nargs="?", type=Path, help="custom wallpaper folder")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    coding = root / "nvim-code"
    folder = args.folder.resolve() if args.folder else coding / "backgrounds"
    checks = {
        ".png": verify_png,
        ".jpg": verify_jpeg,
        ".jpeg": verify_jpeg,
        ".gif": verify_gif,
        ".bmp": verify_bmp,
        ".webp": verify_webp,
    }
    wallpapers = [
        path for path in folder.rglob("*")
        if path.is_file() and path.suffix.lower() in checks
    ]
    if not wallpapers:
        print(f"FAIL: No supported wallpapers found in {folder}")
        return 1

    paths = sorted(wallpapers)
    if args.folder is None:
        paths.append(coding / "dashboard-logo.png")
    errors = []
    for path in paths:
        try:
            checks[path.suffix.lower()](path.read_bytes())
        except (OSError, ValueError) as error:
            label = path.relative_to(folder if args.folder else root)
            errors.append(f"{label}: {error}")

    if errors:
        print("\n".join(errors))
        print(f"FAIL: {len(errors)} of {len(paths)} image files")
        return 1

    print(f"PASS: {len(paths)} image files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Check whether an OpenType/TrueType font covers every character used in a Godot project.

Uses Python 3 standard library ONLY (parses SFNT cmap format 4 and format 12 tables directly).

Usage:
    python tools/check_glyphs.py --font assets/fonts/NotoSansSC-Subset.otf [--project .] [--include-tests]
"""

from __future__ import annotations

import argparse
import pathlib
import struct
import sys

SKIP_DIRS = {".godot", ".git", "build", "test_outputs", "__pycache__"}
SOURCE_EXTS = {".gd", ".tscn", ".tres"}


def read_font_codepoints(font_path: pathlib.Path) -> set[int]:
    """Return all Unicode codepoints mapped in a TTF/OTF font's cmap table."""
    data = font_path.read_bytes()
    if len(data) < 12:
        raise ValueError(f"Font file too small: {font_path}")

    sfnt_version, num_tables = struct.unpack_from(">IH", data, 0)
    if sfnt_version not in (0x00010000, 0x4F54544F):  # TrueType or OTTO (CFF)
        raise ValueError(f"Unsupported SFNT header 0x{sfnt_version:08X} in {font_path}")

    cmap_offset = None
    for i in range(num_tables):
        rec_off = 12 + i * 16
        tag = data[rec_off : rec_off + 4]
        offset = struct.unpack_from(">I", data, rec_off + 8)[0]
        if tag == b"cmap":
            cmap_offset = offset
            break
    if cmap_offset is None:
        raise ValueError(f"No cmap table found in {font_path}")

    _, num_subtables = struct.unpack_from(">HH", data, cmap_offset)
    codepoints: set[int] = set()

    for i in range(num_subtables):
        sub_rec = cmap_offset + 4 + i * 8
        platform_id, encoding_id, sub_offset = struct.unpack_from(">HHI", data, sub_rec)
        # Prefer Unicode (0) or Windows Unicode BMP/UCS-4 (3, 1 / 3, 10)
        if not (platform_id == 0 or (platform_id == 3 and encoding_id in (1, 10))):
            continue
        pos = cmap_offset + sub_offset
        fmt = struct.unpack_from(">H", data, pos)[0]

        if fmt == 4:
            seg_count = struct.unpack_from(">H", data, pos + 6)[0] // 2
            end_codes_pos = pos + 14
            start_codes_pos = end_codes_pos + seg_count * 2 + 2
            id_delta_pos = start_codes_pos + seg_count * 2
            id_range_pos = id_delta_pos + seg_count * 2
            for s in range(seg_count):
                end_code = struct.unpack_from(">H", data, end_codes_pos + s * 2)[0]
                start_code = struct.unpack_from(">H", data, start_codes_pos + s * 2)[0]
                if start_code == 0xFFFF and end_code == 0xFFFF:
                    continue
                id_delta = struct.unpack_from(">h", data, id_delta_pos + s * 2)[0]
                id_range_off = struct.unpack_from(">H", data, id_range_pos + s * 2)[0]
                for cp in range(start_code, end_code + 1):
                    if id_range_off == 0:
                        gid = (cp + id_delta) & 0xFFFF
                    else:
                        gid_addr = id_range_pos + s * 2 + id_range_off + (cp - start_code) * 2
                        if gid_addr + 2 > len(data):
                            gid = 0
                        else:
                            gid = struct.unpack_from(">H", data, gid_addr)[0]
                            if gid != 0:
                                gid = (gid + id_delta) & 0xFFFF
                    if gid != 0:
                        codepoints.add(cp)

        elif fmt == 12:
            num_groups = struct.unpack_from(">I", data, pos + 12)[0]
            grp_pos = pos + 16
            for g in range(num_groups):
                start_char, end_char, start_gid = struct.unpack_from(">III", data, grp_pos + g * 12)
                for offset_i in range(end_char - start_char + 1):
                    if start_gid + offset_i != 0:
                        codepoints.add(start_char + offset_i)

    return codepoints


def collect_project_chars(project_dir: pathlib.Path, include_tests: bool = False) -> set[str]:
    chars: set[str] = set()
    for p in project_dir.rglob("*"):
        if not p.is_file() or p.suffix not in SOURCE_EXTS:
            continue
        rel_parts = set(p.relative_to(project_dir).parts)
        if rel_parts & SKIP_DIRS:
            continue
        if not include_tests and "tests" in rel_parts:
            continue
        text = p.read_text(encoding="utf-8", errors="replace")
        for ch in text:
            cp = ord(ch)
            # Ignore ASCII control chars (newline, tab, CR) and BOM
            if cp < 0x20 or cp == 0x7F or cp == 0xFEFF:
                continue
            chars.add(ch)
    return chars


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Verify font glyph coverage for Godot project sources.")
    parser.add_argument("--font", required=True, help="Path to .ttf/.otf font file.")
    parser.add_argument("--project", default=str(repo_root), help="Godot project root directory.")
    parser.add_argument("--include-tests", action="store_true", help="Also scan tests/*.gd characters.")
    args = parser.parse_args()

    font_path = pathlib.Path(args.font).resolve()
    project_dir = pathlib.Path(args.project).resolve()
    if not font_path.is_file():
        print(f"ERROR: font not found: {font_path}", file=sys.stderr)
        return 2

    covered = read_font_codepoints(font_path)
    used_chars = collect_project_chars(project_dir, include_tests=args.include_tests)
    cjk_chars = [c for c in used_chars if 0x4E00 <= ord(c) <= 0x9FFF]
    missing = sorted([c for c in used_chars if ord(c) not in covered], key=ord)

    print(f"Font: {font_path} ({font_path.stat().st_size:,} bytes, {len(covered):,} glyphs in cmap)")
    print(f"Scanned: {project_dir} (include_tests={args.include_tests})")
    print(f"Unique chars: {len(used_chars)} (CJK ideographs: {len(cjk_chars)})")
    print(f"Missing chars: {len(missing)}")

    if missing:
        preview = ", ".join(f"{repr(c)} (U+{ord(c):04X})" for c in missing[:50])
        print(f"MISSING: {preview}")
        return 1
    print("OK: 100% character coverage verified.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

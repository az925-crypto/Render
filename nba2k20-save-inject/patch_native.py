#!/usr/bin/env python3
"""Patch the NBA2K20 native library to control player/cloth quality.

The mod menu and the game's video settings can raise the player LOD at runtime.
These in-place .text patches make the chosen setting permanent, including in
MyCareer, without moving any code (the mod menu's hard-coded offsets stay valid).

Config (environment variables):
  PLAYER_LOD        0 = do not patch (use the game setting), 1..4 = force it
  CLOTH_MODE        "static" = force the no-cloth-sim path, "default" = leave it
  SKIP_HEIGHT_POPUP 1/0 = skip the PlayerLod==1 height-edit popup

Patches (ARM64, file offset == virtual address in .text):
  0xf1bdf8  VideoSettings_GetPlayerLod  -> return PLAYER_LOD
  0xde6c18  GlobalData_SetPlayerLod     -> always store 1 (static cloth path)
  0xe9944c  CareerCreateHeight handler  -> skip the PlayerLod==1 popup

Usage: patch_native.py <base.apk> <out.so>
"""
import os
import sys
import zipfile

SO_ENTRY = "lib/arm64-v8a/libnba2k20_clean_opt.so"
NOP = bytes.fromhex("1f2003d5")
RET = bytes.fromhex("c0035fd6")
GET_PLAYER_LOD_ORIG = bytes.fromhex("48c200d008213891000540b9c0035fd6")
SET_PLAYER_LOD_ORIG = bytes.fromhex("f303002a")
POPUP_BRANCH_ORIG = bytes.fromhex("21010054")


def movz_w0(value: int) -> bytes:
    """movz w0, #value (0..65535), little-endian."""
    return (0x52800000 | (value << 5)).to_bytes(4, "little")


def env_bool(name: str, default: str) -> bool:
    return os.environ.get(name, default).strip().lower() in ("1", "yes", "true", "on")


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    apk_path, out_path = sys.argv[1], sys.argv[2]

    player_lod = int(os.environ.get("PLAYER_LOD", "1"))
    cloth_mode = os.environ.get("CLOTH_MODE", "static").strip().lower()
    skip_popup = env_bool("SKIP_HEIGHT_POPUP", "1")

    if not 0 <= player_lod <= 4:
        print(f"PLAYER_LOD must be 0..4, got {player_lod}", file=sys.stderr)
        return 2
    if cloth_mode not in ("static", "default"):
        print(f"CLOTH_MODE must be static/default, got {cloth_mode}", file=sys.stderr)
        return 2

    with zipfile.ZipFile(apk_path) as zf:
        try:
            data = zf.read(SO_ENTRY)
        except KeyError:
            print(f"missing {SO_ENTRY} in {apk_path}", file=sys.stderr)
            return 1

    print(
        f"== native lib: {len(data)} bytes "
        f"(player_lod={player_lod} cloth_mode={cloth_mode} skip_popup={int(skip_popup)})"
    )
    buf = bytearray(data)

    # Always check that the base is the version these offsets were derived from.
    if bytes(buf[0xF1BDF8 : 0xF1BDF8 + 16]) != GET_PLAYER_LOD_ORIG:
        print("unexpected VideoSettings_GetPlayerLod bytes", file=sys.stderr)
        return 1
    if bytes(buf[0xDE6C18 : 0xDE6C18 + 4]) != SET_PLAYER_LOD_ORIG:
        print("unexpected GlobalData_SetPlayerLod bytes", file=sys.stderr)
        return 1
    if bytes(buf[0xE9944C : 0xE9944C + 4]) != POPUP_BRANCH_ORIG:
        print("unexpected CareerCreateHeight branch bytes", file=sys.stderr)
        return 1

    if player_lod:
        patch = movz_w0(player_lod) + NOP + NOP + RET
        buf[0xF1BDF8 : 0xF1BDF8 + 16] = patch
        print(f"  0xf1bdf8: VideoSettings_GetPlayerLod -> {player_lod}")
    else:
        print("  0xf1bdf8: VideoSettings_GetPlayerLod left untouched")

    if cloth_mode == "static":
        buf[0xDE6C18 : 0xDE6C18 + 4] = bytes.fromhex("f3030032")
        print("  0xde6c18: GlobalData_SetPlayerLod -> 1 (static cloth path)")
    else:
        print("  0xde6c18: GlobalData_SetPlayerLod left untouched")

    if player_lod == 1 and skip_popup:
        buf[0xE9944C : 0xE9944C + 4] = bytes.fromhex("09000014")
        print("  0xe9944c: CareerCreateHeight popup -> skipped")
    else:
        print("  0xe9944c: CareerCreateHeight popup left untouched")

    with open(out_path, "wb") as fh:
        fh.write(buf)
    print(f"== wrote {out_path} ({len(buf)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

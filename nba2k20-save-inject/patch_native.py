#!/usr/bin/env python3
"""Patch the NBA2K20 native library for the v4 save.

Config (environment variables):
  PLAYER_LOD        0 = do not patch (use the game setting), 1..4 = force it
  CLOTH_MODE        "static" = force the no-cloth-sim path, "default" = leave it
  SKIP_HEIGHT_POPUP 1/0 = skip the PlayerLod==1 height-edit popup

v4 patches (ARM64, file offset == virtual address in .text):
  0xf1bdf8  VideoSettings_GetPlayerLod      -> return PLAYER_LOD
  0xde6c18  GlobalData_SetPlayerLod         -> always store 1 (static cloth path)
  0xe9944c  CareerCreateHeight handler      -> skip the PlayerLod==1 popup
  0x10eb358 USERDATA_MYPLAYER::Deserialize -> height hook (170.18 cm)
  0x10ecd1c USERDATA_MYPLAYER::DeserializeWithMeta
                                            -> height hook (170.18 cm)
  0xe61e28  MemoryCard_AutoLoadRoster       -> load the city roster by name

The two deserialize hooks run the original PLAYERDATA deserializer, then write
170.18 into PLAYERDATA.height (this+0x18).  The save file still contains the
same value for the MyPlayer roster record, so both the profile and the career
save end up at 170.18 cm.

The autoload hook points the roster autoload at
`OVERALL2K NBA2K27 CITY COURT NEW CF.ROS`, which SaveInstaller writes to the
game's files directory.  The original code reads that name from a runtime
AutoSave info block; the string lives in an unused zero-filled data cave.

Usage: patch_native.py <base.apk> <out.so>
"""
import os
import struct
import sys
import zipfile

SO_ENTRY = "lib/arm64-v8a/libnba2k20_clean_opt.so"

# --- v3 quality patches -----------------------------------------------------
GET_PLAYER_LOD_OFF = 0xF1BDF8
GET_PLAYER_LOD_ORIG = bytes.fromhex("48c200d008213891000540b9c0035fd6")
SET_PLAYER_LOD_OFF = 0xDE6C18
SET_PLAYER_LOD_ORIG = bytes.fromhex("f303002a")
POPUP_BRANCH_OFF = 0xE9944C
POPUP_BRANCH_ORIG = bytes.fromhex("21010054")

# --- v4 height hooks --------------------------------------------------------
# USERDATA_MYPLAYER::Deserialize / DeserializeWithMeta both call the PLAYERDATA
# deserializer first.  Replace those calls with a call to our cave stubs.
DESER_CALL_OFF = 0x10EB358
DESER_CALL_TARGET = 0xB7C390          # PLAYERDATA::Deserialize
META_CALL_OFF = 0x10ECD1C
META_CALL_TARGET = 0xB7F800           # PLAYERDATA::DeserializeWithMeta

CAVE = 0x1CE6074                       # 0x58 zero bytes before cms_get0_enveloped
HOOK_SIZE = 28                         # 7 instructions
HEIGHT_WORD = 0x432A2E15               # 170.18f

# --- v4 roster autoload -----------------------------------------------------
AUTOLOAD_LDR_OFF = 0xE61E28
AUTOLOAD_LDR_ORIG = bytes.fromhex("030840f9")  # ldr x3, [x0, #0x10]
ROSTER_NAME = "OVERALL2K NBA2K27 CITY COURT NEW CF.ROS"
ROSTER_STR_OFF = 0x1F9B498             # 0x100 unused zero bytes
ROSTER_STR = ROSTER_NAME.encode("utf-16le") + b"\x00\x00"

NOP = bytes.fromhex("1f2003d5")
RET = bytes.fromhex("c0035fd6")


def movz_w(rd: int, imm16: int) -> bytes:
    return (0x52800000 | ((imm16 & 0xFFFF) << 5) | rd).to_bytes(4, "little")


def movk_w(rd: int, imm16: int, shift: int) -> bytes:
    hw = shift // 16
    if shift not in (0, 16):
        raise ValueError("movk shift must be 0 or 16")
    return (0x72800000 | (hw << 21) | ((imm16 & 0xFFFF) << 5) | rd).to_bytes(4, "little")


def str_w(rt: int, rn: int, offset: int) -> bytes:
    if offset % 4 or not 0 <= offset // 4 < 0x1000:
        raise ValueError("bad str offset")
    return (0xB9000000 | ((offset // 4) << 10) | (rn << 5) | rt).to_bytes(4, "little")


def bl(src: int, dst: int) -> bytes:
    delta = dst - src
    if delta % 4 or not -(1 << 27) <= delta < (1 << 27):
        raise ValueError(f"bl out of range: {src:#x} -> {dst:#x}")
    return (0x94000000 | ((delta >> 2) & 0x03FFFFFF)).to_bytes(4, "little")


def decode_bl(word: bytes, src: int) -> int:
    value = int.from_bytes(word, "little")
    if value & 0xFC000000 != 0x94000000:
        raise ValueError("not a bl")
    imm = value & 0x03FFFFFF
    if imm & 0x02000000:
        imm -= 0x04000000
    return src + imm * 4


def adrp_add(rd: int, target: int, pc: int) -> bytes:
    page_delta = ((target & ~0xFFF) - (pc & ~0xFFF)) >> 12
    if not -(1 << 20) <= page_delta < (1 << 20):
        raise ValueError("adrp out of range")
    immlo = page_delta & 3
    immhi = (page_delta >> 2) & 0x7FFFF
    adrp = 0x90000000 | (immlo << 29) | (immhi << 5) | rd
    add = 0x91000000 | ((target & 0xFFF) << 10) | (rd << 5) | rd
    return adrp.to_bytes(4, "little") + add.to_bytes(4, "little")


def height_hook(original: int, at: int) -> bytes:
    """Call the original PLAYERDATA deserializer, then force height."""
    body = bytearray()
    body += struct.pack("<I", 0xA9BF7BFD)          # stp x29, x30, [sp, #-0x10]!
    body += bl(at + len(body), original)
    body += movz_w(9, HEIGHT_WORD & 0xFFFF)
    body += movk_w(9, HEIGHT_WORD >> 16, 16)
    body += str_w(9, 20, 0x18)                     # str w9, [x20, #0x18]
    body += struct.pack("<I", 0xA8C17BFD)          # ldp x29, x30, [sp], #0x10
    body += RET
    if len(body) != HOOK_SIZE:
        raise AssertionError("unexpected hook size")
    return bytes(body)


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

    # Every patch is checked against the exact base-library bytes first.
    if bytes(buf[GET_PLAYER_LOD_OFF:GET_PLAYER_LOD_OFF + 16]) != GET_PLAYER_LOD_ORIG:
        print("unexpected VideoSettings_GetPlayerLod bytes", file=sys.stderr)
        return 1
    if bytes(buf[SET_PLAYER_LOD_OFF:SET_PLAYER_LOD_OFF + 4]) != SET_PLAYER_LOD_ORIG:
        print("unexpected GlobalData_SetPlayerLod bytes", file=sys.stderr)
        return 1
    if bytes(buf[POPUP_BRANCH_OFF:POPUP_BRANCH_OFF + 4]) != POPUP_BRANCH_ORIG:
        print("unexpected CareerCreateHeight branch bytes", file=sys.stderr)
        return 1
    if decode_bl(bytes(buf[DESER_CALL_OFF:DESER_CALL_OFF + 4]), DESER_CALL_OFF) != DESER_CALL_TARGET:
        print("unexpected USERDATA_MYPLAYER::Deserialize call", file=sys.stderr)
        return 1
    if decode_bl(bytes(buf[META_CALL_OFF:META_CALL_OFF + 4]), META_CALL_OFF) != META_CALL_TARGET:
        print("unexpected USERDATA_MYPLAYER::DeserializeWithMeta call", file=sys.stderr)
        return 1
    if bytes(buf[AUTOLOAD_LDR_OFF:AUTOLOAD_LDR_OFF + 4]) != AUTOLOAD_LDR_ORIG:
        print("unexpected MemoryCard_AutoLoadRoster filename load", file=sys.stderr)
        return 1

    hook_a = CAVE
    hook_b = CAVE + HOOK_SIZE
    if any(buf[CAVE:CAVE + 2 * HOOK_SIZE]):
        print("height hook cave is not empty", file=sys.stderr)
        return 1
    if any(buf[ROSTER_STR_OFF:ROSTER_STR_OFF + len(ROSTER_STR)]):
        print("roster string cave is not empty", file=sys.stderr)
        return 1
    if ROSTER_STR_OFF <= CAVE + 2 * HOOK_SIZE < ROSTER_STR_OFF + len(ROSTER_STR):
        print("cave ranges overlap", file=sys.stderr)
        return 1

    if player_lod:
        patch = movz_w(0, player_lod) + NOP + NOP + RET
        buf[GET_PLAYER_LOD_OFF:GET_PLAYER_LOD_OFF + 16] = patch
        print(f"  0xf1bdf8: VideoSettings_GetPlayerLod -> {player_lod}")
    else:
        print("  0xf1bdf8: VideoSettings_GetPlayerLod left untouched")

    if cloth_mode == "static":
        buf[SET_PLAYER_LOD_OFF:SET_PLAYER_LOD_OFF + 4] = bytes.fromhex("f3030032")
        print("  0xde6c18: GlobalData_SetPlayerLod -> 1 (static cloth path)")
    else:
        print("  0xde6c18: GlobalData_SetPlayerLod left untouched")

    if player_lod == 1 and skip_popup:
        buf[POPUP_BRANCH_OFF:POPUP_BRANCH_OFF + 4] = bytes.fromhex("09000014")
        print("  0xe9944c: CareerCreateHeight popup -> skipped")
    else:
        print("  0xe9944c: CareerCreateHeight popup left untouched")

    buf[hook_a:hook_a + HOOK_SIZE] = height_hook(DESER_CALL_TARGET, hook_a)
    buf[hook_b:hook_b + HOOK_SIZE] = height_hook(META_CALL_TARGET, hook_b)
    buf[DESER_CALL_OFF:DESER_CALL_OFF + 4] = bl(DESER_CALL_OFF, hook_a)
    buf[META_CALL_OFF:META_CALL_OFF + 4] = bl(META_CALL_OFF, hook_b)
    print(f"  0x10eb358: USERDATA_MYPLAYER::Deserialize -> height 170.18")
    print(f"  0x10ecd1c: USERDATA_MYPLAYER::DeserializeWithMeta -> height 170.18")

    buf[ROSTER_STR_OFF:ROSTER_STR_OFF + len(ROSTER_STR)] = ROSTER_STR
    buf[AUTOLOAD_LDR_OFF:AUTOLOAD_LDR_OFF + 8] = adrp_add(3, ROSTER_STR_OFF, AUTOLOAD_LDR_OFF)
    print(f"  0xe61e28: MemoryCard_AutoLoadRoster -> {ROSTER_NAME}")

    with open(out_path, "wb") as fh:
        fh.write(buf)
    print(f"== wrote {out_path} ({len(buf)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

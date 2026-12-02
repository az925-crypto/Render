#!/usr/bin/env python3
# Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
"""Turn a stock chess.com bundle into a patched, self-signed split set.

The mod is injected as a ContentProvider declared in the manifest, a dex with
the panel/engine code, and Stockfish itself as lib/arm64-v8a/libzertex.so
(chess.com sets extractNativeLibs=true, which is the only place Android 10+
still lets an app execute a binary from).

Splits cannot be merged into the base APK: their resources live in a separate
resource table, so the output is the patched base plus every original split
re-signed with the same key. Install them with `adb install-multiple`.
"""
import argparse
import hashlib
import os
import re
import shutil
import sys
import time
import urllib.request
import zipfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import apkzip
import apksign
from axml_patch import RES_XML_START_ELEMENT, Manifest, patch, rename_package

PROVIDER_CLASS = "com.zertex.mod.ModProvider"
PROVIDER_AUTHORITY = "com.zertex.mod.init"
CLONE_PACKAGE = "com.chess.mod"
CLONE_LABEL = "Chess Mod"
STOCKFISH_NAME = "lib/arm64-v8a/libzertex.so"
STOCKFISH_SHA256 = "ffd8fc2004d3d19f9fdab95d84c92709aea92e8d3af405eda0b281b23cf1daf8"
STOCKFISH_URL = ("https://github.com/az925-crypto/Render/releases/download/"
                 "chesscom-mod-v1.0.0/libstockfish.so")
SIGNATURE_SUFFIXES = (".SF", ".RSA", ".DSA", ".EC")
CACHE = os.path.join(os.path.expanduser("~"), ".cache", "chesscom-mod")

VERSION = "2.6"
AUTHOR = "Zertex"
REPO = "https://github.com/az925-crypto/Render"
LICENSE_NAME = "assets/zertex-license.txt"
LICENSE_PATH = os.path.join(HERE, "LICENSE")
if not os.path.isfile(LICENSE_PATH):
    # Running build_mod.py straight from the repo, not the packed payload.
    LICENSE_PATH = os.path.join(os.path.dirname(HERE), "LICENSE")


def log(message):
    print("[chesscom-mod] " + message, flush=True)


def fail(message):
    print("[chesscom-mod] error: " + message, file=sys.stderr, flush=True)
    sys.exit(1)


def human(size):
    for unit in ("B", "KB", "MB", "GB"):
        if size < 1024 or unit == "GB":
            return "%.1f %s" % (size, unit) if unit != "B" else "%d B" % size
        size /= 1024.0


def package_name(manifest_raw):
    manifest = Manifest(manifest_raw)
    for chunk in manifest.chunks:
        if chunk.type != RES_XML_START_ELEMENT or manifest.element_name(chunk) != "manifest":
            continue
        for attr in manifest.attributes(chunk):
            if manifest.pool.get(attr["name"]) == "package":
                return manifest.pool.get(attr["data"])
    return None


def android_boolean(manifest_raw, attribute):
    manifest = Manifest(manifest_raw)
    for chunk in manifest.chunks:
        if chunk.type != RES_XML_START_ELEMENT or manifest.element_name(chunk) != "application":
            continue
        for attr in manifest.attributes(chunk):
            if manifest.pool.get(attr["name"]) == attribute:
                return bool(attr["data"])
    return None


def is_signature_file(name):
    if name == "stamp-cert-sha256" or name == "META-INF/MANIFEST.MF":
        return True
    return name.startswith("META-INF/") and name.endswith(SIGNATURE_SUFFIXES)


# -- inputs --------------------------------------------------------------
def find_splits(base, explicit):
    if explicit:
        if os.path.isdir(explicit):
            return sorted(os.path.join(explicit, name) for name in os.listdir(explicit)
                          if name.endswith(".apk") and name.startswith("split_"))
        return list(explicit)
    folder = os.path.dirname(os.path.abspath(base))
    return sorted(os.path.join(folder, name) for name in os.listdir(folder)
                  if name.startswith("split_") and name.endswith(".apk"))


def next_dex_name(names):
    highest = 0
    for name in names:
        if not name.startswith("classes") or not name.endswith(".dex"):
            continue
        middle = name[7:-4]
        if middle == "":
            number = 1
        elif middle.isdigit():
            number = int(middle)
        else:
            continue
        highest = max(highest, number)
    return "classes%d.dex" % (highest + 1)


def stockfish_path(explicit):
    if explicit:
        if not os.path.isfile(explicit):
            fail("stockfish tidak ditemukan: " + explicit)
        return explicit
    os.makedirs(CACHE, exist_ok=True)
    target = os.path.join(CACHE, "libstockfish.so")
    if os.path.isfile(target):
        with open(target, "rb") as fp:
            digest = hashlib.sha256(fp.read()).hexdigest()
        if digest == STOCKFISH_SHA256:
            return target
        log("cache stockfish rusak, unduh ulang")
        os.unlink(target)
    log("mengunduh stockfish arm64 (%s)" % STOCKFISH_URL)
    try:
        with urllib.request.urlopen(STOCKFISH_URL, timeout=300) as response, \
                open(target + ".part", "wb") as out:
            shutil.copyfileobj(response, out, 1 << 20)
    except Exception as exc:
        fail("gagal mengunduh stockfish: %s\n"
             "unduh manual lalu jalankan dengan --stockfish <file>" % exc)
    with open(target + ".part", "rb") as fp:
        digest = hashlib.sha256(fp.read()).hexdigest()
    if digest != STOCKFISH_SHA256:
        os.unlink(target + ".part")
        fail("sha256 stockfish tidak cocok: " + digest)
    os.replace(target + ".part", target)
    return target


def dex_path():
    for name in ("classes.dex", "mod.dex"):
        path = os.path.join(HERE, name)
        if os.path.isfile(path):
            return path
    fail("dex mod tidak ada di payload (build rusak)")


def license_bytes():
    try:
        with open(LICENSE_PATH, "rb") as fp:
            return fp.read()
    except OSError:
        fail("LICENSE tidak ada di payload (build rusak)")


# -- build ---------------------------------------------------------------
def build_base(base, out_path, dex, engine, strip_signatures, clone_package):
    with open(base, "rb") as fp:
        index = apkzip.parse(fp)
    names = [entry.name for entry in index.entries]
    if "AndroidManifest.xml" not in names:
        fail("base.apk tidak punya AndroidManifest.xml")
    with open(base, "rb") as fp:
        index = apkzip.parse(fp)
        for entry in index.entries:
            if entry.name == "AndroidManifest.xml":
                fp.seek(entry.data_offset)
                raw = fp.read(entry.csize)
                if entry.method == 8:
                    raw = zlib.decompress(raw, -15)
                break

    package = package_name(raw)
    if package != "com.chess":
        fail("base.apk bukan com.chess (ditemukan %r)" % package)
    if android_boolean(raw, "extractNativeLibs") is False:
        fail("manifest chess.com mematikan extractNativeLibs; stockfish tidak bisa dijalankan")

    authority = PROVIDER_AUTHORITY if not clone_package else clone_package + ".zertex.init"
    patched = patch(raw, PROVIDER_CLASS, authority, False,
                    clone_package=clone_package,
                    clone_label=CLONE_LABEL if clone_package else None)
    additions = [(next_dex_name(names), dex, False)]
    replacements = {"AndroidManifest.xml": patched}

    license_data = license_bytes()
    if LICENSE_NAME in names:
        replacements[LICENSE_NAME] = license_data
    else:
        additions.append((LICENSE_NAME, license_data, False))

    if STOCKFISH_NAME in names:
        replacements[STOCKFISH_NAME] = engine
    else:
        additions.append((STOCKFISH_NAME, engine, True))

    def drop(name):
        return strip_signatures(name)

    apkzip.rewrite(base, out_path, drop=drop, replace=replacements, add=additions)
    apkzip.verify(out_path)


def build_split(split, out_path, clone_package):
    if not clone_package:
        apkzip.rewrite(split, out_path, drop=is_signature_file)
        return
    with zipfile.ZipFile(split) as source:
        raw = source.read("AndroidManifest.xml")
    renamed = rename_package(raw, clone_package)
    apkzip.rewrite(split, out_path, drop=is_signature_file,
                   replace={"AndroidManifest.xml": renamed})
    with zipfile.ZipFile(out_path) as built:
        package = package_name(built.read("AndroidManifest.xml"))
    if package != clone_package:
        fail("split %s tidak ikut berganti paket (%r)" % (os.path.basename(split), package))


def main(argv):
    log("%s build %s - %s" % (AUTHOR, VERSION, REPO))
    parser = argparse.ArgumentParser(
        prog="chesscom-mod.sh",
        description="Patch the installed chess.com APK with an in-app engine panel.",
        epilog="%s build %s. Original: %s. Keep the credits and LICENSE."
               % (AUTHOR, VERSION, REPO))
    parser.add_argument("--version", action="version",
                        version="chesscom-mod.sh %s (%s) - %s"
                                % (VERSION, AUTHOR, REPO))
    parser.add_argument("--base", required=True, help="base.apk from the chess.com bundle")
    parser.add_argument("--splits", help="folder or list of split_config*.apk files")
    parser.add_argument("--stockfish", help="arm64 stockfish binary (skips the download)")
    parser.add_argument("--out", default="chesscom-mod-out", help="output folder")
    parser.add_argument("--clone", action="store_true",
                        help="pasang berdampingan dengan chess.com asli "
                             "(paket %s)" % CLONE_PACKAGE)
    parser.add_argument("--package", help="id paket untuk --clone (default %s)"
                        % CLONE_PACKAGE)
    parser.add_argument("--install", action="store_true", help="adb install after patching")
    parser.add_argument("--yes", action="store_true", help="do not ask before uninstalling")
    args = parser.parse_args(argv)

    clone_package = None
    if args.clone or args.package:
        clone_package = args.package or CLONE_PACKAGE
        if not re.match(r"^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$", clone_package):
            fail("id paket clone tidak valid: " + clone_package)
        if clone_package == "com.chess":
            fail("id paket clone tidak boleh com.chess")
        if args.out == "chesscom-mod-out":
            args.out = "chesscom-mod-clone-out"

    started = time.time()
    base = os.path.abspath(args.base)
    if not os.path.isfile(base):
        fail("base.apk tidak ditemukan: " + base)
    splits = [path for path in find_splits(base, args.splits) if path != base]
    if not splits:
        fail("split_config*.apk tidak ditemukan di folder yang sama.\n"
             "Patch butuh seluruh bundle (base + split), bukan base saja.")
    abi_split = [path for path in splits if "arm64_v8a" in os.path.basename(path)]
    if not abi_split:
        fail("split arm64-v8a tidak ada; bundle ini tidak bisa dipakai di HP arm64")

    engine = stockfish_path(args.stockfish)
    with open(dex_path(), "rb") as fp:
        dex = fp.read()
    with open(engine, "rb") as fp:
        engine_bytes = fp.read()
    log("base  : %s (%s)" % (os.path.basename(base), human(os.path.getsize(base))))
    log("dex   : sha256 " + hashlib.sha256(dex).hexdigest())
    log("splits: %d" % len(splits))
    log("engine: %s (%s)" % (os.path.basename(engine), human(len(engine_bytes))))
    if clone_package:
        log("clone : %s (chess.com asli tetap bisa dipasang)" % clone_package)

    out = os.path.abspath(args.out)
    os.makedirs(out, exist_ok=True)
    base_out = os.path.join(out, "base.apk")

    log("menulis base + dex + stockfish")
    build_base(base, base_out, dex, engine_bytes, is_signature_file, clone_package)

    log("menandatangani base.apk")
    apksign.sign(base_out, KEY, CERT, PUBLIC)

    outputs = [base_out]
    for split in splits:
        target = os.path.join(out, os.path.basename(split))
        build_split(split, target, clone_package)
        apksign.sign(target, KEY, CERT, PUBLIC)
        outputs.append(target)
        log("  + %s" % os.path.basename(target))

    for path in outputs:
        apkzip.verify(path)
    log("selesai dalam %.1f detik" % (time.time() - started))
    log("output: " + out)
    print()
    if clone_package:
        print("Clone %s bisa dipasang berdampingan dengan chess.com asli." % clone_package)
        print("  adb install-multiple %s" % " ".join(os.path.basename(p) for p in outputs))
        print("  adb uninstall %s   # hanya untuk menghapus clone" % clone_package)
    else:
        print("Pasang (versi asli harus dilepas dulu karena beda tanda tangan):")
        print("  adb uninstall com.chess")
        print("  adb install-multiple %s" % " ".join(os.path.basename(p) for p in outputs))
    print()
    print("Alternatif di HP: buka folder output dengan SAI / split installer.")
    print()
    print("%s build %s - %s" % (AUTHOR, VERSION, REPO))
    print("Jangan hapus kredit. Lihat LICENSE di dalam patcher.")

    if args.install:
        if not args.yes:
            answer = input("Pasang %s sekarang? [y/N] "
                           % (clone_package or "versi mod")).strip().lower()
            if answer != "y":
                log("dibatalkan")
                return 0
        import subprocess
        if clone_package is None:
            subprocess.call(["adb", "uninstall", "com.chess"])
        result = subprocess.call(["adb", "install-multiple"] + outputs)
        if result != 0:
            fail("adb install-multiple gagal (kode %d)" % result)
        log("terpasang")
    return 0


KEYS = os.path.join(HERE, "keystore")
if not os.path.isdir(KEYS):
    # Running build_mod.py straight from the repo, not the packed payload.
    KEYS = os.path.join(os.path.dirname(HERE), "keystore")


def read_key(name):
    with open(os.path.join(KEYS, name), "r") as fp:
        return fp.read()


KEY = read_key("chesscom-mod.key.pem")
CERT = read_key("chesscom-mod.cert.pem")
PUBLIC = read_key("chesscom-mod.pub.pem")

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

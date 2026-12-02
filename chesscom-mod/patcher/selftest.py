#!/usr/bin/env python3
# Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
"""End-to-end check of the patcher: aapt2 -> AXML patch -> zip rewrite -> v2 sign.

Runs on the CI machine (needs aapt2, apksigner and android.jar) and produces a
throwaway APK, so nothing here depends on chess.com's proprietary files.
"""
import argparse
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import apkzip
import apksign
from axml_patch import RES_XML_START_ELEMENT, Manifest, patch, selftest as axml_selftest

MANIFEST = """<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.example.selftest">
    <uses-sdk android:minSdkVersion="28" android:targetSdkVersion="35" />
    <application android:label="selftest" android:extractNativeLibs="true" />
</manifest>
"""


def sdk_root():
    for name in ("ANDROID_HOME", "ANDROID_SDK_ROOT"):
        value = os.environ.get(name)
        if value and os.path.isdir(value):
            return value
    return "/opt/android-sdk"


def sdk_tool(name):
    root = sdk_root()
    builds = os.path.join(root, "build-tools")
    candidates = sorted(os.listdir(builds), reverse=True) if os.path.isdir(builds) else []
    for version in candidates:
        path = os.path.join(builds, version, name)
        if os.path.isfile(path):
            return path
    found = shutil.which(name)
    if found:
        return found
    raise SystemExit("selftest: cannot find %s in %s" % (name, root))


def android_jar():
    root = sdk_root()
    platforms = os.path.join(root, "platforms")
    for name in sorted(os.listdir(platforms), reverse=True):
        path = os.path.join(platforms, name, "android.jar")
        if os.path.isfile(path):
            return path
    raise SystemExit("selftest: android.jar not found under " + platforms)


def run(cmd, **kwargs):
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            universal_newlines=True, **kwargs)
    if result.returncode != 0:
        sys.stderr.write("selftest: command failed: %s\n%s\n" % (" ".join(cmd), result.stdout))
        raise SystemExit(1)
    return result.stdout


def read_entry(path, name):
    with open(path, "rb") as fp:
        index = apkzip.parse(fp)
        for entry in index.entries:
            if entry.name != name:
                continue
            fp.seek(entry.data_offset)
            raw = fp.read(entry.csize)
            return zlib.decompress(raw, -15) if entry.method == 8 else raw
    raise SystemExit("selftest: %s not in %s" % (name, path))


def provider_present(manifest_raw):
    manifest = Manifest(manifest_raw)
    for chunk in manifest.chunks:
        if chunk.type != RES_XML_START_ELEMENT or manifest.element_name(chunk) != "provider":
            continue
        for attr in manifest.attributes(chunk):
            if (manifest.pool.get(attr["name"]) == "name"
                    and manifest.pool.get(attr["data"]) == "com.zertex.mod.ModProvider"):
                return True
    return False


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--dex", default=os.path.join(HERE, "classes.dex"))
    parser.add_argument("--manifest",
                        help="binary AXML to use instead of building one with aapt2")
    args = parser.parse_args(argv)
    if not os.path.isfile(args.dex):
        raise SystemExit("selftest: %s missing, build it with d8 first" % args.dex)

    axml_selftest()

    work = tempfile.mkdtemp(prefix="chesscom-mod-selftest.")
    try:
        unsigned = os.path.join(work, "unsigned.apk")
        if args.manifest:
            with open(args.manifest, "rb") as fp:
                manifest = fp.read()
            with zipfile.ZipFile(unsigned, "w", zipfile.ZIP_STORED) as archive:
                archive.writestr("AndroidManifest.xml", manifest)
                archive.writestr("resources.arsc", b"\0" * 256)
        else:
            source = os.path.join(work, "AndroidManifest.xml")
            with open(source, "w") as fp:
                fp.write(MANIFEST)
            run([sdk_tool("aapt2"), "link", "--manifest", source,
                 "-I", android_jar(), "-o", unsigned])
            manifest = read_entry(unsigned, "AndroidManifest.xml")
        patched = patch(manifest, "com.zertex.mod.ModProvider", "com.zertex.mod.init", False)
        if not provider_present(patched):
            raise SystemExit("selftest: injected provider not found in patched manifest")

        with open(args.dex, "rb") as fp:
            dex = fp.read()
        rebuilt = os.path.join(work, "rebuilt.apk")
        apkzip.rewrite(unsigned, rebuilt, replace={"AndroidManifest.xml": patched},
                       add=[("classes2.dex", dex, False),
                            ("lib/arm64-v8a/libzertex.so", b"\x7fELF" + b"\0" * 4096, True)])
        apkzip.verify(rebuilt)
        with zipfile.ZipFile(rebuilt) as archive:
            if archive.testzip() is not None:
                raise SystemExit("selftest: rewritten zip is corrupt")
            if len(archive.read("classes2.dex")) != len(dex):
                raise SystemExit("selftest: reassembled dex differs in size")

        signed = os.path.join(work, "signed.apk")
        shutil.copyfile(rebuilt, signed)
        key = open(os.path.join(HERE, "..", "keystore", "chesscom-mod.key.pem")).read()
        cert = open(os.path.join(HERE, "..", "keystore", "chesscom-mod.cert.pem")).read()
        public = open(os.path.join(HERE, "..", "keystore", "chesscom-mod.pub.pem")).read()
        apksign.sign(signed, key, cert, public)

        output = run([sdk_tool("apksigner"), "verify", "--min-sdk-version", "28",
                      "--verbose", signed])
        if "Verifies" not in output or "v2 scheme (APK Signature Scheme v2): true" not in output:
            sys.stderr.write(output)
            raise SystemExit("selftest: apksigner rejected the output")

        with open(signed, "rb") as fp:
            index = apkzip.parse(fp)
            stored = {entry.name: entry for entry in index.entries}
        for name in ("AndroidManifest.xml", "classes2.dex",
                     "lib/arm64-v8a/libzertex.so"):
            if name not in stored:
                raise SystemExit("selftest: %s missing from signed APK" % name)
        if stored["lib/arm64-v8a/libzertex.so"].data_offset % 4:
            raise SystemExit("selftest: native library is not 4-byte aligned")
        print("selftest ok: AXML patch + zip rewrite + v2 signature verified")
        return 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

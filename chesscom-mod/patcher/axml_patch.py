#!/usr/bin/env python3
# Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
"""Patch an Android binary manifest without aapt2 or apktool.

The chess.com patcher needs exactly two edits:

  * remove ``android:requiredSplitTypes`` so a base-only install is accepted
    (only used with --single), and
  * add one ``<provider>`` as the last child of ``<application>``.

Every other chunk is copied byte-for-byte, so resource ids, the string pool
order and the rest of the manifest stay intact. The encoder is round-trip
exact on the original file (``--roundtrip``), which is the property that makes
this safe to run on a real APK.
"""
import struct
import sys

RES_STRING_POOL_TYPE = 0x0001
RES_XML_START_NAMESPACE = 0x0100
RES_XML_START_ELEMENT = 0x0102
RES_XML_END_ELEMENT = 0x0103

UTF8_FLAG = 1 << 8

TYPE_STRING = 0x03
TYPE_INT_BOOLEAN = 0x12


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


def i32(b, o):
    return struct.unpack_from("<i", b, o)[0]


def read_uleb(b, o):
    value = shift = 0
    while True:
        x = b[o]
        o += 1
        value |= (x & 0x7F) << shift
        if not x & 0x80:
            return value, o
        shift += 7


def write_uleb(value):
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        if value:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            return bytes(out)


class StringPool:
    def __init__(self, raw):
        self.raw = raw
        self.header_size = u16(raw, 2)
        self.flags = u32(raw, 16)
        self.string_count = u32(raw, 8)
        self.style_count = u32(raw, 12)
        self.strings_start = u32(raw, 20)
        self.utf8 = bool(self.flags & UTF8_FLAG)
        self.offsets = [u32(raw, self.header_size + i * 4) for i in range(self.string_count)]
        self.data = raw[self.strings_start:]

    def get(self, idx):
        if idx < 0 or idx >= self.string_count:
            return None
        o = self.offsets[idx]
        if self.utf8:
            _, o = read_uleb(self.data, o)
            blen, o = read_uleb(self.data, o)
            return self.data[o:o + blen].decode("utf-8", "replace")
        n = u16(self.data, o)
        o += 2
        if n & 0x8000:
            n = (n & 0x7FFF) | (u16(self.data, o) << 15)
            o += 2
        return self.data[o:o + n * 2].decode("utf-16-le", "replace")

    def encode(self, s):
        if self.utf8:
            body = s.encode("utf-8")
            return write_uleb(len(s.encode("utf-16-le")) // 2) + write_uleb(len(body)) + body + b"\x00"
        body = s.encode("utf-16-le")
        n = len(body) // 2
        prefix = (struct.pack("<H", n) if n < 0x8000
                  else struct.pack("<HH", (n & 0x7FFF) | 0x8000, n >> 15))
        return prefix + body + b"\x00\x00"

    def with_extra(self, extra):
        if self.style_count:
            raise ValueError("styled string pools are not supported")
        data = bytearray(self.data)
        while len(data) % 4:
            data.append(0)
        offsets = list(self.offsets)
        for s in extra:
            offsets.append(len(data))
            data += self.encode(s)
            while len(data) % 4:
                data.append(0)
        count = len(offsets)
        strings_start = self.header_size + count * 4 + self.style_count * 4
        chunk = bytearray()
        chunk += struct.pack("<HHI", RES_STRING_POOL_TYPE, self.header_size, 0)
        chunk += struct.pack("<IIIII", count, self.style_count, self.flags, strings_start, 0)
        chunk += b"".join(struct.pack("<I", o) for o in offsets)
        chunk += bytes(self.style_count * 4)
        chunk += data
        while len(chunk) % 4:
            chunk.append(0)
        struct.pack_into("<I", chunk, 4, len(chunk))
        return bytes(chunk)


class Chunk:
    def __init__(self, raw):
        size = u32(raw, 4)
        self.raw = raw[:size]          # callers pass the whole tail, keep one chunk
        self.type = u16(self.raw, 0)
        self.header_size = u16(self.raw, 2)
        self.size = size


def split_chunks(raw):
    chunks, offset = [], 8
    while offset < len(raw):
        chunk = Chunk(raw[offset:])
        if chunk.size < 8:
            raise ValueError("corrupt chunk at %d" % offset)
        chunks.append(chunk)
        offset += chunk.size
    return chunks


class Manifest:
    def __init__(self, raw):
        self.raw = raw
        self.header = raw[:8]
        self.chunks = split_chunks(raw)
        self.pool_index = -1
        for i, c in enumerate(self.chunks):
            if c.type == RES_STRING_POOL_TYPE:
                self.pool_index = i
                break
        if self.pool_index < 0:
            raise ValueError("no string pool")
        self.pool = StringPool(self.chunks[self.pool_index].raw)

    def element_name(self, chunk):
        return self.pool.get(u32(chunk.raw, 20))

    def attributes(self, chunk):
        start, size, count = u16(chunk.raw, 24), u16(chunk.raw, 26), u16(chunk.raw, 28)
        out = []
        for i in range(count):
            o = 16 + start + i * size
            out.append({
                "ns": i32(chunk.raw, o),
                "name": u32(chunk.raw, o + 4),
                "raw": i32(chunk.raw, o + 8),
                "type": chunk.raw[o + 15],
                "data": u32(chunk.raw, o + 16),
            })
        return out

    def serialize(self, chunks=None):
        out = bytearray(self.header)
        for c in (chunks or self.chunks):
            out += c.raw
        struct.pack_into("<I", out, 4, len(out))
        return bytes(out)

    # -- edits -----------------------------------------------------------
    def strip_attributes(self, names):
        """Remove attributes by name from every start element."""
        wanted = set(names)
        chunks = list(self.chunks)
        for i, c in enumerate(chunks):
            if c.type != RES_XML_START_ELEMENT:
                continue
            attrs = [a for a in self.attributes(c) if self.pool.get(a["name"]) not in wanted]
            if len(attrs) == len(self.attributes(c)):
                continue
            chunks[i] = Chunk(self.build_start_element(u32(c.raw, 8), u32(c.raw, 20), i32(c.raw, 16), attrs))
        return chunks

    def insert_provider(self, class_name, authority):
        wanted = ["provider", class_name, authority, "name", "authorities", "exported", "enabled"]
        existing = {self.pool.get(i) for i in range(self.pool.string_count)}
        new_pool = StringPool(self.pool.with_extra([s for s in wanted if s not in existing]))
        index = {new_pool.get(i): i for i in range(new_pool.string_count)}

        android_ns = None
        for c in self.chunks:
            if c.type == RES_XML_START_NAMESPACE and self.pool.get(u32(c.raw, 16)) == "android":
                android_ns = u32(c.raw, 20)
                break
        if android_ns is None:
            raise ValueError("android namespace not found")

        start = end = depth = None
        for i, c in enumerate(self.chunks):
            if start is None:
                if c.type == RES_XML_START_ELEMENT and self.element_name(c) == "application":
                    start, depth = i, 1
                continue
            if c.type == RES_XML_START_ELEMENT:
                depth += 1
            elif c.type == RES_XML_END_ELEMENT:
                depth -= 1
                if depth == 0:
                    end = i
                    break
        if end is None:
            raise ValueError("no </application>")

        line = u32(self.chunks[start].raw, 8)
        attrs = [
            {"ns": android_ns, "name": index["name"], "raw": index[class_name],
             "type": TYPE_STRING, "data": index[class_name]},
            {"ns": android_ns, "name": index["authorities"], "raw": index[authority],
             "type": TYPE_STRING, "data": index[authority]},
            {"ns": android_ns, "name": index["exported"], "raw": -1,
             "type": TYPE_INT_BOOLEAN, "data": 0},
            {"ns": android_ns, "name": index["enabled"], "raw": -1,
             "type": TYPE_INT_BOOLEAN, "data": 1},
        ]
        chunks = list(self.chunks)
        chunks[self.pool_index] = Chunk(new_pool.raw)
        chunks[end:end] = [Chunk(self.build_start_element(line, index["provider"], -1, attrs)),
                           Chunk(self.build_end_element(line, index["provider"]))]
        return chunks

    @staticmethod
    def build_start_element(line, name_idx, ns, attrs):
        body = bytearray()
        for a in attrs:
            body += struct.pack("<iIi", a["ns"], a["name"], a["raw"])
            body += struct.pack("<HBBI", 8, 0, a["type"], a["data"])
        size = 36 + len(body)
        out = bytearray(struct.pack("<HHI", RES_XML_START_ELEMENT, 16, size))
        out += struct.pack("<IIiI", line, 0xFFFFFFFF, ns, name_idx)
        out += struct.pack("<HHHHHH", 20, 20, len(attrs), 0, 0, 0)
        out += body
        return bytes(out)

    @staticmethod
    def build_end_element(line, name_idx):
        out = bytearray(struct.pack("<HHI", RES_XML_END_ELEMENT, 16, 24))
        out += struct.pack("<IIiI", line, 0xFFFFFFFF, -1, name_idx)
        return bytes(out)


def _manifest_package(manifest):
    for c in manifest.chunks:
        if c.type != RES_XML_START_ELEMENT or manifest.element_name(c) != "manifest":
            continue
        for a in manifest.attributes(c):
            if manifest.pool.get(a["name"]) == "package":
                return manifest.pool.get(a["data"])
    return None


def rename_package(raw, new_package, new_label=None):
    """Give the bundle a second package id so it installs beside the original.

    Only identifiers that the OS treats globally are touched: the manifest
    package, provider authorities, custom permission names, task affinities and
    instrumentation targets. Java class names stay as they are.
    """
    manifest = Manifest(raw)
    old_package = _manifest_package(manifest)
    if not old_package:
        raise ValueError("manifest has no package attribute")
    known = [manifest.pool.get(i) for i in range(manifest.pool.string_count)]
    index = {value: i for i, value in enumerate(known)}
    extras = []

    def intern(value):
        found = index.get(value)
        if found is None:
            found = len(known) + len(extras)
            extras.append(value)
            index[value] = found
        return found

    def rename(value):
        if value == old_package:
            return new_package
        if value.startswith(old_package + "."):
            return new_package + value[len(old_package):]
        return value

    chunks = list(manifest.chunks)
    for i, c in enumerate(chunks):
        if c.type != RES_XML_START_ELEMENT:
            continue
        element = manifest.element_name(c)
        out = []
        dirty = False
        for a in manifest.attributes(c):
            name = manifest.pool.get(a["name"])
            value = manifest.pool.get(a["data"]) if a["type"] == TYPE_STRING else None
            new_value = value
            if element == "application" and name == "label" and new_label:
                new_value = new_label
            elif value is not None:
                if element == "manifest" and name == "package":
                    new_value = rename(value)
                elif name == "authorities":
                    new_value = ";".join(rename(part) for part in value.split(";"))
                elif name in ("permission", "readPermission", "writePermission",
                              "taskAffinity"):
                    new_value = rename(value)
                elif name in ("name", "targetPackage") and element in (
                        "permission", "uses-permission", "uses-permission-sdk-23",
                        "permission-tree", "permission-group", "instrumentation"):
                    new_value = rename(value)
            if new_value != value:
                a = dict(a)
                a["raw"] = intern(new_value)
                a["data"] = a["raw"]
                a["type"] = TYPE_STRING
                dirty = True
            out.append(a)
        if dirty:
            chunks[i] = Chunk(Manifest.build_start_element(
                u32(c.raw, 8), u32(c.raw, 20), i32(c.raw, 16), out))
    if extras:
        chunks[manifest.pool_index] = Chunk(manifest.pool.with_extra(extras))
    rebuilt = Manifest(manifest.header + b"".join(c.raw for c in chunks))
    return rebuilt.serialize()


def patch(raw, class_name, authority, strip_split_types, clone_package=None,
          clone_label=None):
    if clone_package:
        raw = rename_package(raw, clone_package, clone_label)
    manifest = Manifest(raw)
    chunks = manifest.chunks
    if strip_split_types:
        chunks = manifest.strip_attributes(["requiredSplitTypes", "splitTypes"])
    patched = Manifest(manifest.header + b"".join(c.raw for c in chunks))
    patched.chunks = patched.insert_provider(class_name, authority)
    out = patched.serialize()
    verify(out, class_name, authority)
    return out


def verify(raw, class_name, authority):
    manifest = Manifest(raw)
    found = False
    app = False
    for c in manifest.chunks:
        if c.type != RES_XML_START_ELEMENT:
            continue
        name = manifest.element_name(c)
        if name == "application":
            app = True
        if name != "provider":
            continue
        attrs = {manifest.pool.get(a["name"]): a for a in manifest.attributes(c)}
        if not {"name", "authorities", "exported", "enabled"} <= set(attrs):
            continue
        if manifest.pool.get(attrs["name"]["data"]) != class_name:
            continue
        if manifest.pool.get(attrs["authorities"]["data"]) != authority:
            continue
        if attrs["exported"]["data"] != 0 or not attrs["enabled"]["data"]:
            continue
        found = True
    if not app or not found:
        raise ValueError("patch verification failed (app=%s provider=%s)" % (app, found))


# -- self test -----------------------------------------------------------
def _build_fixture():
    strings = ["manifest", "application", "name", "requiredSplitTypes", "android",
               "http://schemas.android.com/apk/res/android", "package", "com.chess",
               "provider", "authorities", "com.chess.fileprovider", "label"]
    offsets, data = [], bytearray()
    for s in strings:
        offsets.append(len(data))
        body = s.encode("utf-16-le")
        data += struct.pack("<H", len(body) // 2) + body + b"\x00\x00"
    strings_start = 28 + len(strings) * 4
    pool = bytearray(struct.pack("<HHI", RES_STRING_POOL_TYPE, 28, 0))
    pool += struct.pack("<IIIII", len(strings), 0, 0, strings_start, 0)
    pool += b"".join(struct.pack("<I", o) for o in offsets) + data
    while len(pool) % 4:
        pool.append(0)
    struct.pack_into("<I", pool, 4, len(pool))

    namespace = bytearray(struct.pack("<HHI", RES_XML_START_NAMESPACE, 16, 24))
    namespace += struct.pack("<IIII", 1, 0xFFFFFFFF, 4, 5)

    app_attr = {"ns": 5, "name": 3, "raw": 2, "type": TYPE_STRING, "data": 2}
    label_attr = {"ns": 5, "name": 11, "raw": -1, "type": 0x01, "data": 0x7F0F0000}
    package_attr = {"ns": -1, "name": 6, "raw": 7, "type": TYPE_STRING, "data": 7}
    authority_attr = {"ns": 5, "name": 9, "raw": 10, "type": TYPE_STRING, "data": 10}
    chunks = (
        bytes(pool)
        + bytes(namespace)
        + Manifest.build_start_element(2, 0, -1, [package_attr])
        + Manifest.build_start_element(3, 1, -1, [app_attr, label_attr])
        + Manifest.build_start_element(4, 8, -1, [authority_attr])
        + Manifest.build_end_element(4, 8)
        + Manifest.build_end_element(5, 1)
        + Manifest.build_end_element(5, 0)
    )
    raw = bytearray(struct.pack("<HHI", 0x0003, 8, 0) + chunks)
    struct.pack_into("<I", raw, 4, len(raw))
    return bytes(raw)


def _attribute(manifest, element, name):
    for c in manifest.chunks:
        if c.type != RES_XML_START_ELEMENT or manifest.element_name(c) != element:
            continue
        for a in manifest.attributes(c):
            if manifest.pool.get(a["name"]) == name:
                return manifest.pool.get(a["data"])
    return None


def selftest():
    raw = _build_fixture()
    assert Manifest(raw).serialize() == raw, "roundtrip is not byte exact"
    patched = patch(raw, "com.zertex.mod.ModProvider", "com.zertex.mod.init", True)
    verify(patched, "com.zertex.mod.ModProvider", "com.zertex.mod.init")
    stripped = Manifest(patched)
    for c in stripped.chunks:
        if c.type != RES_XML_START_ELEMENT:
            continue
        for a in stripped.attributes(c):
            assert stripped.pool.get(a["name"]) != "requiredSplitTypes", "attribute survived strip"

    clone = Manifest(rename_package(raw, "com.chess.mod", "Chess Mod"))
    assert _manifest_package(clone) == "com.chess.mod", "package not renamed"
    assert _attribute(clone, "provider", "authorities") == "com.chess.mod.fileprovider", \
        "authority not renamed"
    assert _attribute(clone, "application", "label") == "Chess Mod", "label not replaced"
    verify(patch(raw, "com.zertex.mod.ModProvider", "com.chess.mod.zertex.init", False,
                 clone_package="com.chess.mod", clone_label="Chess Mod"),
           "com.zertex.mod.ModProvider", "com.chess.mod.zertex.init")
    print("selftest OK")


def main(argv):
    if "--selftest" in argv:
        selftest()
        return 0
    if "--roundtrip" in argv:
        path = [a for a in argv[1:] if not a.startswith("--")][0]
        raw = open(path, "rb").read()
        print("roundtrip identical:", Manifest(raw).serialize() == raw)
        return 0
    if len(argv) < 5:
        print("usage: axml_patch.py <in> <out> <class> <authority> [--strip-split-types]", file=sys.stderr)
        return 2
    raw = open(argv[1], "rb").read()
    out = patch(raw, argv[3], argv[4], "--strip-split-types" in argv)
    open(argv[2], "wb").write(out)
    print("patched manifest: %d -> %d bytes" % (len(raw), len(out)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

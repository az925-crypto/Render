#!/usr/bin/env python3
# Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
"""ZIP reader/writer that moves entries without touching their bytes.

``zipfile`` recompresses everything on write. A patched APK must keep every
entry byte-identical - ``resources.arsc`` in particular has to stay stored,
uncompressed and 4-byte aligned - so this module copies the raw streams and
rebuilds only the headers. It also streams, so a 200 MB APK never sits in RAM.
"""
import shutil
import struct
import zlib

LOCAL_SIG = 0x04034B50
CENTRAL_SIG = 0x02014B50
END_SIG = 0x06054B50
ALIGN_EXTRA_ID = 0xD935
ZIP64_MARKER = 0xFFFFFFFF


class ZipError(Exception):
    pass


class Entry(object):
    """One central-directory record plus where its data lives."""

    __slots__ = ("name", "name_bytes", "ver_made", "ver_need", "flags", "method",
                 "mtime", "mdate", "crc", "csize", "usize", "iattr", "eattr",
                 "data_offset", "payload", "encoded")

    def __init__(self):
        self.payload = None
        self.encoded = None

    def copy(self):
        e = Entry()
        for slot in Entry.__slots__:
            setattr(e, slot, getattr(self, slot))
        return e

    def set_payload(self, payload):
        self.payload = payload
        self.crc = zlib.crc32(payload) & 0xFFFFFFFF
        self.usize = len(payload)
        if self.method == 8:
            compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
            self.encoded = compressor.compress(payload) + compressor.flush()
        else:
            self.encoded = payload
        self.csize = len(self.encoded)


class ZipIndex(object):
    def __init__(self):
        self.entries = []
        self.cd_offset = 0
        self.cd_size = 0
        self.eocd_offset = 0
        self.file_size = 0


def _read_exact(fp, count):
    data = fp.read(count)
    if len(data) != count:
        raise ZipError("truncated zip")
    return data


def parse(fp):
    """Index a ZIP file. ``fp`` must be seekable and opened in binary mode."""
    fp.seek(0, 2)
    size = fp.tell()
    if size < 22:
        raise ZipError("not a zip")
    tail = min(size, 66000)
    fp.seek(size - tail)
    blob = fp.read()
    end = blob.rfind(struct.pack("<I", END_SIG))
    if end < 0:
        raise ZipError("no end of central directory")
    eocd_offset = size - tail + end
    disk, cd_disk, n_disk, n_total, cd_size, cd_offset, comment = struct.unpack_from(
        "<HHHHIIH", blob, end + 4)
    if disk or cd_disk or n_disk != n_total:
        raise ZipError("multi-disk zip is not supported")
    if cd_offset == ZIP64_MARKER or cd_size == ZIP64_MARKER or n_total == 0xFFFF:
        raise ZipError("zip64 archives are not supported")
    if eocd_offset + 22 + comment > size:
        raise ZipError("truncated end of central directory")

    index = ZipIndex()
    index.cd_offset = cd_offset
    index.cd_size = cd_size
    index.eocd_offset = eocd_offset
    index.file_size = size

    cursor = cd_offset
    for _ in range(n_total):
        fp.seek(cursor)
        header = _read_exact(fp, 46)
        fields = struct.unpack("<IHHHHHHIIIHHHHHII", header)
        if fields[0] != CENTRAL_SIG:
            raise ZipError("bad central directory record")
        e = Entry()
        (_, e.ver_made, e.ver_need, e.flags, e.method, e.mtime, e.mdate,
         e.crc, e.csize, e.usize, name_len, extra_len, comment_len, _disk,
         e.iattr, e.eattr, local_offset) = fields
        e.name_bytes = _read_exact(fp, name_len)
        e.name = e.name_bytes.decode("utf-8" if e.flags & 0x800 else "cp437")
        fp.seek(extra_len + comment_len, 1)
        if e.csize == ZIP64_MARKER or e.usize == ZIP64_MARKER or local_offset == ZIP64_MARKER:
            raise ZipError("zip64 entry is not supported: " + e.name)

        fp.seek(local_offset)
        local = struct.unpack("<IHHHHHIIIHH", _read_exact(fp, 30))
        if local[0] != LOCAL_SIG:
            raise ZipError("bad local header: " + e.name)
        if local[2] & 0x08:
            raise ZipError("data descriptors are not supported: " + e.name)
        e.data_offset = local_offset + 30 + local[9] + local[10]
        if e.data_offset + e.csize > size:
            raise ZipError("entry data out of range: " + e.name)
        index.entries.append(e)
        cursor += 46 + name_len + extra_len + comment_len
    return index


def _copy_range(src, dst, offset, length):
    src.seek(offset)
    while length:
        chunk = src.read(min(length, 1 << 20))
        if not chunk:
            raise ZipError("unexpected end of file")
        dst.write(chunk)
        length -= len(chunk)


def _align_extra(offset, name_len, align):
    padding = (-(offset + 30 + name_len + 4)) % align
    return struct.pack("<HH", ALIGN_EXTRA_ID, padding) + b"\x00" * padding


def rewrite(src_path, dst_path, drop=None, replace=None, add=(), align=4):
    """Write a copy of ``src_path`` with entries patched.

    ``drop(name)``    skip an entry
    ``replace``       name -> bytes, keeps the entry's compression method
    ``add``           sequence of (name, bytes, stored)
    """
    replace = replace or {}
    with open(src_path, "rb") as src, open(dst_path, "wb") as dst:
        index = parse(src)
        fields = []
        for original in index.entries:
            if drop and drop(original.name):
                continue
            entry = original.copy()
            if entry.name in replace:
                entry.set_payload(replace[entry.name])
            fields.append([entry, 0])

        for name, payload, stored in add:
            entry = Entry()
            entry.name = name
            entry.name_bytes = name.encode("utf-8")
            entry.ver_made = 20
            entry.ver_need = 20
            entry.flags = 0x800
            entry.method = 0 if stored else 8
            entry.mtime = 0
            entry.mdate = 0x21  # 1981-01-01, what bundletool uses
            entry.iattr = 0
            entry.eattr = 0o644 << 16
            entry.set_payload(payload)
            fields.append([entry, 0])

        for field in fields:
            entry = field[0]
            offset = dst.tell()
            extra = b""
            if entry.method == 0:
                extra = _align_extra(offset, len(entry.name_bytes), align)
            dst.write(struct.pack("<IHHHHHIIIHH", LOCAL_SIG, entry.ver_need,
                                  entry.flags & ~0x08, entry.method, entry.mtime,
                                  entry.mdate, entry.crc, entry.csize, entry.usize,
                                  len(entry.name_bytes), len(extra)))
            dst.write(entry.name_bytes)
            dst.write(extra)
            if entry.encoded is not None:
                dst.write(entry.encoded)
            else:
                _copy_range(src, dst, entry.data_offset, entry.csize)
            field[1] = offset

        cd_offset = dst.tell()
        for entry, offset in fields:
            dst.write(struct.pack("<IHHHHHHIIIHHHHHII", CENTRAL_SIG, entry.ver_made,
                                  entry.ver_need, entry.flags & ~0x08, entry.method,
                                  entry.mtime, entry.mdate, entry.crc, entry.csize,
                                  entry.usize, len(entry.name_bytes), 0, 0, 0,
                                  entry.iattr, entry.eattr, offset))
            dst.write(entry.name_bytes)
        cd_size = dst.tell() - cd_offset
        dst.write(struct.pack("<IHHHHIIH", END_SIG, 0, 0, len(fields), len(fields),
                              cd_size, cd_offset, 0))


def verify(path):
    """Cheap structural check: every central-directory entry is reachable."""
    with open(path, "rb") as fp:
        index = parse(fp)
        for entry in index.entries:
            if entry.data_offset + entry.csize > index.file_size:
                raise ZipError("bad entry: " + entry.name)
        return len(index.entries)


if __name__ == "__main__":
    import sys
    print("%s: %d entries" % (sys.argv[1], verify(sys.argv[1])))

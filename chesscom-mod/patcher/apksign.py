#!/usr/bin/env python3
# Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
"""APK Signature Scheme v2 signer, no Java and no external tools.

Android 11+ refuses v1-only signatures for apps targeting API 30+, so the
patcher has to produce a real v2 block. The format is small enough to build
here: RSA PKCS#1 v1.5 over SHA-256, the chunked content digest from the v2
spec, and the signing block inserted in front of the central directory.

Only the v2 scheme is emitted. v2 alone is accepted from Android 7 up and is
enough for sideloading; v3 only adds key rotation, which this key never does.
"""
import base64
import hashlib
import os
import re
import struct

import apkzip

SIG_RSA_PKCS1_SHA256 = 0x0103
V2_BLOCK_ID = 0x7109871A
MAGIC = b"APK Sig Block 42"
CHUNK = 1 << 20
DIGEST_INFO_PREFIX = bytes.fromhex("3031300d060960864801650304020105000420")


# -- PEM / DER -----------------------------------------------------------
def pem_der(text, label):
    match = re.search(r"-----BEGIN %s-----(.*?)-----END %s-----" % (label, label),
                      text, re.S)
    if not match:
        raise ValueError("missing %s block" % label)
    return base64.b64decode(re.sub(r"\s+", "", match.group(1)))


def _tlv(data, pos):
    tag = data[pos]
    length = data[pos + 1]
    pos += 2
    if length & 0x80:
        count = length & 0x7F
        length = int.from_bytes(data[pos:pos + count], "big")
        pos += count
    end = pos + length
    if end > len(data):
        raise ValueError("truncated DER")
    return tag, pos, end


def _children(data, start, end):
    out = []
    while start < end:
        item = _tlv(data, start)
        out.append(item)
        start = item[2]
    return out


def load_private_key(text):
    """Return (modulus, private exponent, key size in bytes)."""
    if "BEGIN RSA PRIVATE KEY" in text:
        pkcs1 = pem_der(text, "RSA PRIVATE KEY")
    else:
        outer = pem_der(text, "PRIVATE KEY")
        tag, start, end = _tlv(outer, 0)
        if tag != 0x30:
            raise ValueError("not a PKCS#8 key")
        items = _children(outer, start, end)
        if len(items) < 3 or items[2][0] != 0x04:
            raise ValueError("not a PKCS#8 key")
        pkcs1 = outer[items[2][1]:items[2][2]]
    tag, start, end = _tlv(pkcs1, 0)
    if tag != 0x30:
        raise ValueError("not an RSA key")
    items = _children(pkcs1, start, end)
    mod = int.from_bytes(pkcs1[items[1][1]:items[1][2]], "big")
    exp = int.from_bytes(pkcs1[items[3][1]:items[3][2]], "big")
    size = (mod.bit_length() + 7) // 8
    if size < 256:
        raise ValueError("RSA key must be at least 2048 bits")
    return mod, exp, size


def rsa_sign(modulus, exponent, size, message):
    digest_info = DIGEST_INFO_PREFIX + hashlib.sha256(message).digest()
    padding = size - len(digest_info) - 3
    if padding < 8:
        raise ValueError("key too small for SHA-256")
    encoded = b"\x00\x01" + b"\xff" * padding + b"\x00" + digest_info
    return pow(int.from_bytes(encoded, "big"), exponent, modulus).to_bytes(size, "big")


# -- v2 structures -------------------------------------------------------
def _lp(data):
    return struct.pack("<I", len(data)) + data


def _seq(items):
    return _lp(b"".join(items))


def _signed_data(digest, certificate):
    digest_record = struct.pack("<I", SIG_RSA_PKCS1_SHA256) + _lp(digest)
    digests = _seq([_lp(digest_record)])
    certificates = _seq([_lp(certificate)])
    attributes = _seq([])
    return digests + certificates + attributes


def _signer_value(signed, signature, public_key):
    signature_record = struct.pack("<I", SIG_RSA_PKCS1_SHA256) + _lp(signature)
    signatures = _lp(signature_record)
    signer = _lp(signed) + _lp(signatures) + _lp(public_key)
    return _seq([_lp(signer)])


def _block(value):
    pair = struct.pack("<Q", 4 + len(value)) + struct.pack("<I", V2_BLOCK_ID) + value
    size = len(pair) + 8 + len(MAGIC)
    return struct.pack("<Q", size) + pair + struct.pack("<Q", size) + MAGIC


# -- content digest ------------------------------------------------------
def _chunk_digests(fp, ranges):
    """SHA-256 of each 1 MiB chunk of the concatenated ranges (v2 spec)."""
    out = []
    buffer = bytearray()
    for offset, length in ranges:
        fp.seek(offset)
        while length:
            piece = fp.read(min(length, CHUNK - len(buffer)))
            if not piece:
                raise apkzip.ZipError("unexpected end of file while hashing")
            buffer += piece
            length -= len(piece)
            if len(buffer) == CHUNK:
                out.append(hashlib.sha256(b"\xa5" + struct.pack("<I", len(buffer))
                                          + bytes(buffer)).digest())
                del buffer[:]
    if buffer:
        out.append(hashlib.sha256(b"\xa5" + struct.pack("<I", len(buffer))
                                  + bytes(buffer)).digest())
    return out


def content_digest(fp, entries_range, cd_range, eocd):
    """v2 content digest of one APK, as if no signing block were present.

    Section 1 is everything before the central directory (local headers and
    entry data, contiguous), section 2 is the central directory and section 3
    is the *original* end of central directory record. apksig hashes the EOCD
    with the pre-signing central-directory offset, so the verifier can rebuild
    the same bytes by subtracting the block length.
    """
    chunks = []
    chunks.extend(_chunk_digests(fp, [entries_range]))
    chunks.extend(_chunk_digests(fp, [cd_range]))
    chunks.extend(_digest_bytes(eocd))
    return hashlib.sha256(b"\x5a" + struct.pack("<I", len(chunks))
                          + b"".join(chunks)).digest()


def _digest_bytes(data):
    return [hashlib.sha256(b"\xa5" + struct.pack("<I", len(data)) + data).digest()]


def _copy(src, dst, offset, length):
    src.seek(offset)
    while length:
        piece = src.read(min(length, 1 << 20))
        if not piece:
            raise apkzip.ZipError("unexpected end of file while copying")
        dst.write(piece)
        length -= len(piece)


def sign(path, key_pem, cert_pem, public_pem):
    """Sign ``path`` in place with a v2 signature."""
    modulus, exponent, size = load_private_key(key_pem)
    certificate = pem_der(cert_pem, "CERTIFICATE")
    public_key = pem_der(public_pem, "PUBLIC KEY")

    with open(path, "r+b") as fp:
        index = apkzip.parse(fp)
        eocd_length = index.file_size - index.eocd_offset
        fp.seek(index.eocd_offset)
        eocd = fp.read(eocd_length)
        if len(eocd) != eocd_length:
            raise apkzip.ZipError("truncated end of central directory")

        # The block size depends only on the key and certificate, so it can be
        # measured before the digest exists.
        probe = _block(_signer_value(_signed_data(b"\x00" * 32, certificate),
                                     b"\x00" * size, public_key))
        shift = len(probe)

        patched_eocd = bytearray(eocd)
        struct.pack_into("<I", patched_eocd, 16, index.cd_offset + shift)

        digest = content_digest(fp, (0, index.cd_offset),
                                (index.cd_offset, index.cd_size), eocd)
        signed = _signed_data(digest, certificate)
        signature = rsa_sign(modulus, exponent, size, signed)
        block = _block(_signer_value(signed, signature, public_key))
        if len(block) != shift:
            raise AssertionError("signing block size changed")

        temp = path + ".signed"
        with open(temp, "wb") as out:
            _copy(fp, out, 0, index.cd_offset)
            out.write(block)
            _copy(fp, out, index.cd_offset, index.eocd_offset - index.cd_offset)
            out.write(patched_eocd)
    os.replace(temp, path)

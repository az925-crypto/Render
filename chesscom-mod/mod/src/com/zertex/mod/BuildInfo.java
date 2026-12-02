/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import android.content.Context;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.Enumeration;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/**
 * Build provenance for the drawer: hash of the injected dex and the signing
 * certificate. The official dex hash is published with the release notes, so
 * a modified copy is visible even when the UI credits have been rewritten.
 */
final class BuildInfo {

    static final class Info {
        final String dexSha;
        final String certSha;
        final boolean officialSignature;

        Info(String dexSha, String certSha, boolean officialSignature) {
            this.dexSha = dexSha;
            this.certSha = certSha;
            this.officialSignature = officialSignature;
        }

        String dexShort() {
            return shortHash(dexSha);
        }

        String certShort() {
            return shortHash(certSha);
        }
    }

    private static final Object LOCK = new Object();
    private static volatile Info cached;

    static Info probe(Context context) {
        Info info = cached;
        if (info != null) return info;
        synchronized (LOCK) {
            if (cached != null) return cached;
            String dex = dexSha256(context);
            String cert = certSha256(context);
            info = new Info(dex, cert, Brand.CERT_SHA256.equalsIgnoreCase(cert));
            cached = info;
            L.i("provenance dex=" + dex + " cert=" + cert + " official=" + info.officialSignature);
            return info;
        }
    }

    private static String dexSha256(Context context) {
        ZipFile zip = null;
        try {
            zip = new ZipFile(context.getApplicationInfo().sourceDir);
            List<String> names = new ArrayList<>();
            Enumeration<? extends ZipEntry> entries = zip.entries();
            while (entries.hasMoreElements()) {
                String name = entries.nextElement().getName();
                if (name.startsWith("classes") && name.endsWith(".dex")) names.add(name);
            }
            Collections.sort(names, new Comparator<String>() {
                @Override
                public int compare(String left, String right) {
                    return dexNumber(right) - dexNumber(left);
                }
            });
            for (String name : names) {
                ZipEntry entry = zip.getEntry(name);
                if (entry == null) continue;
                byte[] data = read(zip.getInputStream(entry));
                String text = new String(data, StandardCharsets.ISO_8859_1);
                if (text.contains("com/zertex/mod/BuildInfo")) return sha256(data);
            }
        } catch (Throwable t) {
            L.w("buildinfo dex", t);
        } finally {
            close(zip);
        }
        return "?";
    }

    private static int dexNumber(String name) {
        String middle = name.substring(7, name.length() - 4);
        if (middle.isEmpty()) return 1;
        try {
            return Integer.parseInt(middle);
        } catch (NumberFormatException ignored) {
            return 0;
        }
    }

    private static String certSha256(Context context) {
        try {
            PackageManager pm = context.getPackageManager();
            PackageInfo info = pm.getPackageInfo(context.getPackageName(),
                    PackageManager.GET_SIGNING_CERTIFICATES);
            Signature[] signatures = info.signingInfo == null ? null
                    : info.signingInfo.getApkContentsSigners();
            if (signatures != null && signatures.length > 0) {
                return sha256(signatures[0].toByteArray());
            }
        } catch (Throwable t) {
            L.w("buildinfo cert", t);
        }
        return "?";
    }

    private static byte[] read(InputStream input) throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream(64 * 1024);
        byte[] buffer = new byte[16 * 1024];
        int count;
        while ((count = input.read(buffer)) > 0) out.write(buffer, 0, count);
        input.close();
        return out.toByteArray();
    }

    private static String sha256(byte[] data) throws Exception {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(data);
        StringBuilder text = new StringBuilder(digest.length * 2);
        for (byte value : digest) {
            text.append(Character.forDigit((value >> 4) & 0xF, 16));
            text.append(Character.forDigit(value & 0xF, 16));
        }
        return text.toString();
    }

    private static String shortHash(String hash) {
        if (hash == null || hash.length() < 12 || "?".equals(hash)) return "?";
        return hash.substring(0, 12).toUpperCase();
    }

    private static void close(ZipFile zip) {
        if (zip == null) return;
        try {
            zip.close();
        } catch (Throwable ignored) {
        }
    }

    private BuildInfo() {
    }
}

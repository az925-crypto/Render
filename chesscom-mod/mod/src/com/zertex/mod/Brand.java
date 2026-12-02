/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/**
 * Author identity that is used by the panel and checked at runtime.
 *
 * <p>The author name is assembled from characters instead of a string literal,
 * so a blind search-and-replace of "Zertex" in the dex does not silently
 * rebrand the panel. If the name is changed without also changing the seal,
 * the panel warns and the engine refuses to search. This is a speed bump for
 * copycats, not DRM: a determined repack can still patch the check out.
 */
final class Brand {

    static final String AUTHOR = new String(new char[]{'Z', 'e', 'r', 't', 'e', 'x'});
    static final String ORIGINAL = new String(new char[]{'Z', 'e', 'r', 't', 'e', 'x'});
    static final String VERSION = "2.6";
    static final String REPO = "https://github.com/az925-crypto/Render";

    /** SHA-256 of the official APK signing certificate (lowercase hex). */
    static final String CERT_SHA256 =
            "de7a4fe042182186d7e76e4c43d78db43d72ab13f37a9549b268c3ec3754f47e";

    /** FNV-1a 64 of "Zertex". Update only if the author name itself changes. */
    private static final long AUTHOR_SEAL = 0xe3ab00266ece01fbL;

    static boolean creditIntact() {
        return AUTHOR.equals(ORIGINAL) && fnv(AUTHOR) == AUTHOR_SEAL;
    }

    static long fnv(String value) {
        long hash = 0xcbf29ce484222325L;
        for (int i = 0; i < value.length(); i++) {
            hash ^= value.charAt(i);
            hash *= 0x100000001b3L;
        }
        return hash;
    }

    private Brand() {
    }
}

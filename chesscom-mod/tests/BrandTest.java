/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/** Guards the author seal that gates the engine in a tampered build. */
public final class BrandTest {

    public static void main(String[] args) {
        if (!"Zertex".equals(Brand.AUTHOR)) {
            throw new AssertionError("unexpected author: " + Brand.AUTHOR);
        }
        if (!Brand.creditIntact()) {
            throw new AssertionError("author seal is stale");
        }
        if (Brand.fnv(Brand.AUTHOR) != 0xe3ab00266ece01fbL) {
            throw new AssertionError("FNV mismatch: " + Long.toHexString(Brand.fnv(Brand.AUTHOR)));
        }
        if (Brand.VERSION.isEmpty() || Brand.REPO.isEmpty()) {
            throw new AssertionError("version/repo is empty");
        }
        System.out.println("BrandTest OK " + Brand.AUTHOR + " v" + Brand.VERSION);
    }

    private BrandTest() {
    }
}

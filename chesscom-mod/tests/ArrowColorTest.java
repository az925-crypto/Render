/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/** Run with: java -cp build/test com.zertex.mod.ArrowColorTest */
public final class ArrowColorTest {

    public static void main(String[] args) {
        // Rank 1 is always the best move, whatever its margin.
        check("best", ArrowColor.forRank(0, -500), ArrowColor.BEST);
        // A second line as good as the first is still "good", not an error.
        check("equal", ArrowColor.forRank(1, 0), ArrowColor.GOOD);
        check("good", ArrowColor.forRank(1, 40), ArrowColor.GOOD);
        check("ok", ArrowColor.forRank(1, 41), ArrowColor.OK);
        check("ok edge", ArrowColor.forRank(1, 120), ArrowColor.OK);
        check("bad", ArrowColor.forRank(2, 121), ArrowColor.BAD);
        System.out.println("arrow colours ok");
    }

    private static void check(String label, int actual, int expected) {
        if (actual != expected) {
            throw new AssertionError(label + ": expected " + Integer.toHexString(expected)
                    + ", got " + Integer.toHexString(actual));
        }
    }

    private ArrowColorTest() {
    }
}

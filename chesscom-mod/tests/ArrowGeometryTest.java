/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/** Run with: java -cp build/test com.zertex.mod.ArrowGeometryTest */
public final class ArrowGeometryTest {

    public static void main(String[] args) {
        float sq = 100f;

        // White at the bottom: a1 is left/bottom, h8 right/top.
        check("a1 x", BoardGeometry.centerX(0, 0, false, sq), 50f);
        check("a1 y", BoardGeometry.centerY(0, 0, false, sq), 750f);
        check("h8 x", BoardGeometry.centerX(7, 7, false, sq), 750f);
        check("h8 y", BoardGeometry.centerY(7, 7, false, sq), 50f);
        // e2 -> e4 goes up the screen.
        check("e2 y", BoardGeometry.centerY(4, 1, false, sq), 650f);
        check("e4 y", BoardGeometry.centerY(4, 3, false, sq), 450f);

        // Black at the bottom: a1 is right/top, h8 left/bottom.
        check("flip a1 x", BoardGeometry.centerX(0, 0, true, sq), 750f);
        check("flip a1 y", BoardGeometry.centerY(0, 0, true, sq), 50f);
        // e2 -> e4 goes down the screen.
        check("flip e2 y", BoardGeometry.centerY(4, 1, true, sq), 150f);
        check("flip e4 y", BoardGeometry.centerY(4, 3, true, sq), 350f);

        System.out.println("arrow geometry ok");
    }

    private static void check(String label, float actual, float expected) {
        if (Math.abs(actual - expected) > 0.01f) {
            throw new AssertionError(label + ": expected " + expected + ", got " + actual);
        }
    }

    private ArrowGeometryTest() {
    }
}

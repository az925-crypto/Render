/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/** Run with: java -cp build/test com.zertex.mod.EvalMathTest */
public final class EvalMathTest {

    public static void main(String[] args) {
        checkCp("equal", 0, 0.5f);
        checkCp("white", 100, 0.544f);
        checkCp("black", -100, 0.456f);
        checkCp("max", 100000, 0.94f);
        checkCp("min", -100000, 0.06f);

        checkWdl("dead draw", 0, 1000, 0.5f);
        checkWdl("white winning", 500, 400, 0.7f);
        checkWdl("black winning", 100, 300, 0.25f);
        checkWdl("white clamp", 1000, 0, 0.94f);
        checkWdl("black clamp", 0, 0, 0.06f);

        checkNps("under thousand", 999, "999");
        checkNps("thousands", 84200, "84k");
        checkNps("millions", 1234567, "1.2M");
        checkNps("zero", 0, "0");
        System.out.println("eval math ok");
    }

    private static void checkCp(String label, int cp, float expected) {
        float actual = EvalMath.whiteFraction(cp);
        if (Math.abs(actual - expected) > 0.001f) {
            throw new AssertionError(label + ": expected " + expected + ", got " + actual);
        }
    }

    private static void checkWdl(String label, int win, int draw, float expected) {
        float actual = EvalMath.whiteFractionFromWdl(win, draw);
        if (Math.abs(actual - expected) > 0.001f) {
            throw new AssertionError(label + ": expected " + expected + ", got " + actual);
        }
    }

    private static void checkNps(String label, long nps, String expected) {
        String actual = EvalMath.formatNps(nps);
        if (!expected.equals(actual)) {
            throw new AssertionError(label + ": expected " + expected + ", got " + actual);
        }
    }

    private EvalMathTest() {
    }
}

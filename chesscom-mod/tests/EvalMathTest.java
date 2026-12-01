package com.chessmod;

/** Run with: java -cp build/test com.chessmod.EvalMathTest */
public final class EvalMathTest {

    public static void main(String[] args) {
        check("equal", 0, 0.5f);
        check("white", 100, 0.544f);
        check("black", -100, 0.456f);
        check("max", 100000, 0.94f);
        check("min", -100000, 0.06f);
        System.out.println("eval bar ok");
    }

    private static void check(String label, int cp, float expected) {
        float actual = EvalMath.whiteFraction(cp);
        if (Math.abs(actual - expected) > 0.001f) {
            throw new AssertionError(label + ": expected " + expected + ", got " + actual);
        }
    }

    private EvalMathTest() {
    }
}

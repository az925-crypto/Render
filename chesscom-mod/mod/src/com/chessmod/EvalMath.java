package com.chessmod;

/** Pure statistics used by the panel, testable without Android. */
final class EvalMath {

    /** White's share of the 2dp eval bar: 50% at 0.00, clamped to 6%..94%. */
    static float whiteFraction(int cpWhite) {
        float fraction = 0.5f + cpWhite * 0.00044f;
        if (fraction < 0.06f) return 0.06f;
        if (fraction > 0.94f) return 0.94f;
        return fraction;
    }

    private EvalMath() {
    }
}

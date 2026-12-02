/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import java.util.Locale;

/** Pure statistics used by the panel, testable without Android. */
final class EvalMath {

    /** White's share of the 2dp eval bar: 50% at 0.00, clamped to 6%..94%. */
    static float whiteFraction(int cpWhite) {
        return clampFraction(0.5f + cpWhite * 0.00044f);
    }

    /**
     * White's share from Stockfish WDL (per mille, White's view). A draw counts
     * half for each side, which is what the eval bar should show.
     */
    static float whiteFractionFromWdl(int whiteWin, int draw) {
        return clampFraction((whiteWin + draw * 0.5f) / 1000f);
    }

    private static float clampFraction(float fraction) {
        if (fraction < 0.06f) return 0.06f;
        if (fraction > 0.94f) return 0.94f;
        return fraction;
    }

    /** 1234567 -> "1.2M", 84200 -> "84k", 999 -> "999". */
    static String formatNps(long nps) {
        if (nps < 0) return "0";
        if (nps >= 1000000L) {
            return String.format(Locale.US, "%.1fM", nps / 1000000f);
        }
        if (nps >= 1000L) {
            return Math.round(nps / 1000f) + "k";
        }
        return String.valueOf(nps);
    }

    private EvalMath() {
    }
}

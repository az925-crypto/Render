package com.chessmod;

/**
 * Quality colours for the MultiPV arrows, kept free of Android imports so the
 * thresholds can be tested on the JVM.
 */
final class ArrowColor {

    static final int BEST = 0xFF4285F4;
    static final int GOOD = 0xFF34A85C;
    static final int OK = 0xFFECA020;
    static final int BAD = 0xFFDC443C;

    static int forRank(int rank, int deltaCp) {
        if (rank == 0) return BEST;
        if (deltaCp <= 40) return GOOD;
        if (deltaCp <= 120) return OK;
        return BAD;
    }

    private ArrowColor() {
    }
}

/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/**
 * Quality colours for the MultiPV arrows, kept free of Android imports so the
 * thresholds can be tested on the JVM.
 */
final class ArrowColor {

    static final int BEST = 0xFF38BDF8;
    static final int GOOD = 0xFF4CC38A;
    static final int OK = 0xFF85858B;
    static final int BAD = 0xFFE5484D;

    static int forRank(int rank, int deltaCp) {
        if (rank == 0) return BEST;
        if (deltaCp <= 40) return GOOD;
        if (deltaCp <= 120) return OK;
        return BAD;
    }

    private ArrowColor() {
    }
}

/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

/** Pixel-centre maths kept free of Android imports so it can be tested on the JVM. */
final class BoardGeometry {

    static float centerX(int file, int rank, boolean flipped, float square) {
        int column = flipped ? 7 - file : file;
        return (column + 0.5f) * square;
    }

    static float centerY(int file, int rank, boolean flipped, float square) {
        int row = flipped ? rank : 7 - rank;
        return (row + 0.5f) * square;
    }

    private BoardGeometry() {
    }
}

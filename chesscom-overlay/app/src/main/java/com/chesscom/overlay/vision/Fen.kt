package com.chesscom.overlay.vision

/**
 * FEN construction and the small amount of board sanity checking the capture
 * pipeline needs before it hands a position to the engine.
 *
 * Squares are stored a8..h1 (index 0 is a8, index 63 is h1), the same order
 * the FEN placement field is written in.
 */
object Fen {

    fun placement(squares: CharArray): String {
        require(squares.size == 64)
        val sb = StringBuilder(80)
        for (rank in 0 until 8) {
            var empty = 0
            for (file in 0 until 8) {
                val piece = squares[rank * 8 + file]
                if (piece == '.') {
                    empty++
                } else {
                    if (empty > 0) {
                        sb.append(empty)
                        empty = 0
                    }
                    sb.append(piece)
                }
            }
            if (empty > 0) sb.append(empty)
            if (rank < 7) sb.append('/')
        }
        return sb.toString()
    }

    /**
     * Castling rights are deliberately omitted. The vision path has no move
     * history, and a wrong right is worse than a missing one: Stockfish will
     * happily suggest a castle that the real game does not allow.
     */
    fun build(squares: CharArray, sideToMove: Char, fullmove: Int = 1): String {
        val side = if (sideToMove == 'b') 'b' else 'w'
        return "${placement(squares)} $side - - 0 ${fullmove.coerceAtLeast(1)}"
    }

    /** Reject obviously impossible reads so garbage never reaches the engine. */
    fun plausible(squares: CharArray): Boolean {
        var whiteKings = 0
        var blackKings = 0
        var whitePieces = 0
        var blackPieces = 0
        var whitePawns = 0
        var blackPawns = 0
        for (piece in squares) {
            when (piece) {
                'K' -> whiteKings++
                'k' -> blackKings++
                'P' -> { whitePawns++; whitePieces++ }
                'p' -> { blackPawns++; blackPieces++ }
                'Q', 'R', 'B', 'N' -> whitePieces++
                'q', 'r', 'b', 'n' -> blackPieces++
                '.' -> Unit
                else -> return false
            }
        }
        return whiteKings == 1 && blackKings == 1 &&
            whitePieces <= 15 && blackPieces <= 15 &&
            whitePawns <= 8 && blackPawns <= 8
    }

    fun squareName(index: Int): String {
        val rank = index / 8
        val file = index % 8
        return "${('a' + file)}${8 - rank}"
    }
}

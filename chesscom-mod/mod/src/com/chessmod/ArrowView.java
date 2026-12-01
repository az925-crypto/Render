package com.chessmod;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

/**
 * Transparent view laid exactly over the chess board. It draws the best move
 * from the panel's first engine line as an arrow, inside the app window.
 *
 * The board is assumed to be an 8x8 grid filling the view, which is how
 * chess.com's ChessBoardView draws it. The user can flip the mapping with the
 * small arrow button in the panel if they are playing as black.
 */
final class ArrowView extends View {

    private static final String PREFS = "chessmod";
    private static final String KEY_FLIPPED = "arrow_flipped";

    private final Paint shaft = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint outline = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint headPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path head = new Path();
    private final SharedPreferences prefs;

    private String move;
    private boolean flipped;

    ArrowView(Context context) {
        super(context);
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        flipped = prefs.getBoolean(KEY_FLIPPED, false);

        setClickable(false);
        setFocusable(false);
        setWillNotDraw(false);

        shaft.setColor(Color.argb(220, 76, 175, 80));
        shaft.setStyle(Paint.Style.STROKE);
        shaft.setStrokeCap(Paint.Cap.ROUND);
        headPaint.setColor(Color.argb(230, 76, 175, 80));
        headPaint.setStyle(Paint.Style.FILL);
        outline.setColor(Color.argb(90, 0, 0, 0));
        outline.setStyle(Paint.Style.STROKE);
        outline.setStrokeCap(Paint.Cap.ROUND);
    }

    void setMove(String uci) {
        String next = null;
        if (uci != null && uci.length() >= 4) {
            char f1 = uci.charAt(0), r1 = uci.charAt(1);
            char f2 = uci.charAt(2), r2 = uci.charAt(3);
            if (f1 >= 'a' && f1 <= 'h' && f2 >= 'a' && f2 <= 'h'
                    && r1 >= '1' && r1 <= '8' && r2 >= '1' && r2 <= '8') {
                next = uci.substring(0, 4);
            }
        }
        if (next == null ? move != null : !next.equals(move)) {
            move = next;
            invalidate();
        }
    }

    boolean toggleFlip() {
        flipped = !flipped;
        prefs.edit().putBoolean(KEY_FLIPPED, flipped).apply();
        invalidate();
        return flipped;
    }

    void attach(ViewGroup decor) {
        if (getParent() == decor) return;
        if (getParent() instanceof ViewGroup) {
            ((ViewGroup) getParent()).removeView(this);
        }
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(0, 0);
        lp.gravity = Gravity.TOP | Gravity.START;
        decor.addView(this, lp);
    }

    void detach() {
        if (getParent() instanceof ViewGroup) {
            ((ViewGroup) getParent()).removeView(this);
        }
    }

    /** Match the overlay to the board's current position inside the decor. */
    void placeOver(View board, ViewGroup decor) {
        if (board == null || !board.isShown()
                || board.getWidth() <= 0 || board.getHeight() <= 0) {
            setVisibility(GONE);
            return;
        }
        int[] boardLocation = new int[2];
        int[] decorLocation = new int[2];
        board.getLocationOnScreen(boardLocation);
        decor.getLocationOnScreen(decorLocation);
        int left = boardLocation[0] - decorLocation[0];
        int top = boardLocation[1] - decorLocation[1];
        int width = board.getWidth();
        int height = board.getHeight();

        FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) getLayoutParams();
        if (lp == null) {
            lp = new FrameLayout.LayoutParams(width, height);
            lp.gravity = Gravity.TOP | Gravity.START;
            setLayoutParams(lp);
        }
        if (lp.leftMargin != left || lp.topMargin != top
                || lp.width != width || lp.height != height) {
            lp.leftMargin = left;
            lp.topMargin = top;
            lp.width = width;
            lp.height = height;
            setLayoutParams(lp);
        }
        if (getVisibility() != VISIBLE) setVisibility(VISIBLE);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        String m = move;
        int width = getWidth(), height = getHeight();
        if (m == null || width <= 0 || height <= 0) return;

        float square = Math.min(width, height) / 8f;
        int fromFile = m.charAt(0) - 'a';
        int fromRank = m.charAt(1) - '1';
        int toFile = m.charAt(2) - 'a';
        int toRank = m.charAt(3) - '1';

        float fromX = BoardGeometry.centerX(fromFile, fromRank, flipped, square);
        float fromY = BoardGeometry.centerY(fromFile, fromRank, flipped, square);
        float toX = BoardGeometry.centerX(toFile, toRank, flipped, square);
        float toY = BoardGeometry.centerY(toFile, toRank, flipped, square);

        float dx = toX - fromX;
        float dy = toY - fromY;
        float length = (float) Math.hypot(dx, dy);
        if (length < square * 0.1f) return;
        float ux = dx / length;
        float uy = dy / length;

        float headLength = Math.min(square * 0.42f, length * 0.45f);
        float headWidth = square * 0.38f;
        float baseX = toX - ux * headLength;
        float baseY = toY - uy * headLength;
        float startX = fromX + ux * square * 0.18f;
        float startY = fromY + uy * square * 0.18f;

        shaft.setStrokeWidth(square * 0.16f);
        outline.setStrokeWidth(square * 0.16f + Math.max(2f, square * 0.05f));
        canvas.drawLine(startX, startY, baseX + ux * 2f, baseY + uy * 2f, outline);
        canvas.drawLine(startX, startY, baseX, baseY, shaft);

        head.reset();
        head.moveTo(toX, toY);
        head.lineTo(baseX - uy * headWidth / 2f, baseY + ux * headWidth / 2f);
        head.lineTo(baseX + uy * headWidth / 2f, baseY - ux * headWidth / 2f);
        head.close();
        canvas.drawPath(head, headPaint);
        canvas.drawCircle(fromX, fromY, square * 0.13f, headPaint);
    }
}

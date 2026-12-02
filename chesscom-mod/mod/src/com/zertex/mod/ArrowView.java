/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

/**
 * Transparent view laid exactly over the chess board. It draws up to five
 * engine lines as arrows inside the app window, best line last so it stays on
 * top, and labels every tip with its rank.
 *
 * Colour says how good a line is compared with the engine's own best move:
 * blue = best, green = as good, grey = playable, red = a mistake.
 *
 * The board is assumed to be an 8x8 grid filling the view, which is how
 * chess.com's ChessBoardView draws it. The user can flip the mapping with the
 * White/Black switch in the panel if they are playing as black.
 */
final class ArrowView extends View {

    private static final String PREFS = "chessmod";
    private static final String KEY_FLIPPED = "arrow_flipped";
    private static final int SLOTS = Engine.MAX_MULTIPV;

    private static final int[] ALPHA = {235, 185, 160, 135, 110};
    private static final float[] FAN = {0f, 0.10f, -0.10f, 0.18f, -0.18f};

    private final Paint shaft = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint outline = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint headPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint badgeFill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint badgeStroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint labelPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path head = new Path();
    private final RectF badge = new RectF();
    private final SharedPreferences prefs;
    private final float density;

    private final String[] moves = new String[SLOTS];
    private final int[] scores = new int[SLOTS];
    private int count;
    private int focus = -1;
    private boolean suppressed;
    private boolean flipped;

    ArrowView(Context context) {
        super(context);
        density = context.getResources().getDisplayMetrics().density;
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        flipped = prefs.getBoolean(KEY_FLIPPED, false);

        setClickable(false);
        setFocusable(false);
        setWillNotDraw(false);

        shaft.setStyle(Paint.Style.STROKE);
        shaft.setStrokeCap(Paint.Cap.ROUND);
        outline.setColor(Color.argb(90, 0, 0, 0));
        outline.setStyle(Paint.Style.STROKE);
        outline.setStrokeCap(Paint.Cap.ROUND);
        headPaint.setStyle(Paint.Style.FILL);
        badgeFill.setStyle(Paint.Style.FILL);
        badgeFill.setColor(0xFF141415);
        badgeStroke.setStyle(Paint.Style.STROKE);
        labelPaint.setColor(0xFFEDEDED);
        labelPaint.setTypeface(Typeface.MONOSPACE);
        labelPaint.setTextAlign(Paint.Align.LEFT);
    }

    void setMoves(String[] uciMoves, int[] cpScores) {
        String[] nextMoves = new String[SLOTS];
        int[] nextScores = new int[SLOTS];
        int nextCount = 0;
        for (int i = 0; i < SLOTS; i++) {
            String uci = uciMoves != null && i < uciMoves.length ? normalize(uciMoves[i]) : null;
            if (uci == null) break;
            nextMoves[nextCount] = uci;
            nextScores[nextCount] = cpScores != null && i < cpScores.length ? cpScores[i] : 0;
            nextCount++;
        }

        boolean changed = nextCount != count;
        for (int i = 0; !changed && i < nextCount; i++) {
            changed = !nextMoves[i].equals(moves[i]) || nextScores[i] != scores[i];
        }
        if (!changed) return;

        count = nextCount;
        for (int i = 0; i < SLOTS; i++) {
            moves[i] = nextMoves[i];
            scores[i] = nextScores[i];
        }
        if (focus >= count) focus = -1;
        invalidate();
    }

    void setFocus(int index) {
        int next = index >= 0 && index < count ? index : -1;
        if (next == focus) return;
        focus = next;
        invalidate();
    }

    void setFlipped(boolean value) {
        if (flipped == value) return;
        flipped = value;
        prefs.edit().putBoolean(KEY_FLIPPED, flipped).apply();
        invalidate();
    }

    boolean isFlipped() {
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

    /** Hide the arrows together with the panel, without losing their moves. */
    void setSuppressed(boolean value) {
        suppressed = value;
        setVisibility(value ? GONE : VISIBLE);
    }

    /** Match the overlay to the board's current position inside the decor. */
    void placeOver(View board, ViewGroup decor) {
        if (suppressed) return;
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
        int width = getWidth(), height = getHeight();
        if (count == 0 || width <= 0 || height <= 0) return;
        float square = Math.min(width, height) / 8f;

        for (int i = count - 1; i >= 0; i--) {
            if (focus < 0 || focus == i) drawArrow(canvas, i, square);
        }
        for (int i = count - 1; i >= 0; i--) {
            if (focus < 0 || focus == i) drawBadge(canvas, i, square, width, height);
        }
    }

    private void drawArrow(Canvas canvas, int rank, float square) {
        float[] ends = ends(rank, square);
        float fromX = ends[0], fromY = ends[1], toX = ends[2], toY = ends[3];

        float dx = toX - fromX;
        float dy = toY - fromY;
        float length = (float) Math.hypot(dx, dy);
        if (length < square * 0.1f) return;
        float ux = dx / length;
        float uy = dy / length;

        float headLength = Math.min(square * 0.40f, length * 0.45f);
        float headWidth = square * 0.34f;
        float baseX = toX - ux * headLength;
        float baseY = toY - uy * headLength;
        float startX = fromX + ux * square * 0.15f;
        float startY = fromY + uy * square * 0.15f;

        float fan = FAN[rank] * square;
        startX += -uy * fan;
        startY += ux * fan;

        float stroke = dp(rank == 0 ? 6.5f : 4.8f);
        int color = withAlpha(colorFor(rank), ALPHA[rank]);
        shaft.setColor(color);
        shaft.setStrokeWidth(stroke);
        outline.setStrokeWidth(stroke + dp(1.5f));
        canvas.drawLine(startX, startY, baseX + ux * 2f, baseY + uy * 2f, outline);
        canvas.drawLine(startX, startY, baseX, baseY, shaft);

        head.reset();
        head.moveTo(toX, toY);
        head.lineTo(baseX - uy * headWidth / 2f, baseY + ux * headWidth / 2f);
        head.lineTo(baseX + uy * headWidth / 2f, baseY - ux * headWidth / 2f);
        head.close();
        headPaint.setColor(color);
        canvas.drawPath(head, headPaint);
        canvas.drawCircle(fromX, fromY, square * (rank == 0 ? 0.13f : 0.10f),
                headPaint);
    }

    private void drawBadge(Canvas canvas, int rank, float square, int width, int height) {
        float[] ends = ends(rank, square);
        float fromX = ends[0], fromY = ends[1], toX = ends[2], toY = ends[3];
        float dx = toX - fromX;
        float dy = toY - fromY;
        float length = (float) Math.hypot(dx, dy);
        if (length < square * 0.1f) return;
        float ux = dx / length;
        float uy = dy / length;
        float headLength = Math.min(square * 0.40f, length * 0.45f);

        float badgeWidth = dp(22);
        float badgeHeight = dp(16);
        float cx = toX - ux * (headLength * 0.45f);
        float cy = toY - uy * (headLength * 0.45f);
        cx = Math.max(badgeWidth / 2f + 2f, Math.min(width - badgeWidth / 2f - 2f, cx));
        cy = Math.max(badgeHeight / 2f + 2f, Math.min(height - badgeHeight / 2f - 2f, cy));

        badge.set(cx - badgeWidth / 2f, cy - badgeHeight / 2f,
                cx + badgeWidth / 2f, cy + badgeHeight / 2f);
        float radius = dp(5);
        canvas.drawRoundRect(badge, radius, radius, badgeFill);
        badgeStroke.setColor(withAlpha(colorFor(rank), 235));
        badgeStroke.setStrokeWidth(dp(1.2f));
        canvas.drawRoundRect(badge, radius, radius, badgeStroke);

        labelPaint.setTextSize(sp(9.5f));
        String text = "#" + (rank + 1);
        float textWidth = labelPaint.measureText(text);
        Paint.FontMetrics metrics = labelPaint.getFontMetrics();
        float baseline = cy - (metrics.ascent + metrics.descent) / 2f;
        canvas.drawText(text, cx - textWidth / 2f, baseline, labelPaint);
    }

    private float[] ends(int rank, float square) {
        String m = moves[rank];
        int fromFile = m.charAt(0) - 'a';
        int fromRank = m.charAt(1) - '1';
        int toFile = m.charAt(2) - 'a';
        int toRank = m.charAt(3) - '1';
        return new float[]{
                BoardGeometry.centerX(fromFile, fromRank, flipped, square),
                BoardGeometry.centerY(fromFile, fromRank, flipped, square),
                BoardGeometry.centerX(toFile, toRank, flipped, square),
                BoardGeometry.centerY(toFile, toRank, flipped, square)
        };
    }

    private int colorFor(int rank) {
        return ArrowColor.forRank(rank, Math.abs(scores[0] - scores[rank]));
    }

    private static int withAlpha(int color, int alpha) {
        return (color & 0x00FFFFFF) | (alpha << 24);
    }

    private int dp(float value) {
        return Math.round(value * density);
    }

    private float sp(float value) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, value,
                getResources().getDisplayMetrics());
    }

    private static String normalize(String uci) {
        if (uci == null || uci.length() < 4) return null;
        char f1 = uci.charAt(0), r1 = uci.charAt(1);
        char f2 = uci.charAt(2), r2 = uci.charAt(3);
        if (f1 < 'a' || f1 > 'h' || f2 < 'a' || f2 > 'h') return null;
        if (r1 < '1' || r1 > '8' || r2 < '1' || r2 > '8') return null;
        return uci.substring(0, 4);
    }
}

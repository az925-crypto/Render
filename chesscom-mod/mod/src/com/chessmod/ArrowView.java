package com.chessmod;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

/**
 * Transparent view laid exactly over the chess board. It draws the first three
 * engine lines as arrows inside the app window, best line first, and labels
 * each tip with its rank.
 *
 * Colour says how good a line is compared with the engine's own best move:
 * blue = best, green = as good, amber = playable, red = a mistake.
 *
 * The board is assumed to be an 8x8 grid filling the view, which is how
 * chess.com's ChessBoardView draws it. The user can flip the mapping with the
 * small arrow button in the panel if they are playing as black.
 */
final class ArrowView extends View {

    private static final String PREFS = "chessmod";
    private static final String KEY_FLIPPED = "arrow_flipped";

    private static final int SLOTS = 3;

    private final Paint shaft = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint outline = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint headPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint badgePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint labelPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path head = new Path();
    private final RectF badge = new RectF();
    private final SharedPreferences prefs;

    private final String[] moves = new String[SLOTS];
    private final int[] scores = new int[SLOTS];
    private int count;
    private int focus = -1;
    private boolean flipped;

    ArrowView(Context context) {
        super(context);
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        flipped = prefs.getBoolean(KEY_FLIPPED, false);

        setClickable(false);
        setFocusable(false);
        setWillNotDraw(false);

        shaft.setStyle(Paint.Style.STROKE);
        shaft.setStrokeCap(Paint.Cap.ROUND);
        outline.setColor(Color.argb(110, 0, 0, 0));
        outline.setStyle(Paint.Style.STROKE);
        outline.setStrokeCap(Paint.Cap.ROUND);
        headPaint.setStyle(Paint.Style.FILL);
        labelPaint.setColor(Color.WHITE);
        labelPaint.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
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

    /** One colour per visible line, matching the arrow colours. */
    int[] lineColors() {
        int[] colors = new int[count];
        for (int i = 0; i < count; i++) colors[i] = colorFor(i);
        return colors;
    }

    void setFocus(int index) {
        int next = index >= 0 && index < count ? index : -1;
        if (next == focus) return;
        focus = next;
        invalidate();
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
        int width = getWidth(), height = getHeight();
        if (count == 0 || width <= 0 || height <= 0) return;
        float square = Math.min(width, height) / 8f;

        // Worst line first so the best arrow ends up on top of the others.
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

        // Fan the second and third arrows slightly so they do not hide each other.
        float fan = (rank == 1 ? 0.10f : rank == 2 ? -0.10f : 0f) * square;
        startX += -uy * fan;
        startY += ux * fan;

        float stroke = square * (rank == 0 ? 0.15f : rank == 1 ? 0.115f : 0.095f);
        int color = colorFor(rank);
        shaft.setColor(color);
        shaft.setStrokeWidth(stroke);
        outline.setStrokeWidth(stroke + Math.max(2f, square * 0.045f));
        canvas.drawLine(startX, startY, baseX + ux * 2f, baseY + uy * 2f, outline);
        canvas.drawLine(startX, startY, baseX, baseY, shaft);

        head.reset();
        head.moveTo(toX, toY);
        head.lineTo(baseX - uy * headWidth / 2f, baseY + ux * headWidth / 2f);
        head.lineTo(baseX + uy * headWidth / 2f, baseY - ux * headWidth / 2f);
        head.close();
        headPaint.setColor(color);
        canvas.drawPath(head, headPaint);
        canvas.drawCircle(fromX, fromY, square * (rank == 0 ? 0.13f : 0.10f), headPaint);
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

        float textSize = square * 0.22f;
        String text = "#" + (rank + 1);
        labelPaint.setTextSize(textSize);
        float textWidth = labelPaint.measureText(text);
        float badgeHeight = textSize * 1.5f;
        float badgeWidth = textWidth + textSize * 0.7f;

        float cx = toX + ux * (headLength + badgeHeight * 0.7f);
        float cy = toY + uy * (headLength + badgeHeight * 0.7f);
        cx = Math.max(badgeWidth / 2f + 2f, Math.min(width - badgeWidth / 2f - 2f, cx));
        cy = Math.max(badgeHeight / 2f + 2f, Math.min(height - badgeHeight / 2f - 2f, cy));

        badge.set(cx - badgeWidth / 2f, cy - badgeHeight / 2f,
                cx + badgeWidth / 2f, cy + badgeHeight / 2f);
        badgePaint.setColor(colorFor(rank));
        canvas.drawRoundRect(badge, badgeHeight / 2f, badgeHeight / 2f, badgePaint);
        canvas.drawText(text, cx - textWidth / 2f, cy + textSize * 0.36f, labelPaint);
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
        return ArrowColor.forRank(rank, scores[0] - scores[rank]);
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

package com.chessmod;

import android.app.Activity;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * The in-app panel: a small card added to the activity's own decor view, so it
 * lives inside chess.com's window instead of a SYSTEM_ALERT_WINDOW overlay.
 */
final class Panel {

    private final LinearLayout root;
    private final TextView status;
    private final TextView[] rows = new TextView[3];
    private final LinearLayout body;
    private final float density;

    interface RowAction {
        void onRow(int index);
    }

    private ViewGroup attachedTo;
    private boolean collapsed;
    private Runnable flipAction;
    private RowAction rowAction;
    private int focused = -1;

    Panel(Activity activity) {
        density = activity.getResources().getDisplayMetrics().density;

        root = new LinearLayout(activity);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(10), dp(7), dp(10), dp(9));

        GradientDrawable background = new GradientDrawable();
        background.setColor(Color.argb(238, 14, 18, 22));
        background.setCornerRadius(dp(10));
        background.setStroke(dp(1), Color.argb(70, 255, 255, 255));
        root.setBackground(background);
        root.setElevation(dp(8));

        LinearLayout headerRow = new LinearLayout(activity);
        headerRow.setOrientation(LinearLayout.HORIZONTAL);
        headerRow.setGravity(Gravity.CENTER_VERTICAL);

        TextView header = new TextView(activity);
        header.setText("\u265e  Engine");
        header.setTextColor(Color.argb(235, 255, 255, 255));
        header.setTextSize(12);
        header.setTypeface(null, 1);
        header.setPadding(0, dp(2), 0, dp(4));
        header.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        headerRow.addView(header, new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        TextView flip = new TextView(activity);
        flip.setText("\u2195");
        flip.setTextColor(Color.argb(220, 255, 255, 255));
        flip.setTextSize(15);
        flip.setPadding(dp(8), dp(2), dp(2), dp(4));
        flip.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                if (flipAction != null) flipAction.run();
            }
        });
        headerRow.addView(flip, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        root.addView(headerRow, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        status = new TextView(activity);
        status.setTextColor(Color.argb(190, 255, 255, 255));
        status.setTextSize(10);
        status.setText("menunggu posisi");
        root.addView(status, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        body = new LinearLayout(activity);
        body.setOrientation(LinearLayout.VERTICAL);
        body.setPadding(0, dp(4), 0, 0);
        for (int i = 0; i < rows.length; i++) {
            final int index = i;
            TextView row = new TextView(activity);
            row.setText("—");
            row.setTextColor(Color.argb(240, 232, 234, 237));
            row.setTextSize(12);
            row.setTypeface(android.graphics.Typeface.MONOSPACE);
            row.setPadding(dp(4), dp(3), dp(4), dp(3));
            row.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    if (rowAction != null) rowAction.onRow(index);
                }
            });
            rows[i] = row;
            body.addView(row, new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));
        }
        root.addView(body, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        headerRow.setOnTouchListener(new View.OnTouchListener() {
            private float downX, downY;
            private int startLeft, startTop;
            private boolean dragging;

            @Override
            public boolean onTouch(View view, MotionEvent event) {
                FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) root.getLayoutParams();
                if (lp == null) return false;
                switch (event.getActionMasked()) {
                    case MotionEvent.ACTION_DOWN:
                        downX = event.getRawX();
                        downY = event.getRawY();
                        startLeft = lp.leftMargin;
                        startTop = lp.topMargin;
                        dragging = false;
                        return true;
                    case MotionEvent.ACTION_MOVE:
                        int dx = (int) (event.getRawX() - downX);
                        int dy = (int) (event.getRawY() - downY);
                        if (Math.abs(dx) > dp(6) || Math.abs(dy) > dp(6)) dragging = true;
                        if (dragging) {
                            lp.leftMargin = Math.max(0, startLeft + dx);
                            lp.topMargin = Math.max(0, startTop + dy);
                            root.setLayoutParams(lp);
                        }
                        return true;
                    case MotionEvent.ACTION_UP:
                        if (!dragging) toggle();
                        return true;
                    default:
                        return false;
                }
            }
        });
    }

    void setFlipAction(Runnable action) {
        flipAction = action;
    }

    void setRowAction(RowAction action) {
        rowAction = action;
    }

    void setFocus(int index) {
        focused = index;
        for (int i = 0; i < rows.length; i++) {
            rows[i].setBackgroundColor(i == focused
                    ? Color.argb(46, 255, 255, 255) : Color.TRANSPARENT);
        }
    }

    private void toggle() {
        collapsed = !collapsed;
        body.setVisibility(collapsed ? View.GONE : View.VISIBLE);
        status.setVisibility(collapsed ? View.GONE : View.VISIBLE);
    }

    void attach(ViewGroup decor) {
        if (attachedTo == decor && root.getParent() == decor) return;
        detach();
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(dp(212), ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.leftMargin = dp(8);
        lp.topMargin = dp(64);
        decor.addView(root, lp);
        attachedTo = decor;
        L.i("panel attached");
    }

    void detach() {
        if (attachedTo != null && root.getParent() == attachedTo) {
            attachedTo.removeView(root);
        }
        attachedTo = null;
    }

    void setStatus(String text) {
        if (status.getText().toString().equals(text)) return;
        status.setText(text);
    }

    void setLines(String[] lines, int[] colors, String note) {
        int shown = 0;
        for (int i = 0; i < rows.length; i++) {
            String value = lines != null && i < lines.length ? lines[i] : null;
            if (value == null) {
                rows[i].setVisibility(View.GONE);
                rows[i].setText("—");
            } else {
                rows[i].setVisibility(View.VISIBLE);
                rows[i].setText(value);
                rows[i].setTextColor(colors != null && i < colors.length
                        ? colors[i] : Color.argb(240, 232, 234, 237));
                shown++;
            }
        }
        if (shown == 0) {
            setFocus(-1);
            if (note != null) setStatus(note);
        }
    }

    private int dp(int value) {
        return Math.round(value * density);
    }
}

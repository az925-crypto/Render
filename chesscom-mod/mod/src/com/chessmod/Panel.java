package com.chessmod;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Graphite Dark panel: a solid card added to the activity's own decor view, so
 * it lives inside chess.com's window instead of a SYSTEM_ALERT_WINDOW overlay.
 *
 * Everything is built in code; the patcher never touches Chess.com's resources.
 */
final class Panel {

    interface RowAction {
        void onRow(int index);
    }

    interface SideAction {
        void onSide(boolean black);
    }

    interface MultiPvAction {
        void onMultiPv(int count);
    }

    private static final String PREFS = "chessmod";
    private static final String KEY_MULTIPV = "multipv";
    private static final String KEY_GLASS = "panel_glass";

    private static final int C_PANEL = 0xFF141415;
    private static final int C_PANEL_GLASS = 0xDB141415;
    private static final int C_DRAWER = 0xFF121213;
    private static final int C_CARD = 0xFF19191B;
    private static final int C_ACTIVE = 0xFF232325;
    private static final int C_SWITCH = 0xFF0F0F10;
    private static final int C_BORDER = 0x17EDEDED;
    private static final int C_BORDER_OUTER = 0x29EDEDED;
    private static final int C_TEXT = 0xFFEDEDED;
    private static final int C_SECOND = 0xFFA1A1A6;
    private static final int C_MUTED = 0xFF85858B;
    private static final int C_ACCENT = 0xFF38BDF8;
    private static final int C_POS = 0xFF4CC38A;
    private static final int C_TRACK = 0xFF2C2C30;
    private static final int C_ON_LIGHT = 0xFF0F0F10;
    private static final int C_BADGE_BEST = 0x2938BDF8;
    private static final int C_BADGE_REST = 0x10EDEDED;

    private static final Typeface MEDIUM = Typeface.create("sans-serif-medium", Typeface.NORMAL);
    private static final Typeface MONO = Typeface.MONOSPACE;

    private final float density;
    private final SharedPreferences prefs;

    private final LinearLayout root;
    private final LinearLayout header;
    private TextView miniScore;
    private LinearLayout sideBox;
    private FrameLayout sideWhite;
    private FrameLayout sideBlack;
    private SliderIcon menuIcon;
    private ChevronIcon collapseIcon;
    private final EvalBar evalBar;
    private final LinearLayout statusRow;
    private TextView statusLeft;
    private TextView statusRight;
    private final LinearLayout rowsContainer;
    private final Row[] rows = new Row[Engine.MAX_MULTIPV];
    private final LinearLayout drawer;
    private TextView mpvValue;
    private final TextView[] mpvButtons = new TextView[Engine.MAX_MULTIPV];
    private TextView solidButton;
    private TextView glassButton;

    private ViewGroup attachedTo;
    private boolean minimized;
    private boolean drawerOpen;
    private boolean glass;
    private boolean black;
    private int multiPv = 3;
    private int focused = -1;

    private RowAction rowAction;
    private SideAction sideAction;
    private MultiPvAction multiPvAction;

    Panel(Activity activity) {
        density = activity.getResources().getDisplayMetrics().density;
        prefs = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        multiPv = clamp(prefs.getInt(KEY_MULTIPV, 3));
        glass = prefs.getBoolean(KEY_GLASS, false);

        root = new LinearLayout(activity);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setClipToOutline(true);
        root.setForeground(borderOnly());
        applyPanelBackground();

        header = buildHeader(activity);
        root.addView(header, lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(34)));

        evalBar = new EvalBar(activity);
        root.addView(evalBar, lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(2)));

        statusRow = buildStatus(activity);
        root.addView(statusRow, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        rowsContainer = buildRows(activity);
        root.addView(rowsContainer, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        drawer = buildDrawer(activity);
        drawer.setVisibility(View.GONE);
        root.addView(drawer, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        setMultiPv(multiPv, false);
        setGlass(glass, false);
        setSide(false);
        setMinimized(false);
    }

    // ---------------------------------------------------------------- header

    private LinearLayout buildHeader(Activity a) {
        LinearLayout bar = new LinearLayout(a);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(10), 0, dp(8), 0);

        FrameLayout iconBox = new FrameLayout(a);
        iconBox.setBackground(box(C_ACTIVE, 6, C_BORDER, 1));
        TextView knight = text(a, "\u265E", 13, C_TEXT, Typeface.DEFAULT);
        knight.setGravity(Gravity.CENTER);
        iconBox.addView(knight, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        bar.addView(iconBox, lp(dp(20), dp(20)));

        TextView title = text(a, "Engine", 12.5f, C_TEXT, MEDIUM);
        title.setSingleLine(true);
        LinearLayout.LayoutParams titleLp = lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        titleLp.leftMargin = dp(6);
        bar.addView(title, titleLp);

        View dot = new View(a);
        GradientDrawable dotBg = new GradientDrawable();
        dotBg.setShape(GradientDrawable.OVAL);
        dotBg.setColor(C_POS);
        dot.setBackground(dotBg);
        LinearLayout.LayoutParams dotLp = lp(dp(5), dp(5));
        dotLp.leftMargin = dp(4);
        bar.addView(dot, dotLp);

        miniScore = text(a, "\u2014", 11.5f, C_POS, MONO);
        miniScore.setSingleLine(true);
        miniScore.setVisibility(View.GONE);
        LinearLayout.LayoutParams scoreLp = lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        scoreLp.leftMargin = dp(4);
        bar.addView(miniScore, scoreLp);

        View spacer = new View(a);
        bar.addView(spacer, new LinearLayout.LayoutParams(0, 1, 1f));

        sideBox = buildSideBox(a);
        LinearLayout.LayoutParams sideLp = lp(LinearLayout.LayoutParams.WRAP_CONTENT, dp(24));
        sideLp.leftMargin = dp(4);
        bar.addView(sideBox, sideLp);

        menuIcon = new SliderIcon(a);
        menuIcon.setBackground(box(Color.TRANSPARENT, 6, 0, 0));
        menuIcon.setContentDescription("Menu pengaturan");
        menuIcon.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                toggleDrawer();
            }
        });
        LinearLayout.LayoutParams menuLp = lp(dp(24), dp(24));
        menuLp.leftMargin = dp(4);
        bar.addView(menuIcon, menuLp);

        collapseIcon = new ChevronIcon(a);
        collapseIcon.setBackground(box(Color.TRANSPARENT, 6, 0, 0));
        collapseIcon.setContentDescription("Perkecil panel");
        collapseIcon.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                setMinimized(!minimized);
            }
        });
        LinearLayout.LayoutParams collapseLp = lp(dp(24), dp(24));
        collapseLp.leftMargin = dp(4);
        bar.addView(collapseIcon, collapseLp);

        installDrag(bar);
        return bar;
    }

    private LinearLayout buildSideBox(Activity a) {
        LinearLayout box = new LinearLayout(a);
        box.setOrientation(LinearLayout.HORIZONTAL);
        box.setGravity(Gravity.CENTER);
        box.setPadding(dp(2), dp(2), dp(2), dp(2));
        box.setBackground(box(C_SWITCH, 6, C_BORDER, 1));

        sideWhite = sideButton(a, false);
        sideBlack = sideButton(a, true);
        box.addView(sideWhite, lp(dp(22), dp(18)));
        LinearLayout.LayoutParams blackLp = lp(dp(22), dp(18));
        blackLp.leftMargin = dp(2);
        box.addView(sideBlack, blackLp);
        return box;
    }

    private FrameLayout sideButton(Activity a, final boolean isBlack) {
        FrameLayout button = new FrameLayout(a);
        View circle = new View(a);
        GradientDrawable disc = new GradientDrawable();
        disc.setShape(GradientDrawable.OVAL);
        disc.setColor(isBlack ? C_PANEL : C_TEXT);
        if (isBlack) disc.setStroke(Math.round(dp(1.5f)), C_SECOND);
        circle.setBackground(disc);
        button.addView(circle, new FrameLayout.LayoutParams(dp(10), dp(10), Gravity.CENTER));
        button.setBackground(box(Color.TRANSPARENT, 4, 0, 0));
        button.setContentDescription(isBlack ? "Hitam di bawah" : "Putih di bawah");
        button.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                if (black != isBlack) {
                    setSide(isBlack);
                    if (sideAction != null) sideAction.onSide(isBlack);
                }
            }
        });
        return button;
    }

    private void installDrag(final View bar) {
        bar.setOnTouchListener(new View.OnTouchListener() {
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
                        if (Math.abs(dx) > dp(4) || Math.abs(dy) > dp(4)) dragging = true;
                        if (dragging) {
                            lp.leftMargin = Math.max(0, startLeft + dx);
                            lp.topMargin = Math.max(0, startTop + dy);
                            root.setLayoutParams(lp);
                        }
                        return true;
                    case MotionEvent.ACTION_UP:
                        return dragging;
                    default:
                        return false;
                }
            }
        });
    }

    // ------------------------------------------------------------ body rows

    private LinearLayout buildStatus(Activity a) {
        LinearLayout row = new LinearLayout(a);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dp(10), dp(6), dp(10), dp(4));

        statusLeft = text(a, "Menunggu posisi", 11, C_MUTED, MONO);
        statusLeft.setSingleLine(true);
        statusRight = text(a, "3 panah", 11, C_MUTED, MONO);
        statusRight.setSingleLine(true);
        statusRight.setGravity(Gravity.END);

        row.addView(statusLeft, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        row.addView(statusRight, lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));
        return row;
    }

    private LinearLayout buildRows(Activity a) {
        LinearLayout list = new LinearLayout(a);
        list.setOrientation(LinearLayout.VERTICAL);
        list.setPadding(dp(6), dp(2), dp(6), dp(8));

        for (int i = 0; i < rows.length; i++) {
            final int index = i;
            Row row = new Row(a, index);
            LinearLayout.LayoutParams lp = lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(26));
            if (i > 0) lp.topMargin = dp(2);
            row.setVisibility(View.GONE);
            list.addView(row, lp);
            rows[i] = row;
        }
        return list;
    }

    // --------------------------------------------------------------- drawer

    private LinearLayout buildDrawer(Activity a) {
        LinearLayout panel = new LinearLayout(a);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setBackgroundColor(C_DRAWER);

        View divider = new View(a);
        divider.setBackgroundColor(C_BORDER);
        panel.addView(divider, lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(1)));

        LinearLayout content = new LinearLayout(a);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(10), dp(10), dp(10), dp(10));
        panel.addView(content, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        LinearLayout counts = new LinearLayout(a);
        counts.setOrientation(LinearLayout.VERTICAL);
        LinearLayout countLabels = new LinearLayout(a);
        countLabels.setOrientation(LinearLayout.HORIZONTAL);
        countLabels.setGravity(Gravity.CENTER_VERTICAL);
        TextView countLabel = text(a, "Jumlah panah gerakan", 11, C_SECOND, Typeface.DEFAULT);
        countLabel.setSingleLine(true);
        mpvValue = text(a, multiPv + " panah", 11, C_TEXT, MONO);
        countLabels.addView(countLabel, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        countLabels.addView(mpvValue, lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));
        LinearLayout.LayoutParams labelsLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        labelsLp.bottomMargin = dp(6);
        counts.addView(countLabels, labelsLp);

        LinearLayout choices = new LinearLayout(a);
        choices.setOrientation(LinearLayout.HORIZONTAL);
        for (int i = 0; i < Engine.MAX_MULTIPV; i++) {
            final int count = i + 1;
            TextView button = text(a, String.valueOf(count), 11, C_SECOND, MONO);
            button.setGravity(Gravity.CENTER);
            button.setContentDescription(count + " panah");
            button.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    chooseMultiPv(count);
                }
            });
            LinearLayout.LayoutParams buttonLp = new LinearLayout.LayoutParams(0, dp(26), 1f);
            if (i < Engine.MAX_MULTIPV - 1) buttonLp.rightMargin = dp(4);
            choices.addView(button, buttonLp);
            mpvButtons[i] = button;
        }
        counts.addView(choices, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));
        content.addView(counts, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        LinearLayout background = new LinearLayout(a);
        background.setOrientation(LinearLayout.VERTICAL);
        TextView bgLabel = text(a, "Latar panel", 11, C_SECOND, Typeface.DEFAULT);
        bgLabel.setSingleLine(true);
        LinearLayout.LayoutParams bgLabelLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        bgLabelLp.bottomMargin = dp(6);
        background.addView(bgLabel, bgLabelLp);

        LinearLayout bgChoices = new LinearLayout(a);
        bgChoices.setOrientation(LinearLayout.HORIZONTAL);
        solidButton = text(a, "Latar solid", 10.5f, C_SECOND, Typeface.DEFAULT);
        glassButton = text(a, "Latar glass", 10.5f, C_SECOND, Typeface.DEFAULT);
        solidButton.setGravity(Gravity.CENTER);
        glassButton.setGravity(Gravity.CENTER);
        solidButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                chooseGlass(false);
            }
        });
        glassButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                chooseGlass(true);
            }
        });
        LinearLayout.LayoutParams solidLp = new LinearLayout.LayoutParams(0, dp(26), 1f);
        solidLp.rightMargin = dp(4);
        bgChoices.addView(solidButton, solidLp);
        bgChoices.addView(glassButton, new LinearLayout.LayoutParams(0, dp(26), 1f));
        background.addView(bgChoices, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        LinearLayout.LayoutParams bgLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        bgLp.topMargin = dp(10);
        content.addView(background, bgLp);

        LinearLayout card = new LinearLayout(a);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(box(C_CARD, 8, C_BORDER, 1));
        card.setPadding(dp(10), dp(8), dp(10), dp(8));

        LinearLayout creditRow = new LinearLayout(a);
        creditRow.setOrientation(LinearLayout.HORIZONTAL);
        creditRow.setGravity(Gravity.CENTER_VERTICAL);
        TextView credit = text(a, "Dibuat oleh BWZ", 11.5f, C_TEXT, MEDIUM);
        credit.setSingleLine(true);
        TextView version = text(a, "v2.1", 10, C_MUTED, MONO);
        creditRow.addView(credit, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        creditRow.addView(version, lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));
        card.addView(creditRow, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        TextView tagline = text(a, "BWZ \u00b7 Stockfish NNUE Overlay", 10.5f, C_MUTED,
                Typeface.DEFAULT);
        tagline.setSingleLine(true);
        LinearLayout.LayoutParams taglineLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        taglineLp.topMargin = dp(2);
        card.addView(tagline, taglineLp);

        LinearLayout.LayoutParams cardLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        cardLp.topMargin = dp(10);
        content.addView(card, cardLp);

        return panel;
    }

    // ---------------------------------------------------------------- state

    void setStatus(String left, String right) {
        statusLeft.setText(left);
        statusRight.setText(right);
    }

    void setMeta(String right) {
        statusRight.setText(right);
    }

    void setLines(Engine.Result result) {
        int count = result == null ? 0 : result.count;
        for (int i = 0; i < rows.length; i++) {
            boolean show = i < count && result.moves[i] != null;
            rows[i].setVisibility(show ? View.VISIBLE : View.GONE);
            if (show) {
                rows[i].bind(result.moves[i], result.scoreText[i], i);
            }
        }
        miniScore.setText(count > 0 && result.moves[0] != null
                ? result.scoreText[0] : "\u2014");
        applyRowStyles();
    }

    void setEval(int cpWhite) {
        evalBar.setScore(cpWhite);
    }

    void setFocus(int index) {
        focused = index >= 0 && index < multiPv ? index : -1;
        applyRowStyles();
    }

    void setSide(boolean isBlack) {
        black = isBlack;
        styleSide(sideWhite, !black);
        styleSide(sideBlack, black);
    }

    int getMultiPv() {
        return multiPv;
    }

    void setRowAction(RowAction action) {
        rowAction = action;
    }

    void setSideAction(SideAction action) {
        sideAction = action;
    }

    void setMultiPvAction(MultiPvAction action) {
        multiPvAction = action;
    }

    private void chooseMultiPv(int count) {
        if (count == multiPv) return;
        setMultiPv(count, true);
    }

    private void setMultiPv(int count, boolean notify) {
        multiPv = clamp(count);
        prefs.edit().putInt(KEY_MULTIPV, multiPv).apply();
        mpvValue.setText(multiPv + " panah");
        for (int i = 0; i < mpvButtons.length; i++) {
            styleChoice(mpvButtons[i], i + 1 == multiPv);
        }
        for (int i = multiPv; i < rows.length; i++) {
            rows[i].setVisibility(View.GONE);
        }
        statusRight.setText(multiPv + " panah");
        applyRowStyles();
        if (notify && multiPvAction != null) multiPvAction.onMultiPv(multiPv);
    }

    private void chooseGlass(boolean value) {
        if (value == glass) return;
        setGlass(value, true);
    }

    private void setGlass(boolean value, boolean save) {
        glass = value;
        if (save) prefs.edit().putBoolean(KEY_GLASS, glass).apply();
        applyPanelBackground();
        styleChoice(solidButton, !glass);
        styleChoice(glassButton, glass);
    }

    private void setMinimized(boolean value) {
        minimized = value;
        evalBar.setVisibility(value ? View.GONE : View.VISIBLE);
        statusRow.setVisibility(value ? View.GONE : View.VISIBLE);
        rowsContainer.setVisibility(value ? View.GONE : View.VISIBLE);
        sideBox.setVisibility(value ? View.GONE : View.VISIBLE);
        menuIcon.setVisibility(value ? View.GONE : View.VISIBLE);
        miniScore.setVisibility(value ? View.VISIBLE : View.GONE);
        if (value && drawerOpen) {
            drawerOpen = false;
            menuIcon.setActive(false);
            menuIcon.setBackground(box(Color.TRANSPARENT, 6, 0, 0));
        }
        drawer.setVisibility(drawerOpen ? View.VISIBLE : View.GONE);
        collapseIcon.setCollapsed(value);
        updateWidth();
    }

    private void toggleDrawer() {
        drawerOpen = !drawerOpen;
        drawer.setVisibility(drawerOpen ? View.VISIBLE : View.GONE);
        menuIcon.setActive(drawerOpen);
        menuIcon.setBackground(box(drawerOpen ? C_ACTIVE : Color.TRANSPARENT, 6, 0, 0));
    }

    private void applyPanelBackground() {
        root.setBackground(box(glass ? C_PANEL_GLASS : C_PANEL, 14, C_BORDER_OUTER, 1));
    }

    private void applyRowStyles() {
        int highlight = focused >= 0 ? focused : 0;
        for (int i = 0; i < rows.length; i++) {
            rows[i].setBackground(box(i == highlight ? C_ACTIVE : Color.TRANSPARENT,
                    8, 0, 0));
        }
    }

    private void styleSide(FrameLayout button, boolean active) {
        button.setBackground(box(active ? C_ACTIVE : Color.TRANSPARENT, 4, 0, 0));
    }

    private void styleChoice(TextView button, boolean active) {
        button.setBackground(box(active ? C_TEXT : C_CARD, 6, active ? 0 : C_BORDER, 1));
        button.setTextColor(active ? C_ON_LIGHT : C_SECOND);
    }

    // --------------------------------------------------------------- attach

    void attach(ViewGroup decor) {
        if (attachedTo == decor && root.getParent() == decor) return;
        detach();
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                minimized ? ViewGroup.LayoutParams.WRAP_CONTENT : dp(240),
                ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.leftMargin = dp(8);
        lp.topMargin = dp(64);
        decor.addView(root, lp);
        attachedTo = decor;
        root.setMinimumWidth(minimized ? dp(172) : 0);
        L.i("panel attached");
    }

    void detach() {
        if (attachedTo != null && root.getParent() == attachedTo) {
            attachedTo.removeView(root);
        }
        attachedTo = null;
    }

    private void updateWidth() {
        if (attachedTo == null) return;
        ViewGroup.LayoutParams params = root.getLayoutParams();
        if (!(params instanceof FrameLayout.LayoutParams)) return;
        FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) params;
        lp.width = minimized ? ViewGroup.LayoutParams.WRAP_CONTENT : dp(240);
        root.setLayoutParams(lp);
        root.setMinimumWidth(minimized ? dp(172) : 0);
    }

    // ---------------------------------------------------------------- chrome

    private final class Row extends LinearLayout {

        private final TextView badge;
        private final TextView move;
        private final TextView score;
        private final int index;

        Row(Context context, int index) {
            super(context);
            this.index = index;
            setOrientation(HORIZONTAL);
            setGravity(Gravity.CENTER_VERTICAL);
            setPadding(dp(6), 0, dp(6), 0);
            setBackground(box(Color.TRANSPARENT, 8, 0, 0));

            badge = text(context, "1", 10.5f, C_ACCENT, MONO);
            badge.setGravity(Gravity.CENTER);
            addView(badge, lp(dp(18), dp(18)));

            move = text(context, "", 12.5f, C_TEXT, MONO);
            move.setSingleLine(true);
            move.setEllipsize(TextUtils.TruncateAt.END);
            LinearLayout.LayoutParams moveLp = new LinearLayout.LayoutParams(0,
                    LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            moveLp.leftMargin = dp(8);
            addView(move, moveLp);

            score = text(context, "", 11.5f, C_POS, MONO);
            score.setSingleLine(true);
            score.setGravity(Gravity.END);
            LinearLayout.LayoutParams scoreLp = lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT);
            scoreLp.leftMargin = dp(6);
            addView(score, scoreLp);

            setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    if (rowAction != null) rowAction.onRow(index);
                }
            });
        }

        void bind(String moveText, String scoreText, int rank) {
            badge.setText(String.valueOf(rank + 1));
            badge.setBackground(box(rank == 0 ? C_BADGE_BEST : C_BADGE_REST, 5, 0, 0));
            badge.setTextColor(rank == 0 ? C_ACCENT : rank < 3 ? C_POS : C_MUTED);
            move.setText(moveText);
            move.setTextColor(rank == 0 ? C_TEXT : C_SECOND);
            score.setText(scoreText);
            score.setTextColor(scoreText != null && scoreText.startsWith("-")
                    ? C_SECOND : C_POS);
        }
    }

    private static final class EvalBar extends View {

        private final Paint track = new Paint();
        private final Paint fill = new Paint();
        private float fraction = 0.5f;

        EvalBar(Context context) {
            super(context);
            track.setColor(C_TRACK);
            fill.setColor(C_TEXT);
        }

        void setScore(int cpWhite) {
            float next = EvalMath.whiteFraction(cpWhite);
            if (Math.abs(next - fraction) < 0.001f) return;
            fraction = next;
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            int width = getWidth(), height = getHeight();
            canvas.drawRect(0, 0, width, height, track);
            canvas.drawRect(0, 0, width * fraction, height, fill);
        }
    }

    private static final class SliderIcon extends View {

        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float density;
        private boolean active;

        SliderIcon(Context context) {
            super(context);
            density = context.getResources().getDisplayMetrics().density;
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeCap(Paint.Cap.ROUND);
            paint.setStrokeWidth(1.5f * density);
            paint.setColor(C_SECOND);
        }

        void setActive(boolean value) {
            active = value;
            paint.setColor(value ? C_TEXT : C_SECOND);
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float width = getWidth(), height = getHeight();
            float left = width * 0.22f, right = width * 0.78f;
            float[] ys = {height * 0.30f, height * 0.50f, height * 0.70f};
            float[] knobs = {0.40f, 0.62f, 0.34f};
            for (int i = 0; i < ys.length; i++) {
                canvas.drawLine(left, ys[i], right, ys[i], paint);
                paint.setStyle(Paint.Style.FILL);
                canvas.drawCircle(left + (right - left) * knobs[i], ys[i],
                        1.8f * density, paint);
                paint.setStyle(Paint.Style.STROKE);
            }
        }
    }

    private static final class ChevronIcon extends View {

        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path path = new Path();
        private final float density;
        private boolean collapsed;

        ChevronIcon(Context context) {
            super(context);
            density = context.getResources().getDisplayMetrics().density;
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeCap(Paint.Cap.ROUND);
            paint.setStrokeJoin(Paint.Join.ROUND);
            paint.setStrokeWidth(1.5f * density);
            paint.setColor(C_SECOND);
        }

        void setCollapsed(boolean value) {
            collapsed = value;
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float width = getWidth(), height = getHeight();
            float top = height * 0.38f, bottom = height * 0.62f;
            path.reset();
            path.moveTo(width * 0.30f, collapsed ? top : bottom);
            path.lineTo(width * 0.50f, collapsed ? bottom : top);
            path.lineTo(width * 0.70f, collapsed ? top : bottom);
            canvas.drawPath(path, paint);
        }
    }

    // ----------------------------------------------------------------- utils

    private LinearLayout.LayoutParams lp(int width, int height) {
        return new LinearLayout.LayoutParams(width, height);
    }

    private TextView text(Context context, String value, float sp, int color, Typeface face) {
        TextView view = new TextView(context);
        view.setText(value);
        view.setTextSize(sp);
        view.setTextColor(color);
        view.setTypeface(face);
        return view;
    }

    private GradientDrawable borderOnly() {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setShape(GradientDrawable.RECTANGLE);
        drawable.setColor(Color.TRANSPARENT);
        drawable.setCornerRadius(dp(14));
        drawable.setStroke(Math.max(1, dp(1)), C_BORDER_OUTER);
        return drawable;
    }

    private GradientDrawable box(int color, int radiusDp, int strokeColor, float strokeDp) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setShape(GradientDrawable.RECTANGLE);
        drawable.setColor(color);
        drawable.setCornerRadius(dp(radiusDp));
        if (strokeColor != 0) {
            drawable.setStroke(Math.max(1, Math.round(dp(strokeDp))), strokeColor);
        }
        return drawable;
    }

    private int dp(int value) {
        return Math.round(value * density);
    }

    private int dp(float value) {
        return Math.round(value * density);
    }

    private static int clamp(int value) {
        return Math.max(1, Math.min(Engine.MAX_MULTIPV, value));
    }
}

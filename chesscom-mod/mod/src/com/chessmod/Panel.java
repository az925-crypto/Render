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
import android.widget.ScrollView;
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

    interface EngineAction {
        void onEngine(int depth, int threads, int hash, int timeMs);
    }

    interface HideAction {
        void onHidden(boolean hidden);
    }

    private interface OptionAction {
        void onOption(int value);
    }

    private static final String PREFS = "chessmod";
    private static final String KEY_MULTIPV = "multipv";
    private static final String KEY_GLASS = "panel_glass";
    private static final String KEY_DEPTH = "engine_depth";
    private static final String KEY_THREADS = "engine_threads";
    private static final String KEY_HASH = "engine_hash";
    private static final String KEY_TIME = "engine_time";

    private static final int[] DEPTHS = {0, 12, 16, 20, 24};
    private static final String[] DEPTH_LABELS = {"Auto", "12", "16", "20", "24"};
    private static final int[] THREADS = {1, 2, 4};
    private static final int[] HASHES = {16, 64, 128};
    private static final int[] TIMES = {0, 1000, 2000, 3000, 5000};
    private static final String[] TIME_LABELS = {"Bebas", "1s", "2s", "3s", "5s"};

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
    private ChoiceRow depthRow;
    private ChoiceRow threadsRow;
    private ChoiceRow hashRow;
    private ChoiceRow timeRow;
    private FrameLayout bubble;

    private ViewGroup attachedTo;
    private boolean minimized;
    private boolean drawerOpen;
    private boolean hidden;
    private boolean glass;
    private boolean black;
    private int multiPv = 3;
    private int depth;
    private int threads = 2;
    private int hashMb = 64;
    private int timeLimit;
    private int focused = -1;

    private RowAction rowAction;
    private SideAction sideAction;
    private MultiPvAction multiPvAction;
    private EngineAction engineAction;
    private HideAction hideAction;

    Panel(Activity activity) {
        density = activity.getResources().getDisplayMetrics().density;
        prefs = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        multiPv = clamp(prefs.getInt(KEY_MULTIPV, 3));
        glass = prefs.getBoolean(KEY_GLASS, false);
        depth = clampDepth(prefs.getInt(KEY_DEPTH, 0));
        threads = clampThreads(prefs.getInt(KEY_THREADS, 2));
        hashMb = clampHash(prefs.getInt(KEY_HASH, 64));
        timeLimit = clampTime(prefs.getInt(KEY_TIME, 0));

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

        bubble = buildBubble(activity);
        bubble.setVisibility(View.GONE);
        root.addView(bubble, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.MATCH_PARENT));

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
                        if (!dragging) view.performClick();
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

        // Five settings groups outgrow a short screen, so the drawer scrolls.
        ScrollView scroll = new ScrollView(a);
        scroll.setFillViewport(true);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.addView(content, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT));
        panel.addView(scroll, lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(300)));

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

        depthRow = new ChoiceRow(a, "Kedalaman", DEPTH_LABELS, DEPTHS, depth, "",
                new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        depth = value;
                        prefs.edit().putInt(KEY_DEPTH, depth).apply();
                        notifyEngine();
                    }
                });
        addSetting(content, depthRow);

        threadsRow = new ChoiceRow(a, "Thread CPU", new String[]{"1", "2", "4"}, THREADS,
                threads, "", new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        threads = value;
                        prefs.edit().putInt(KEY_THREADS, threads).apply();
                        notifyEngine();
                    }
                });
        addSetting(content, threadsRow);

        hashRow = new ChoiceRow(a, "Memori hash", new String[]{"16", "64", "128"}, HASHES,
                hashMb, " MB", new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        hashMb = value;
                        prefs.edit().putInt(KEY_HASH, hashMb).apply();
                        notifyEngine();
                    }
                });
        addSetting(content, hashRow);

        timeRow = new ChoiceRow(a, "Batas waktu", TIME_LABELS, TIMES, timeLimit, "",
                new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        timeLimit = value;
                        prefs.edit().putInt(KEY_TIME, timeLimit).apply();
                        notifyEngine();
                    }
                });
        addSetting(content, timeRow);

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

        TextView hide = text(a, "Sembunyikan panel", 11, C_SECOND, MEDIUM);
        hide.setGravity(Gravity.CENTER);
        hide.setContentDescription("Sembunyikan panel jadi gelembung kecil");
        hide.setBackground(box(C_CARD, 6, C_BORDER, 1));
        hide.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                setHidden(true);
            }
        });
        LinearLayout.LayoutParams hideLp = lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(28));
        hideLp.topMargin = dp(10);
        content.addView(hide, hideLp);

        LinearLayout card = new LinearLayout(a);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(box(C_CARD, 8, C_BORDER, 1));
        card.setPadding(dp(10), dp(8), dp(10), dp(8));

        LinearLayout creditRow = new LinearLayout(a);
        creditRow.setOrientation(LinearLayout.HORIZONTAL);
        creditRow.setGravity(Gravity.CENTER_VERTICAL);
        TextView credit = text(a, "Dibuat oleh BWZ", 11.5f, C_TEXT, MEDIUM);
        credit.setSingleLine(true);
        TextView version = text(a, "v2.3", 10, C_MUTED, MONO);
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

    private void addSetting(LinearLayout content, View row) {
        LinearLayout.LayoutParams params = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        params.topMargin = dp(10);
        content.addView(row, params);
    }

    private FrameLayout buildBubble(Activity a) {
        FrameLayout frame = new FrameLayout(a);
        TextView knight = text(a, "\u265E", 15, C_TEXT, Typeface.DEFAULT);
        knight.setGravity(Gravity.CENTER);
        frame.addView(knight, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        frame.setContentDescription("Buka panel engine");
        frame.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                setHidden(false);
            }
        });
        installDrag(frame);
        return frame;
    }

    /** One labelled row of choice chips with the current value on the right. */
    private final class ChoiceRow extends LinearLayout {

        private final TextView value;
        private final TextView[] buttons;
        private final String[] labels;
        private final int[] values;
        private final String suffix;
        private final OptionAction action;
        private int selected;

        ChoiceRow(Activity a, String title, String[] labels, int[] values, int current,
                String suffix, OptionAction action) {
            super(a);
            this.labels = labels;
            this.values = values;
            this.suffix = suffix;
            this.action = action;
            setOrientation(VERTICAL);

            LinearLayout head = new LinearLayout(a);
            head.setOrientation(HORIZONTAL);
            head.setGravity(Gravity.CENTER_VERTICAL);
            TextView label = text(a, title, 11, C_SECOND, Typeface.DEFAULT);
            label.setSingleLine(true);
            value = text(a, "", 11, C_TEXT, MONO);
            head.addView(label, new LinearLayout.LayoutParams(0,
                    LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
            head.addView(value, lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT));
            LinearLayout.LayoutParams headLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT);
            headLp.bottomMargin = dp(6);
            addView(head, headLp);

            LinearLayout chips = new LinearLayout(a);
            chips.setOrientation(HORIZONTAL);
            buttons = new TextView[labels.length];
            for (int i = 0; i < labels.length; i++) {
                final int index = i;
                TextView button = text(a, labels[i], 11, C_SECOND, MONO);
                button.setGravity(Gravity.CENTER);
                button.setOnClickListener(new View.OnClickListener() {
                    @Override
                    public void onClick(View view) {
                        select(index);
                        if (action != null) action.onOption(values[index]);
                    }
                });
                LinearLayout.LayoutParams buttonLp =
                        new LinearLayout.LayoutParams(0, dp(26), 1f);
                if (i < labels.length - 1) buttonLp.rightMargin = dp(4);
                chips.addView(button, buttonLp);
                buttons[i] = button;
            }
            addView(chips, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT));

            int found = 0;
            for (int i = 0; i < values.length; i++) {
                if (values[i] == current) found = i;
            }
            select(found);
        }

        void select(int index) {
            selected = Math.max(0, Math.min(values.length - 1, index));
            for (int i = 0; i < buttons.length; i++) {
                styleChoice(buttons[i], i == selected);
            }
            value.setText(labels[selected] + suffix);
        }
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
    }

    /**
     * WDL when Stockfish reports it, centipawns otherwise. Streaming calls this
     * on every partial result, so keep it allocation-free.
     */
    void setEval(Engine.Result result) {
        if (result == null || result.count == 0 || result.moves[0] == null) {
            evalBar.setFraction(0.5f);
            return;
        }
        if (result.hasWdl && result.wdlWin[0] >= 0) {
            evalBar.setFraction(EvalMath.whiteFractionFromWdl(
                    result.wdlWin[0], result.wdlDraw[0]));
        } else {
            evalBar.setFraction(EvalMath.whiteFraction(result.scores[0]));
        }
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

    void setEngineAction(EngineAction action) {
        engineAction = action;
    }

    void setHideAction(HideAction action) {
        hideAction = action;
    }

    int getDepth() {
        return depth;
    }

    int getThreads() {
        return threads;
    }

    int getHash() {
        return hashMb;
    }

    int getTime() {
        return timeLimit;
    }

    private void notifyEngine() {
        if (engineAction != null) engineAction.onEngine(depth, threads, hashMb, timeLimit);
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
        if (value && drawerOpen) {
            drawerOpen = false;
            menuIcon.setActive(false);
            menuIcon.setBackground(box(Color.TRANSPARENT, 6, 0, 0));
        }
        collapseIcon.setCollapsed(value);
        applyVisibility();
        updateWidth();
    }

    /**
     * Hide everything except a small semi-transparent bubble. Tapping the
     * bubble brings the panel back; arrows follow the same state.
     */
    void setHidden(boolean value) {
        if (hidden == value) return;
        hidden = value;
        if (value && drawerOpen) {
            drawerOpen = false;
            menuIcon.setActive(false);
            menuIcon.setBackground(box(Color.TRANSPARENT, 6, 0, 0));
        }
        applyVisibility();
        updateWidth();
        if (hideAction != null) hideAction.onHidden(hidden);
    }

    boolean isHidden() {
        return hidden;
    }

    private void applyVisibility() {
        boolean show = !hidden;
        boolean full = show && !minimized;
        // The drawer replaces the move list so the settings fit one screen.
        boolean body = full && !drawerOpen;
        header.setVisibility(show ? View.VISIBLE : View.GONE);
        bubble.setVisibility(show ? View.GONE : View.VISIBLE);
        evalBar.setVisibility(full ? View.VISIBLE : View.GONE);
        statusRow.setVisibility(body ? View.VISIBLE : View.GONE);
        rowsContainer.setVisibility(body ? View.VISIBLE : View.GONE);
        sideBox.setVisibility(full ? View.VISIBLE : View.GONE);
        menuIcon.setVisibility(full ? View.VISIBLE : View.GONE);
        miniScore.setVisibility(show && minimized ? View.VISIBLE : View.GONE);
        drawer.setVisibility(show && drawerOpen ? View.VISIBLE : View.GONE);
        if (hidden) {
            root.setForeground(null);
            root.setBackground(box(0xD9141415, 20, C_BORDER_OUTER, 1));
            root.setAlpha(0.62f);
        } else {
            root.setForeground(borderOnly());
            root.setAlpha(1f);
            applyPanelBackground();
        }
    }

    private void toggleDrawer() {
        if (hidden) return;
        drawerOpen = !drawerOpen;
        menuIcon.setActive(drawerOpen);
        menuIcon.setBackground(box(drawerOpen ? C_ACTIVE : Color.TRANSPARENT, 6, 0, 0));
        applyVisibility();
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
                hidden ? dp(40)
                        : minimized ? ViewGroup.LayoutParams.WRAP_CONTENT : dp(240),
                hidden ? dp(40) : ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.leftMargin = dp(8);
        lp.topMargin = dp(64);
        decor.addView(root, lp);
        attachedTo = decor;
        root.setMinimumWidth(hidden || !minimized ? 0 : dp(172));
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
        if (hidden) {
            lp.width = dp(40);
            lp.height = dp(40);
            root.setMinimumWidth(0);
        } else {
            lp.width = minimized ? ViewGroup.LayoutParams.WRAP_CONTENT : dp(240);
            lp.height = ViewGroup.LayoutParams.WRAP_CONTENT;
            root.setMinimumWidth(minimized ? dp(172) : 0);
        }
        root.setLayoutParams(lp);
    }

    // ---------------------------------------------------------------- chrome

    private final class Row extends LinearLayout {

        private final TextView badge;
        private final TextView move;
        private final TextView score;
        private final int index;
        private int boundRank = -1;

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
            if (rank != boundRank) {
                boundRank = rank;
                badge.setBackground(box(rank == 0 ? C_BADGE_BEST : C_BADGE_REST, 5, 0, 0));
                badge.setTextColor(rank == 0 ? C_ACCENT : rank < 3 ? C_POS : C_MUTED);
                move.setTextColor(rank == 0 ? C_TEXT : C_SECOND);
            }
            badge.setText(String.valueOf(rank + 1));
            move.setText(moveText);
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

        void setFraction(float next) {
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

    private static int clampDepth(int value) {
        for (int option : DEPTHS) {
            if (option == value) return value;
        }
        return 0;
    }

    private static int clampThreads(int value) {
        for (int option : THREADS) {
            if (option == value) return value;
        }
        return 2;
    }

    private static int clampHash(int value) {
        for (int option : HASHES) {
            if (option == value) return value;
        }
        return 64;
    }

    private static int clampTime(int value) {
        for (int option : TIMES) {
            if (option == value) return value;
        }
        return 0;
    }
}

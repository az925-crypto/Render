/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.text.Spannable;
import android.text.SpannableString;
import android.text.TextUtils;
import android.text.style.ForegroundColorSpan;
import android.text.style.RelativeSizeSpan;
import android.transition.AutoTransition;
import android.transition.TransitionManager;
import android.view.Gravity;
import android.view.animation.PathInterpolator;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/**
 * Ink Matrix + Glass panel: a solid card added to the activity's own decor
 * view, so it lives inside chess.com's window instead of a
 * SYSTEM_ALERT_WINDOW overlay.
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
    private static final String KEY_POS_X = "panel_x";
    private static final String KEY_POS_Y = "panel_y";

    private static final int[] DEPTHS = {0, 12, 16, 20, 24};
    private static final String[] DEPTH_LABELS = {"Auto", "12", "16", "20", "24"};
    private static final int[] THREADS = {1, 2, 4};
    private static final int[] HASHES = {16, 64, 128};
    private static final int[] TIMES = {0, 1000, 2000, 3000, 5000};
    private static final String[] TIME_LABELS = {"Bebas", "1s", "2s", "3s", "5s"};

    private static final int C_PANEL = 0xFF0C0F16;
    private static final int C_PANEL_GLASS = 0xC20C0F16;
    private static final int C_DRAWER = 0xFF090B11;
    private static final int C_DRAWER_GLASS = 0xB8090B11;
    private static final int C_CARD = 0xFF131823;
    private static final int C_ACTIVE = 0xFF1A2130;
    private static final int C_SWITCH = 0xFF07090E;
    private static final int C_BORDER = 0x1AEEF0F5;
    private static final int C_BORDER_OUTER = 0x33EEF0F5;
    private static final int C_CHIP_ACTIVE = 0xFF1E293B;
    private static final int C_CHIP_BORDER_ACTIVE = 0x55EEF0F5;
    private static final int C_CHIP_BORDER_ACCENT = 0x8C38BDF8;
    private static final int C_TEXT = 0xFFEEF0F5;
    private static final int C_SECOND = 0xFFA3A9B8;
    private static final int C_MUTED = 0xFF7A8296;
    private static final int C_ACCENT = 0xFF38BDF8;
    private static final int C_POS = 0xFF4CC38A;
    private static final int C_ALERT = 0xFFFF7A7A;
    private static final int C_TRACK = 0xFF1B2232;
    private static final int C_ON_LIGHT = 0xFF07090E;
    private static final int C_BADGE_BEST = 0x2E38BDF8;
    private static final int C_BADGE_REST = 0x14EEF0F5;
    private static final int C_ROW_BAR = 0x1E38BDF8;

    private static final Typeface MEDIUM = Typeface.create("sans-serif-medium", Typeface.NORMAL);
    private static final Typeface MONO = Typeface.MONOSPACE;

    private final float density;
    private final SharedPreferences prefs;

    private final LinearLayout root;
    private final LinearLayout mainCol;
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
    private LinearLayout advancedSection;
    private TextView advancedToggle;
    private TextView buildLine;
    private TextView certLine;
    private FrameLayout bubble;

    private ViewGroup attachedTo;
    private boolean minimized;
    private boolean drawerOpen;
    private boolean advancedOpen;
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
        glass = prefs.getBoolean(KEY_GLASS, true);
        depth = clampDepth(prefs.getInt(KEY_DEPTH, 0));
        threads = clampThreads(prefs.getInt(KEY_THREADS, 2));
        hashMb = clampHash(prefs.getInt(KEY_HASH, 64));
        timeLimit = clampTime(prefs.getInt(KEY_TIME, 0));

        root = new LinearLayout(activity);
        root.setOrientation(LinearLayout.HORIZONTAL);
        root.setClipToOutline(true);
        root.setElevation(dp(12));
        root.setForeground(borderOnly());
        applyPanelBackground();

        evalBar = new EvalBar(activity);
        root.addView(evalBar, lp(dp(6), LinearLayout.LayoutParams.MATCH_PARENT));

        mainCol = new LinearLayout(activity);
        mainCol.setOrientation(LinearLayout.VERTICAL);
        root.addView(mainCol, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        header = buildHeader(activity);
        mainCol.addView(header, lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(38)));

        statusRow = buildStatus(activity);
        mainCol.addView(statusRow, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        rowsContainer = buildRows(activity);
        mainCol.addView(rowsContainer, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        drawer = buildDrawer(activity);
        drawer.setVisibility(View.GONE);
        mainCol.addView(drawer, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        bubble = buildBubble(activity);
        bubble.setVisibility(View.GONE);
        root.addView(bubble, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.MATCH_PARENT));

        setMultiPv(multiPv, false);
        setGlass(glass, false);
        setSide(false);
        setMinimized(false);
        loadProvenance(activity);
    }

    // ---------------------------------------------------------------- header

    private LinearLayout buildHeader(Activity a) {
        LinearLayout bar = new LinearLayout(a);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(12), 0, dp(8), 0);

        FrameLayout iconBox = new FrameLayout(a);
        iconBox.setBackground(box(C_ACTIVE, 6, C_BORDER, 1));
        KnightIcon knight = new KnightIcon(a);
        iconBox.addView(knight, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        bar.addView(iconBox, lp(dp(22), dp(22)));

        TextView title = text(a, Brand.AUTHOR, 12.5f, C_TEXT, MEDIUM);
        title.setSingleLine(true);
        title.setContentDescription("Panel engine " + Brand.AUTHOR);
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
                            int maxX = attachedTo != null ? Math.max(0, attachedTo.getWidth() - root.getWidth()) : Integer.MAX_VALUE;
                            int maxY = attachedTo != null ? Math.max(0, attachedTo.getHeight() - root.getHeight()) : Integer.MAX_VALUE;
                            lp.leftMargin = Math.max(0, Math.min(maxX, startLeft + dx));
                            lp.topMargin = Math.max(0, Math.min(maxY, startTop + dy));
                            root.setLayoutParams(lp);
                        }
                        return true;
                    case MotionEvent.ACTION_UP:
                        if (dragging) {
                            prefs.edit()
                                    .putInt(KEY_POS_X, lp.leftMargin)
                                    .putInt(KEY_POS_Y, lp.topMargin)
                                    .apply();
                        } else {
                            view.performClick();
                        }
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
        row.setPadding(dp(12), dp(8), dp(12), dp(4));

        statusLeft = text(a, "Menunggu posisi", 11.5f, C_SECOND, Typeface.DEFAULT);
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
        list.setPadding(dp(8), dp(4), dp(8), dp(10));

        for (int i = 0; i < rows.length; i++) {
            final int index = i;
            Row row = new Row(a, index);
            LinearLayout.LayoutParams lp = lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(30));
            if (i > 0) lp.topMargin = dp(3);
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

        int screenH = a.getResources().getDisplayMetrics().heightPixels;
        int maxDrawerH = Math.min(dp(260), Math.max(dp(160), screenH / 2));
        MaxHeightScrollView scroll = new MaxHeightScrollView(a, maxDrawerH);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.addView(content, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT));
        panel.addView(scroll, lp(LinearLayout.LayoutParams.MATCH_PARENT,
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

        advancedToggle = text(a, "Lanjutan \u25BE", 11, C_SECOND, MEDIUM);
        advancedToggle.setGravity(Gravity.CENTER_VERTICAL);
        advancedToggle.setPadding(dp(8), 0, dp(8), 0);
        advancedToggle.setBackground(box(C_CARD, 6, C_BORDER, 1));
        advancedToggle.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                animateLayout();
                advancedOpen = !advancedOpen;
                advancedSection.setVisibility(advancedOpen ? View.VISIBLE : View.GONE);
                advancedToggle.setText(advancedOpen ? "Lanjutan \u25B4" : "Lanjutan \u25BE");
            }
        });
        LinearLayout.LayoutParams advToggleLp = lp(LinearLayout.LayoutParams.MATCH_PARENT, dp(26));
        advToggleLp.topMargin = dp(10);
        content.addView(advancedToggle, advToggleLp);

        advancedSection = new LinearLayout(a);
        advancedSection.setOrientation(LinearLayout.VERTICAL);
        advancedSection.setVisibility(View.GONE);
        content.addView(advancedSection, lp(LinearLayout.LayoutParams.MATCH_PARENT,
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
        addSetting(advancedSection, depthRow);

        threadsRow = new ChoiceRow(a, "Thread CPU", new String[]{"1", "2", "4"}, THREADS,
                threads, "", new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        threads = value;
                        prefs.edit().putInt(KEY_THREADS, threads).apply();
                        notifyEngine();
                    }
                });
        addSetting(advancedSection, threadsRow);

        hashRow = new ChoiceRow(a, "Memori hash", new String[]{"16", "64", "128"}, HASHES,
                hashMb, " MB", new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        hashMb = value;
                        prefs.edit().putInt(KEY_HASH, hashMb).apply();
                        notifyEngine();
                    }
                });
        addSetting(advancedSection, hashRow);

        timeRow = new ChoiceRow(a, "Batas waktu", TIME_LABELS, TIMES, timeLimit, "",
                new OptionAction() {
                    @Override
                    public void onOption(int value) {
                        timeLimit = value;
                        prefs.edit().putInt(KEY_TIME, timeLimit).apply();
                        notifyEngine();
                    }
                });
        addSetting(advancedSection, timeRow);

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
        TextView credit = text(a, "Dibuat oleh " + Brand.AUTHOR, 11.5f, C_TEXT, MEDIUM);
        credit.setSingleLine(true);
        TextView version = text(a, "v" + Brand.VERSION, 10, C_MUTED, MONO);
        creditRow.addView(credit, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        creditRow.addView(version, lp(LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));
        card.addView(creditRow, lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        TextView tagline = text(a, Brand.AUTHOR + " \u00b7 Stockfish NNUE Overlay", 10.5f,
                C_MUTED, Typeface.DEFAULT);
        tagline.setSingleLine(true);
        LinearLayout.LayoutParams taglineLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        taglineLp.topMargin = dp(2);
        card.addView(tagline, taglineLp);

        buildLine = text(a, "Build \u2026", 9.5f, C_MUTED, MONO);
        buildLine.setSingleLine(true);
        LinearLayout.LayoutParams buildLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        buildLp.topMargin = dp(4);
        card.addView(buildLine, buildLp);

        certLine = text(a, "Signature \u2026", 9.5f, C_MUTED, MONO);
        certLine.setSingleLine(true);
        LinearLayout.LayoutParams certLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        certLp.topMargin = dp(1);
        card.addView(certLine, certLp);

        if (!Brand.creditIntact()) {
            TextView warning = text(a, "KREDIT DIUBAH \u2014 bukan rilis resmi "
                    + Brand.ORIGINAL, 9.5f, C_ALERT, MEDIUM);
            warning.setSingleLine(false);
            LinearLayout.LayoutParams warningLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT);
            warningLp.topMargin = dp(4);
            card.addView(warning, warningLp);
        }

        LinearLayout.LayoutParams cardLp = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        cardLp.topMargin = dp(10);
        content.addView(card, cardLp);

        return panel;
    }

    private void loadProvenance(final Activity activity) {
        final Context context = activity.getApplicationContext();
        Thread thread = new Thread(new Runnable() {
            @Override
            public void run() {
                final BuildInfo.Info info = BuildInfo.probe(context);
                activity.runOnUiThread(new Runnable() {
                    @Override
                    public void run() {
                        applyProvenance(info);
                    }
                });
            }
        }, "zertex-provenance");
        thread.setDaemon(true);
        thread.start();
    }

    private void applyProvenance(BuildInfo.Info info) {
        if (buildLine != null) {
            buildLine.setText("Build " + info.dexShort() + " \u00b7 dex");
        }
        if (certLine != null) {
            boolean official = info.officialSignature;
            certLine.setText((official ? "Signature resmi \u00b7 " : "Signature lain \u00b7 ")
                    + info.certShort());
            certLine.setTextColor(official ? C_MUTED : C_ALERT);
        }
    }

    private void addSetting(LinearLayout content, View row) {
        LinearLayout.LayoutParams params = lp(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        params.topMargin = dp(10);
        content.addView(row, params);
    }

    private FrameLayout buildBubble(Activity a) {
        FrameLayout frame = new FrameLayout(a);
        KnightIcon knight = new KnightIcon(a);
        frame.addView(knight, new FrameLayout.LayoutParams(dp(22), dp(22), Gravity.CENTER));
        frame.setContentDescription("Buka panel engine " + Brand.AUTHOR);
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
                String tail = result.pvTail != null && i < result.pvTail.length ? result.pvTail[i] : null;
                int delta = Math.abs(result.scores[0] - result.scores[i]);
                float strength = Math.max(0.24f, 0.88f - delta / 260f);
                rows[i].bind(result.moves[i], tail, result.scoreText[i], i, strength);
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
            styleChoice(mpvButtons[i], i + 1 == multiPv, true);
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
        if (attachedTo != null) animateLayout();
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
        mainCol.setVisibility(show ? View.VISIBLE : View.GONE);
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
            root.setBackground(box(0xCC0C0F16, 20, 0x7338BDF8, 1));
            root.setAlpha(0.76f);
        } else {
            root.setForeground(borderOnly());
            root.setAlpha(1f);
            applyPanelBackground();
        }
    }

    private void toggleDrawer() {
        if (hidden) return;
        animateLayout();
        drawerOpen = !drawerOpen;
        menuIcon.setActive(drawerOpen);
        menuIcon.setBackground(box(drawerOpen ? C_ACTIVE : Color.TRANSPARENT, 6, 0, 0));
        applyVisibility();
    }

    private void applyPanelBackground() {
        root.setBackground(box(glass ? C_PANEL_GLASS : C_PANEL, 14, 0, 0));
        if (drawer != null) drawer.setBackgroundColor(glass ? C_DRAWER_GLASS : C_DRAWER);
    }

    private void animateLayout() {
        if (attachedTo == null) return;
        try {
            AutoTransition t = new AutoTransition();
            t.setDuration(180);
            t.setInterpolator(new PathInterpolator(0.22f, 1f, 0.36f, 1f));
            TransitionManager.beginDelayedTransition(root, t);
        } catch (Throwable ignored) {
        }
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
        styleChoice(button, active, false);
    }

    private void styleChoice(TextView button, boolean active, boolean accent) {
        int bg = active ? C_CHIP_ACTIVE : C_CARD;
        int stroke = active ? (accent ? C_CHIP_BORDER_ACCENT : C_CHIP_BORDER_ACTIVE) : C_BORDER;
        button.setBackground(box(bg, 6, stroke, 1));
        button.setTextColor(active ? C_TEXT : C_MUTED);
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
        int savedX = prefs.getInt(KEY_POS_X, dp(8));
        int savedY = prefs.getInt(KEY_POS_Y, dp(64));
        int maxX = decor.getWidth() > dp(240) ? decor.getWidth() - dp(240) : savedX;
        int maxY = decor.getHeight() > dp(120) ? decor.getHeight() - dp(120) : savedY;
        lp.leftMargin = Math.max(0, Math.min(maxX, savedX));
        lp.topMargin = Math.max(0, Math.min(maxY, savedY));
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
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final int index;
        private int boundRank = -1;
        private float strength = 0f;

        Row(Context context, int index) {
            super(context);
            this.index = index;
            setWillNotDraw(false);
            setClipToOutline(true);
            barPaint.setColor(C_ROW_BAR);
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

        @Override
        protected void onDraw(Canvas canvas) {
            if (strength > 0f) {
                canvas.drawRect(0, 0, getWidth() * strength, getHeight(), barPaint);
            }
            super.onDraw(canvas);
        }

        void bind(String moveText, String tailText, String scoreText, int rank, float barStrength) {
            if (Math.abs(barStrength - strength) > 0.01f) {
                strength = barStrength;
                invalidate();
            }
            if (rank != boundRank) {
                boundRank = rank;
                badge.setBackground(box(rank == 0 ? C_BADGE_BEST : C_BADGE_REST, 5, 0, 0));
                badge.setTextColor(rank == 0 ? C_ACCENT : rank < 3 ? C_POS : C_MUTED);
                move.setTextColor(rank == 0 ? C_TEXT : C_SECOND);
            }
            badge.setText(String.valueOf(rank + 1));
            if (tailText != null && !tailText.isEmpty()) {
                SpannableString span = new SpannableString(moveText + "  " + tailText);
                int start = moveText.length();
                span.setSpan(new ForegroundColorSpan(C_MUTED), start, span.length(),
                        Spannable.SPAN_EXCLUSIVE_EXCLUSIVE);
                span.setSpan(new RelativeSizeSpan(0.88f), start, span.length(),
                        Spannable.SPAN_EXCLUSIVE_EXCLUSIVE);
                move.setText(span);
            } else {
                move.setText(moveText);
            }
            score.setText(scoreText);
            score.setTextColor(scoreText != null && scoreText.startsWith("-")
                    ? C_SECOND : C_POS);
        }
    }

    private static final class EvalBar extends View {

        private final Paint track = new Paint();
        private final Paint fill = new Paint();
        private float fraction = 0.5f;
        private float target = 0.5f;
        private ValueAnimator anim;

        EvalBar(Context context) {
            super(context);
            track.setColor(C_TRACK);
            fill.setColor(C_TEXT);
        }

        void setFraction(float next) {
            if (Math.abs(next - target) < 0.002f) return;
            target = next;
            if (anim != null) anim.cancel();
            anim = ValueAnimator.ofFloat(fraction, next);
            anim.setDuration(260);
            anim.setInterpolator(new PathInterpolator(0.22f, 1f, 0.36f, 1f));
            anim.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
                @Override
                public void onAnimationUpdate(ValueAnimator a) {
                    fraction = (Float) a.getAnimatedValue();
                    invalidate();
                }
            });
            anim.start();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            int width = getWidth(), height = getHeight();
            canvas.drawRect(0, 0, width, height, track);
            float fillH = height * fraction;
            canvas.drawRect(0, height - fillH, width, height, fill);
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

    private static final class KnightIcon extends View {

        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path path = new Path();
        private final float density;

        KnightIcon(Context context) {
            super(context);
            density = context.getResources().getDisplayMetrics().density;
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeCap(Paint.Cap.ROUND);
            paint.setStrokeJoin(Paint.Join.ROUND);
            paint.setStrokeWidth(1.45f * density);
            paint.setColor(C_TEXT);
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth(), h = getHeight();
            float sx = w / 24f, sy = h / 24f;
            path.reset();
            path.moveTo(6f * sx, 19f * sy);
            path.lineTo(18f * sx, 19f * sy);
            path.moveTo(8f * sx, 19f * sy);
            path.cubicTo(8f * sx, 15.5f * sy, 10.5f * sx, 14f * sy, 11f * sx, 11.5f * sy);
            path.lineTo(8f * sx, 12.2f * sy);
            path.lineTo(6.8f * sx, 10.2f * sy);
            path.lineTo(10.5f * sx, 6.2f * sy);
            path.lineTo(12.2f * sx, 4.8f * sy);
            path.cubicTo(15.6f * sx, 5.4f * sy, 17.5f * sx, 8.2f * sy, 17.2f * sx, 12.5f * sy);
            path.cubicTo(17f * sx, 15.2f * sy, 16.2f * sx, 17.2f * sy, 16f * sx, 19f * sy);
            canvas.drawPath(path, paint);
        }
    }

    private static final class MaxHeightScrollView extends ScrollView {

        private final int maxHeight;

        MaxHeightScrollView(Context context, int maxHeight) {
            super(context);
            this.maxHeight = maxHeight;
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int capped = MeasureSpec.makeMeasureSpec(maxHeight, MeasureSpec.AT_MOST);
            super.onMeasure(widthMeasureSpec, capped);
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

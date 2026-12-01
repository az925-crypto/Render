package com.chessmod;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.ViewGroup;

/**
 * Owns the wiring: find the board view of the current activity, attach the
 * panel, poll the FEN and ask the engine. Everything is failure-tolerant; a
 * broken reflection lookup leaves stock chess.com untouched.
 */
final class ModRuntime {

    private static final int MAX_ATTACH_ATTEMPTS = 20;
    private static final long TICK_MS = 600;

    static volatile Application app;
    private static volatile Handler main;

    private static boolean started;
    private static Activity activity;
    private static View board;
    private static Panel panel;
    private static ArrowView arrow;
    private static String lastFen = "";
    private static int attempts;

    static void start(Context context) {
        if (started) return;
        started = true;
        app = (Application) context.getApplicationContext();
        main = new Handler(Looper.getMainLooper());
        app.registerActivityLifecycleCallbacks(new Application.ActivityLifecycleCallbacks() {
            @Override
            public void onActivityResumed(Activity a) {
                activity = a;
                attempts = 0;
                lastFen = "";
                main.removeCallbacks(attachTask);
                main.postDelayed(attachTask, 400);
            }

            @Override
            public void onActivityPaused(Activity a) {
                if (activity != a) return;
                main.removeCallbacks(attachTask);
                main.removeCallbacks(tickTask);
                if (panel != null) panel.detach();
                if (arrow != null) {
                    arrow.detach();
                    arrow.setMove(null);
                }
                activity = null;
                board = null;
            }

            @Override
            public void onActivityCreated(Activity a, Bundle state) {
            }

            @Override
            public void onActivityStarted(Activity a) {
            }

            @Override
            public void onActivityStopped(Activity a) {
            }

            @Override
            public void onActivitySaveInstanceState(Activity a, Bundle state) {
            }

            @Override
            public void onActivityDestroyed(Activity a) {
            }
        });
        L.i("installed in " + context.getPackageName());
    }

    static void post(Runnable runnable) {
        Handler handler = main;
        if (handler != null) handler.post(runnable);
    }

    private static final Runnable attachTask = new Runnable() {
        @Override
        public void run() {
            Activity a = activity;
            if (a == null || a.isFinishing()) return;
            View decor = a.getWindow().getDecorView();
            View found = PositionReader.findBoard(decor);
            if (found == null) {
                if (++attempts < MAX_ATTACH_ATTEMPTS) {
                    main.postDelayed(this, 500);
                } else {
                    L.i("no board view found");
                }
                return;
            }
            if (found != board) {
                board = found;
                L.i("board view " + found.getClass().getName());
            }
            if (panel == null) {
                panel = new Panel(a);
                arrow = new ArrowView(a);
                panel.setFlipAction(new Runnable() {
                    @Override
                    public void run() {
                        if (arrow == null) return;
                        boolean flipped = arrow.toggleFlip();
                        if (panel != null) {
                            panel.setStatus(flipped ? "panah: hitam di bawah" : "panah: putih di bawah");
                        }
                    }
                });
                Engine.get().setListener(new Engine.Listener() {
                    @Override
                    public void onResult(String fen, String[] lines, String bestMove, String note) {
                        if (fen != null && !fen.equals(lastFen)) return;
                        if (panel != null) panel.setLines(lines, note);
                        if (arrow != null) arrow.setMove(bestMove);
                    }
                });
            }
            if (decor instanceof ViewGroup) {
                ViewGroup group = (ViewGroup) decor;
                if (arrow != null) {
                    arrow.attach(group);
                    arrow.placeOver(found, group);
                }
                panel.attach(group);
            }
            main.removeCallbacks(tickTask);
            main.post(tickTask);
        }
    };

    private static final Runnable tickTask = new Runnable() {
        @Override
        public void run() {
            // onActivityPaused() removes the callback, but a tick already running
            // would otherwise re-post itself after the activity is gone.
            if (activity == null) return;
            try {
                View decor = activity.getWindow().getDecorView();
                if (arrow != null && board != null && decor instanceof ViewGroup) {
                    arrow.placeOver(board, (ViewGroup) decor);
                }
                String fen = PositionReader.read(board);
                if (fen != null) {
                    if (!fen.equals(lastFen)) {
                        lastFen = fen;
                        String side = "w".equals(PositionReader.sideToMove(fen)) ? "putih" : "hitam";
                        if (panel != null) {
                            panel.setStatus(side + " jalan · mencari…");
                            panel.setLines(null, null);
                        }
                        if (arrow != null) arrow.setMove(null);
                        Engine.get().request(fen);
                    }
                } else if (panel != null && lastFen.isEmpty()) {
                    panel.setStatus("posisi belum terbaca");
                }
            } catch (Throwable t) {
                L.w("tick", t);
            }
            main.postDelayed(this, TICK_MS);
        }
    };

    private ModRuntime() {
    }
}

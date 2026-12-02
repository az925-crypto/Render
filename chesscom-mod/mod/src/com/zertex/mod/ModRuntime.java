/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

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
    private static final long TICK_MS = 300;

    static volatile Application app;
    private static volatile Handler main;

    private static boolean started;
    private static Activity activity;
    private static View board;
    private static Panel panel;
    private static ArrowView arrow;
    private static int focus = -1;
    private static String lastFen = "";
    private static String sideLabel = "Menunggu posisi";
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
                Engine.get().cancel();
                if (panel != null) {
                    panel.detach();
                    panel.setFocus(-1);
                }
                if (arrow != null) {
                    arrow.detach();
                    arrow.setMoves(null, null);
                    arrow.setFocus(-1);
                }
                focus = -1;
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
            try {
                attachNow(a, this);
            } catch (Throwable t) {
                // A broken lookup or panel layout must never take chess.com down.
                L.w("attach", t);
                if (++attempts < MAX_ATTACH_ATTEMPTS) main.postDelayed(this, 1000);
            }
        }
    };

    private static void attachNow(Activity a, Runnable retry) {
        View decor = a.getWindow().getDecorView();
        View found = PositionReader.findBoard(decor);
        if (found == null) {
            if (++attempts < MAX_ATTACH_ATTEMPTS) {
                main.postDelayed(retry, 500);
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
            panel.setSide(arrow.isFlipped());
            Engine.get().setMultiPv(panel.getMultiPv());
            Engine.get().setConfig(panel.getDepth(), panel.getThreads(),
                    panel.getHash(), panel.getTime());

            panel.setEngineAction(new Panel.EngineAction() {
                @Override
                public void onEngine(int depth, int threads, int hash, int timeMs) {
                    Engine.get().setConfig(depth, threads, hash, timeMs);
                }
            });
            panel.setHideAction(new Panel.HideAction() {
                @Override
                public void onHidden(boolean hidden) {
                    if (arrow == null) return;
                    arrow.setSuppressed(hidden);
                    if (!hidden && activity != null && board != null) {
                        View decor = activity.getWindow().getDecorView();
                        if (decor instanceof ViewGroup) arrow.placeOver(board, (ViewGroup) decor);
                    }
                }
            });

            panel.setSideAction(new Panel.SideAction() {
                @Override
                public void onSide(boolean black) {
                    if (arrow != null) arrow.setFlipped(black);
                }
            });
            panel.setMultiPvAction(new Panel.MultiPvAction() {
                @Override
                public void onMultiPv(int count) {
                    focus = -1;
                    if (arrow != null) {
                        arrow.setFocus(-1);
                        arrow.setMoves(null, null);
                    }
                    if (panel != null) {
                        panel.setFocus(-1);
                        panel.setLines(null);
                        panel.setEval(null);
                    }
                    Engine.get().setMultiPv(count);
                }
            });
            panel.setRowAction(new Panel.RowAction() {
                @Override
                public void onRow(int index) {
                    if (arrow == null || panel == null) return;
                    focus = focus == index ? -1 : index;
                    arrow.setFocus(focus);
                    panel.setFocus(focus);
                }
            });
            Engine.get().setListener(new Engine.Listener() {
                @Override
                public void onResult(String fen, Engine.Result result, String note) {
                    if (fen != null && !fen.equals(lastFen)) return;
                    if (result == null) {
                        if (panel != null) {
                            panel.setLines(null);
                            panel.setEval(null);
                            if (note != null) {
                                panel.setStatus(note, panel.getMultiPv() + " panah");
                            }
                        }
                        if (arrow != null) arrow.setMoves(null, null);
                        return;
                    }
                    if (arrow != null) arrow.setMoves(result.moves, result.scores);
                    if (panel == null) return;
                    panel.setLines(result);
                    panel.setEval(result);
                    StringBuilder meta = new StringBuilder();
                    if (result.depth > 0) meta.append('d').append(result.depth);
                    if (result.nps > 0) {
                        if (meta.length() > 0) meta.append(" · ");
                        meta.append(EvalMath.formatNps(result.nps)).append(" nps");
                    }
                    if (meta.length() == 0) meta.append(result.count).append(" panah");
                    panel.setMeta(meta.toString());
                }
            });
        }
        if (decor instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) decor;
            if (arrow != null) {
                arrow.attach(group);
                arrow.placeOver(found, group);
                arrow.setSuppressed(panel.isHidden());
            }
            panel.attach(group);
        }
        main.removeCallbacks(tickTask);
        main.post(tickTask);
    }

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
                        sideLabel = "w".equals(PositionReader.sideToMove(fen))
                                ? "Putih jalan" : "Hitam jalan";
                        if (panel != null) {
                            panel.setStatus(sideLabel, panel.getMultiPv() + " panah");
                            panel.setLines(null);
                            panel.setEval(null);
                            panel.setFocus(-1);
                        }
                        if (arrow != null) {
                            arrow.setMoves(null, null);
                            arrow.setFocus(-1);
                        }
                        focus = -1;
                        Engine.get().request(fen);
                    }
                } else if (panel != null && lastFen.isEmpty()) {
                    panel.setStatus("Posisi belum terbaca", panel.getMultiPv() + " panah");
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

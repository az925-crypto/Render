package com.chessmod;

import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.File;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.util.Locale;

/**
 * Stockfish over a UCI pipe.
 *
 * The engine ships as lib/arm64-v8a/libstockfish.so (extractNativeLibs is true
 * in chess.com's manifest), so the binary lands in nativeLibraryDir, the one
 * place the app is still allowed to execve() from on Android 10+.
 */
final class Engine {

    interface Listener {
        void onResult(String fen, String[] lines, String bestMove, String note);
    }

    private static final int MULTIPV = 3;
    private static Engine instance;

    private Process process;
    private BufferedWriter stdin;
    private BufferedReader stdout;
    private Thread worker;

    private final Object lock = new Object();
    private String pending;
    private String lastFen = "";
    private String bestMove;
    private Listener listener;

    static synchronized Engine get() {
        if (instance == null) instance = new Engine();
        return instance;
    }

    void setListener(Listener l) {
        this.listener = l;
    }

    void request(final String fen) {
        if (fen == null) return;
        synchronized (lock) {
            if (fen.equals(lastFen)) return;
            lastFen = fen;
            pending = fen;
            if (worker == null) {
                worker = new Thread(new Runnable() {
                    @Override
                    public void run() {
                        loop();
                    }
                }, "chessmod-engine");
                worker.setDaemon(true);
                worker.start();
            } else {
                lock.notifyAll();
            }
        }
    }

    void stop() {
        try {
            if (stdin != null) send("quit");
        } catch (Throwable ignored) {
        }
        try {
            if (process != null) process.destroy();
        } catch (Throwable ignored) {
        }
        process = null;
        stdin = null;
        stdout = null;
        worker = null;
    }

    private void loop() {
        try {
            if (!boot()) {
                emit(null, null, null, "stockfish tidak bisa dijalankan");
                return;
            }
            while (true) {
                String fen;
                synchronized (lock) {
                    while (pending == null) lock.wait();
                    fen = pending;
                    pending = null;
                }
                String[] lines = search(fen);
                if (lines == null) {
                    emit(null, null, null, "engine berhenti");
                    return;
                }
                emit(fen, lines, bestMove, null);
            }
        } catch (Throwable t) {
            L.w("engine", t);
            emit(null, null, null, "engine error");
        } finally {
            synchronized (lock) {
                worker = null;
            }
        }
    }

    private boolean boot() throws Exception {
        String dir = ModRuntime.app.getApplicationInfo().nativeLibraryDir;
        File binary = new File(dir, "libstockfish.so");
        if (!binary.exists()) {
            L.i("engine missing at " + binary);
            return false;
        }
        process = new ProcessBuilder(binary.getAbsolutePath())
                .redirectErrorStream(true)
                .start();
        stdin = new BufferedWriter(new OutputStreamWriter(process.getOutputStream(), "UTF-8"));
        stdout = new BufferedReader(new InputStreamReader(process.getInputStream(), "UTF-8"));

        send("uci");
        if (!readUntil("uciok")) return false;
        send("setoption name MultiPV value " + MULTIPV);
        send("setoption name Threads value 2");
        send("setoption name Hash value 64");
        send("isready");
        return readUntil("readyok");
    }

    private boolean readUntil(String token) throws Exception {
        while (true) {
            String line = stdout.readLine();
            if (line == null) return false;
            if (line.equals(token) || line.endsWith(" " + token)) return true;
        }
    }

    private String[] search(String fen) throws Exception {
        bestMove = null;
        send("position fen " + fen);
        send("go movetime 900");

        String[] lines = new String[MULTIPV];
        while (true) {
            String line = stdout.readLine();
            if (line == null) return null;
            if (line.startsWith("bestmove")) break;
            if (!line.startsWith("info ") || line.indexOf(" pv ") < 0) continue;

            String[] tokens = line.split("\\s+");
            int index = -1;
            String score = "";
            String move = null;
            for (int i = 0; i < tokens.length - 1; i++) {
                if ("multipv".equals(tokens[i])) {
                    index = Integer.parseInt(tokens[i + 1]) - 1;
                } else if ("score".equals(tokens[i])) {
                    String kind = tokens[i + 1];
                    int value = Integer.parseInt(tokens[i + 2]);
                    score = "cp".equals(kind) ? pawns(value) : "M" + value;
                } else if ("pv".equals(tokens[i])) {
                    move = tokens[i + 1];
                    break;
                }
            }
            if (index >= 0 && index < MULTIPV && move != null) {
                lines[index] = (index + 1) + ".  " + move + "   " + score;
                if (index == 0) bestMove = move;
            }
        }
        if (lines[0] == null) bestMove = null;
        return lines;
    }

    private static String pawns(int cp) {
        double value = cp / 100.0;
        return String.format(Locale.US, "%s%.2f", value >= 0 ? "+" : "", value);
    }

    private void send(String command) {
        try {
            stdin.write(command);
            stdin.write("\n");
            stdin.flush();
        } catch (Throwable t) {
            L.w("uci", t);
        }
    }

    private void emit(final String fen, final String[] lines, final String best, final String note) {
        if (listener == null) return;
        final Listener l = listener;
        ModRuntime.post(new Runnable() {
            @Override
            public void run() {
                try {
                    l.onResult(fen, lines, best, note);
                } catch (Throwable t) {
                    L.w("listener", t);
                }
            }
        });
    }

    private Engine() {
    }
}

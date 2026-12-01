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

    /** One MultiPV answer: the text rows plus the raw move/score per rank. */
    static final class Result {
        final String[] lines = new String[MULTIPV];
        final String[] moves = new String[MULTIPV];
        /** Centipawns from the side-to-move's point of view; mates are huge. */
        final int[] scores = new int[MULTIPV];
    }

    interface Listener {
        void onResult(String fen, Result result, String note);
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
                emit(null, null, "stockfish tidak bisa dijalankan");
                return;
            }
            while (true) {
                String fen;
                synchronized (lock) {
                    while (pending == null) lock.wait();
                    fen = pending;
                    pending = null;
                }
                Result result = search(fen);
                if (result == null) {
                    emit(null, null, "engine berhenti");
                    return;
                }
                emit(fen, result, null);
            }
        } catch (Throwable t) {
            L.w("engine", t);
            emit(null, null, "engine error");
        } finally {
            synchronized (lock) {
                worker = null;
            }
        }
    }

    private boolean boot() throws Exception {
        File dir = ModRuntime.app.getApplicationInfo().nativeLibraryDir == null
                ? null : new File(ModRuntime.app.getApplicationInfo().nativeLibraryDir);
        File binary = dir == null ? null : new File(dir, "libstockfish.so");
        if (binary == null || !binary.isFile()) {
            L.i("engine: libstockfish.so not found");
            return false;
        }
        if (!binary.canExecute()) {
            // extractNativeLibs=true already gives 0755; this is a belt and braces.
            //noinspection ResultOfMethodCallIgnored
            binary.setExecutable(true);
        }
        ProcessBuilder builder = new ProcessBuilder(binary.getAbsolutePath());
        builder.redirectErrorStream(true);
        process = builder.start();
        stdin = new BufferedWriter(new OutputStreamWriter(process.getOutputStream(), "UTF-8"));
        stdout = new BufferedReader(new InputStreamReader(process.getInputStream(), "UTF-8"));

        send("uci");
        if (!readUntil("uciok")) return false;
        send("setoption name Threads value 2");
        send("setoption name Hash value 32");
        send("setoption name MultiPV value " + MULTIPV);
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

    private Result search(String fen) throws Exception {
        send("position fen " + fen);
        send("go movetime 900");

        Result result = new Result();
        while (true) {
            String line = stdout.readLine();
            if (line == null) return null;
            if (line.startsWith("bestmove")) break;
            if (!line.startsWith("info ") || line.indexOf(" pv ") < 0) continue;

            String[] tokens = line.split("\\s+");
            int index = -1;
            int cp = 0;
            String score = "";
            String move = null;
            for (int i = 0; i < tokens.length - 1; i++) {
                if ("multipv".equals(tokens[i])) {
                    index = Integer.parseInt(tokens[i + 1]) - 1;
                } else if ("score".equals(tokens[i])) {
                    String kind = tokens[i + 1];
                    int value = Integer.parseInt(tokens[i + 2]);
                    if ("cp".equals(kind)) {
                        cp = value;
                        score = pawns(value);
                    } else {
                        // Mate in `value` moves: closer mates rank higher.
                        cp = value > 0 ? 10000 - value * 10 : -10000 - value * 10;
                        score = "M" + value;
                    }
                } else if ("pv".equals(tokens[i])) {
                    move = tokens[i + 1];
                    break;
                }
            }
            if (index >= 0 && index < MULTIPV && move != null) {
                result.lines[index] = (index + 1) + ".  " + move + "   " + score;
                result.moves[index] = move;
                result.scores[index] = cp;
            }
        }
        return result;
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

    private void emit(final String fen, final Result result, final String note) {
        if (listener == null) return;
        final Listener l = listener;
        ModRuntime.post(new Runnable() {
            @Override
            public void run() {
                try {
                    l.onResult(fen, result, note);
                } catch (Throwable t) {
                    L.w("listener", t);
                }
            }
        });
    }

    private Engine() {
    }
}

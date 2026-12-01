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

    static final int MAX_MULTIPV = 5;

    /** One MultiPV answer, with every score already normalised to White's view. */
    static final class Result {
        final String[] lines;
        final String[] moves;
        /** Centipawns from White's point of view; mates are huge. */
        final int[] scores;
        final String[] scoreText;
        final int count;
        int depth;

        Result(int count) {
            this.count = count;
            lines = new String[count];
            moves = new String[count];
            scores = new int[count];
            scoreText = new String[count];
        }
    }

    interface Listener {
        void onResult(String fen, Result result, String note);
    }

    private static Engine instance;

    private Process process;
    private BufferedWriter stdin;
    private BufferedReader stdout;
    private Thread worker;

    private final Object lock = new Object();
    private String pending;
    private String lastFen = "";
    private String currentFen;
    private volatile int multiPv = 3;
    private volatile int depthLimit;
    private volatile int threads = 2;
    private volatile int hashMb = 32;
    private int appliedMultiPv = -1;
    private int appliedThreads = -1;
    private int appliedHash = -1;
    private Listener listener;

    static synchronized Engine get() {
        if (instance == null) instance = new Engine();
        return instance;
    }

    void setListener(Listener l) {
        this.listener = l;
    }

    /** Change the number of lines without waiting for the next board move. */
    void setMultiPv(int count) {
        int next = Math.max(1, Math.min(MAX_MULTIPV, count));
        synchronized (lock) {
            if (next == multiPv) return;
            multiPv = next;
            research();
        }
    }

    /**
     * Depth cap (0 = the 0.9 s movetime), thread count and hash size in MB.
     * Called from the settings drawer; re-searches the current position.
     */
    void setConfig(int depth, int threadCount, int hashSize) {
        int d = Math.max(0, Math.min(30, depth));
        int t = Math.max(1, Math.min(8, threadCount));
        int h = Math.max(8, Math.min(512, hashSize));
        synchronized (lock) {
            if (d == depthLimit && t == threads && h == hashMb) return;
            depthLimit = d;
            threads = t;
            hashMb = h;
            research();
        }
    }

    private void research() {
        if (currentFen == null) return;
        lastFen = "";
        pending = currentFen;
        if (worker == null) startWorker();
        else lock.notifyAll();
    }

    void request(final String fen) {
        if (fen == null) return;
        synchronized (lock) {
            currentFen = fen;
            if (fen.equals(lastFen)) return;
            lastFen = fen;
            pending = fen;
            if (worker == null) startWorker();
            else lock.notifyAll();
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

    private void startWorker() {
        worker = new Thread(new Runnable() {
            @Override
            public void run() {
                loop();
            }
        }, "chessmod-engine");
        worker.setDaemon(true);
        worker.start();
    }

    private void loop() {
        try {
            if (!boot()) {
                emit(null, null, "Stockfish tidak bisa dijalankan");
                return;
            }
            while (true) {
                String fen;
                synchronized (lock) {
                    while (pending == null) lock.wait();
                    fen = pending;
                    pending = null;
                }
                int count = multiPv;
                if (count != appliedMultiPv) {
                    send("setoption name MultiPV value " + count);
                    appliedMultiPv = count;
                }
                if (threads != appliedThreads) {
                    send("setoption name Threads value " + threads);
                    appliedThreads = threads;
                }
                if (hashMb != appliedHash) {
                    send("setoption name Hash value " + hashMb);
                    appliedHash = hashMb;
                }
                Result result = search(fen, count);
                if (result == null) {
                    emit(null, null, "Engine berhenti");
                    return;
                }
                emit(fen, result, null);
            }
        } catch (Throwable t) {
            L.w("engine", t);
            emit(null, null, "Engine error");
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
            // extractNativeLibs=true already gives 0755; this is belt and braces.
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
        appliedThreads = threads;
        appliedHash = hashMb;
        send("setoption name Threads value " + threads);
        send("setoption name Hash value " + hashMb);
        int count = multiPv;
        send("setoption name MultiPV value " + count);
        appliedMultiPv = count;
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

    private Result search(String fen, int count) throws Exception {
        send("position fen " + fen);
        send(depthLimit > 0 ? "go depth " + depthLimit : "go movetime 900");

        boolean white = whiteToMove(fen);
        Result result = new Result(count);
        while (true) {
            String line = stdout.readLine();
            if (line == null) return null;
            if (line.startsWith("bestmove")) break;
            if (!line.startsWith("info ") || line.indexOf(" pv ") < 0) continue;

            String[] tokens = line.split("\\s+");
            int index = -1;
            int depth = 0;
            int cp = 0;
            String kind = null;
            int raw = 0;
            String move = null;
            for (int i = 0; i < tokens.length - 1; i++) {
                if ("multipv".equals(tokens[i])) {
                    index = Integer.parseInt(tokens[i + 1]) - 1;
                } else if ("depth".equals(tokens[i])) {
                    depth = Integer.parseInt(tokens[i + 1]);
                } else if ("score".equals(tokens[i])) {
                    kind = tokens[i + 1];
                    raw = Integer.parseInt(tokens[i + 2]);
                    cp = "cp".equals(kind) ? raw
                            : raw > 0 ? 10000 - raw * 10 : -10000 - raw * 10;
                } else if ("pv".equals(tokens[i])) {
                    move = tokens[i + 1];
                    break;
                }
            }
            if (depth > result.depth) result.depth = depth;
            if (index >= 0 && index < count && move != null && kind != null) {
                result.moves[index] = move;
                result.scores[index] = white ? cp : -cp;
                result.scoreText[index] = scoreText(white, kind, raw);
                result.lines[index] = (index + 1) + ".  " + move + "   "
                        + result.scoreText[index];
            }
        }
        return result;
    }

    private static String scoreText(boolean white, String kind, int raw) {
        int shown = white ? raw : -raw;
        if ("cp".equals(kind)) {
            return String.format(Locale.US, "%s%.2f", shown >= 0 ? "+" : "", shown / 100.0);
        }
        return shown >= 0 ? "M" + shown : "-M" + (-shown);
    }

    private static boolean whiteToMove(String fen) {
        int space = fen.indexOf(' ');
        return space >= 0 && fen.length() > space + 1 && fen.charAt(space + 1) == 'w';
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

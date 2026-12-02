/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.File;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;

/**
 * Stockfish over a UCI pipe.
 *
 * The engine ships as lib/arm64-v8a/libzertex.so (extractNativeLibs is true
 * in chess.com's manifest), so the binary lands in nativeLibraryDir, the one
 * place the app is still allowed to execve() from on Android 10+.
 *
 * One daemon thread owns the pipe and runs one search at a time. Requests and
 * setting changes only bump a generation counter and write "stop" when a search
 * is running, so a new position never waits for the previous depth-24 search to
 * finish. Every emission is tagged with its generation; stale answers are
 * dropped both here and on the UI thread.
 */
final class Engine {

    static final int MAX_MULTIPV = 5;

    private static final int CACHE_LIMIT = 64;
    private static final long PARTIAL_INTERVAL_NS = 250L * 1000L * 1000L;
    private static final int AUTO_MOVETIME_MS = 900;

    /** One MultiPV answer, with every score already normalised to White's view. */
    static final class Result {
        final String[] lines;
        final String[] moves;
        final String[] pvTail;
        /** Centipawns from White's point of view; mates are huge. */
        final int[] scores;
        final String[] scoreText;
        /** Windows per mille from White's view, -1 when absent. */
        final int[] wdlWin;
        final int[] wdlDraw;
        final int count;
        int depth;
        long nps;
        long nodes;
        boolean hasWdl;

        Result(int count) {
            this.count = count;
            lines = new String[count];
            moves = new String[count];
            pvTail = new String[count];
            scores = new int[count];
            scoreText = new String[count];
            wdlWin = new int[count];
            wdlDraw = new int[count];
            for (int i = 0; i < count; i++) {
                wdlWin[i] = -1;
                wdlDraw[i] = -1;
            }
        }

        Result(Result other) {
            count = other.count;
            lines = other.lines.clone();
            moves = other.moves.clone();
            pvTail = other.pvTail.clone();
            scores = other.scores.clone();
            scoreText = other.scoreText.clone();
            wdlWin = other.wdlWin.clone();
            wdlDraw = other.wdlDraw.clone();
            depth = other.depth;
            nps = other.nps;
            nodes = other.nodes;
            hasWdl = other.hasWdl;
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
    private final Object writeLock = new Object();
    /** FEN waiting for the worker; guarded by lock. */
    private String pending;
    /** Last requested FEN; guarded by lock. */
    private String currentFen;
    private int generation;
    private boolean searching;

    private volatile int multiPv = 3;
    private volatile int depthLimit;
    private volatile int timeLimit;
    private volatile int threads = 2;
    private volatile int hashMb = 64;
    private int appliedMultiPv = -1;
    private int appliedThreads = -1;
    private int appliedHash = -1;

    private volatile Listener listener;

    private final LinkedHashMap<String, Result> cache =
            new LinkedHashMap<String, Result>(16, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, Result> eldest) {
                    return size() > CACHE_LIMIT;
                }
            };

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
            researchLocked();
        }
    }

    /**
     * Depth cap (0 = time only), thread count, hash size in MB and optional
     * movetime cap in ms (0 = no cap). Called from the settings drawer.
     */
    void setConfig(int depth, int threadCount, int hashSize, int timeMs) {
        int d = Math.max(0, Math.min(30, depth));
        int t = Math.max(1, Math.min(8, threadCount));
        int h = Math.max(8, Math.min(512, hashSize));
        int ms = Math.max(0, Math.min(60000, timeMs));
        synchronized (lock) {
            if (d == depthLimit && t == threads && h == hashMb && ms == timeLimit) return;
            depthLimit = d;
            threads = t;
            hashMb = h;
            timeLimit = ms;
            researchLocked();
        }
    }

    private void researchLocked() {
        if (currentFen == null) return;
        scheduleLocked(currentFen);
    }

    void request(final String fen) {
        if (fen == null) return;
        synchronized (lock) {
            if (fen.equals(currentFen)) return;
            currentFen = fen;
            scheduleLocked(fen);
        }
    }

    private void scheduleLocked(String fen) {
        generation++;
        pending = fen;
        if (searching) send("stop");
        if (worker == null) startWorker();
        else lock.notifyAll();
    }

    /**
     * Stop the current search but keep the process (and its 109 MB net) warm.
     * Used when chess.com goes to the background.
     */
    void cancel() {
        synchronized (lock) {
            generation++;
            pending = null;
            currentFen = null;
            if (searching) send("stop");
        }
    }

    private void closeEngine() {
        try {
            if (process != null) process.destroy();
        } catch (Throwable ignored) {
        }
        process = null;
        stdin = null;
        stdout = null;
    }

    private void startWorker() {
        worker = new Thread(new Runnable() {
            @Override
            public void run() {
                loop();
            }
        }, "zertex-engine");
        worker.setDaemon(true);
        worker.start();
    }

    private void loop() {
        try {
            int restarts = 0;
            while (true) {
                String fen;
                int gen;
                int count;
                int depth;
                int time;
                int threadCount;
                int hashSize;
                synchronized (lock) {
                    while (pending == null) lock.wait();
                    fen = pending;
                    pending = null;
                    gen = generation;
                    count = multiPv;
                    depth = depthLimit;
                    time = timeLimit;
                    threadCount = threads;
                    hashSize = hashMb;
                }
                if (!Brand.creditIntact()) {
                    emit(gen, null, null, "Build bukan rilis resmi " + Brand.ORIGINAL);
                    return;
                }
                if (stdout == null || process == null) {
                    if (!boot()) {
                        emit(gen, null, null, "Stockfish tidak bisa dijalankan");
                        return;
                    }
                }
                applySettings(count, threadCount, hashSize);
                String key = cacheKey(fen, count, depth, time, threadCount, hashSize);
                Result cached;
                synchronized (cache) {
                    cached = cache.get(key);
                }
                if (cached != null) {
                    if (isCurrent(gen)) emit(gen, fen, cached, null);
                    continue;
                }
                Result result = search(gen, fen, count, depth, time);
                if (result == null) {
                    closeEngine();
                    emit(gen, null, null, "Engine berhenti");
                    synchronized (lock) {
                        if (pending == null && fen.equals(currentFen)) pending = fen;
                    }
                    if (++restarts > 2) return;
                    continue;
                }
                restarts = 0;
                if (isCurrent(gen)) {
                    synchronized (cache) {
                        cache.put(key, result);
                    }
                    emit(gen, fen, result, null);
                }
            }
        } catch (Throwable t) {
            L.w("engine", t);
            emit(currentGeneration(), null, null, "Engine error");
        } finally {
            synchronized (lock) {
                worker = null;
                searching = false;
            }
        }
    }

    private boolean boot() throws Exception {
        File dir = ModRuntime.app.getApplicationInfo().nativeLibraryDir == null
                ? null : new File(ModRuntime.app.getApplicationInfo().nativeLibraryDir);
        File binary = dir == null ? null : new File(dir, "libzertex.so");
        if (binary == null || !binary.isFile()) {
            L.i("engine: libzertex.so not found");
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
        appliedMultiPv = -1;
        appliedThreads = -1;
        appliedHash = -1;

        send("uci");
        if (!readUntil("uciok")) return false;
        send("setoption name UCI_ShowWDL value true");
        applySettings(multiPv, threads, hashMb);
        send("isready");
        return readUntil("readyok");
    }

    private void applySettings(int count, int threadCount, int hashSize) {
        if (threadCount != appliedThreads) {
            send("setoption name Threads value " + threadCount);
            appliedThreads = threadCount;
        }
        if (hashSize != appliedHash) {
            send("setoption name Hash value " + hashSize);
            appliedHash = hashSize;
        }
        if (count != appliedMultiPv) {
            send("setoption name MultiPV value " + count);
            appliedMultiPv = count;
        }
    }

    private boolean readUntil(String token) throws Exception {
        while (true) {
            String line = stdout.readLine();
            if (line == null) return false;
            if (line.equals(token) || line.endsWith(" " + token)) return true;
        }
    }

    /**
     * Runs one search and streams partial snapshots every 250 ms. Returns null
     * only when the process died; a search cut short by "stop" still returns
     * its bestmove result, which the caller drops when its generation is stale.
     */
    private Result search(final int gen, String fen, int count, int depth, int time)
            throws Exception {
        Result result = new Result(count);
        boolean white = whiteToMove(fen);
        long lastEmit = 0;
        synchronized (lock) {
            if (gen != generation) {
                searching = false;
                return result;
            }
            searching = true;
        }
        try {
            send("position fen " + fen);
            send(goCommand(depth, time));
            while (true) {
                String line = stdout.readLine();
                if (line == null) return null;
                if (line.startsWith("bestmove")) break;
                if (!line.startsWith("info ") || line.indexOf(" pv ") < 0) continue;
                if (!applyInfo(line, result, white, count)) continue;
                long now = System.nanoTime();
                if (now - lastEmit >= PARTIAL_INTERVAL_NS && isCurrent(gen)) {
                    lastEmit = now;
                    emit(gen, fen, new Result(result), null);
                }
            }
            return result;
        } finally {
            synchronized (lock) {
                searching = false;
            }
        }
    }

    private static String goCommand(int depth, int time) {
        StringBuilder sb = new StringBuilder("go");
        if (depth > 0) sb.append(" depth ").append(depth);
        if (time > 0) sb.append(" movetime ").append(time);
        if (depth == 0 && time == 0) sb.append(" movetime ").append(AUTO_MOVETIME_MS);
        return sb.toString();
    }

    private static boolean applyInfo(String line, Result result, boolean white, int count) {
        String[] tokens = line.split("\\s+");
        int index = 0;
        int depth = 0;
        int cp = 0;
        String kind = null;
        int raw = 0;
        int wdlWin = -1;
        int wdlDraw = -1;
        int wdlLoss = -1;
        long nps = 0;
        long nodes = 0;
        String move = null;
        String tail = null;
        for (int i = 0; i < tokens.length - 1; i++) {
            String token = tokens[i];
            if ("multipv".equals(token)) {
                index = safeInt(tokens, i + 1, 1) - 1;
            } else if ("depth".equals(token)) {
                depth = safeInt(tokens, i + 1, 0);
            } else if ("nps".equals(token)) {
                nps = safeLong(tokens, i + 1, 0);
            } else if ("nodes".equals(token)) {
                nodes = safeLong(tokens, i + 1, 0);
            } else if ("score".equals(token)) {
                if (i + 2 < tokens.length) {
                    kind = tokens[i + 1];
                    raw = safeInt(tokens, i + 2, 0);
                    cp = "cp".equals(kind) ? raw
                            : raw > 0 ? 10000 - raw * 10 : -10000 - raw * 10;
                }
            } else if ("wdl".equals(token)) {
                if (i + 3 < tokens.length) {
                    wdlWin = safeInt(tokens, i + 1, -1);
                    wdlDraw = safeInt(tokens, i + 2, -1);
                    wdlLoss = safeInt(tokens, i + 3, -1);
                }
            } else if ("pv".equals(token)) {
                move = tokens[i + 1];
                if (i + 2 < tokens.length) {
                    StringBuilder sb = new StringBuilder(tokens[i + 2]);
                    if (i + 3 < tokens.length) {
                        sb.append(' ').append(tokens[i + 3]);
                    }
                    tail = sb.toString();
                }
                break;
            }
        }
        if (depth > result.depth) result.depth = depth;
        if (nps > 0) result.nps = nps;
        if (nodes > result.nodes) result.nodes = nodes;
        if (move == null || kind == null || index < 0 || index >= count) return false;

        result.moves[index] = move;
        result.pvTail[index] = tail;
        result.scores[index] = white ? cp : -cp;
        result.scoreText[index] = scoreText(white, kind, raw);
        result.lines[index] = (index + 1) + ".  " + move + "   " + result.scoreText[index];
        if (wdlWin >= 0 && wdlDraw >= 0 && wdlLoss >= 0) {
            result.wdlWin[index] = white ? wdlWin : wdlLoss;
            result.wdlDraw[index] = wdlDraw;
            result.hasWdl = true;
        }
        return true;
    }

    private static int safeInt(String[] tokens, int index, int fallback) {
        if (index < 0 || index >= tokens.length) return fallback;
        try {
            return Integer.parseInt(tokens[index]);
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static long safeLong(String[] tokens, int index, long fallback) {
        if (index < 0 || index >= tokens.length) return fallback;
        try {
            return Long.parseLong(tokens[index]);
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static String cacheKey(String fen, int count, int depth, int time,
                                   int threadCount, int hashSize) {
        return count + "|" + depth + "|" + time + "|" + threadCount + "|" + hashSize + "|" + fen;
    }

    private boolean isCurrent(int gen) {
        synchronized (lock) {
            return gen == generation;
        }
    }

    private int currentGeneration() {
        synchronized (lock) {
            return generation;
        }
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
        synchronized (writeLock) {
            try {
                if (stdin == null) return;
                stdin.write(command);
                stdin.write("\n");
                stdin.flush();
            } catch (Throwable t) {
                L.w("uci", t);
            }
        }
    }

    private void emit(final int gen, final String fen, final Result result, final String note) {
        final Listener l = listener;
        if (l == null) return;
        ModRuntime.post(new Runnable() {
            @Override
            public void run() {
                if (!isCurrent(gen)) return;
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

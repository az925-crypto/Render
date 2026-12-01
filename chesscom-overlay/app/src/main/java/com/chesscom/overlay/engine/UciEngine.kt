package com.chesscom.overlay.engine

import java.io.BufferedReader
import java.io.BufferedWriter
import java.io.File
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * UCI driver for the bundled Stockfish executable.
 *
 * The binary ships as jniLibs/arm64-v8a/libstockfish.so. Android extracts it
 * to nativeLibraryDir, the only app-owned path from which execve() is allowed
 * on Android 10+. A separate JNI shim would only duplicate the pipe handling
 * that ProcessBuilder already provides.
 */
class UciEngine(private val binary: File) {

    data class Info(val depth: Int, val cp: Int?, val mate: Int?, val pv: String)

    data class Result(
        val bestMove: String?,
        val cp: Int?,
        val mate: Int?,
        val depth: Int,
        val pv: String
    )

    private val lock = Any()
    private val lines = LinkedBlockingQueue<String>()
    private var process: Process? = null
    private var writer: BufferedWriter? = null
    private var readerThread: Thread? = null

    @Volatile
    private var running = false

    fun isAvailable(): Boolean = binary.isFile

    fun start(): Boolean = synchronized(lock) {
        if (process?.isAlive == true) return true
        if (!binary.isFile) return false

        return try {
            val started = ProcessBuilder(binary.absolutePath)
                .redirectErrorStream(true)
                .start()
            process = started
            writer = BufferedWriter(OutputStreamWriter(started.outputStream))
            running = true
            val thread = Thread({ pump(started) }, "stockfish-reader")
            thread.isDaemon = true
            readerThread = thread
            thread.start()

            send("uci")
            if (await("uciok", 5000) == null) {
                close()
                return false
            }
            send("setoption name Threads value 2")
            send("setoption name Hash value 32")
            send("isready")
            if (await("readyok", 5000) == null) {
                close()
                return false
            }
            true
        } catch (_: Exception) {
            close()
            false
        }
    }

    /**
     * Blocks until Stockfish emits bestmove or the deadline expires. Callers
     * run this on the analysis executor, never on the main thread.
     */
    fun analyse(
        fen: String,
        depth: Int,
        movetimeMs: Int,
        onInfo: ((Info) -> Unit)? = null
    ): Result? = synchronized(lock) {
        if (process?.isAlive != true && !start()) return null

        lines.clear()
        send("stop")
        poll("bestmove", 150) // discard a stale search, if there was one

        send("position fen $fen")
        send("go depth ${depth.coerceIn(4, 22)} movetime ${movetimeMs.coerceIn(300, 20000)}")

        val deadline = System.currentTimeMillis() + movetimeMs + 8000L
        var lastInfo = Info(0, null, null, "")

        while (System.currentTimeMillis() < deadline) {
            if (process?.isAlive != true) return null
            val line = lines.poll(250, TimeUnit.MILLISECONDS) ?: continue
            if (line == EOF) break
            if (line.startsWith("info ")) {
                val parsed = parseInfo(line) ?: continue
                if (parsed.depth >= lastInfo.depth) {
                    lastInfo = parsed
                    onInfo?.invoke(parsed)
                }
            }
            if (line.startsWith("bestmove")) {
                val move = line.split(' ').getOrNull(1)
                    ?.takeUnless { it == "(none)" || it == "0000" }
                return Result(move, lastInfo.cp, lastInfo.mate, lastInfo.depth, lastInfo.pv)
            }
        }

        send("stop")
        null
    }

    fun close() = synchronized(lock) {
        running = false
        try {
            writer?.let {
                it.write("quit\n")
                it.flush()
            }
        } catch (_: Exception) {
        }
        try {
            writer?.close()
        } catch (_: Exception) {
        }
        process?.let {
            if (!it.waitFor(400, TimeUnit.MILLISECONDS)) it.destroy()
        }
        process = null
        writer = null
        readerThread = null
        lines.clear()
    }

    private fun pump(process: Process) {
        try {
            val reader = BufferedReader(InputStreamReader(process.inputStream))
            while (running) {
                val line = reader.readLine() ?: break
                lines.offer(line)
            }
        } catch (_: Exception) {
        } finally {
            lines.offer(EOF)
        }
    }

    private fun send(command: String) {
        val out = writer ?: return
        out.write(command)
        out.write("\n")
        out.flush()
    }

    private fun await(prefix: String, timeoutMs: Long): String? = poll(prefix, timeoutMs)

    private fun poll(prefix: String, timeoutMs: Long): String? {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            val line = lines.poll(50, TimeUnit.MILLISECONDS) ?: continue
            if (line == EOF) return null
            if (line.startsWith(prefix)) return line
        }
        return null
    }

    private fun parseInfo(line: String): Info? {
        val depth = DEPTH.find(line)?.groupValues?.get(1)?.toIntOrNull() ?: return null
        val cp = CP.find(line)?.groupValues?.get(1)?.toIntOrNull()
        val mate = MATE.find(line)?.groupValues?.get(1)?.toIntOrNull()
        val pv = PV.find(line)?.groupValues?.get(1)?.trim().orEmpty()
        return Info(depth, cp, mate, pv)
    }

    private companion object {
        const val EOF = "__EOF__"
        val DEPTH = Regex("""\bdepth (\d+)""")
        val CP = Regex("""\bscore cp (-?\d+)""")
        val MATE = Regex("""\bscore mate (-?\d+)""")
        val PV = Regex("""\bpv (.+)$""")
    }
}

# Stockfish build input

The app does not compile Stockfish from source in CI. It ships the official
Stockfish 19 Android arm64 universal executable and talks UCI to it.

| Field | Value |
|---|---|
| Release | `sf_19` |
| Asset | `stockfish-android-arm64-universal.tar.gz` |
| Tar SHA-256 | `ebb24051aa4a222b4daaf049b882ecf1163d370c128fe02316602643f4d5e426` |
| Binary SHA-256 | `ffd8fc2004d3d19f9fdab95d84c92709aea92e8d3af405eda0b281b23cf1daf8` |
| Destination | `app/src/main/jniLibs/arm64-v8a/libstockfish.so` |
| Licence | GPL-3.0 (Stockfish) |

`fetch_stockfish.sh` downloads, verifies both hashes, and places the binary.
Both the local build and `.github/workflows/chesscom-overlay-build.yml` use
that script.

Why a `.so` name: Android only permits `execve()` from the app's
`nativeLibraryDir` on Android 10+. Packaging the executable as a native
library makes the installer put it there. The app runs it with
`ProcessBuilder` and speaks UCI over stdin/stdout; no JNI shim is needed.

The binary is statically linked against Android API 29. Devices on API 26-28
can install the app but cannot run the engine; the overlay reports the engine
failure instead of pretending to analyse.

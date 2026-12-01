/*
 * chess.com Android dynamic analysis helper.
 *
 * Purpose: for REA only. It reports the board view rect, screen position,
 * orientation and the FEN the app itself has built. It does not modify the
 * game, the board or the engine.
 *
 * Usage (rooted device or emulator with frida-server):
 *   frida -U -f com.chess -l chesscom_hooks.js --no-pause
 *
 * Tested class names are from com.chess 4.10.28 (versionCode 280125).
 * If a future release renames them, the script prints the failure and the
 * overlay falls back to pure CV; the app does not depend on this script.
 */

var lastSignature = null;
var boardView = null;

function log(message) {
    console.log("[chesscom-rea] " + message);
}

function javaArrayInt(values) {
    return Java.array('int', values);
}

function findVariant(position) {
    // DisplayPosition (y) holds a variants.e in a field. R8 has renamed the
    // field in past releases, so scan declared fields instead of assuming "a".
    var cls = position.getClass();
    while (cls !== null) {
        var fields = cls.getDeclaredFields();
        for (var i = 0; i < fields.length; i++) {
            try {
                fields[i].setAccessible(true);
                var value = fields[i].get(position);
                if (value !== null) {
                    var name = value.getClass().getName();
                    if (name.indexOf("com.chess.chessboard.variants") === 0) {
                        return value;
                    }
                }
            } catch (e) {
                // private/final field combinations can throw; keep scanning.
            }
        }
        cls = cls.getSuperclass();
    }
    return null;
}

function readFen(view) {
    try {
        var position = view.getPosition();
        if (position === null) return null;
        var variant = findVariant(position);
        if (variant === null) return null;
        var method = variant.getClass().getMethod("o");
        var fen = method.invoke(variant);
        return fen === null ? null : String(fen);
    } catch (e) {
        return null;
    }
}

function readSquareSize(view) {
    try {
        var deps = view["getDependencies$cbview_release"]();
        if (deps === null) return null;
        return Number(deps.t().getSquareSize());
    } catch (e) {
        return null;
    }
}

function dump(view, tag) {
    try {
        var location = javaArrayInt([0, 0]);
        view.getLocationOnScreen(location);
        var rect = {
            left: location[0],
            top: location[1],
            right: location[0] + view.getWidth(),
            bottom: location[1] + view.getHeight(),
            width: view.getWidth(),
            height: view.getHeight()
        };
        var fen = readFen(view);
        var square = readSquareSize(view);
        var payload = {
            tag: tag,
            rect: rect,
            squareSize: square === null ? Math.round(view.getWidth() / 8) : square,
            flip: view.getFlipBoard(),
            fen: fen
        };
        var signature = JSON.stringify(payload);
        if (signature === lastSignature) return;
        lastSignature = signature;
        send(payload);
        log(JSON.stringify(payload));
    } catch (e) {
        log("dump failed: " + e);
    }
}

function install() {
    var Hooked = null;
    try {
        Hooked = Java.use("com.chess.chessboard.view.ChessBoardView");
    } catch (e) {
        return false;
    }

    try {
        Hooked.onLayout.implementation = function (changed, left, top, right, bottom) {
            this.onLayout(changed, left, top, right, bottom);
            boardView = this;
            dump(this, "layout");
        };
    } catch (e) {
        log("onLayout hook failed: " + e);
    }

    try {
        Hooked.onMeasure.implementation = function (widthSpec, heightSpec) {
            this.onMeasure(widthSpec, heightSpec);
            boardView = this;
            dump(this, "measure");
        };
    } catch (e) {
        log("onMeasure hook failed: " + e);
    }

    setInterval(function () {
        Java.perform(function () {
            if (boardView !== null) dump(boardView, "poll");
        });
    }, 750);

    log("hooks installed on com.chess.chessboard.view.ChessBoardView");
    return true;
}

Java.perform(function () {
    if (install()) return;
    // The class may not be loaded during the first frames of a cold start.
    var attempts = 0;
    var timer = setInterval(function () {
        Java.perform(function () {
            attempts++;
            if (install() || attempts > 20) {
                clearInterval(timer);
                if (attempts > 20) log("ChessBoardView not found; CV fallback required");
            }
        });
    }, 500);
});

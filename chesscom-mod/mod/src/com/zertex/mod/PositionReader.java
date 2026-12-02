/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import android.view.View;
import android.view.ViewGroup;

import java.lang.reflect.Method;

/**
 * Reads the live position out of chess.com's board view.
 *
 * The board view class is com.chess.chessboard.view.ChessBoardView (or the
 * older com.chess.chessboard.v2.ChessBoardView). Its position accessor returns
 * com.chess.chessboard.variants.e, whose o() is the FEN string. Both are
 * resolved by reflection so a renamed implementation degrades to "no position"
 * instead of crashing the app.
 */
final class PositionReader {

    private static final String[] GETTERS = {"getPositionWithPremoves", "getPosition", "getBoard"};
    private static final String[] STRING_GETTERS = {"o", "getFen", "getFEN", "toFen", "toString"};
    private static final String VARIANT = "com.chess.chessboard.variants.e";

    private static volatile String workingGetter;

    static View findBoard(View root) {
        return findBoard(root, 0);
    }

    private static View findBoard(View view, int depth) {
        if (view == null || depth > 40) return null;
        String name = view.getClass().getName();
        if (name.contains("ChessBoardView")) return view;
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i = 0; i < group.getChildCount(); i++) {
                View found = findBoard(group.getChildAt(i), depth + 1);
                if (found != null) return found;
            }
        }
        return null;
    }

    static String read(View board) {
        if (board == null) return null;

        String cached = workingGetter;
        if (cached != null) {
            String fen = fromGetter(board, cached);
            if (fen != null) return fen;
            workingGetter = null;
        }
        for (String getter : GETTERS) {
            String fen = fromGetter(board, getter);
            if (fen != null) {
                workingGetter = getter;
                return fen;
            }
        }
        // Fallback: any no-arg accessor that returns the position interface or
        // a String. Newer builds may rename the getter.
        try {
            for (Method m : board.getClass().getMethods()) {
                if (m.getParameterTypes().length != 0) continue;
                Class<?> rt = m.getReturnType();
                if (rt != String.class && !VARIANT.equals(rt.getName())) continue;
                String fen = extract(invoke(board, m));
                if (fen != null) {
                    workingGetter = m.getName();
                    return fen;
                }
            }
        } catch (Throwable t) {
            L.w("scan", t);
        }
        return null;
    }

    private static String fromGetter(View board, String name) {
        try {
            Method m = board.getClass().getMethod(name);
            return extract(invoke(board, m));
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static Object invoke(Object target, Method m) {
        try {
            m.setAccessible(true);
            return m.invoke(target);
        } catch (Throwable t) {
            return null;
        }
    }

    private static String extract(Object position) {
        if (position == null) return null;
        if (position instanceof String) return valid((String) position);
        for (String name : STRING_GETTERS) {
            try {
                Method m = position.getClass().getMethod(name);
                Object value = invoke(position, m);
                if (value instanceof String) {
                    String fen = valid((String) value);
                    if (fen != null) return fen;
                }
            } catch (Throwable ignored) {
            }
        }
        return null;
    }

    static String valid(String raw) {
        if (raw == null) return null;
        String s = raw.trim();
        while (s.startsWith("position fen ")) s = s.substring(13).trim();
        String[] parts = s.split("\\s+");
        if (parts.length < 2) return null;
        String[] ranks = parts[0].split("/");
        if (ranks.length != 8) return null;
        for (String rank : ranks) {
            int squares = 0;
            for (int i = 0; i < rank.length(); i++) {
                char c = rank.charAt(i);
                if (c >= '1' && c <= '8') squares += c - '0';
                else if ("pnbrqkPNBRQK".indexOf(c) >= 0) squares += 1;
                else return null;
            }
            if (squares != 8) return null;
        }
        if (!"w".equals(parts[1]) && !"b".equals(parts[1])) return null;
        return s;
    }

    static String sideToMove(String fen) {
        String[] parts = fen.split("\\s+");
        return parts.length > 1 ? parts[1] : "?";
    }

    private PositionReader() {
    }
}

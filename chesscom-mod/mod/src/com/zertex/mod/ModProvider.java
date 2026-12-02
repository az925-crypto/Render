/*
 * Zertex chess.com mod - Copyright (c) 2026 Zertex. See LICENSE.
 */
package com.zertex.mod;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;

/**
 * Declared in the patched manifest. Android creates every provider before the
 * first activity, so onCreate() is the earliest hook available to injected
 * code that has no other entry point.
 */
public final class ModProvider extends ContentProvider {

    @Override
    public boolean onCreate() {
        try {
            ModRuntime.start(getContext());
        } catch (Throwable t) {
            L.w("provider", t);
        }
        // Never fail the host app because of the mod.
        return true;
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        return null;
    }

    @Override
    public String getType(Uri uri) {
        return null;
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        return 0;
    }
}

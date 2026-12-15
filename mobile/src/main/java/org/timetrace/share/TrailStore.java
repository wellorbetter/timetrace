package org.timetrace.share;

import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.*;

import java.util.*;

final class TrailStore extends SQLiteOpenHelper {
    TrailStore(Context context) {
        super(context, "footprints.db", null, 1);
    }

    @Override
    public void onCreate(SQLiteDatabase db) {
        db.execSQL(
                "CREATE TABLE points(t INTEGER PRIMARY KEY, session INTEGER, lat REAL, lon REAL,"
                    + " place TEXT DEFAULT '')");
        db.execSQL("CREATE TABLE diary(day INTEGER PRIMARY KEY, text TEXT)");
    }

    @Override
    public void onUpgrade(SQLiteDatabase db, int from, int to) {}

    List<Trail> between(long start, long end) {
        ArrayList<Trail> result = new ArrayList<>();
        try (Cursor c =
                getReadableDatabase()
                        .rawQuery(
                                "SELECT * FROM points WHERE t>=? AND t<? ORDER BY t",
                                new String[] {String.valueOf(start), String.valueOf(end)})) {
            while (c.moveToNext())
                result.add(
                        new Trail(
                                c.getLong(0),
                                c.getLong(1),
                                c.getDouble(2),
                                c.getDouble(3),
                                c.getString(4)));
        }
        return result;
    }

    String diary(long day) {
        try (Cursor c =
                getReadableDatabase()
                        .rawQuery(
                                "SELECT text FROM diary WHERE day=?",
                                new String[] {String.valueOf(day)})) {
            return c.moveToFirst() ? c.getString(0) : "";
        }
    }

    void erase(long start, long end) {
        SQLiteDatabase db = getWritableDatabase();
        db.beginTransaction();
        try {
            db.execSQL("DELETE FROM points WHERE t>=? AND t<?", new Object[] {start, end});
            db.execSQL("DELETE FROM diary WHERE day=?", new Object[] {start});
            db.setTransactionSuccessful();
        } finally {
            db.endTransaction();
        }
    }
}

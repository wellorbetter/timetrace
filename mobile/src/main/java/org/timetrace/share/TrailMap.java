package org.timetrace.share;

import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteException;
import android.graphics.*;
import android.view.*;

import java.util.*;

/** Offline Web Mercator view. The optional local raster tiles use the MBTiles TMS row order. */
final class TrailMap extends View {
    private List<Trail> points = Collections.emptyList();
    private final Paint brush = new Paint(Paint.ANTI_ALIAS_FLAG);
    private double left, top, scale;
    private final float unit;
    private final Map<String, Bitmap> tiles = new HashMap<>();
    SQLiteDatabase atlas;

    interface Pick {
        void select(Trail point);
    }

    Pick onPick;

    TrailMap(Context context) {
        super(context);
        unit = getResources().getDisplayMetrics().density;
        setContentDescription("足迹地图，点路线标记地点");
    }

    void show(List<Trail> rows) {
        points = rows;
        tiles.clear();
        invalidate();
    }

    private float x(Trail p) {
        return (float) ((p.x() - left) * scale);
    }

    private float y(Trail p) {
        return (float) ((p.y() - top) * scale);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        brush.setTextSize(13 * unit);
        brush.setColor(0xff405338);
        if (points.isEmpty()) {
            canvas.drawText("这个时段还没有足迹", 20 * unit, getHeight() / 2f, brush);
            return;
        }
        double x0 = 1, x1 = 0, y0 = 1, y1 = 0;
        for (Trail p : points) {
            x0 = Math.min(x0, p.x());
            x1 = Math.max(x1, p.x());
            y0 = Math.min(y0, p.y());
            y1 = Math.max(y1, p.y());
        }
        scale =
                Math.min(
                        (getWidth() - 64 * unit) / Math.max(0.000005, x1 - x0),
                        (getHeight() - 64 * unit) / Math.max(0.000005, y1 - y0));
        left = (x0 + x1 - getWidth() / scale) / 2;
        top = (y0 + y1 - getHeight() / scale) / 2;
        boolean mapped = false;
        try {
            mapped = atlas != null && drawTiles(canvas);
        } catch (SQLiteException damagedTile) {
            atlas.close();
            atlas = null;
            tiles.clear();
            canvas.drawColor(0xffe3ebdf);
        }
        if (!mapped) {
            brush.setColor(0xffd3dfcf);
            brush.setStrokeWidth(1);
            for (float a = 0; a < getWidth(); a += 40 * unit)
                canvas.drawLine(a, 0, a, getHeight(), brush);
            for (float a = 0; a < getHeight(); a += 40 * unit)
                canvas.drawLine(0, a, getWidth(), a, brush);
        }
        brush.setColor(0xff405338);
        canvas.drawText(mapped ? "北 ↑" : "路线示意 · 北 ↑", 12 * unit, 20 * unit, brush);
        brush.setStrokeCap(Paint.Cap.ROUND);
        Trail prev = null;
        for (Trail p : points) {
            boolean linked = prev != null && p.follows(prev);
            if (linked) {
                brush.setColor(0xff426c3e);
                brush.setStrokeWidth(4 * unit);
                canvas.drawLine(x(prev), y(prev), x(p), y(p), brush);
            }
            if (!linked || !p.place.isEmpty() || p == points.get(points.size() - 1)) {
                brush.setColor(0xffffffff);
                canvas.drawCircle(x(p), y(p), 8 * unit, brush);
                brush.setColor(p.place.isEmpty() ? 0xff2e592e : 0xffa45918);
                canvas.drawCircle(x(p), y(p), 5 * unit, brush);
            }
            prev = p;
        }
    }

    private boolean drawTiles(Canvas canvas) {
        int z = Math.max(0, Math.min(20, (int) (Math.log(scale / (256 * unit)) / Math.log(2))));
        int count = 1 << z;
        float edge = (float) (scale / count);
        boolean found = false;
        for (int i = Math.max(0, (int) (left * count));
                i < count && i < left * count + getWidth() / edge;
                i++) {
            for (int j = Math.max(0, (int) (top * count));
                    j < count && j < top * count + getHeight() / edge;
                    j++) {
                String key = z + "/" + i + "/" + j;
                if (!tiles.containsKey(key)) {
                    try (Cursor c =
                            atlas.rawQuery(
                                    "SELECT tile_data FROM tiles WHERE zoom_level=? AND"
                                            + " tile_column=? AND tile_row=?",
                                    new String[] {"" + z, "" + i, "" + (count - 1 - j)})) {
                        Bitmap bitmap = null;
                        if (c.moveToFirst()) {
                            byte[] bytes = c.getBlob(0);
                            bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
                        }
                        tiles.put(key, bitmap);
                    }
                }
                Bitmap tile = tiles.get(key);
                if (tile == null) continue;
                float x = (float) ((i - left * count) * edge),
                        y = (float) ((j - top * count) * edge);
                canvas.drawBitmap(tile, null, new RectF(x, y, x + edge, y + edge), null);
                found = true;
            }
        }
        return found;
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        if (event.getAction() == MotionEvent.ACTION_UP) {
            performClick();
            Trail pick = null;
            double nearest = 30 * unit;
            for (Trail p : points) {
                double d = Math.hypot(x(p) - event.getX(), y(p) - event.getY());
                if (d <= nearest) {
                    nearest = d;
                    pick = p;
                }
            }
            if (pick != null) onPick.select(pick);
        }
        return true;
    }

    @Override
    public boolean performClick() {
        super.performClick();
        return true;
    }
}

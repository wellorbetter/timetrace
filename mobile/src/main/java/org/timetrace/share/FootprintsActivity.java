package org.timetrace.share;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.database.sqlite.*;
import android.graphics.drawable.GradientDrawable;
import android.location.LocationManager;
import android.os.*;
import android.view.*;
import android.widget.*;

import org.json.JSONException;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.*;

public final class FootprintsActivity extends Activity {
    private static final int LOCATE = 10, EXPORT = 11, MAP = 12;
    private final Calendar day = Calendar.getInstance();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private int begin = 0, end = 1440;
    private TrailStore store;
    private TrailMap map;
    private Button date, from, to, record;
    private TextView caption, places;
    private List<Trail> rows;
    private String pending;
    private int pad;

    private final Runnable tick =
            new Runnable() {
                @Override
                public void run() {
                    refresh();
                    if (WalkService.running) handler.postDelayed(this, 5000);
                }
            };

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        store = new TrailStore(this);
        int icons = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR;
        if (Build.VERSION.SDK_INT >= 26) icons |= View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
        getWindow().getDecorView().setSystemUiVisibility(icons);
        day.set(Calendar.HOUR_OF_DAY, 0);
        day.set(Calendar.MINUTE, 0);
        day.set(Calendar.SECOND, 0);
        day.set(Calendar.MILLISECOND, 0);
        pad = (int) (16 * getResources().getDisplayMetrics().density);
        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(0xfff3f5f0);
        scroll.setOnApplyWindowInsetsListener(
                (v, insets) -> {
                    v.setPadding(
                            insets.getSystemWindowInsetLeft(),
                            insets.getSystemWindowInsetTop(),
                            insets.getSystemWindowInsetRight(),
                            insets.getSystemWindowInsetBottom());
                    return insets;
                });
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, pad, pad, pad);
        scroll.addView(root);
        TextView title = label(root, "我的足迹", 26);
        title.setTextColor(0xff20271f);
        label(root, "定位仅在开启后记录，原始轨迹保留在本机。", 14);
        record =
                button(
                        root,
                        "开始记录",
                        v -> {
                            if (WalkService.running) {
                                stopService(new Intent(this, WalkService.class));
                                handler.removeCallbacks(tick);
                                handler.postDelayed(tick, 300);
                            } else if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                                    != PackageManager.PERMISSION_GRANTED) {
                                String[] permissions =
                                        Build.VERSION.SDK_INT >= 33
                                                ? new String[] {
                                                    Manifest.permission.ACCESS_COARSE_LOCATION,
                                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                                    Manifest.permission.POST_NOTIFICATIONS
                                                }
                                                : new String[] {
                                                    Manifest.permission.ACCESS_COARSE_LOCATION,
                                                    Manifest.permission.ACCESS_FINE_LOCATION
                                                };
                                requestPermissions(permissions, LOCATE);
                            } else startWalk();
                        });
        record.setBackgroundTintList(android.content.res.ColorStateList.valueOf(0xff506b48));
        record.setTextColor(0xffffffff);
        date =
                button(
                        root,
                        "日期",
                        v ->
                                new DatePickerDialog(
                                                this,
                                                (d, y, m, n) -> {
                                                    day.set(y, m, n);
                                                    begin = 0;
                                                    end = 1440;
                                                    refresh();
                                                },
                                                day.get(Calendar.YEAR),
                                                day.get(Calendar.MONTH),
                                                day.get(Calendar.DAY_OF_MONTH))
                                        .show());
        LinearLayout period = new LinearLayout(this);
        root.addView(period);
        from = button(period, "起点", v -> time(true));
        to = button(period, "终点", v -> time(false));
        button(
                period,
                "全天",
                v -> {
                    begin = 0;
                    end = 1440;
                    refresh();
                });
        map = new TrailMap(this);
        GradientDrawable frame = new GradientDrawable();
        frame.setColor(0xffe3ebdf);
        frame.setCornerRadius(pad);
        map.setBackground(frame);
        map.setClipToOutline(true);
        map.onPick = this::mark;
        root.addView(map, new LinearLayout.LayoutParams(-1, 16 * pad));
        caption = label(root, "", 14);
        places = label(root, "", 15);
        button(root, "回看与写日记", v -> edit());
        button(
                root,
                "选择离线底图 · MBTiles",
                v ->
                        startActivityForResult(
                                new Intent(Intent.ACTION_OPEN_DOCUMENT)
                                        .addCategory(Intent.CATEGORY_OPENABLE)
                                        .setType("*/*"),
                                MAP));
        button(
                root,
                "删除当天足迹与日记",
                v -> {
                    if (WalkService.running) {
                        notice("请先停止记录");
                        return;
                    }
                    new AlertDialog.Builder(this)
                            .setTitle("删除所选日期的全部足迹和日记？")
                            .setMessage("包括所选时段以外的记录，无法撤销。")
                            .setNegativeButton("取消", null)
                            .setPositiveButton(
                                    "删除",
                                    (dialog, which) -> {
                                        store.erase(at(0), at(1440));
                                        refresh();
                                    })
                            .show();
                });
        setContentView(scroll);
        File file = new File(getFilesDir(), "offline.mbtiles");
        if (file.exists()) openAtlas(file);
    }

    private void openAtlas(File file) {
        if (map.atlas != null) map.atlas.close();
        try {
            map.atlas =
                    SQLiteDatabase.openDatabase(file.getPath(), null, SQLiteDatabase.OPEN_READONLY);
        } catch (SQLiteException e) {
            map.atlas = null;
            notice("离线底图不可用，显示路线示意");
        }
    }

    private TextView label(LinearLayout root, String text, int size) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(size);
        t.setTextColor(0xff465340);
        t.setPadding(0, pad / 2, 0, pad / 2);
        root.addView(t);
        return t;
    }

    private Button button(LinearLayout root, String text, View.OnClickListener click) {
        Button b = new Button(this);
        b.setText(text);
        b.setAllCaps(false);
        b.setTextColor(0xff344b2d);
        b.setOnClickListener(click);
        GradientDrawable shape = new GradientDrawable();
        shape.setCornerRadius(pad * 0.65f);
        shape.setColor(0xffe3edde);
        b.setBackground(shape);
        b.setStateListAnimator(null);
        boolean horizontal = root.getOrientation() == LinearLayout.HORIZONTAL;
        LinearLayout.LayoutParams params =
                new LinearLayout.LayoutParams(horizontal ? 0 : -1, -2, horizontal ? 1 : 0);
        params.setMargins(0, pad / 4, horizontal ? pad / 4 : 0, pad / 4);
        root.addView(b, params);
        return b;
    }

    private void notice(String message) {
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show();
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] grants) {
        super.onRequestPermissionsResult(code, permissions, grants);
        if (code == LOCATE) {
            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                    == PackageManager.PERMISSION_GRANTED) startWalk();
            else notice("未开启精确定位，仍可查看已有足迹");
        }
    }

    private void startWalk() {
        if (!getSystemService(LocationManager.class)
                .isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            notice("请先打开系统定位");
            return;
        }
        Intent service = new Intent(this, WalkService.class);
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(service);
        else startService(service);
        handler.removeCallbacks(tick);
        handler.postDelayed(tick, 400);
    }

    private long at(int minutes) {
        Calendar c = (Calendar) day.clone();
        if (minutes == 1440) c.add(Calendar.DAY_OF_MONTH, 1);
        else {
            c.set(Calendar.HOUR_OF_DAY, minutes / 60);
            c.set(Calendar.MINUTE, minutes % 60);
        }
        return c.getTimeInMillis();
    }

    private void time(boolean first) {
        int n = (first ? begin : end) % 1440;
        new TimePickerDialog(
                        this,
                        (view, h, m) -> {
                            int v = h * 60 + m;
                            if (!first && v == 0) v = 1440;
                            if (first ? v >= end : v <= begin) {
                                notice("结束时间应晚于开始时间");
                                return;
                            }
                            if (first) begin = v;
                            else end = v;
                            refresh();
                        },
                        n / 60,
                        n % 60,
                        true)
                .show();
    }

    private void refresh() {
        record.setText(WalkService.running ? "停止记录" : "开始记录");
        date.setText(new SimpleDateFormat("yyyy-MM-dd  E", Locale.CHINA).format(day.getTime()));
        from.setText(String.format(Locale.ROOT, "从 %02d:%02d", begin / 60, begin % 60));
        to.setText(String.format(Locale.ROOT, "至 %02d:%02d", end / 60, end % 60));
        List<Trail> fresh = store.between(at(begin), at(end));
        rows = fresh;
        map.show(rows);
        caption.setText(
                rows.isEmpty()
                        ? (WalkService.running ? "正在记录，等待此时段的定位点" : "选择日期或开始一次记录")
                        : rows.size() + " 个记录点 · 点路线可标记地点");
        StringBuilder text = new StringBuilder();
        SimpleDateFormat fmt = new SimpleDateFormat("HH:mm", Locale.ROOT);
        for (Trail p : rows)
            if (!p.place.isEmpty())
                text.append(fmt.format(p.time)).append("  ").append(p.place).append("\n");
        places.setText(text.toString().trim());
        places.setVisibility(text.length() == 0 ? View.GONE : View.VISIBLE);
    }

    private void mark(Trail point) {
        EditText name = new EditText(this);
        name.setHint("输入地名，留空可移除");
        name.setText(point.place);
        new AlertDialog.Builder(this)
                .setTitle(new SimpleDateFormat("HH:mm · 标记地点", Locale.ROOT).format(point.time))
                .setView(name)
                .setNegativeButton("取消", null)
                .setPositiveButton(
                        "保存",
                        (d, w) -> {
                            store.getWritableDatabase()
                                    .execSQL(
                                            "UPDATE points SET place=? WHERE t=?",
                                            new Object[] {
                                                name.getText().toString().trim(), point.time
                                            });
                            refresh();
                        })
                .show();
    }

    private void edit() {
        long stamp = at(0);
        EditText text = new EditText(this);
        text.setMinLines(4);
        String saved = store.diary(stamp);
        String excerpt = Trail.summary(rows);
        text.setText(saved.isEmpty() ? excerpt : saved);
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(pad, 0, pad, 0);
        content.addView(text);
        if (!saved.isEmpty() && !excerpt.isEmpty())
            button(content, "追加所选时段", v -> text.append("\n" + excerpt));
        label(content, "导出包含上方文字和日期，请核对后选择保存位置。", 13);
        new AlertDialog.Builder(this)
                .setTitle("当天日记")
                .setView(content)
                .setNegativeButton("取消", null)
                .setPositiveButton(
                        "保存",
                        (d, w) ->
                                store.getWritableDatabase()
                                        .execSQL(
                                                "INSERT OR REPLACE INTO diary(day,text)"
                                                        + " VALUES(?,?)",
                                                new Object[] {stamp, text.getText().toString()}))
                .setNeutralButton(
                        "导出手记",
                        (d, w) -> {
                            try {
                                pending =
                                        Entry.encode(
                                                text.getText().toString(),
                                                UUID.randomUUID().toString(),
                                                stamp);
                            } catch (JSONException | IllegalArgumentException e) {
                                notice("请核对手记长度");
                                return;
                            }
                            startActivityForResult(
                                    new Intent(Intent.ACTION_CREATE_DOCUMENT)
                                            .setType("application/json")
                                            .putExtra(Intent.EXTRA_TITLE, "footprints.json"),
                                    EXPORT);
                        })
                .show();
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (result != RESULT_OK || data == null || data.getData() == null) return;
        if (request == EXPORT && pending != null) {
            try (OutputStream out = getContentResolver().openOutputStream(data.getData())) {
                if (out == null) throw new IOException();
                out.write(pending.getBytes(StandardCharsets.UTF_8));
                notice("手记已导出");
            } catch (IOException e) {
                notice("导出失败");
            }
            pending = null;
        } else if (request == MAP) {
            loadMap(data.getData());
        }
    }

    private void loadMap(android.net.Uri uri) {
        File target = new File(getFilesDir(), "offline.mbtiles");
        notice("正在导入离线底图");
        new Thread(
                        () -> {
                            File next = null;
                            try (InputStream in = getContentResolver().openInputStream(uri)) {
                                if (in == null) throw new IOException();
                                next = File.createTempFile("atlas", ".part", getFilesDir());
                                try (OutputStream out = new FileOutputStream(next)) {
                                    byte[] bytes = new byte[65536];
                                    for (int n; (n = in.read(bytes)) != -1; )
                                        out.write(bytes, 0, n);
                                }
                                try (SQLiteDatabase db =
                                        SQLiteDatabase.openDatabase(
                                                next.getPath(),
                                                null,
                                                SQLiteDatabase.OPEN_READONLY)) {
                                    db.compileStatement(
                                                    "SELECT length(tile_data) FROM tiles WHERE"
                                                            + " zoom_level>=0 AND tile_row>=0 AND"
                                                            + " tile_column>=0 LIMIT 1")
                                            .simpleQueryForLong();
                                }
                                if (!next.renameTo(target)) throw new IOException();
                                runOnUiThread(
                                        () -> {
                                            if (isDestroyed()) return;
                                            openAtlas(target);
                                            refresh();
                                            if (map.atlas != null) notice("离线底图已载入");
                                        });
                            } catch (IOException | SQLiteException e) {
                                if (next != null) next.delete();
                                runOnUiThread(() -> notice("无法读取底图，请选择栅格 MBTiles"));
                            }
                        })
                .start();
    }

    @Override
    protected void onResume() {
        super.onResume();
        handler.removeCallbacks(tick);
        tick.run();
    }

    @Override
    protected void onPause() {
        handler.removeCallbacks(tick);
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        if (map.atlas != null) map.atlas.close();
        store.close();
        super.onDestroy();
    }
}

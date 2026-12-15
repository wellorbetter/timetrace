package org.timetrace.share;

import android.Manifest;
import android.app.*;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.location.*;
import android.os.*;

public final class WalkService extends Service implements LocationListener {
    static boolean running;
    private LocationManager manager;
    private TrailStore store;
    private long session;

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if ("stop".equals(intent.getAction())) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (running) return START_NOT_STICKY;
        manager = getSystemService(LocationManager.class);
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                        != PackageManager.PERMISSION_GRANTED
                || !manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            stopSelf();
            return START_NOT_STICKY;
        }
        Notification.Builder builder;
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager.class)
                    .createNotificationChannel(
                            new NotificationChannel(
                                    "walk", "足迹记录", NotificationManager.IMPORTANCE_LOW));
            builder = new Notification.Builder(this, "walk");
        } else {
            builder = new Notification.Builder(this);
        }
        PendingIntent stop =
                PendingIntent.getService(
                        this,
                        0,
                        new Intent(this, WalkService.class).setAction("stop"),
                        PendingIntent.FLAG_IMMUTABLE);
        PendingIntent open =
                PendingIntent.getActivity(
                        this,
                        1,
                        new Intent(this, FootprintsActivity.class)
                                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                        PendingIntent.FLAG_IMMUTABLE);
        startForeground(
                41,
                builder.setSmallIcon(android.R.drawable.ic_menu_mylocation)
                        .setOngoing(true)
                        .setContentTitle("正在记录足迹")
                        .setContentIntent(open)
                        .addAction(new Notification.Action.Builder(null, "停止记录", stop).build())
                        .build());
        store = new TrailStore(this);
        session = System.currentTimeMillis();
        manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 5000, 3, this);
        running = true;
        return START_NOT_STICKY;
    }

    @Override
    public void onLocationChanged(Location location) {
        if (!running
                || location.getTime() < session
                || (location.hasAccuracy() && location.getAccuracy() > 100)) return;
        store.getWritableDatabase()
                .execSQL(
                        "INSERT OR IGNORE INTO points(t,session,lat,lon) VALUES(?,?,?,?)",
                        new Object[] {
                            location.getTime(),
                            session,
                            location.getLatitude(),
                            location.getLongitude()
                        });
    }

    @Override
    public void onProviderDisabled(String provider) {
        stopSelf();
    }

    @Override
    public void onProviderEnabled(String provider) {}

    @Override
    public void onStatusChanged(String provider, int status, Bundle extras) {}

    @Override
    public void onDestroy() {
        running = false;
        if (manager != null) manager.removeUpdates(this);
        if (store != null) store.close();
        stopForeground(true);
        super.onDestroy();
    }
}

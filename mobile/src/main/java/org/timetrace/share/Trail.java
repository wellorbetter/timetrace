package org.timetrace.share;

import java.text.SimpleDateFormat;
import java.util.*;

final class Trail {
    final long time, session;
    final double lat, lon;
    final String place;

    Trail(long time, long session, double lat, double lon, String place) {
        this.time = time;
        this.session = session;
        this.lat = lat;
        this.lon = lon;
        this.place = place;
    }

    boolean follows(Trail previous) {
        return session == previous.session && time - previous.time <= 5 * 60_000L;
    }

    double x() {
        return (lon + 180) / 360;
    }

    double y() {
        double r = Math.toRadians(Math.max(-85.05112878, Math.min(85.05112878, lat)));
        return (1 - Math.log(Math.tan(Math.PI / 4 + r / 2)) / Math.PI) / 2;
    }

    static String summary(List<Trail> rows) {
        if (rows.isEmpty()) return "";
        SimpleDateFormat fmt = new SimpleDateFormat("HH:mm", Locale.ROOT);
        StringBuilder text =
                new StringBuilder(
                                new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT)
                                        .format(rows.get(0).time))
                        .append(" 足迹");
        for (int i = 0; i < rows.size(); i++) {
            Trail point = rows.get(i);
            if (i == 0 || !point.follows(rows.get(i - 1))) {
                text.append("\n").append(fmt.format(point.time)).append(" 开始记录");
            }
            if (!point.place.isEmpty()) {
                text.append("\n").append(fmt.format(point.time)).append("  ").append(point.place);
            }
            if (i + 1 == rows.size() || !rows.get(i + 1).follows(point)) {
                text.append("\n").append(fmt.format(point.time)).append(" 最后记录");
            }
        }
        return text.toString();
    }
}

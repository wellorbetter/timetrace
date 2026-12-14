package org.timetrace.share;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

final class Strips {
    static final int HEIGHT = 1536;
    static final int MARGIN = 160;
    final int top;
    final int bottom;
    private final int start;
    private final int end;
    private final List<Line> lines = new ArrayList<>();

    Strips(int start, int imageHeight) {
        this.start = start;
        end = Math.min(imageHeight, start + HEIGHT);
        top = Math.max(0, start - MARGIN);
        bottom = Math.min(imageHeight, end + MARGIN);
    }

    // Adjacent strips supply context. Only the strip containing a line's
    // vertical midpoint owns it, even when identical text occurs elsewhere.
    void add(int left, int localCenter, String text) {
        int center = top + localCenter;
        if (center >= start && center < end && !text.trim().isEmpty()) {
            lines.add(new Line(left, center, text));
        }
    }

    void appendTo(StringBuilder out) {
        Collections.sort(lines, (a, b) -> a.y == b.y ? a.x - b.x : a.y - b.y);
        for (Line line : lines) {
            if (out.length() != 0) out.append('\n');
            out.append(line.text);
        }
    }

    private static final class Line {
        final int x;
        final int y;
        final String text;

        Line(int x, int y, String text) {
            this.x = x;
            this.y = y;
            this.text = text;
        }
    }
}

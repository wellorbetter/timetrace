package org.timetrace.share;

import static org.junit.Assert.*;

import org.junit.Test;

import java.util.*;

public class TrailTest {
    private Trail point(long at, long id, String label) {
        return new Trail(at, id, 0.012345, 0.023456, label);
    }

    @Test
    public void neverBridgeStoppedSessionsOrLongGaps() {
        Trail first = point(1000, 1, "");
        assertTrue(point(2000, 1, "").follows(first));
        assertFalse(point(2000, 2, "").follows(first));
        assertFalse(point(400000, 1, "").follows(first));
        assertEquals("", Trail.summary(Collections.emptyList()));
    }

    @Test
    public void diaryDoesNotIncludeRawFixes() throws Exception {
        String summary =
                Trail.summary(
                        Arrays.asList(
                                point(1000, 1, ""), point(5000, 1, "示例园区"), point(7000, 2, "")));
        assertEquals(2, summary.split("开始记录", -1).length - 1);
        String handoff = Entry.encode(summary, "demo-walk", 1000);
        assertTrue(handoff.contains("示例园区"));
        assertFalse(handoff.contains("0.012345"));
        assertFalse(handoff.contains("0.023456"));
    }

    @Test
    public void eastAndNorthAreOriented() {
        Trail origin = new Trail(0, 0, 0, 0, "");
        Trail point = point(1, 1, "");
        assertTrue(point.x() > origin.x());
        assertTrue(point.y() < origin.y());
    }
}

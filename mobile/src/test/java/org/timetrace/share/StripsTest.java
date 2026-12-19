package org.timetrace.share;

import org.junit.Test;
import static org.junit.Assert.*;

public class StripsTest {
    @Test public void boundaryOwnedOnceAndRepeatedPhrasesSurvive() {
        int height = Strips.HEIGHT * 2 + 90;
        int[] centers = {4, Strips.HEIGHT - 1, Strips.HEIGHT,
                Strips.HEIGHT + 2, Strips.HEIGHT * 2, height - 1};
        String[] lines = {"模拟开头", "好的", "分界处", "好的", "最后一段", "结束"};
        StringBuilder text = new StringBuilder();
        for (int start = 0; start < height; start += Strips.HEIGHT) {
            Strips part = new Strips(start, height);
            assertTrue(part.top >= 0 && part.bottom <= height);
            for (int i = centers.length - 1; i >= 0; i--) {
                if (centers[i] >= part.top && centers[i] < part.bottom) {
                    part.add(3, centers[i] - part.top, lines[i]);
                }
            }
            part.appendTo(text);
        }
        assertEquals("模拟开头\n好的\n分界处\n好的\n最后一段\n结束", text.toString());
    }

    @Test public void shortImageAndSameRowOrder() {
        Strips part = new Strips(0, 320);
        part.add(300, 10, "模拟右侧");
        part.add(1, 10, "模拟左侧");
        StringBuilder text = new StringBuilder();
        part.appendTo(text);
        assertEquals("模拟左侧\n模拟右侧", text.toString());
    }
}

package org.timetrace.share;

import org.json.JSONObject;
import org.junit.Test;
import java.util.Scanner;
import static org.junit.Assert.*;

public class EntryTest {
    @Test public void onlySingleShares() {
        String action = "android.intent.action.SEND";
        assertEquals(Entry.Kind.TEXT, Entry.kind(action, "text/plain"));
        assertEquals(Entry.Kind.IMAGE, Entry.kind(action, "image/png"));
        assertEquals(Entry.Kind.UNSUPPORTED, Entry.kind(action, "audio/wav"));
        assertEquals(Entry.Kind.UNSUPPORTED, Entry.kind(action + "_MULTIPLE", "image/png"));
    }

    @Test public void selectedTextOnly() {
        assertTrue(Entry.suggest("记得带票").contains("待办"));
        assertTrue(Entry.suggest("改到周日，记得带票").contains("变化"));
        assertThrows(IllegalArgumentException.class, () -> Entry.encode("  ", "empty", 1));
    }

    @Test public void desktopContract() throws Exception {
        try (Scanner input = new Scanner(getClass().getResourceAsStream("/fixture.json"), "UTF-8")) {
            JSONObject expected = new JSONObject(input.nextLine());
            String json = Entry.encode("模拟参观改到周日，记得带票", "demo-03", 1893456000000L);
            JSONObject actual = new JSONObject(json);
            assertEquals(expected.length(), actual.length());
            assertEquals(expected.getString("id"), actual.getString("id"));
            assertEquals(expected.getInt("version"), actual.getInt("version"));
            assertEquals(expected.getLong("at"), actual.getLong("at"));
            assertEquals(expected.getString("text"), actual.getString("text"));
        }
    }
}

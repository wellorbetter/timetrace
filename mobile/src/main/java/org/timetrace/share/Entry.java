package org.timetrace.share;

import org.json.JSONException;
import org.json.JSONObject;

final class Entry {
    enum Kind { IMAGE, TEXT, UNSUPPORTED }

    static Kind kind(String action, String type) {
        if (!"android.intent.action.SEND".equals(action)) return Kind.UNSUPPORTED;
        if ("text/plain".equals(type)) return Kind.TEXT;
        if (type != null && type.startsWith("image/")) return Kind.IMAGE;
        return Kind.UNSUPPORTED;
    }

    static String suggest(String text) {
        if (text.contains("改到") || text.contains("推迟") || text.contains("取消")) {
            return "可能有变化，请核对原约定";
        }
        if (text.contains("记得") || text.contains("我会") || text.contains("提醒我")) {
            return "可能有待办，请核对承诺";
        }
        return "请只保留希望记住的文字";
    }

    static String encode(String text, String id, long at) throws JSONException {
        if (text.trim().isEmpty() || text.length() > 32000) {
            throw new IllegalArgumentException("Select 1–32000 characters");
        }
        return new JSONObject().put("version", 1).put("id", id)
                .put("at", at).put("text", text).toString();
    }
}

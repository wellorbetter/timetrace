package org.timetrace.share;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.TextRecognizer;
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions;

import org.json.JSONException;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.UUID;

public final class ShareActivity extends Activity {
    private static final int SAVE = 1;
    private TextView status;
    private EditText editor;
    private Button export;
    private TextRecognizer recognizer;
    private String pending;
    private long sharedAt;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        page.setPadding(pad, pad * 2, pad, pad * 2);
        status = new TextView(this);
        status.setTextSize(18);
        page.addView(status);
        editor = new EditText(this);
        editor.setGravity(android.view.Gravity.TOP);
        editor.setHint("核对文字并删去无关内容");
        page.addView(editor, new LinearLayout.LayoutParams(-1, 0, 1));
        TextView notice = new TextView(this);
        notice.setText("仅导出编辑框中的文字和分享时间。文件是明文，请选择本机文件夹。");
        page.addView(notice);
        export = new Button(this);
        export.setText("确认并选择保存位置");
        export.setEnabled(false);
        export.setOnClickListener(view -> chooseFile());
        page.addView(export);
        Button cancel = new Button(this);
        cancel.setText("放弃");
        cancel.setOnClickListener(view -> finish());
        page.addView(cancel);
        setContentView(page);
        editor.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            public void onTextChanged(CharSequence s, int start, int before, int count) {}
            public void afterTextChanged(Editable value) {
                String text = value.toString();
                status.setText(text.length() > 32000 ? "请缩短到 32000 字符以内" : Entry.suggest(text));
                export.setEnabled(!text.trim().isEmpty() && text.length() <= 32000);
            }
        });
        sharedAt = System.currentTimeMillis();
        if (state != null && state.containsKey("draft")) {
            sharedAt = state.getLong("at");
            pending = state.getString("pending");
            editor.setText(state.getString("draft"));
            return;
        }
        Intent intent = getIntent();
        switch (Entry.kind(intent.getAction(), intent.getType())) {
            case TEXT:
                editor.setText(intent.getCharSequenceExtra(Intent.EXTRA_TEXT));
                break;
            case IMAGE:
                Object value = intent.getParcelableExtra(Intent.EXTRA_STREAM);
                if (value instanceof Uri && "content".equals(((Uri) value).getScheme())) {
                    recognize((Uri) value);
                } else {
                    status.setText("无法读取所选图片");
                }
                break;
            default:
                finish();
        }
    }

    private void recognize(Uri uri) {
        status.setText("正在本机识别图片…");
        editor.setEnabled(false);
        try {
            InputImage image = InputImage.fromFilePath(this, uri);
            recognizer = TextRecognition.getClient(new ChineseTextRecognizerOptions.Builder().build());
            recognizer.process(image).addOnCompleteListener(result -> {
                if (isDestroyed() || isFinishing()) return;
                editor.setEnabled(true);
                if (result.isSuccessful() && !result.getResult().getText().trim().isEmpty()) {
                    editor.setText(result.getResult().getText());
                } else {
                    status.setText("未识别文字，可手动输入");
                }
            });
        } catch (IOException | SecurityException | IllegalArgumentException error) {
            editor.setEnabled(true);
            status.setText("图片不可用，可手动输入");
        }
    }

    private void chooseFile() {
        try {
            pending = Entry.encode(editor.getText().toString(), UUID.randomUUID().toString(), sharedAt);
        } catch (JSONException | IllegalArgumentException error) {
            status.setText("请核对所选文字");
            return;
        }
        Intent create = new Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE).setType("application/json")
                .putExtra(Intent.EXTRA_TITLE, "memory.json");
        startActivityForResult(create, SAVE);
    }

    @Override
    protected void onActivityResult(int code, int result, Intent data) {
        super.onActivityResult(code, result, data);
        if (code != SAVE || pending == null) return;
        String record = pending;
        pending = null;
        if (result != RESULT_OK || data == null || data.getData() == null) return;
        try (OutputStream out = getContentResolver().openOutputStream(data.getData())) {
            if (out == null) throw new IOException();
            out.write(record.getBytes(StandardCharsets.UTF_8));
        } catch (IOException | SecurityException error) {
            status.setText("未能写入，请重新选择文件");
            return;
        }
        Toast.makeText(this, "可在桌面人物簿中导入此文件", Toast.LENGTH_SHORT).show();
        finish();
    }

    @Override
    protected void onSaveInstanceState(Bundle state) {
        super.onSaveInstanceState(state);
        if (editor.isEnabled()) {
            state.putLong("at", sharedAt);
            state.putString("draft", editor.getText().toString());
            state.putString("pending", pending);
        }
    }

    @Override
    protected void onDestroy() {
        if (recognizer != null) recognizer.close();
        super.onDestroy();
    }
}

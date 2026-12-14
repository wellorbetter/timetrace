package org.timetrace.share;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.BitmapRegionDecoder;
import android.graphics.Rect;
import android.net.Uri;

import com.google.android.gms.tasks.Tasks;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.Text;
import com.google.mlkit.vision.text.TextRecognizer;

import java.io.IOException;
import java.io.InputStream;
import java.util.concurrent.ExecutionException;

final class ScreenshotOcr {
    static String read(Context context, Uri uri, boolean png, TextRecognizer reader)
            throws IOException, InterruptedException, ExecutionException {
        if (!png) {
            return Tasks.await(reader.process(InputImage.fromFilePath(context, uri))).getText();
        }
        try (InputStream stream = context.getContentResolver().openInputStream(uri)) {
            if (stream == null) throw new IOException();
            BitmapRegionDecoder decoder = BitmapRegionDecoder.newInstance(stream, false);
            if (decoder == null) throw new IOException();
            try {
                int width = decoder.getWidth();
                int height = decoder.getHeight();
                BitmapFactory.Options options = new BitmapFactory.Options();
                options.inSampleSize = 1;
                while (width / options.inSampleSize > 2048) options.inSampleSize *= 2;
                StringBuilder output = new StringBuilder();
                for (int y = 0; y < height; y += Strips.HEIGHT) {
                    if (Thread.interrupted()) throw new InterruptedException();
                    Strips part = new Strips(y, height);
                    Rect area = new Rect(0, part.top, width, part.bottom);
                    Bitmap tile = decoder.decodeRegion(area, options);
                    if (tile == null) throw new IOException();
                    Text result = Tasks.await(reader.process(InputImage.fromBitmap(tile, 0)));
                    int tileHeight = tile.getHeight();
                    tile.recycle();
                    for (Text.TextBlock block : result.getTextBlocks()) {
                        for (Text.Line line : block.getLines()) {
                            Rect box = line.getBoundingBox();
                            if (box == null) continue;
                            int local = box.centerY() * area.height() / tileHeight;
                            part.add(box.left, local, line.getText());
                        }
                    }
                    part.appendTo(output);
                }
                return output.toString();
            } finally {
                decoder.recycle();
            }
        }
    }
}

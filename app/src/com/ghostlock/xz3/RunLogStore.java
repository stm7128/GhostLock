package com.ghostlock.xz3;

import android.content.Context;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.OutputStreamWriter;
import java.io.Writer;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * Bounded persistent run log inspired by Sesame's RunLogStore.
 *
 * <p>Every app/helper log line is appended to {@code filesDir/last-run.log}.
 * The export action copies the file with a timestamp header into the
 * app-specific external files directory, which needs no storage permission
 * and is reachable with {@code adb pull} or a file manager.</p>
 */
final class RunLogStore {
    private static final String LOG_NAME = "last-run.log";
    private static final String EXPORT_NAME = "ghostlock-last-run.log";
    private static final long MAX_BYTES = 256L * 1024L;
    private static final long KEEP_BYTES = 128L * 1024L;

    private final Context context;
    private final File logFile;
    private final SimpleDateFormat timeFormat =
            new SimpleDateFormat("HH:mm:ss.SSS", Locale.US);

    RunLogStore(Context context) {
        this.context = context.getApplicationContext();
        this.logFile = new File(this.context.getFilesDir(), LOG_NAME);
    }

    synchronized void append(String line) {
        if (line == null) {
            return;
        }
        try {
            File parent = logFile.getParentFile();
            if (parent != null && !parent.exists()) {
                parent.mkdirs();
            }
            try (Writer writer = new OutputStreamWriter(
                    new FileOutputStream(logFile, true), StandardCharsets.UTF_8)) {
                writer.write(timeFormat.format(new Date()));
                writer.write(' ');
                writer.write(line);
                writer.write('\n');
            }
            if (logFile.length() > MAX_BYTES) {
                trimLocked();
            }
        } catch (IOException ignored) {
        }
    }

    private void trimLocked() throws IOException {
        byte[] data = readAll(logFile);
        int keep = (int) Math.min((long) data.length, KEEP_BYTES);
        int start = data.length - keep;
        while (start < data.length && data[start] != '\n') {
            start++;
        }
        if (start >= data.length) {
            start = Math.max(0, data.length - keep);
        }
        try (OutputStream out = new FileOutputStream(logFile, false)) {
            out.write(data, start, data.length - start);
        }
    }

    synchronized File exportLog() {
        try {
            File dir = context.getExternalFilesDir(null);
            if (dir == null) {
                dir = context.getFilesDir();
            }
            if (dir != null && !dir.exists()) {
                dir.mkdirs();
            }
            if (dir == null) {
                return null;
            }
            File outFile = new File(dir, EXPORT_NAME);
            try (OutputStream out = new FileOutputStream(outFile, false)) {
                String stamp = new SimpleDateFormat("yyyy-MM-dd HH:mm:ss Z", Locale.US)
                        .format(new Date());
                String header = "# XZ3 GhostLock run log exported " + stamp + "\n";
                out.write(header.getBytes(StandardCharsets.UTF_8));
                if (logFile.exists() && logFile.length() > 0) {
                    try (InputStream in = new FileInputStream(logFile)) {
                        byte[] buf = new byte[16384];
                        int n;
                        while ((n = in.read(buf)) > 0) {
                            out.write(buf, 0, n);
                        }
                    }
                } else {
                    out.write("(no log lines)\n".getBytes(StandardCharsets.UTF_8));
                }
            }
            return outFile;
        } catch (IOException e) {
            return null;
        }
    }

    private static byte[] readAll(File file) throws IOException {
        long length = file.length();
        if (length <= 0 || length > Integer.MAX_VALUE) {
            return new byte[0];
        }
        byte[] data = new byte[(int) length];
        int off = 0;
        try (InputStream in = new FileInputStream(file)) {
            while (off < data.length) {
                int n = in.read(data, off, data.length - off);
                if (n <= 0) {
                    break;
                }
                off += n;
            }
        }
        if (off == data.length) {
            return data;
        }
        byte[] trimmed = new byte[off];
        System.arraycopy(data, 0, trimmed, 0, off);
        return trimmed;
    }
}

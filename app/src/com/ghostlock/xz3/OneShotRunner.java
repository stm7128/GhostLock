package com.ghostlock.xz3;

import android.content.Context;
import android.util.Log;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Shared one-shot execution used by MainActivity and AutoRunService.
 */
final class OneShotRunner {
    interface LogSink {
        void log(String line);
    }

    interface StateListener {
        void onState(String status);
    }

    private static final AtomicBoolean ACTIVE = new AtomicBoolean(false);

    private OneShotRunner() {
    }

    static boolean tryAcquire() {
        return ACTIVE.compareAndSet(false, true);
    }

    static void release() {
        ACTIVE.set(false);
    }

    static int run(Context context, String helperPath, LogSink log, StateListener state) {
        final File helper = new File(helperPath);
        if (!helper.exists()) {
            log.log("[app] helper missing: " + helperPath);
            return -1;
        }
        final long runStartedAt = System.currentTimeMillis();
        int exit = -1;
        log.log("[app] starting one-shot");
        helper.setExecutable(true, true);
        try {
            File filesDir = context.getFilesDir();
            File kp = new File(filesDir, "kernelpatch.ko");
            File apd = new File(filesDir, "apd");
            File busybox = new File(filesDir, "busybox");
            log.log("[app] extracting kernelpatch.ko / apd / busybox");
            copyAsset(context, "kernelpatch.ko", kp);
            copyAsset(context, "apd", apd);
            copyAsset(context, "busybox", busybox);

            final int maxAttempts = 2;
            for (int attempt = 1; attempt <= maxAttempts; attempt++) {
                final String runningStatus =
                        "Running one-shot (attempt " + attempt + "/" + maxAttempts + ")...";
                if (state != null) {
                    state.onState(runningStatus);
                }
                log.log("[app] attempt " + attempt + "/" + maxAttempts);
                log.log("[app] exec: " + helperPath + " --kbase --apatch --no-shell");
                exit = runHelperOnce(helperPath, kp, apd, busybox, log, state);
                log.log("[app] attempt " + attempt + " exit=" + exit);
                if (exit == 0) {
                    break;
                }
                if (exit == 8) {
                    if (state != null) {
                        state.onState("Reboot required (post-PGD failure)");
                    }
                    log.log("[app] post-PGD failure: leave helper/B alive and reboot normally; do not force-stop");
                    break;
                }
                if (exit != 2 || attempt == maxAttempts) {
                    break;
                }
                log.log("[app] kbase stage failed; retrying one-shot");
                Thread.sleep(1500L);
            }
        } catch (Exception e) {
            log.log("[app] one-shot error: " + e);
        }
        log.log("[app] one-shot result exit=" + exit
                + " elapsed=" + (System.currentTimeMillis() - runStartedAt) + "ms");
        if (exit == 0) {
            log.log("[verify] one-shot complete; open APatch Manager to manage root and modules");
        }
        return exit;
    }

    private static void copyAsset(Context context, String name, File dest) throws IOException {
        byte[] buf = new byte[65536];
        int n;
        try (InputStream in = context.getAssets().open(name);
             OutputStream out = new FileOutputStream(dest)) {
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
            }
        }
        dest.setReadable(true, true);
    }

    private static int runHelperOnce(final String helperPath, File kp, File apd, File busybox,
                                     final LogSink log, final StateListener state) throws Exception {
        ProcessBuilder pb = new ProcessBuilder(helperPath, "--kbase", "--apatch", "--no-shell");
        pb.redirectErrorStream(true);
        pb.environment().put("GHOSTLOCK_KPATCH", kp.getAbsolutePath());
        pb.environment().put("GHOSTLOCK_APD", apd.getAbsolutePath());
        pb.environment().put("GHOSTLOCK_BUSYBOX", busybox.getAbsolutePath());
        final Process p = pb.start();
        final long[] lastOutput = {System.currentTimeMillis()};
        final boolean[] warned = {false};
        final boolean[] finished = {false};
        Thread watchdog = new Thread(new Runnable() {
            @Override
            public void run() {
                while (!finished[0]) {
                    try {
                        Thread.sleep(5000L);
                    } catch (InterruptedException e) {
                        return;
                    }
                    if (finished[0] || !p.isAlive()) {
                        return;
                    }
                    if (!warned[0] && System.currentTimeMillis() - lastOutput[0] >= 180000L) {
                        warned[0] = true;
                        log.log("[app] helper idle for 180s; if it is holding the reclaim, reboot normally (do not force-stop)");
                        if (state != null) {
                            state.onState("Helper idle: reboot normally if stuck");
                        }
                    }
                }
            }
        });
        watchdog.setDaemon(true);
        watchdog.start();
        try {
            BufferedReader reader = new BufferedReader(
                    new InputStreamReader(p.getInputStream(), StandardCharsets.UTF_8));
            String line;
            while ((line = reader.readLine()) != null) {
                lastOutput[0] = System.currentTimeMillis();
                log.log(line);
            }
            return p.waitFor();
        } finally {
            finished[0] = true;
            watchdog.interrupt();
        }
    }
}

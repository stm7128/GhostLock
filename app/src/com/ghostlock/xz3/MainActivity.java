package com.ghostlock.xz3;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.ActivityInfo;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.provider.Settings;
import android.util.Log;
import android.view.WindowManager;
import android.widget.Toast;

import com.ghostlock.xz3.ui.AppActions;
import com.ghostlock.xz3.ui.MainScreen;
import com.ghostlock.xz3.ui.UiState;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

public class MainActivity extends Activity {
    private static final String APATCH_PKG = "me.bmax.apatch";
    private static final String ACTION_INSTALL_RESULT = "com.ghostlock.xz3.INSTALL_RESULT";

    private final Handler ui = new Handler(Looper.getMainLooper());
    private MainScreen screen;
    private File filesDir;
    private RunLogStore runLogStore;
    private String helperPath;
    private volatile boolean running;
    private volatile String lastResult = "Ready: run one-shot to enable root + APatch";
    private boolean pendingApatchInstall;
    private int pendingInstallSessionId = -1;
    private PowerManager.WakeLock wakeLock;

    private final BroadcastReceiver installReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            int sessionId = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1);
            if (pendingInstallSessionId < 0 || sessionId != pendingInstallSessionId) {
                appendLog("[app] ignoring unexpected install result session=" + sessionId);
                return;
            }
            int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
            String message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
            if (status == PackageInstaller.STATUS_SUCCESS) {
                pendingInstallSessionId = -1;
                appendLog("[app] APatch Manager installed");
                Toast.makeText(MainActivity.this, "APatch Manager installed", Toast.LENGTH_SHORT).show();
            } else if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
                if (confirm != null && isSystemActivity(confirm)) {
                    appendLog("[app] APatch install confirmation required");
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    try {
                        startActivity(confirm);
                    } catch (Exception e) {
                        appendLog("[app] cannot open APatch install confirmation: " + e);
                        Toast.makeText(MainActivity.this, "Cannot open install dialog", Toast.LENGTH_LONG).show();
                    }
                } else {
                    pendingInstallSessionId = -1;
                    appendLog("[app] APatch install pending but confirmation intent is invalid");
                    Toast.makeText(MainActivity.this, "Install dialog unavailable", Toast.LENGTH_LONG).show();
                }
            } else {
                pendingInstallSessionId = -1;
                appendLog("[app] APatch install failed status=" + status + " msg=" + message);
                Toast.makeText(MainActivity.this, "APatch install failed", Toast.LENGTH_LONG).show();
            }
            updateStatus();
        }
    };

    private boolean isSystemActivity(Intent intent) {
        ActivityInfo info = intent.resolveActivityInfo(getPackageManager(), 0);
        if (info == null || info.applicationInfo == null) {
            return false;
        }
        return (info.applicationInfo.flags & ApplicationInfo.FLAG_SYSTEM) != 0;
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        filesDir = getFilesDir();
        runLogStore = new RunLogStore(this);
        helperPath = getApplicationInfo().nativeLibraryDir + "/libghostlock.so";
        PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "GhostLock:oneshot");
        wakeLock.setReferenceCounted(false);
        buildUi();
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(installReceiver, new IntentFilter(ACTION_INSTALL_RESULT),
                    Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(installReceiver, new IntentFilter(ACTION_INSTALL_RESULT));
        }
        updateStatus();
        if (getIntent() != null && getIntent().getBooleanExtra("autorun", false)) {
            confirmAutorun();
        }
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        boolean autorun = intent != null && intent.getBooleanExtra("autorun", false);
        appendLog("[app] onNewIntent autorun=" + autorun + " running=" + running);
        if (autorun) {
            confirmAutorun();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (screen != null) {
            updateStatus();
        }
        if (pendingApatchInstall) {
            pendingApatchInstall = false;
            if (!isApatchInstalled()) {
                boolean allowed = Build.VERSION.SDK_INT < 26 ||
                        getPackageManager().canRequestPackageInstalls();
                if (allowed) {
                    installApatch();
                } else {
                    appendLog("[app] APatch install permission is still not granted");
                }
            }
        }
    }

    private void confirmAutorun() {
        if (running || isFinishing()) {
            return;
        }
        appendLog("[app] external autorun requested; waiting for user confirmation");
        new AlertDialog.Builder(this)
                .setTitle("Confirm Execution")
                .setMessage("An external launch requested automatic execution. Start now?")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Start", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface dialog, int which) {
                        startOneShot();
                    }
                })
                .show();
    }

    @Override
    protected void onDestroy() {
        if (screen != null) {
            screen.release();
        }
        releaseWakeLock();
        try {
            unregisterReceiver(installReceiver);
        } catch (Exception ignored) {
        }
        super.onDestroy();
    }

    private void buildUi() {
        screen = new MainScreen(this, new AppActions() {
            @Override public void onRunRequested() { startOneShot(); }
            @Override public void onInstallRequested() { installApatch(); }
            @Override public void onOpenRequested() { openApatch(); }
            @Override public void onClearLogRequested() { }
            @Override public void onExportLogRequested() { exportLog(); }
        });
    }

    private boolean isApatchInstalled() {
        try {
            getPackageManager().getPackageInfo(APATCH_PKG, 0);
            return true;
        } catch (PackageManager.NameNotFoundException e) {
            return false;
        }
    }

    private void updateStatus() {
        boolean helperExists = new File(helperPath).exists();
        boolean installed = isApatchInstalled();
        screen.render(new UiState(installed, helperExists, running, lastResult));
    }

    private void acquireWakeLock() {
        try {
            if (wakeLock != null && !wakeLock.isHeld())
                wakeLock.acquire(10 * 60 * 1000L);
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        } catch (Exception ignored) {
        }
    }

    private void releaseWakeLock() {
        try {
            getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            if (wakeLock != null && wakeLock.isHeld())
                wakeLock.release();
        } catch (Exception ignored) {
        }
    }

    private void appendLog(final String line) {
        Log.i("GhostLock", line);
        if (runLogStore != null) {
            runLogStore.append(line);
        }
        if (screen != null) {
            screen.appendLog(line);
        }
    }

    private void exportLog() {
        if (runLogStore == null) {
            Toast.makeText(this, "Log store unavailable", Toast.LENGTH_LONG).show();
            return;
        }
        File out = runLogStore.exportLog();
        if (out == null) {
            appendLog("[app] log export failed");
            Toast.makeText(this, "Log export failed", Toast.LENGTH_LONG).show();
            return;
        }
        appendLog("[app] log exported: " + out.getAbsolutePath());
        Toast.makeText(this, "Log exported:\n" + out.getAbsolutePath(), Toast.LENGTH_LONG).show();
    }

    private void copyAsset(String name, File dest) throws IOException {
        byte[] buf = new byte[65536];
        int n;
        try (InputStream in = getAssets().open(name);
             OutputStream out = new FileOutputStream(dest)) {
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
            }
        }
        dest.setReadable(true, true);
    }

    private int runHelperOnce(File kp, File apd, File busybox) throws Exception {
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
                        appendLog("[app] helper idle for 180s; if it is holding the reclaim, reboot normally (do not force-stop)");
                        lastResult = "Helper idle: reboot normally if stuck";
                        ui.post(new Runnable() {
                            @Override
                            public void run() {
                                updateStatus();
                            }
                        });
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
                appendLog(line);
            }
            return p.waitFor();
        } finally {
            finished[0] = true;
            watchdog.interrupt();
        }
    }

    private void startOneShot() {
        if (running) {
            Toast.makeText(this, "Already running", Toast.LENGTH_SHORT).show();
            return;
        }
        final File helper = new File(helperPath);
        if (!helper.exists()) {
            appendLog("[app] helper missing: " + helperPath);
            Toast.makeText(this, "Helper missing", Toast.LENGTH_LONG).show();
            return;
        }
        running = true;
        lastResult = "Running one-shot...";
        updateStatus();
        if (screen != null) screen.clearLog();
        appendLog("[app] starting one-shot");
        helper.setExecutable(true, true);
        acquireWakeLock();
        final long runStartedAt = System.currentTimeMillis();
        new Thread(new Runnable() {
            @Override
            public void run() {
                final int maxAttempts = 2;
                int exit = -1;
                try {
                    File kp = new File(filesDir, "kernelpatch.ko");
                    File apd = new File(filesDir, "apd");
                    File busybox = new File(filesDir, "busybox");
                    appendLog("[app] extracting kernelpatch.ko / apd / busybox");
                    copyAsset("kernelpatch.ko", kp);
                    copyAsset("apd", apd);
                    copyAsset("busybox", busybox);
                    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
                        final int currentAttempt = attempt;
                        lastResult = "Running one-shot (attempt " + attempt + "/" + maxAttempts + ")...";
                        ui.post(new Runnable() {
                            @Override
                            public void run() {
                                updateStatus();
                            }
                        });
                        appendLog("[app] attempt " + attempt + "/" + maxAttempts);
                        appendLog("[app] exec: " + helperPath + " --kbase --apatch --no-shell");
                        exit = runHelperOnce(kp, apd, busybox);
                        appendLog("[app] attempt " + attempt + " exit=" + exit);
                        if (exit == 0)
                            break;
                        if (exit == 8) {
                            lastResult = "Reboot required (post-PGD failure)";
                            appendLog("[app] post-PGD failure: leave helper/B alive and reboot normally; do not force-stop");
                            break;
                        }
                        if (exit != 2 || attempt == maxAttempts)
                            break;
                        appendLog("[app] kbase stage failed; retrying one-shot");
                        Thread.sleep(1500L);
                    }
                } catch (Exception e) {
                    appendLog("[app] one-shot error: " + e);
                }
                appendLog("[app] one-shot result exit=" + exit
                        + " elapsed=" + (System.currentTimeMillis() - runStartedAt) + "ms");
                if (exit == 0) {
                    appendLog("[verify] one-shot complete; open APatch Manager to manage root and modules");
                }
                final int finalExit = exit;
                ui.post(new Runnable() {
                    @Override
                    public void run() {
                        running = false;
                        releaseWakeLock();
                        lastResult = finalExit == 0
                                ? "One-shot complete: APatch ready"
                                : "One-shot failed (exit=" + finalExit + ")";
                        updateStatus();
                        Toast.makeText(MainActivity.this,
                                finalExit == 0 ? "One-shot finished" : "One-shot failed: " + finalExit,
                                Toast.LENGTH_LONG).show();
                    }
                });
            }
        }, "ghostlock-oneshot").start();
    }

    private void openApatch() {
        Intent launch = getPackageManager().getLaunchIntentForPackage(APATCH_PKG);
        if (launch == null) {
            Toast.makeText(this, "APatch Manager is not installed", Toast.LENGTH_SHORT).show();
            return;
        }
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        startActivity(launch);
    }

    private void installApatch() {
        if (isApatchInstalled()) {
            openApatch();
            return;
        }
        if (Build.VERSION.SDK_INT >= 26 && !getPackageManager().canRequestPackageInstalls()) {
            pendingApatchInstall = true;
            appendLog("[app] allowing install of unknown apps; grant it and return to retry automatically");
            Toast.makeText(this, "Allow installs from this app, then return", Toast.LENGTH_LONG).show();
            try {
                Intent intent = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + getPackageName()));
                startActivity(intent);
            } catch (Exception e) {
                pendingApatchInstall = false;
                appendLog("[app] cannot open unknown-sources settings: " + e);
            }
            return;
        }
        PackageInstaller.Session session = null;
        File staged = new File(getCacheDir(), "apatch-install.apk");
        try {
            copyAsset("APatch.apk", staged);
            long size = staged.length();
            if (size <= 0) {
                throw new IOException("staged APatch.apk is empty");
            }
            PackageInstaller installer = getPackageManager().getPackageInstaller();
            PackageInstaller.SessionParams params = new PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL);
            int sessionId = installer.createSession(params);
            session = installer.openSession(sessionId);
            long totalBytes = 0L;
            byte[] buf = new byte[65536];
            int n;
            try (InputStream in = new FileInputStream(staged);
                 OutputStream out = session.openWrite("base.apk", 0, size)) {
                while ((n = in.read(buf)) > 0) {
                    out.write(buf, 0, n);
                    totalBytes += n;
                }
                out.flush();
                session.fsync(out);
            }
            appendLog("[app] APatch session " + sessionId + " bytes=" + totalBytes);
            Intent result = new Intent(ACTION_INSTALL_RESULT).setPackage(getPackageName());
            int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
            if (Build.VERSION.SDK_INT >= 31) {
                piFlags |= PendingIntent.FLAG_MUTABLE;
            }
            PendingIntent pending = PendingIntent.getBroadcast(
                    this, sessionId, result, piFlags);
            pendingInstallSessionId = sessionId;
            session.commit(pending.getIntentSender());
            appendLog("[app] APatch install requested; confirm the system dialog");
            session.close();
            session = null;
        } catch (Exception e) {
            pendingInstallSessionId = -1;
            if (session != null) {
                try {
                    session.abandon();
                } catch (Exception ignored) {
                }
            }
            appendLog("[app] APatch install error: " + e);
            Toast.makeText(this, "Install failed: " + e, Toast.LENGTH_LONG).show();
        } finally {
            if (staged.exists()) {
                //noinspection ResultOfMethodCallIgnored
                staged.delete();
            }
        }
    }
}

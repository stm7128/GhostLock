package com.ghostlock.xz3;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Log;

/**
 * Foreground service used by BootCompletedReceiver for optional auto-run.
 */
public class AutoRunService extends Service {
    private static final String CHANNEL_ID = "ghostlock_autorun";
    private static final int NOTIFY_ID = 1001;

    private RunLogStore runLogStore;
    private NotificationManager notificationManager;
    private PowerManager.WakeLock wakeLock;
    private Thread worker;

    @Override
    public void onCreate() {
        super.onCreate();
        runLogStore = new RunLogStore(this);
        notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        NotificationChannel channel = new NotificationChannel(
                CHANNEL_ID, "GhostLock auto-run", NotificationManager.IMPORTANCE_LOW);
        channel.setDescription("Automatic one-shot execution after boot");
        notificationManager.createNotificationChannel(channel);
        PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "GhostLock:autorun");
        wakeLock.setReferenceCounted(false);
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (worker != null && worker.isAlive()) {
            return START_NOT_STICKY;
        }
        startForeground(NOTIFY_ID, buildNotification("Starting auto-run...", true));
        if (!AutoRunSettings.isEnabled(this)) {
            log("[boot] auto-run disabled; stopping service");
            finishService("Auto-run disabled", false);
            return START_NOT_STICKY;
        }
        if (!OneShotRunner.tryAcquire()) {
            log("[boot] one-shot already running; skipping auto-run");
            finishService("One-shot already running", false);
            return START_NOT_STICKY;
        }
        acquireWakeLock();
        final String helperPath =
                getApplicationInfo().nativeLibraryDir + "/libghostlock.so";
        final Context appContext = getApplicationContext();
        log("[boot] auto-run service started");
        worker = new Thread(new Runnable() {
            @Override
            public void run() {
                int exit = -1;
                try {
                    exit = OneShotRunner.run(appContext, helperPath,
                            new OneShotRunner.LogSink() {
                                @Override
                                public void log(String line) {
                                    AutoRunService.this.log(line);
                                }
                            },
                            new OneShotRunner.StateListener() {
                                @Override
                                public void onState(String status) {
                                    updateNotification(status, true);
                                }
                            });
                } catch (Exception e) {
                    log("[boot] auto-run error: " + e);
                } finally {
                    OneShotRunner.release();
                    releaseWakeLock();
                }
                String status;
                if (exit == 0) {
                    status = "One-shot complete: APatch ready";
                } else if (exit == 8) {
                    status = "Reboot required (post-PGD failure)";
                } else {
                    status = "One-shot failed (exit=" + exit + ")";
                }
                log("[boot] auto-run finished: " + status);
                finishService(status, false);
            }
        }, "ghostlock-autorun");
        worker.start();
        return START_NOT_STICKY;
    }

    private void log(String line) {
        Log.i("GhostLock", line);
        if (runLogStore != null) {
            runLogStore.append(line);
        }
    }

    private void acquireWakeLock() {
        try {
            if (wakeLock != null && !wakeLock.isHeld()) {
                wakeLock.acquire(10 * 60 * 1000L);
            }
        } catch (Exception ignored) {
        }
    }

    private void releaseWakeLock() {
        try {
            if (wakeLock != null && wakeLock.isHeld()) {
                wakeLock.release();
            }
        } catch (Exception ignored) {
        }
    }

    private Notification buildNotification(String text, boolean ongoing) {
        Intent open = new Intent(this, MainActivity.class);
        open.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP);
        int piFlags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (android.os.Build.VERSION.SDK_INT >= 23) {
            piFlags |= PendingIntent.FLAG_IMMUTABLE;
        }
        PendingIntent contentIntent = PendingIntent.getActivity(this, 0, open, piFlags);
        return new Notification.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_warning)
                .setContentTitle("XZ3 GhostLock")
                .setContentText(text)
                .setStyle(new Notification.BigTextStyle().bigText(text))
                .setOngoing(ongoing)
                .setContentIntent(contentIntent)
                .build();
    }

    private void updateNotification(String text, boolean ongoing) {
        try {
            notificationManager.notify(NOTIFY_ID, buildNotification(text, ongoing));
        } catch (Exception ignored) {
        }
    }

    private void finishService(String text, boolean ongoing) {
        updateNotification(text, ongoing);
        try {
            stopForeground(false);
        } catch (Exception ignored) {
        }
        stopSelf();
    }

    @Override
    public void onDestroy() {
        releaseWakeLock();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}

package com.ghostlock.xz3;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.util.Log;

public class BootCompletedReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        if (intent == null || !Intent.ACTION_BOOT_COMPLETED.equals(intent.getAction())) {
            return;
        }
        if (!AutoRunSettings.isEnabled(context)) {
            Log.i("GhostLock", "[boot] BOOT_COMPLETED ignored (auto-run disabled)");
            return;
        }
        Log.i("GhostLock", "[boot] BOOT_COMPLETED, starting auto-run service");
        Intent service = new Intent(context, AutoRunService.class);
        try {
            if (Build.VERSION.SDK_INT >= 26) {
                context.startForegroundService(service);
            } else {
                context.startService(service);
            }
        } catch (Exception e) {
            Log.e("GhostLock", "[boot] cannot start auto-run service: " + e);
        }
    }
}

package com.ghostlock.xz3;

import android.content.Context;
import android.content.SharedPreferences;

final class AutoRunSettings {
    private static final String PREFS = "ghostlock_settings";
    private static final String KEY_AUTO_RUN = "auto_run";

    private AutoRunSettings() {
    }

    static boolean isEnabled(Context context) {
        return context.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getBoolean(KEY_AUTO_RUN, false);
    }

    static void setEnabled(Context context, boolean enabled) {
        context.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_AUTO_RUN, enabled)
                .apply();
    }
}

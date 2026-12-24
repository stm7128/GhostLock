package com.ghostlock.xz3.ui;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.Button;
import android.widget.ScrollView;
import android.widget.TextView;

import com.ghostlock.xz3.R;

/**
 * MD2 Dark presentation layer for {@code activity_main.xml}.
 * Zero external library dependencies; targets API 29+ (Java 8 compatible).
 */
public final class MainScreen {
    private static final long LOG_FLUSH_DELAY_MS = 60L;
    private static final int MAX_LOG_CHARS = 128 * 1024;
    private static final int TRIM_TO_CHARS = 96 * 1024;

    private final Activity activity;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final Object logLock = new Object();
    private final StringBuilder pendingLog = new StringBuilder();
    private boolean flushScheduled;
    private boolean released;

    private final TextView badgeRunState;
    private final TextView badgeApatch;
    private final TextView badgeHelper;
    private final TextView statusView;
    private final Button runButton;
    private final Button installButton;
    private final Button openButton;
    private final Button autoRunButton;
    private final TextView exportLogButton;
    private final TextView clearLogButton;
    private final ScrollView logScroll;
    private final TextView logView;

    private final Runnable flushRunnable = new Runnable() {
        @Override
        public void run() {
            final String chunk;
            synchronized (logLock) {
                flushScheduled = false;
                if (released || pendingLog.length() == 0) {
                    return;
                }
                chunk = pendingLog.toString();
                pendingLog.setLength(0);
            }
            boolean stickToBottom = isNearBottom();
            logView.append(chunk);
            trimLogIfNeeded();
            if (stickToBottom) {
                logScroll.post(new Runnable() {
                    @Override
                    public void run() {
                        if (!released) {
                            logScroll.fullScroll(View.FOCUS_DOWN);
                        }
                    }
                });
            }
        }
    };

    public MainScreen(Activity activity, final AppActions actions) {
        this.activity = activity;
        activity.setContentView(R.layout.activity_main);

        badgeRunState = activity.findViewById(R.id.badge_run_state);
        badgeApatch = activity.findViewById(R.id.badge_apatch);
        badgeHelper = activity.findViewById(R.id.badge_helper);
        statusView = activity.findViewById(R.id.text_status);
        runButton = activity.findViewById(R.id.btn_run);
        installButton = activity.findViewById(R.id.btn_install);
        openButton = activity.findViewById(R.id.btn_open);
        autoRunButton = activity.findViewById(R.id.btn_autorun);
        exportLogButton = activity.findViewById(R.id.btn_export_log);
        clearLogButton = activity.findViewById(R.id.btn_clear_log);
        logScroll = activity.findViewById(R.id.scroll_log);
        logView = activity.findViewById(R.id.text_log);

        runButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                actions.onRunRequested();
            }
        });
        installButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                actions.onInstallRequested();
            }
        });
        openButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                actions.onOpenRequested();
            }
        });
        autoRunButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                actions.onAutoRunToggleRequested();
            }
        });
        exportLogButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                actions.onExportLogRequested();
            }
        });
        clearLogButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                clearLog();
                actions.onClearLogRequested();
            }
        });
    }

    public void render(UiState state) {
        if (released || state == null) {
            return;
        }
        badgeRunState.setText(state.running ? R.string.badge_running : R.string.badge_idle);
        badgeRunState.setBackgroundResource(state.running ? R.drawable.bg_badge_warn : R.drawable.bg_badge_idle);
        badgeRunState.setTextColor(activity.getColor(
                state.running ? R.color.md2_badge_warn_fg : R.color.md2_badge_idle_fg));

        badgeApatch.setText(state.apatchInstalled ? R.string.badge_installed : R.string.badge_not_installed);
        badgeApatch.setBackgroundResource(state.apatchInstalled ? R.drawable.bg_badge_ok : R.drawable.bg_badge_warn);
        badgeApatch.setTextColor(activity.getColor(
                state.apatchInstalled ? R.color.md2_badge_ok_fg : R.color.md2_badge_warn_fg));

        badgeHelper.setText(state.helperPresent ? R.string.badge_present : R.string.badge_missing);
        badgeHelper.setBackgroundResource(state.helperPresent ? R.drawable.bg_badge_ok : R.drawable.bg_badge_warn);
        badgeHelper.setTextColor(activity.getColor(
                state.helperPresent ? R.color.md2_badge_ok_fg : R.color.md2_badge_warn_fg));

        statusView.setText(state.statusMessage);
        runButton.setEnabled(!state.running);
        installButton.setEnabled(!state.running && !state.apatchInstalled);
        openButton.setEnabled(!state.running && state.apatchInstalled);
        autoRunButton.setText(state.autoRunEnabled
                ? R.string.btn_autorun_on : R.string.btn_autorun_off);
    }

    /**
     * Thread-safe batched log append (flushes at most once per 60 ms).
     */
    public void appendLog(String line) {
        if (released || line == null) {
            return;
        }
        synchronized (logLock) {
            pendingLog.append(line).append('\n');
            if (!flushScheduled) {
                flushScheduled = true;
                ui.postDelayed(flushRunnable, LOG_FLUSH_DELAY_MS);
            }
        }
    }

    public void clearLog() {
        synchronized (logLock) {
            pendingLog.setLength(0);
            flushScheduled = false;
        }
        ui.removeCallbacks(flushRunnable);
        if (Looper.myLooper() == Looper.getMainLooper()) {
            logView.setText("");
        } else {
            ui.post(new Runnable() {
                @Override
                public void run() {
                    if (!released) {
                        logView.setText("");
                    }
                }
            });
        }
    }

    /**
     * Call from {@code Activity.onDestroy()} to cancel pending UI flush callbacks.
     */
    public void release() {
        synchronized (logLock) {
            released = true;
            flushScheduled = false;
            pendingLog.setLength(0);
        }
        ui.removeCallbacks(flushRunnable);
    }

    private boolean isNearBottom() {
        int childCount = logScroll.getChildCount();
        if (childCount == 0) {
            return true;
        }
        View child = logScroll.getChildAt(0);
        int diff = child.getBottom() - (logScroll.getHeight() + logScroll.getScrollY());
        return diff <= 80;
    }

    private void trimLogIfNeeded() {
        int len = logView.length();
        if (len <= MAX_LOG_CHARS) {
            return;
        }
        CharSequence text = logView.getText();
        int cut = len - TRIM_TO_CHARS;
        while (cut < len && text.charAt(cut) != '\n') {
            cut++;
        }
        if (cut < len) {
            logView.setText(text.subSequence(cut + 1, len));
        }
    }
}

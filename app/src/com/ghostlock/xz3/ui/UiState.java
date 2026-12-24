package com.ghostlock.xz3.ui;

/**
 * Immutable snapshot of presentation state rendered by {@link MainScreen}.
 */
public final class UiState {
    public final boolean apatchInstalled;
    public final boolean helperPresent;
    public final boolean running;
    public final boolean autoRunEnabled;
    public final String statusMessage;

    public UiState(boolean apatchInstalled, boolean helperPresent, boolean running,
                   boolean autoRunEnabled, String statusMessage) {
        this.apatchInstalled = apatchInstalled;
        this.helperPresent = helperPresent;
        this.running = running;
        this.autoRunEnabled = autoRunEnabled;
        this.statusMessage = statusMessage != null ? statusMessage : "";
    }
}

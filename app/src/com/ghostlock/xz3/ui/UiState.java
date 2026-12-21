package com.ghostlock.xz3.ui;

/**
 * Immutable snapshot of presentation state rendered by {@link MainScreen}.
 */
public final class UiState {
    public final boolean apatchInstalled;
    public final boolean helperPresent;
    public final boolean running;
    public final String statusMessage;

    public UiState(boolean apatchInstalled, boolean helperPresent, boolean running, String statusMessage) {
        this.apatchInstalled = apatchInstalled;
        this.helperPresent = helperPresent;
        this.running = running;
        this.statusMessage = statusMessage != null ? statusMessage : "";
    }
}

package com.ghostlock.xz3.ui;

/**
 * Pure UI callback boundary separating presentation from application actions.
 */
public interface AppActions {
    void onRunRequested();

    void onInstallRequested();

    void onOpenRequested();

    void onClearLogRequested();

    void onExportLogRequested();

    void onAutoRunToggleRequested();
}

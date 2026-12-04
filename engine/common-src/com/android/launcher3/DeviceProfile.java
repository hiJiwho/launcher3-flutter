package com.android.launcher3;

/**
 * Headless DeviceProfile holding grid dimensions for AOSP Launcher3 engine classes
 * such as FolderGridOrganizer.
 */
public class DeviceProfile {
    public int numColumns;
    public int numRows;
    public int numFolderColumns;
    public int numFolderRows;
    public int numShownHotseatIcons;

    public DeviceProfile() {
        this(4, 5, 4, 4, 4);
    }

    public DeviceProfile(
            int numColumns,
            int numRows,
            int numFolderColumns,
            int numFolderRows,
            int numShownHotseatIcons) {
        this.numColumns = numColumns;
        this.numRows = numRows;
        this.numFolderColumns = numFolderColumns;
        this.numFolderRows = numFolderRows;
        this.numShownHotseatIcons = numShownHotseatIcons;
    }
}

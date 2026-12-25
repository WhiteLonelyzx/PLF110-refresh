package com.oplus.settings.feature.display.zoom;

public enum ScreenRefreshEnum {
    REFRESH_RATE_AUTO("refresh_rate_auto", 50, 0, 2132026978),
    REFRESH_RATE_90("refresh_rate_90Hz", 90, 1, 2132026977),
    REFRESH_RATE_60("refresh_rate_60Hz", 60, 2, 2132026976),
    REFRESH_RATE_120("refresh_rate_120Hz", 120, 3, 2132026973),
    REFRESH_RATE_144("refresh_rate_144Hz", com.oplus.settings.feature.display.ScreenRefreshRateController.REFRESH_RATE_144HZ, 4, 2132026974),
    REFRESH_RATE_165("refresh_rate_165Hz", com.oplus.settings.feature.display.ScreenRefreshRateController.REFRESH_RATE_165HZ, 7, 2132026975);

    private java.lang.String mPreferenceKey;
    private int mPromptCopy;
    private int mSaveModeIndex;
    private int mScreenRefresh;

    ScreenRefreshEnum(java.lang.String str, int i, int i2, int i3) {
        this.mPreferenceKey = str;
        this.mScreenRefresh = i;
        this.mSaveModeIndex = i2;
        this.mPromptCopy = i3;
    }

    public static java.lang.String getPreferenceKeyToIndex(int i) {
        for (com.oplus.settings.feature.display.zoom.ScreenRefreshEnum screenRefreshEnum : values()) {
            if (screenRefreshEnum.mSaveModeIndex == i) {
                return screenRefreshEnum.mPreferenceKey;
            }
        }
        return null;
    }

    public static java.lang.String getPromptCopy(android.content.Context context, int i) {
        for (com.oplus.settings.feature.display.zoom.ScreenRefreshEnum screenRefreshEnum : values()) {
            if (screenRefreshEnum.mSaveModeIndex == i) {
                return context.getResources().getString(screenRefreshEnum.mPromptCopy);
            }
        }
        return "";
    }

    public static int getSaveModeIndex(int i) {
        for (com.oplus.settings.feature.display.zoom.ScreenRefreshEnum screenRefreshEnum : values()) {
            if (screenRefreshEnum.mScreenRefresh == i) {
                return screenRefreshEnum.mSaveModeIndex;
            }
        }
        return -1;
    }

    public java.lang.String getPreferenceKey() {
        return this.mPreferenceKey;
    }

    public void setPreferenceKey(java.lang.String str) {
        this.mPreferenceKey = str;
    }

    public static int getSaveModeIndex(java.lang.String str) {
        for (com.oplus.settings.feature.display.zoom.ScreenRefreshEnum screenRefreshEnum : values()) {
            if (screenRefreshEnum.mPreferenceKey.equals(str)) {
                return screenRefreshEnum.mSaveModeIndex;
            }
        }
        return -1;
    }

    public int getSaveModeIndex() {
        return this.mSaveModeIndex;
    }
}

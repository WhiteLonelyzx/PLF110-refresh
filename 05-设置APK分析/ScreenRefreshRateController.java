package com.oplus.settings.feature.display;

public class ScreenRefreshRateController extends com.android.settings.core.BasePreferenceController implements com.android.settingslib.core.lifecycle.LifecycleObserver, com.android.settingslib.core.lifecycle.events.OnCreate, com.android.settingslib.core.lifecycle.events.OnDestroy {
    public static final java.lang.String KEY_SCREEN_REFRESH_RATE = "screen_refresh_rate";
    public static final int REFRESH_RATE_120HZ = 120;
    public static final int REFRESH_RATE_120HZ_INDEX = 3;
    public static final int REFRESH_RATE_144HZ = 144;
    public static final int REFRESH_RATE_144HZ_INDEX = 4;
    public static final int REFRESH_RATE_165HZ = 165;
    public static final int REFRESH_RATE_165HZ_INDEX = 7;
    public static final int REFRESH_RATE_60HZ = 60;
    public static final int REFRESH_RATE_60HZ_INDEX = 2;
    public static final int REFRESH_RATE_90HZ = 90;
    public static final int REFRESH_RATE_90HZ_INDEX = 1;
    public static final int REFRESH_RATE_AUTO = 50;
    public static final int REFRESH_RATE_AUTO_INDEX = 0;
    public static final int RELOAD_DELAY = 200;
    public static final java.lang.String SCREEN_REFRESH_RATE = "oplus_customize_screen_refresh_rate";
    private static final java.lang.String TAG = "ScreenRefreshRateController";
    private final com.oplus.settings.utils.RegisterHelper<com.oplus.settings.feature.display.ScreenRefreshRateController.RefreshSummaryContentObserver> mContentObserverRegisterHelper;
    private com.oplus.settings.feature.compatwindow.FoldableScreenMonitor mFoldableScreenMonitor;
    private com.oplus.settings.widget.preference.SettingClickableIfDisabledJumpPreference mRefreshRatePreference;

    public final class RefreshSummaryContentObserver extends com.oplus.settings.utils.ContentObserverWithUiThreadHandler {
        public void onChange(boolean z) {
            if (com.oplus.settings.feature.display.ScreenRefreshRateController.this.mRefreshRatePreference != null) {
                com.oplus.settings.feature.display.ScreenRefreshRateController screenRefreshRateController = com.oplus.settings.feature.display.ScreenRefreshRateController.this;
                screenRefreshRateController.refreshSummary(screenRefreshRateController.mRefreshRatePreference);
            }
        }

        private RefreshSummaryContentObserver() {
        }
    }

    public ScreenRefreshRateController(android.content.Context context) {
        super(context, KEY_SCREEN_REFRESH_RATE);
        this.mContentObserverRegisterHelper = com.oplus.settings.utils.RegisterHelper.buildObserver(new java.util.function.Supplier() {
            @Override
            public final java.lang.Object get() {
                com.oplus.settings.feature.display.ScreenRefreshRateController.RefreshSummaryContentObserver lambda$new$0;
                lambda$new$0 = com.oplus.settings.feature.display.ScreenRefreshRateController.this.lambda$new$0();
                return lambda$new$0;
            }
        }).contextManager(((com.android.settingslib.core.AbstractPreferenceController) this).mContext).appendUri(android.provider.Settings.Secure.getUriFor(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SYS_FORCE_60HZ)).appendUri(android.provider.Settings.Secure.getUriFor("oplus_customize_screen_refresh_rate")).build(((com.android.settingslib.core.AbstractPreferenceController) this).mContext);
    }

    public static int get144hzRateMode(android.content.Context context, int i) {
        if (i != 3) {
            return i;
        }
        android.provider.Settings.Secure.putIntForUser(context.getContentResolver(), "oplus_customize_screen_refresh_rate", 4, 0);
        return 4;
    }

    public static int getDefaultRefreshMode() {
        int i;
        if (com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto() || com.oplus.settings.feature.display.ScreenRefreshUtils.sShowRefreshRateList.isEmpty()) {
            i = 0;
        } else {
            i = com.oplus.settings.feature.display.ScreenRefreshUtils.sShowRefreshRateList.get(r0.size() - 1).intValue();
        }
        com.oplus.settings.utils.LogUtils.d(TAG, "getDefaultRefreshMode: " + i);
        return i;
    }

    public static int getMaxRefreshMode() {
        int i;
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.sShowRefreshRateList.isEmpty()) {
            i = 0;
        } else {
            i = com.oplus.settings.feature.display.ScreenRefreshUtils.sShowRefreshRateList.get(r0.size() - 1).intValue();
        }
        com.oplus.settings.utils.LogUtils.d(TAG, "getMaxRefreshMode: " + i);
        return i;
    }

    private static boolean isFoldableSmallScreenDisableDenpendentSetting(android.content.Context context) {
        boolean z = com.oplus.settings.utils.SysFeatureUtils.isSupportDynamicFpsMode() && com.oplus.settings.feature.compatwindow.FoldableScreenUtil.isFoldableScreen() && com.oplus.settings.feature.compatwindow.FoldableScreenUtil.isFolded(context);
        com.oplus.settings.utils.LogUtils.d(TAG, "isFoldableSmallScreenDisableDenpendentSetting result = " + z);
        return z;
    }

    public static boolean isPreferenceDisabled(android.content.Context context) {
        com.oplus.settings.feature.display.ScreenRefreshUtils.reloadSupportRefreshRate(context);
        if (!com.oplus.settings.feature.display.ScreenRefreshUtils.isSupportRefreshRate(context) || com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate()) {
            return isFoldableSmallScreenDisableDenpendentSetting(context) && !com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate();
        }
        return true;
    }

    public com.oplus.settings.feature.display.ScreenRefreshRateController.RefreshSummaryContentObserver lambda$new$0() {
        return new com.oplus.settings.feature.display.ScreenRefreshRateController.RefreshSummaryContentObserver();
    }

    public void lambda$onCreate$1(int i) {
        com.oplus.settings.utils.ThreadPoolUtils.getUiThreadHandler().postDelayed(new java.lang.Runnable() {
            @Override
            public void run() {
                com.oplus.settings.feature.display.ScreenRefreshUtils.reloadSupportRefreshRate(((com.android.settingslib.core.AbstractPreferenceController) com.oplus.settings.feature.display.ScreenRefreshRateController.this).mContext);
                if (com.oplus.settings.feature.display.ScreenRefreshRateController.this.mRefreshRatePreference != null) {
                    com.oplus.settings.feature.display.ScreenRefreshRateController.this.mRefreshRatePreference.setEnabled(com.oplus.settings.feature.display.ScreenRefreshRateController.this.getAvailabilityStatus() == 0);
                    com.oplus.settings.feature.display.ScreenRefreshRateController screenRefreshRateController = com.oplus.settings.feature.display.ScreenRefreshRateController.this;
                    screenRefreshRateController.refreshSummary(screenRefreshRateController.mRefreshRatePreference);
                }
            }
        }, 200L);
    }

    public void refreshSummary(com.oplus.settings.widget.preference.SettingJumpPreference settingJumpPreference) {
        java.lang.CharSequence summary;
        if (settingJumpPreference == null || (summary = getSummary()) == null) {
            return;
        }
        settingJumpPreference.setAssignment(summary);
    }

    public void displayPreference(androidx.preference.PreferenceScreen preferenceScreen) {
        super.displayPreference(preferenceScreen);
        if (preferenceScreen == null) {
            com.oplus.settings.utils.LogUtils.d(TAG, "displayPreference screen is null");
            return;
        }
        com.oplus.settings.widget.preference.SettingClickableIfDisabledJumpPreference findPreference = preferenceScreen.findPreference(getPreferenceKey());
        this.mRefreshRatePreference = findPreference;
        if (findPreference == null || com.oplus.settings.custom.SettingsCustomUtils.isScreenRefreshRateDisabled(((com.android.settingslib.core.AbstractPreferenceController) this).mContext)) {
            return;
        }
        this.mRefreshRatePreference.setDisabledMessage(((com.android.settingslib.core.AbstractPreferenceController) this).mContext.getString(2132026382));
    }

    public int getAvailabilityStatus() {
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.isSupportRefreshRate(((com.android.settingslib.core.AbstractPreferenceController) this).mContext)) {
            boolean isCurrentDisplaySupportRefreshRate = com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate();
            com.oplus.settings.utils.LogUtils.d(TAG, "getAvailabilityStatus isCurrentDisplaySupportRefreshRate = " + isCurrentDisplaySupportRefreshRate);
            return isCurrentDisplaySupportRefreshRate ? 0 : 5;
        }
        boolean isFoldableSmallScreenDisableDenpendentSetting = isFoldableSmallScreenDisableDenpendentSetting(((com.android.settingslib.core.AbstractPreferenceController) this).mContext);
        com.oplus.settings.utils.LogUtils.d(TAG, "getAvailabilityStatus isFoldableSmallScreenDisableDenpendentSetting = " + isFoldableSmallScreenDisableDenpendentSetting);
        return isFoldableSmallScreenDisableDenpendentSetting ? 5 : 3;
    }

    public java.lang.String getPreferenceKey() {
        return KEY_SCREEN_REFRESH_RATE;
    }

    public java.lang.CharSequence getSummary() {
        int intForUser = android.provider.Settings.Secure.getIntForUser(((com.android.settingslib.core.AbstractPreferenceController) this).mContext.getContentResolver(), "oplus_customize_screen_refresh_rate", getDefaultRefreshMode(), 0);
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.get144hzProperties()) {
            intForUser = get144hzRateMode(((com.android.settingslib.core.AbstractPreferenceController) this).mContext, intForUser);
        }
        return !com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate() ? ((com.android.settingslib.core.AbstractPreferenceController) this).mContext.getString(2132027776) : intForUser == 0 ? ((com.android.settingslib.core.AbstractPreferenceController) this).mContext.getString(2132026978) : intForUser == 2 ? ((com.android.settingslib.core.AbstractPreferenceController) this).mContext.getString(2132027776) : intForUser == getMaxRefreshMode() ? ((com.android.settingslib.core.AbstractPreferenceController) this).mContext.getString(2132022353) : "";
    }

    public boolean handlePreferenceTreeClick(androidx.preference.Preference preference) {
        if (android.text.TextUtils.equals(getPreferenceKey(), preference.getKey()) && com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(((com.android.settingslib.core.AbstractPreferenceController) this).mContext) && !com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().getIsLoadCustomerRefreshRate()) {
            com.oplus.settings.utils.LogUtils.d(TAG, "handlePreferenceTreeClick: start load customer refresh rate list");
            com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().loadData();
            com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().setIsLoadCustomerRefreshRate(true);
        }
        return super.handlePreferenceTreeClick(preference);
    }

    public void onCreate(android.os.Bundle bundle) {
        this.mContentObserverRegisterHelper.attach();
        if (com.oplus.settings.feature.compatwindow.FoldableScreenUtil.isFoldableScreen()) {
            com.oplus.settings.feature.display.ScreenRefreshUtils.reloadSupportRefreshRate(((com.android.settingslib.core.AbstractPreferenceController) this).mContext);
            com.oplus.settings.feature.compatwindow.FoldableScreenMonitor foldableScreenMonitor = new com.oplus.settings.feature.compatwindow.FoldableScreenMonitor(((com.android.settingslib.core.AbstractPreferenceController) this).mContext, new com.oplus.settings.feature.compatwindow.FoldableScreenMonitor.OnFoldableScreenStateChangeListener() {
                @Override
                public final void onStateChanged(int i) {
                    com.oplus.settings.feature.display.ScreenRefreshRateController.this.lambda$onCreate$1(i);
                }
            });
            this.mFoldableScreenMonitor = foldableScreenMonitor;
            foldableScreenMonitor.register();
        }
    }

    public void onDestroy() {
        this.mContentObserverRegisterHelper.detach();
        com.oplus.settings.feature.compatwindow.FoldableScreenMonitor foldableScreenMonitor = this.mFoldableScreenMonitor;
        if (foldableScreenMonitor != null) {
            foldableScreenMonitor.unregister();
        }
    }

    public void updateState(androidx.preference.Preference preference) {
        refreshSummary(this.mRefreshRatePreference);
        if (com.oplus.settings.custom.SettingsCustomUtils.isScreenRefreshRateDisabled(((com.android.settingslib.core.AbstractPreferenceController) this).mContext)) {
            this.mRefreshRatePreference.setVisible(false);
        } else {
            if (this.mRefreshRatePreference.isVisible()) {
                return;
            }
            this.mRefreshRatePreference.setVisible(true);
        }
    }
}

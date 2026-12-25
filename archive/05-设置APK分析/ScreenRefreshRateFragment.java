package com.oplus.settings.feature.display;

public class ScreenRefreshRateFragment extends com.android.settings.SettingsPreferenceFragment implements com.android.settingslib.search.Indexable {
    private static final java.lang.String KEY_FOOTER_PREFERENCE = "refresh_rate_footer_description";
    private static final java.lang.String KEY_REFRESH_CATEGORY = "refresh_rate_animation_category";
    private static final java.lang.String KEY_REFRESH_RATE = "refresh_rate";
    private static final java.lang.String KEY_REFRESH_RATE_AUTO = "refresh_rate_auto";
    private static final java.lang.String KEY_REFRESH_RATE_CATEGORY = "refresh_rate_category";
    private static final java.lang.String KEY_REFRESH_RATE_HIGH = "refresh_rate_high";
    private static final java.lang.String KEY_REFRESH_RATE_SIMPLE = "refresh_rate_simple";
    private static final java.lang.String KEY_SCREEN_REFRESH_HIGH = "screen_refresh_high";
    private static final java.lang.String KEY_SCREEN_REFRESH_HIGH_CATEGORY = "screen_refresh_high_aap";
    private static final java.lang.String KEY_SCREEN_REFRESH_RATE = "key_screen_refresh_rate";
    public static final java.lang.String KEY_SYS_FORCE_60HZ = "sys_force_60Hz";
    public static final com.android.settingslib.search.Indexable.SearchIndexProvider SEARCH_INDEX_DATA_PROVIDER = new com.android.settings.search.BaseSearchIndexProvider() {
        public java.util.List<java.lang.String> getNonIndexableKeys(android.content.Context context) {
            java.util.ArrayList arrayList = new java.util.ArrayList();
            com.oplus.settings.feature.display.ScreenRefreshUtils.reloadSupportRefreshRate(context);
            boolean isCurrentDisplaySupportRefreshRate = com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate();
            if (!com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto() || !isCurrentDisplaySupportRefreshRate) {
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_AUTO);
            }
            if (!isCurrentDisplaySupportRefreshRate) {
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SCREEN_REFRESH_RATE);
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_HIGH);
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_SIMPLE);
            }
            if ((com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(context) && com.oplus.settings.feature.display.ScreenRefreshUtils.getDefaultRefreshMode(context) == com.oplus.settings.feature.display.ScreenRefreshUtils.getMaxScreenRate()) || !com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(context)) {
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SCREEN_REFRESH_HIGH);
            }
            if (com.oplus.settings.custom.SettingsCustomUtils.isScreenRefreshRateDisabled(context)) {
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SCREEN_REFRESH_RATE);
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_AUTO);
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_SIMPLE);
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_HIGH);
                arrayList.add(com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SCREEN_REFRESH_HIGH);
            }
            return arrayList;
        }

        public java.lang.String getParentTitle(android.content.Context context) {
            return com.oplus.settings.utils.TitleFormatUtils.formatTitleString(context, new int[]{2132021024});
        }

        public java.util.List<com.android.settingslib.search.SearchIndexableRaw> getRawDataToIndex(android.content.Context context, boolean z) {
            if (!com.oplus.settings.feature.display.ScreenRefreshUtils.isSupportRefreshRate(context)) {
                return null;
            }
            java.util.ArrayList arrayList = new java.util.ArrayList();
            java.lang.String formatTitleString = com.oplus.settings.utils.TitleFormatUtils.formatTitleString(context, getParentTitle(context), context.getString(2132026972));
            com.android.settingslib.search.SearchIndexableRaw searchIndexableRaw = new com.android.settingslib.search.SearchIndexableRaw(context);
            ((android.provider.SearchIndexableData) searchIndexableRaw).key = com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SCREEN_REFRESH_RATE;
            searchIndexableRaw.title = context.getString(2132026972);
            searchIndexableRaw.keywords = context.getString(2132023049);
            ((android.provider.SearchIndexableData) searchIndexableRaw).iconResId = 2131235021;
            searchIndexableRaw.screenTitle = formatTitleString;
            ((android.provider.SearchIndexableData) searchIndexableRaw).className = com.oplus.settings.feature.display.ScreenRefreshRateFragment.class.getName();
            arrayList.add(searchIndexableRaw);
            if (com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto()) {
                com.android.settingslib.search.SearchIndexableRaw searchIndexableRaw2 = new com.android.settingslib.search.SearchIndexableRaw(context);
                ((android.provider.SearchIndexableData) searchIndexableRaw2).key = com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_AUTO;
                searchIndexableRaw2.title = context.getString(2132026978);
                searchIndexableRaw2.keywords = context.getString(2132023050);
                ((android.provider.SearchIndexableData) searchIndexableRaw2).iconResId = 2131235021;
                searchIndexableRaw2.screenTitle = formatTitleString;
                java.lang.String string = context.getString(2132018632);
                java.lang.String string2 = context.getString(2132018633);
                if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(context)) {
                    searchIndexableRaw2.summaryOff = string2;
                    searchIndexableRaw2.summaryOn = string2;
                } else {
                    searchIndexableRaw2.summaryOff = string;
                    searchIndexableRaw2.summaryOn = string;
                }
                ((android.provider.SearchIndexableData) searchIndexableRaw2).className = com.oplus.settings.feature.display.ScreenRefreshRateFragment.class.getName();
                arrayList.add(searchIndexableRaw2);
            }
            com.android.settingslib.search.SearchIndexableRaw searchIndexableRaw3 = new com.android.settingslib.search.SearchIndexableRaw(context);
            java.lang.String string3 = context.getString(2132027774, context.getResources().getString(2132026976));
            ((android.provider.SearchIndexableData) searchIndexableRaw3).key = com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_SIMPLE;
            searchIndexableRaw3.title = context.getString(2132027776);
            searchIndexableRaw3.keywords = context.getString(2132023076);
            ((android.provider.SearchIndexableData) searchIndexableRaw3).iconResId = 2131235021;
            searchIndexableRaw3.screenTitle = formatTitleString;
            searchIndexableRaw3.summaryOff = string3;
            searchIndexableRaw3.summaryOn = string3;
            ((android.provider.SearchIndexableData) searchIndexableRaw3).className = com.oplus.settings.feature.display.ScreenRefreshRateFragment.class.getName();
            arrayList.add(searchIndexableRaw3);
            com.android.settingslib.search.SearchIndexableRaw searchIndexableRaw4 = new com.android.settingslib.search.SearchIndexableRaw(context);
            java.lang.String string4 = context.getString(2132022354, com.oplus.settings.feature.display.ScreenRefreshUtils.getMaxRefreshRateString(context));
            java.lang.String string5 = context.getString(2132022355, com.oplus.settings.feature.display.ScreenRefreshUtils.getMaxRefreshRateString(context));
            ((android.provider.SearchIndexableData) searchIndexableRaw4).key = com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_REFRESH_RATE_HIGH;
            searchIndexableRaw4.title = context.getString(2132022353);
            searchIndexableRaw4.keywords = context.getString(2132022917);
            ((android.provider.SearchIndexableData) searchIndexableRaw4).iconResId = 2131235021;
            searchIndexableRaw4.screenTitle = formatTitleString;
            if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(context)) {
                searchIndexableRaw4.summaryOff = string5;
                searchIndexableRaw4.summaryOn = string5;
            } else {
                searchIndexableRaw4.summaryOff = string4;
                searchIndexableRaw4.summaryOn = string4;
            }
            ((android.provider.SearchIndexableData) searchIndexableRaw4).className = com.oplus.settings.feature.display.ScreenRefreshRateFragment.class.getName();
            arrayList.add(searchIndexableRaw4);
            return arrayList;
        }

        public java.util.List<android.provider.SearchIndexableResource> getXmlResourcesToIndex(android.content.Context context, boolean z) {
            java.util.ArrayList arrayList = new java.util.ArrayList();
            android.provider.SearchIndexableResource searchIndexableResource = new android.provider.SearchIndexableResource(context);
            searchIndexableResource.xmlResId = 2132214236;
            searchIndexableResource.iconResId = 2131235021;
            arrayList.add(searchIndexableResource);
            return arrayList;
        }

        public boolean isPageSearchEnabled(android.content.Context context) {
            return com.oplus.settings.feature.display.ScreenRefreshUtils.isSupportRefreshRate(context);
        }
    };
    private static final java.lang.String TAG = "ScreenRefreshRateFragment";
    private com.oplus.settings.widget.preference.OplusMarkPreference mAutoRefreshRatePreference;
    private com.oplus.settings.feature.compatwindow.FoldableScreenMonitor mFoldableScreenMonitor;
    private com.oplus.settings.widget.SettingsBottomTipPreference mFootPreference;
    private com.oplus.settings.widget.preference.OplusMarkPreference mHighRefreshRatePreference;
    private androidx.preference.PreferenceScreen mPreferenceScreen;
    private com.oplus.settings.widget.preference.SettingsPreferenceCategory mScreenRefreshAppCategory;
    private com.oplus.settings.widget.preference.SettingClickableIfDisabledJumpPreference mScreenRefreshHighAppPreference;
    private com.oplus.settings.widget.preference.SettingsPreferenceCategory mScreenRefreshRateCategory;
    private com.oplus.settings.feature.display.darkmode.ScreenRefreshRatePreference mScreenRefreshRatePreference;
    private com.oplus.settings.widget.preference.SettingsPreferenceCategory mScreenRefreshRatePreferenceCategory;
    private int mScreenWidthDp;
    private com.oplus.settings.widget.preference.OplusMarkPreference mSimpleRefreshRatePreference;
    private android.app.Activity mContext = null;
    private android.database.ContentObserver mDisableContentObserver = new android.database.ContentObserver(new android.os.Handler()) {
        @Override
        public void onChange(boolean z) {
            int i = android.provider.Settings.Secure.getInt(com.oplus.settings.feature.display.ScreenRefreshRateFragment.this.mContext.getContentResolver(), com.oplus.settings.feature.display.ScreenRefreshRateFragment.KEY_SYS_FORCE_60HZ, 0);
            com.oplus.settings.utils.LogUtils.d(com.oplus.settings.feature.display.ScreenRefreshRateFragment.TAG, "onChange state = " + i);
            com.oplus.settings.feature.display.ScreenRefreshRateFragment.this.disablePreference(i);
            if (i == 1) {
                com.oplus.settings.feature.display.ScreenRefreshRateFragment.this.refreshOtherPref(2);
            } else {
                com.oplus.settings.feature.display.ScreenRefreshRateFragment screenRefreshRateFragment = com.oplus.settings.feature.display.ScreenRefreshRateFragment.this;
                screenRefreshRateFragment.refreshOtherPref(screenRefreshRateFragment.getRateMode());
            }
        }
    };
    private android.database.ContentObserver mRefreshUIContentObserver = new android.database.ContentObserver(new android.os.Handler()) {
        @Override
        public void onChange(boolean z) {
            com.oplus.settings.feature.display.ScreenRefreshRateFragment screenRefreshRateFragment = com.oplus.settings.feature.display.ScreenRefreshRateFragment.this;
            screenRefreshRateFragment.refreshOtherPref(screenRefreshRateFragment.getRateMode());
        }
    };

    public void disablePreference(int i) {
        boolean isScreenRateRefreshAsAuto = com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto();
        com.oplus.settings.utils.LogUtils.d(TAG, "disablePreference state = " + i + " isScreenRateRefreshAsAuto = " + isScreenRateRefreshAsAuto);
        if (i == 1) {
            if (isScreenRateRefreshAsAuto) {
                this.mAutoRefreshRatePreference.setEnabled(false);
            }
            this.mSimpleRefreshRatePreference.setEnabled(false);
            this.mHighRefreshRatePreference.setEnabled(false);
            return;
        }
        if (isScreenRateRefreshAsAuto) {
            this.mAutoRefreshRatePreference.setEnabled(true);
        }
        this.mSimpleRefreshRatePreference.setEnabled(true);
        this.mHighRefreshRatePreference.setEnabled(true);
    }

    private java.lang.String getCategoryTitle(int i) {
        if (com.oplus.settings.utils.SysFeatureUtils.isSupportADFR()) {
            return this.mContext.getString(2132026380);
        }
        if (i != 0) {
            if (i != 1) {
                if (i != 2) {
                    if (i != 3 && i != 4 && i != 7) {
                        return null;
                    }
                }
            }
            return getString(2132028275);
        }
        return getString(2132028257);
    }

    public int getRateMode() {
        int intForUser = android.provider.Settings.Secure.getIntForUser(this.mContext.getContentResolver(), "oplus_customize_screen_refresh_rate", com.oplus.settings.feature.display.ScreenRefreshRateController.getDefaultRefreshMode(), 0);
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.get144hzProperties()) {
            return com.oplus.settings.feature.display.ScreenRefreshRateController.get144hzRateMode(this.mContext, intForUser);
        }
        com.oplus.settings.utils.LogUtils.d(TAG, "getRateMode intMode = " + intForUser);
        return intForUser;
    }

    private void handlePreferenceTreeClick(int i) {
        android.provider.Settings.Secure.putIntForUser(this.mContext.getContentResolver(), "oplus_customize_screen_refresh_rate", i, 0);
        com.oplus.settings.utils.LogUtils.d(TAG, "onPreferenceClick set mode " + i);
        java.util.HashMap hashMap = new java.util.HashMap();
        hashMap.put("screen_rate", java.lang.String.valueOf(i));
        hashMap.put("power_save_mode", java.lang.String.valueOf(com.oplus.settings.utils.DcsTrackerEntry.getPowerSaveMode(this.mContext)));
        com.oplus.settings.utils.DcsTrackerEntry.onCommon(this.mContext.getApplicationContext(), "screen_rate_status", hashMap);
        com.oplus.settings.utils.DcsTrackerEntry.recordFunctionChangeStateAndTime(this.mContext.getApplicationContext(), "oplus_customize_screen_refresh_rate", i, false, false);
        refreshOtherPref(i);
    }

    public void onFoldableScreenStateChange(final int i) {
        com.oplus.settings.utils.ThreadPoolUtils.getUiThreadHandler().postDelayed(new java.lang.Runnable() {
            @Override
            public void run() {
                com.oplus.settings.utils.LogUtils.d(com.oplus.settings.feature.display.ScreenRefreshRateFragment.TAG, "onFoldableScreenStateChange, newState =" + i);
                com.oplus.settings.feature.display.ScreenRefreshUtils.reloadSupportRefreshRate(com.oplus.settings.feature.display.ScreenRefreshRateFragment.this.mContext);
                if (com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate()) {
                    return;
                }
                com.oplus.settings.utils.LogUtils.d(com.oplus.settings.feature.display.ScreenRefreshRateFragment.TAG, "onFoldableScreenStateChange, current display doesn't support refresh rate, finish activity");
                com.oplus.settings.feature.display.ScreenRefreshRateFragment.this.finish();
            }
        }, 200L);
    }

    public void refreshOtherPref(int i) {
        if (!isAdded()) {
            com.oplus.settings.utils.LogUtils.d(TAG, "ScreenRefreshRateFragment is not attached");
            return;
        }
        updateFooter(i);
        if (com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto()) {
            this.mAutoRefreshRatePreference.setChecked(i == 0);
            if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(this.mContext)) {
                this.mAutoRefreshRatePreference.setSummary(this.mContext.getString(2132018633));
            } else {
                this.mAutoRefreshRatePreference.setSummary(this.mContext.getString(2132018632));
            }
        }
        this.mSimpleRefreshRatePreference.setChecked(i == 2);
        this.mHighRefreshRatePreference.setChecked(i == com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode());
        this.mSimpleRefreshRatePreference.setSummary(this.mContext.getString(2132027774, getResources().getString(2132026976)));
        java.lang.String maxRefreshRateString = com.oplus.settings.feature.display.ScreenRefreshUtils.getMaxRefreshRateString(this.mContext);
        if (!android.text.TextUtils.isEmpty(maxRefreshRateString)) {
            if (com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode() == 7) {
                this.mHighRefreshRatePreference.setSummary(this.mContext.getString(2132022356, maxRefreshRateString));
            } else if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(this.mContext)) {
                this.mHighRefreshRatePreference.setSummary(this.mContext.getString(2132022355, maxRefreshRateString));
            } else {
                this.mHighRefreshRatePreference.setSummary(this.mContext.getString(2132022354, maxRefreshRateString));
            }
        }
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(this.mContext)) {
            this.mScreenRefreshAppCategory.setVisible(true);
            this.mScreenRefreshAppCategory.setEnabled(i == com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode());
        }
    }

    private void updateFooter(int i) {
        if (this.mFootPreference == null) {
            return;
        }
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(this.mContext)) {
            this.mFootPreference.setVisible(false);
            return;
        }
        java.lang.String categoryTitle = getCategoryTitle(i);
        if (android.text.TextUtils.isEmpty(categoryTitle)) {
            this.mFootPreference.setVisible(false);
        } else {
            this.mFootPreference.setVisible(true);
            this.mFootPreference.setSummary(categoryTitle);
        }
    }

    public int getMetricsCategory() {
        return 250;
    }

    public void onConfigurationChanged(@androidx.annotation.NonNull @org.jetbrains.annotations.NotNull android.content.res.Configuration configuration) {
        super/*com.oplus.settings.SettingsBaseFragment*/.onConfigurationChanged(configuration);
        com.oplus.settings.feature.display.darkmode.ScreenRefreshRatePreference screenRefreshRatePreference = this.mScreenRefreshRatePreference;
        if (screenRefreshRatePreference != null) {
            screenRefreshRatePreference.updateView();
        }
    }

    public void onCreate(android.os.Bundle bundle) {
        super.onCreate(bundle);
        androidx.fragment.app.FragmentActivity activity = getActivity();
        this.mContext = activity;
        com.oplus.settings.feature.display.ScreenRefreshUtils.reloadSupportRefreshRate(activity);
        if (!com.oplus.settings.feature.display.ScreenRefreshUtils.isCurrentDisplaySupportRefreshRate()) {
            finish();
        }
        this.mScreenWidthDp = this.mContext.getResources().getConfiguration().screenWidthDp;
        com.oplus.settings.utils.SettingsUtils.setTranslucentBars(this.mContext);
        addPreferencesFromResource(2132214236);
        androidx.preference.PreferenceScreen preferenceScreen = getPreferenceScreen();
        this.mPreferenceScreen = preferenceScreen;
        this.mScreenRefreshRatePreferenceCategory = preferenceScreen.findPreference(KEY_REFRESH_CATEGORY);
        this.mScreenRefreshRateCategory = this.mPreferenceScreen.findPreference(KEY_REFRESH_RATE_CATEGORY);
        this.mScreenRefreshRatePreference = (com.oplus.settings.feature.display.darkmode.ScreenRefreshRatePreference) this.mPreferenceScreen.findPreference(KEY_REFRESH_RATE);
        this.mAutoRefreshRatePreference = this.mPreferenceScreen.findPreference(KEY_REFRESH_RATE_AUTO);
        this.mSimpleRefreshRatePreference = this.mPreferenceScreen.findPreference(KEY_REFRESH_RATE_SIMPLE);
        this.mHighRefreshRatePreference = this.mPreferenceScreen.findPreference(KEY_REFRESH_RATE_HIGH);
        this.mFootPreference = this.mPreferenceScreen.findPreference(KEY_FOOTER_PREFERENCE);
        this.mScreenRefreshHighAppPreference = this.mPreferenceScreen.findPreference(KEY_SCREEN_REFRESH_HIGH);
        this.mScreenRefreshAppCategory = this.mPreferenceScreen.findPreference(KEY_SCREEN_REFRESH_HIGH_CATEGORY);
        this.mScreenRefreshHighAppPreference.setDisabledMessage(this.mContext.getString(2132019799));
        if (!com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto()) {
            this.mScreenRefreshRateCategory.removePreference(this.mAutoRefreshRatePreference);
        }
        getContentResolver().registerContentObserver(android.provider.Settings.Secure.getUriFor(KEY_SYS_FORCE_60HZ), false, this.mDisableContentObserver);
        getContentResolver().registerContentObserver(android.provider.Settings.Secure.getUriFor("oplus_customize_screen_refresh_rate"), false, this.mRefreshUIContentObserver);
        if (com.oplus.settings.feature.compatwindow.FoldableScreenUtil.isFoldableScreen()) {
            if (this.mFoldableScreenMonitor == null) {
                this.mFoldableScreenMonitor = new com.oplus.settings.feature.compatwindow.FoldableScreenMonitor(this.mContext, new com.oplus.settings.feature.compatwindow.FoldableScreenMonitor.OnFoldableScreenStateChangeListener() {
                    @Override
                    public final void onStateChanged(int i) {
                        com.oplus.settings.feature.display.ScreenRefreshRateFragment.this.onFoldableScreenStateChange(i);
                    }
                });
            }
            this.mFoldableScreenMonitor.register();
        }
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(this.mContext)) {
            this.mScreenRefreshAppCategory.setEnabled(getRateMode() == com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode());
        } else {
            this.mScreenRefreshAppCategory.setVisible(false);
        }
        if (com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().getIsLoadCustomerRefreshRate()) {
            return;
        }
        com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().loadData();
    }

    public void onDestroy() {
        super.onDestroy();
        if (this.mDisableContentObserver != null) {
            getContentResolver().unregisterContentObserver(this.mDisableContentObserver);
        }
        if (this.mRefreshUIContentObserver != null) {
            getContentResolver().unregisterContentObserver(this.mRefreshUIContentObserver);
        }
        com.oplus.settings.feature.compatwindow.FoldableScreenMonitor foldableScreenMonitor = this.mFoldableScreenMonitor;
        if (foldableScreenMonitor != null) {
            foldableScreenMonitor.unregister();
        }
        java.util.List<com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem> customerRefreshRateListData = com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().getCustomerRefreshRateListData();
        if (customerRefreshRateListData != null) {
            customerRefreshRateListData.clear();
            com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().setIsLoadCustomerRefreshRate(false);
            com.oplus.settings.utils.LogUtils.d(TAG, "onDestroy: clear refresh rate app list");
        }
    }

    public boolean onPreferenceTreeClick(androidx.preference.Preference preference) {
        if (KEY_REFRESH_RATE.equals(preference.getKey())) {
            return true;
        }
        int maxRefreshMode = KEY_REFRESH_RATE_SIMPLE.equals(preference.getKey()) ? 2 : KEY_REFRESH_RATE_HIGH.equals(preference.getKey()) ? com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode() : KEY_REFRESH_RATE_AUTO.equals(preference.getKey()) ? 0 : -1;
        if (maxRefreshMode == -1 || getRateMode() == maxRefreshMode) {
            refreshOtherPref(getRateMode());
        } else {
            handlePreferenceTreeClick(maxRefreshMode);
        }
        if (com.oplus.settings.feature.display.ScreenRefreshUtils.isRefreshChoiceSupport(this.mContext)) {
            if (KEY_SCREEN_REFRESH_HIGH.equals(preference.getKey())) {
                return super/*com.android.settings.core.InstrumentedPreferenceFragment*/.onPreferenceTreeClick(preference);
            }
            this.mScreenRefreshAppCategory.setEnabled(maxRefreshMode == com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode());
        }
        androidx.fragment.app.FragmentActivity activity = getActivity();
        if (activity != null) {
            com.oplus.settings.utils.SettingsDcsRecordUtils.recordClick(activity, activity.getIntent(), preference);
        }
        return true;
    }

    public void onResume() {
        super.onResume();
        refreshOtherPref(getRateMode());
        int i = android.provider.Settings.Secure.getInt(this.mContext.getContentResolver(), KEY_SYS_FORCE_60HZ, 0);
        com.oplus.settings.utils.LogUtils.d(TAG, "onResume state = " + i);
        disablePreference(i);
    }

    public boolean supportFullScreen() {
        return true;
    }
}

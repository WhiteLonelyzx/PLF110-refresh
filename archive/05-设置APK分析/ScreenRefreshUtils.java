package com.oplus.settings.feature.display;

public class ScreenRefreshUtils {
    private static final int QHD_WIDTH_LIMIT = 1440;
    private static final java.lang.String RES_ID_TYPE = "string";
    private static final int SUPPORT_REFRESH_MODE_NUM_MIN = 2;
    private static final int SUPPORT_WINDOW_SIZE_LIST_SIZE = 2;
    public static java.util.ArrayList<java.lang.Integer> sShowRefreshRateList = new java.util.ArrayList<>();
    private static java.util.ArrayList<java.lang.Integer> sCurrentDisplayRefreshRateList = new java.util.ArrayList<>();
    private static java.lang.String TAG = com.oplus.settings.feature.display.ScreenRefreshUtils.class.getSimpleName();
    private static java.util.ArrayList<android.util.Pair<java.lang.Integer, java.lang.Integer>> sWindowSizeList = new java.util.ArrayList<>();
    private static java.lang.reflect.Method sSetMethod = null;
    private static java.lang.reflect.Method sGetMethod = null;
    private static java.lang.reflect.Constructor sSetConstructor = null;
    private static java.lang.reflect.Constructor sGetConstructor = null;

    public static boolean checkMaxRefreshSupport(android.content.Context context) {
        return isNewSinglePulseEMSupported() && isDCCheck(context);
    }

    public static void cleanRefreshRate() {
        sSetMethod = null;
        sGetMethod = null;
        sSetConstructor = null;
        sGetConstructor = null;
    }

    public static boolean get144hzProperties() {
        return com.oplus.settings.utils.CustomizeFeatureUtils.isRLMDevice() && android.os.SystemProperties.getInt("ro.oplus.display.app_screen_mode_filter", 0) == 144;
    }

    public static java.util.HashMap<java.lang.String, java.lang.Integer> getAppDefaultRefreshRateList() {
        java.util.HashMap<java.lang.String, java.lang.Integer> hashMap = new java.util.HashMap<>();
        try {
            java.lang.Class<?> cls = java.lang.Class.forName(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshHighAppNewFragment.OPLUS_DISPLAY_MODE_MANAGER);
            java.lang.reflect.Method declaredMethod = cls.getDeclaredMethod("getAppOverrideRefreshRateList", null);
            java.lang.reflect.Constructor<?> declaredConstructor = cls.getDeclaredConstructor(null);
            declaredConstructor.setAccessible(true);
            java.lang.Object invoke = declaredMethod.invoke(declaredConstructor.newInstance(null), null);
            android.os.Bundle bundle = invoke instanceof android.os.Bundle ? (android.os.Bundle) invoke : null;
            java.util.ArrayList<java.lang.String> stringArrayList = bundle != null ? bundle.getStringArrayList("DefaultRateList") : null;
            if (stringArrayList != null) {
                for (int i = 0; i < stringArrayList.size(); i++) {
                    hashMap.put(stringArrayList.get(i).split(",")[0], java.lang.Integer.valueOf(java.lang.Integer.parseInt(stringArrayList.get(i).substring(stringArrayList.get(i).length() - 1))));
                }
                com.oplus.settings.utils.LogUtils.d(TAG, "getAppDefaultRefreshRateList  resultMap : " + hashMap.toString());
                return hashMap;
            }
        } catch (java.lang.Throwable th) {
            com.oplus.settings.utils.LogUtils.e(TAG, "getAppDefaultRefreshRateList e = " + th.getMessage());
        }
        return hashMap;
    }

    public static java.util.HashMap<java.lang.String, java.lang.Integer> getAppExtremeRefreshRateList() {
        java.util.HashMap<java.lang.String, java.lang.Integer> hashMap = new java.util.HashMap<>();
        try {
            java.lang.Class<?> cls = java.lang.Class.forName(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshHighAppNewFragment.OPLUS_DISPLAY_MODE_MANAGER);
            java.lang.reflect.Method declaredMethod = cls.getDeclaredMethod("getAppOverrideRefreshRateList", null);
            java.lang.reflect.Constructor<?> declaredConstructor = cls.getDeclaredConstructor(null);
            declaredConstructor.setAccessible(true);
            java.lang.Object invoke = declaredMethod.invoke(declaredConstructor.newInstance(null), null);
            android.os.Bundle bundle = invoke instanceof android.os.Bundle ? (android.os.Bundle) invoke : null;
            java.util.ArrayList<java.lang.String> stringArrayList = bundle != null ? bundle.getStringArrayList("ExtremeHighRateList") : null;
            if (stringArrayList != null) {
                for (int i = 0; i < stringArrayList.size(); i++) {
                    com.oplus.settings.utils.LogUtils.d(TAG, "getAppExtremeRefreshRateList" + stringArrayList.get(i));
                    hashMap.put(stringArrayList.get(i).split(",")[0], java.lang.Integer.valueOf(java.lang.Integer.parseInt(stringArrayList.get(i).substring(stringArrayList.get(i).length() - 1))));
                }
                com.oplus.settings.utils.LogUtils.d(TAG, "getAppExtremeRefreshRateList  resultMap : " + hashMap.toString());
                return hashMap;
            }
        } catch (java.lang.Throwable th) {
            com.oplus.settings.utils.LogUtils.e(TAG, "getAppExtremeRefreshRateList e = " + th.getMessage());
        }
        return hashMap;
    }

    public static int getAppOverrideRefreshRate(java.lang.String r6) {
        throw new UnsupportedOperationException("Method not decompiled: com.oplus.settings.feature.display.ScreenRefreshUtils.getAppOverrideRefreshRate(java.lang.String):int");
    }

    public static java.util.HashMap<java.lang.String, java.lang.Integer> getAppOverrideRefreshRateList() {
        java.util.HashMap<java.lang.String, java.lang.Integer> hashMap = new java.util.HashMap<>();
        try {
            java.lang.Class<?> cls = java.lang.Class.forName(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshHighAppNewFragment.OPLUS_DISPLAY_MODE_MANAGER);
            java.lang.reflect.Method declaredMethod = cls.getDeclaredMethod("getAppOverrideRefreshRateList", null);
            java.lang.reflect.Constructor<?> declaredConstructor = cls.getDeclaredConstructor(null);
            declaredConstructor.setAccessible(true);
            java.lang.Object invoke = declaredMethod.invoke(declaredConstructor.newInstance(null), null);
            android.os.Bundle bundle = invoke instanceof android.os.Bundle ? (android.os.Bundle) invoke : null;
            java.util.ArrayList<java.lang.String> stringArrayList = bundle != null ? bundle.getStringArrayList("RefreshRateList") : null;
            if (stringArrayList != null) {
                for (int i = 0; i < stringArrayList.size(); i++) {
                    hashMap.put(stringArrayList.get(i).split(",")[0], java.lang.Integer.valueOf(java.lang.Integer.parseInt(stringArrayList.get(i).substring(stringArrayList.get(i).length() - 1))));
                }
                com.oplus.settings.utils.LogUtils.d(TAG, "getAppOverrideRefreshRateList  resultMap : " + hashMap.toString());
                return hashMap;
            }
        } catch (java.lang.Throwable th) {
            com.oplus.settings.utils.LogUtils.e(TAG, "getAppOverrideRefreshRateList e = " + th.getMessage());
        }
        return hashMap;
    }

    public static int getDefaultRefreshMode(android.content.Context context) {
        int intForUser = isRefreshChoiceSupport(context) ? android.provider.Settings.Secure.getIntForUser(context.getContentResolver(), "oplus_customize_screen_refresh_rate", com.oplus.settings.feature.display.ScreenRefreshRateController.getDefaultRefreshMode(), 0) : -1;
        com.oplus.settings.utils.LogUtils.d(TAG, "getDefaultRefreshMode : " + intForUser);
        return intForUser;
    }

    private static java.util.ArrayList<java.lang.Integer> getDisableSupportSaveTndex() {
        return new java.util.ArrayList<>();
    }

    public static float getDisplayMaxRefreshRate(android.content.Context context) {
        android.view.Display display = ((android.hardware.display.DisplayManager) context.getSystemService(com.oplus.dmp.sdk.index.IndexProtocol.CONFIG_DISPLAY)).getDisplay(0);
        android.view.Display.Mode[] supportedModes = display == null ? null : display.getSupportedModes();
        com.oplus.settings.utils.LogUtils.d(TAG, "isSupportRefreshRate: supportedModes: " + java.util.Arrays.toString(supportedModes));
        float f = 0.0f;
        if (supportedModes != null) {
            for (android.view.Display.Mode mode : supportedModes) {
                float refreshRate = mode.getRefreshRate();
                if (refreshRate > f) {
                    f = refreshRate;
                }
            }
        }
        return f;
    }

    public static java.lang.String getMaxRefreshRateString(android.content.Context context) {
        int maxRefreshMode = com.oplus.settings.feature.display.ScreenRefreshRateController.getMaxRefreshMode();
        if (maxRefreshMode == 1) {
            return context.getResources().getString(2132026977);
        }
        if (maxRefreshMode == 7) {
            return context.getResources().getString(2132026975);
        }
        if (maxRefreshMode == 3) {
            return context.getResources().getString(2132026973);
        }
        if (maxRefreshMode != 4) {
            return null;
        }
        return context.getResources().getString(2132026974);
    }

    public static int getMaxScreenRate() {
        if (sShowRefreshRateList.isEmpty()) {
            return 0;
        }
        return sShowRefreshRateList.get(r0.size() - 1).intValue();
    }

    public static int getMinNumberSupportScreenRefresh() {
        return com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto() ? 3 : 2;
    }

    public static java.lang.String getResolutionSizeSummary(android.content.Context context, int i) {
        java.util.List<android.util.Pair<java.lang.Integer, java.lang.Integer>> wmSizeResolutions = com.oplus.settings.utils.FeatureUtils.isWmSizeResolutionSupport() ? getWmSizeResolutions() : getSupportWindowSizeMap(context);
        com.oplus.settings.utils.LogUtils.d(TAG, "getResolutionSummary: windowSizeList: " + wmSizeResolutions, true);
        if (wmSizeResolutions == null || wmSizeResolutions.size() != 2) {
            return "";
        }
        java.text.NumberFormat numberFormat = java.text.NumberFormat.getInstance(com.oplus.settings.utils.LocaleUtils.getCurrentLocale());
        numberFormat.setGroupingUsed(false);
        return numberFormat.format(wmSizeResolutions.get(i).first) + " × " + numberFormat.format(wmSizeResolutions.get(i).second);
    }

    public static java.lang.String getResolutionSummary(android.content.Context context, int i) {
        java.lang.String resolutionSizeSummary = getResolutionSizeSummary(context, i);
        com.oplus.settings.utils.LogUtils.d(TAG, "getResolutionSummary: summary: " + resolutionSizeSummary, true);
        if (android.text.TextUtils.isEmpty(resolutionSizeSummary)) {
            return "";
        }
        return context.getString(i == 0 ? 2132027481 : 2132027484, resolutionSizeSummary);
    }

    public static boolean getSupportNinetyScreenRate() {
        boolean contains = sShowRefreshRateList.contains(1);
        com.oplus.settings.utils.LogUtils.d(TAG, "getSupportNinetyScreenRate " + contains + " sShowRefreshRateList " + sShowRefreshRateList.toString());
        return contains;
    }

    private static java.util.List<android.util.Pair<java.lang.Integer, java.lang.Integer>> getSupportWindowSizeMap(android.content.Context context) {
        android.view.Display.Mode[] supportedModes;
        if (sWindowSizeList.size() == 0 && (supportedModes = getSupportedModes(context)) != null) {
            java.util.HashMap hashMap = new java.util.HashMap();
            for (android.view.Display.Mode mode : supportedModes) {
                hashMap.put(java.lang.Integer.valueOf(mode.getPhysicalHeight()), java.lang.Integer.valueOf(mode.getPhysicalWidth()));
            }
            hashMap.entrySet().stream().sorted(java.util.Map.Entry.comparingByKey()).forEachOrdered(new java.util.function.Consumer() {
                @Override
                public final void accept(java.lang.Object obj) {
                    com.oplus.settings.feature.display.ScreenRefreshUtils.lambda$getSupportWindowSizeMap$0((java.util.Map.Entry) obj);
                }
            });
            com.oplus.settings.utils.LogUtils.d(TAG, "getSupportWindowSizeMap: windowSizeList: " + java.util.Arrays.toString(sWindowSizeList.toArray()));
            return sWindowSizeList;
        }
        return sWindowSizeList;
    }

    private static android.view.Display.Mode[] getSupportedModes(android.content.Context context) {
        android.view.Display display = ((android.hardware.display.DisplayManager) context.getSystemService(com.oplus.dmp.sdk.index.IndexProtocol.CONFIG_DISPLAY)).getDisplay(0);
        android.view.Display.Mode[] supportedModes = display == null ? null : display.getSupportedModes();
        com.oplus.settings.utils.LogUtils.d(TAG, "getSupportedModes: supportedModes: " + java.util.Arrays.toString(supportedModes));
        return supportedModes;
    }

    private static java.util.List<android.util.Pair<java.lang.Integer, java.lang.Integer>> getWmSizeResolutions() {
        java.lang.String str = android.os.SystemProperties.get("ro.oplus.resolution.low", "");
        java.lang.String str2 = android.os.SystemProperties.get("ro.oplus.resolution.high", "");
        if (!android.text.TextUtils.isEmpty(str) && !android.text.TextUtils.isEmpty(str2) && sWindowSizeList.size() == 0) {
            java.lang.String[] split = str.split(",");
            java.lang.String[] split2 = str2.split(",");
            if (split.length == 2 && split2.length == 2) {
                if (com.oplus.settings.utils.SettingsUtils.isNumber(split[0]) && com.oplus.settings.utils.SettingsUtils.isNumber(split[1])) {
                    sWindowSizeList.add(android.util.Pair.create(java.lang.Integer.valueOf(split[1]), java.lang.Integer.valueOf(split[0])));
                }
                if (com.oplus.settings.utils.SettingsUtils.isNumber(split2[0]) && com.oplus.settings.utils.SettingsUtils.isNumber(split2[1])) {
                    sWindowSizeList.add(android.util.Pair.create(java.lang.Integer.valueOf(split2[1]), java.lang.Integer.valueOf(split2[0])));
                }
            }
        }
        return sWindowSizeList;
    }

    public static boolean isCurrentDisplaySupportRefreshRate() {
        boolean z = sCurrentDisplayRefreshRateList.size() >= getMinNumberSupportScreenRefresh();
        com.oplus.settings.utils.LogUtils.d(TAG, "isCurrentDisplaySupportRefreshRate, result: " + z);
        return z;
    }

    public static boolean isDCCheck(android.content.Context context) {
        return 1 == android.provider.Settings.Secure.getIntForUser(context.getContentResolver(), com.oplus.settings.feature.othersettings.development.OplusSinglePulseEMDevelopController.SINGLE_PULSE_EM_SETTINGS, 0, -2);
    }

    public static boolean isFhdHightResolution(android.content.Context context) {
        java.util.List<android.util.Pair<java.lang.Integer, java.lang.Integer>> wmSizeResolutions = com.oplus.settings.utils.FeatureUtils.isWmSizeResolutionSupport() ? getWmSizeResolutions() : getSupportWindowSizeMap(context);
        com.oplus.settings.utils.LogUtils.d(TAG, "isFhdHightResolution: windowSizeList: " + wmSizeResolutions);
        if (wmSizeResolutions == null || wmSizeResolutions.size() != 2) {
            return false;
        }
        int intValue = ((java.lang.Integer) wmSizeResolutions.get(1).second).intValue();
        com.oplus.settings.utils.LogUtils.d(TAG, "isFhdHightResolution: highResolutionWidth: " + intValue);
        return intValue < QHD_WIDTH_LIMIT;
    }

    public static boolean isNewSinglePulseEMSupported() {
        return com.oplus.settings.utils.SettingsUtils.isSinglePulseEMSupported() && com.oplus.settings.utils.FeatureUtils.isSinglePulseRefreshrateSupport();
    }

    public static boolean isRefreshChoiceSupport(android.content.Context context) {
        boolean z;
        boolean z2 = false;
        if (!isSupportRefreshRate(context)) {
            return false;
        }
        com.oplus.settings.utils.LogUtils.d("isRLMDevice() " + com.oplus.settings.utils.CustomizeFeatureUtils.isRLMDevice());
        if (com.oplus.settings.utils.CustomizeFeatureUtils.isRLMDevice()) {
            z = com.oplus.settings.utils.SysFeatureUtils.isScreenHighRefreshChoiceSupport();
        } else {
            if (3 <= getMaxScreenRate() && !com.oplus.settings.utils.SysFeatureUtils.isDisableScreenHighRefreshChoiceSupport()) {
                z2 = true;
            }
            z = z2;
        }
        com.oplus.settings.utils.LogUtils.d(TAG, "isRefreshChoiceSupport: support:" + z);
        return z;
    }

    public static boolean isSupportRefreshRate(android.content.Context context) {
        boolean isSupportDynamicFpsMode = com.oplus.settings.utils.SysFeatureUtils.isSupportDynamicFpsMode();
        java.lang.String str = TAG;
        java.lang.StringBuilder sb = new java.lang.StringBuilder();
        sb.append("isSupportRefreshRate: isNotSupportDynamicFpsMode: ");
        sb.append(!isSupportDynamicFpsMode);
        sb.append(" sShowRefreshRateList = ");
        sb.append(sShowRefreshRateList);
        com.oplus.settings.utils.LogUtils.d(str, sb.toString());
        if (!isSupportDynamicFpsMode) {
            return false;
        }
        if (sShowRefreshRateList.isEmpty()) {
            android.view.Display[] displays = ((android.hardware.display.DisplayManager) context.getSystemService(com.oplus.dmp.sdk.index.IndexProtocol.CONFIG_DISPLAY)).getDisplays();
            int length = displays.length;
            for (int i = 0; i < length; i++) {
                android.view.Display display = displays[i];
                android.view.Display.Mode[] supportedModes = display == null ? null : display.getSupportedModes();
                com.oplus.settings.utils.LogUtils.d(TAG, "isSupportRefreshRate: supportedModes: " + java.util.Arrays.toString(supportedModes));
                java.util.ArrayList<java.lang.Integer> loadRefreshRate = loadRefreshRate(context, supportedModes);
                if (loadRefreshRate != null) {
                    sShowRefreshRateList = loadRefreshRate;
                    if (display.getDisplayId() == context.getDisplayId()) {
                        sCurrentDisplayRefreshRateList = loadRefreshRate;
                    }
                }
            }
            if (!sCurrentDisplayRefreshRateList.isEmpty()) {
                sShowRefreshRateList = sCurrentDisplayRefreshRateList;
            }
        }
        boolean z = sShowRefreshRateList.size() >= getMinNumberSupportScreenRefresh();
        com.oplus.settings.utils.LogUtils.d(TAG, "isSupportRefreshRate, sShowRefreshRateList: " + sShowRefreshRateList + " result = " + z);
        return z;
    }

    public static void lambda$getSupportWindowSizeMap$0(java.util.Map.Entry entry) {
        com.oplus.settings.utils.LogUtils.d(TAG, "getSupportWindowSizeMap: key: " + entry.getKey() + ", value: " + entry.getValue(), true);
        sWindowSizeList.add(android.util.Pair.create((java.lang.Integer) entry.getKey(), (java.lang.Integer) entry.getValue()));
    }

    public static java.util.ArrayList<java.lang.Integer> loadRefreshRate(android.content.Context context, android.view.Display.Mode[] modeArr) {
        if (modeArr == null) {
            return null;
        }
        int length = modeArr.length;
        if (com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto()) {
            length++;
        }
        if (length < getMinNumberSupportScreenRefresh()) {
            return null;
        }
        com.oplus.settings.utils.LogUtils.d(TAG, "loadRefreshRate: supportedModes size: " + modeArr.length);
        java.util.ArrayList arrayList = new java.util.ArrayList();
        if (com.oplus.settings.utils.SysFeatureUtils.isScreenRateRefreshAsAuto()) {
            arrayList.add(50);
        }
        for (android.view.Display.Mode mode : modeArr) {
            arrayList.add(java.lang.Integer.valueOf((int) mode.getRefreshRate()));
        }
        java.util.HashSet hashSet = new java.util.HashSet();
        hashSet.addAll(arrayList);
        arrayList.clear();
        arrayList.addAll(hashSet);
        com.oplus.settings.utils.LogUtils.d(TAG, "getAvailableRefreshRate refresh rate supported list: " + arrayList, true);
        if (arrayList.size() < getMinNumberSupportScreenRefresh()) {
            com.oplus.settings.utils.LogUtils.d(TAG, "refresh rate supported  size less than two", true);
            return null;
        }
        java.util.Collections.sort(arrayList);
        java.util.ArrayList<java.lang.Integer> refreshToSaveModeTndex = refreshToSaveModeTndex(arrayList);
        if (refreshToSaveModeTndex.size() < getMinNumberSupportScreenRefresh()) {
            com.oplus.settings.utils.LogUtils.d(TAG, "effective refresh rate supported  size less than two", true);
            return null;
        }
        java.util.ArrayList<java.lang.Integer> arrayList2 = new java.util.ArrayList<>();
        arrayList2.addAll(refreshToSaveModeTndex);
        java.util.ArrayList<java.lang.Integer> disableSupportSaveTndex = getDisableSupportSaveTndex();
        com.oplus.settings.utils.LogUtils.d(TAG, "getAvailableRefreshRate disableSupportSaveTndex: " + disableSupportSaveTndex, true);
        if (disableSupportSaveTndex != null && disableSupportSaveTndex.size() != 0) {
            java.util.Iterator<java.lang.Integer> it = disableSupportSaveTndex.iterator();
            while (it.hasNext()) {
                java.lang.Integer next = it.next();
                if (arrayList2.contains(next)) {
                    arrayList2.remove(next);
                }
            }
            if (arrayList2.size() < getMinNumberSupportScreenRefresh()) {
                return null;
            }
        }
        return arrayList2;
    }

    private static java.util.ArrayList<java.lang.Integer> refreshToSaveModeTndex(java.util.List<java.lang.Integer> list) {
        java.util.ArrayList<java.lang.Integer> arrayList = new java.util.ArrayList<>();
        if (list != null && list.size() != 0) {
            java.util.Iterator<java.lang.Integer> it = list.iterator();
            while (it.hasNext()) {
                int saveModeIndex = com.oplus.settings.feature.display.zoom.ScreenRefreshEnum.getSaveModeIndex(it.next().intValue());
                if (saveModeIndex != -1) {
                    arrayList.add(java.lang.Integer.valueOf(saveModeIndex));
                }
            }
        }
        return arrayList;
    }

    public static void reloadSupportRefreshRate(android.content.Context context) {
        sShowRefreshRateList.clear();
        sCurrentDisplayRefreshRateList.clear();
        isSupportRefreshRate(context);
    }

    public static void removeAllCustomizeRefreshRate() {
        try {
            java.lang.Class<?> cls = java.lang.Class.forName(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshHighAppNewFragment.OPLUS_DISPLAY_MODE_MANAGER);
            java.lang.reflect.Method declaredMethod = cls.getDeclaredMethod("removeAllCustomizeRefreshRate", null);
            java.lang.reflect.Constructor<?> declaredConstructor = cls.getDeclaredConstructor(null);
            declaredConstructor.setAccessible(true);
            java.lang.Object invoke = declaredMethod.invoke(declaredConstructor.newInstance(null), null);
            com.oplus.settings.utils.LogUtils.d(TAG, "removeAllCustomizeRefreshRate callBackInt " + invoke);
        } catch (java.lang.Throwable th) {
            com.oplus.settings.utils.LogUtils.e(TAG, "removeAllCustomizeRefreshRate e = " + th.getMessage());
        }
    }

    public static void setAppOverrideExtremeRefreshRate(java.lang.String str, int i) {
        try {
            if (sSetMethod != null) {
                if (sSetConstructor == null) {
                }
                java.lang.Object invoke = sSetMethod.invoke(sSetConstructor.newInstance(null), str, 3, java.lang.Integer.valueOf(i));
                java.lang.Object invoke2 = sSetMethod.invoke(sSetConstructor.newInstance(null), str, 0, java.lang.Integer.valueOf(i));
                com.oplus.settings.utils.LogUtils.d(TAG, "setAppOverrideExtremeRefreshRate callBackInt " + invoke + "callBackBooleanSmart " + invoke2 + "packageName : " + str + " refreshKey: " + i);
            }
            java.lang.Class<?> cls = java.lang.Class.forName(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshHighAppNewFragment.OPLUS_DISPLAY_MODE_MANAGER);
            java.lang.Class cls2 = java.lang.Integer.TYPE;
            sSetMethod = cls.getDeclaredMethod("setAppOverrideRefreshRate", java.lang.String.class, cls2, cls2);
            java.lang.reflect.Constructor<?> declaredConstructor = cls.getDeclaredConstructor(null);
            sSetConstructor = declaredConstructor;
            declaredConstructor.setAccessible(true);
            java.lang.Object invoke3 = sSetMethod.invoke(sSetConstructor.newInstance(null), str, 3, java.lang.Integer.valueOf(i));
            java.lang.Object invoke22 = sSetMethod.invoke(sSetConstructor.newInstance(null), str, 0, java.lang.Integer.valueOf(i));
            com.oplus.settings.utils.LogUtils.d(TAG, "setAppOverrideExtremeRefreshRate callBackInt " + invoke3 + "callBackBooleanSmart " + invoke22 + "packageName : " + str + " refreshKey: " + i);
        } catch (java.lang.Throwable th) {
            com.oplus.settings.utils.LogUtils.e(TAG, "setAppOverrideExtremeRefreshRate e = " + th.getMessage());
        }
    }

    public static void setAppOverrideRefreshRate(java.lang.String str, int i) {
        try {
            if (sSetMethod != null) {
                if (sSetConstructor == null) {
                }
                java.lang.Object invoke = sSetMethod.invoke(sSetConstructor.newInstance(null), str, 3, java.lang.Integer.valueOf(i));
                com.oplus.settings.utils.LogUtils.d(TAG, "setAppOverrideRefreshRate callBackInt " + invoke + "packageName : " + str + " refreshKey: " + i);
            }
            java.lang.Class<?> cls = java.lang.Class.forName(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshHighAppNewFragment.OPLUS_DISPLAY_MODE_MANAGER);
            java.lang.Class cls2 = java.lang.Integer.TYPE;
            sSetMethod = cls.getDeclaredMethod("setAppOverrideRefreshRate", java.lang.String.class, cls2, cls2);
            java.lang.reflect.Constructor<?> declaredConstructor = cls.getDeclaredConstructor(null);
            sSetConstructor = declaredConstructor;
            declaredConstructor.setAccessible(true);
            java.lang.Object invoke2 = sSetMethod.invoke(sSetConstructor.newInstance(null), str, 3, java.lang.Integer.valueOf(i));
            com.oplus.settings.utils.LogUtils.d(TAG, "setAppOverrideRefreshRate callBackInt " + invoke2 + "packageName : " + str + " refreshKey: " + i);
        } catch (java.lang.Throwable th) {
            com.oplus.settings.utils.LogUtils.e(TAG, "setAppOverrideRefreshRate e = " + th.getMessage());
        }
    }

    public static void setDCCheckOff(android.content.Context context) {
        if (checkMaxRefreshSupport(context)) {
            android.provider.Settings.Secure.putIntForUser(context.getContentResolver(), com.oplus.settings.feature.othersettings.development.OplusSinglePulseEMDevelopController.SINGLE_PULSE_EM_SETTINGS, 0, -2);
        }
    }
}

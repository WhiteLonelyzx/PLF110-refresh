package com.oplus.settings.feature.display.refreshhigh;

public class ScreenRefreshRateAppPreLoad {
    private static final java.lang.String CAMERA_PACKAGE_NAME = "com.oplus.camera";
    private static final int DRAWABLE_LENGTH = 36;
    private static final java.lang.String TAG = "CustomerRefreshRateApp";
    private static volatile com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad sInstance;
    private static java.util.List<com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem> sRefreshHighApplications = new java.util.ArrayList();
    private com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.ScreenRefreshRatePreLoadCallback mScreenRefreshRatePreLoadCallback;
    private boolean mHasRegister = false;
    private final com.android.internal.content.PackageMonitor mRefreshRatePackageMonitor = new com.android.internal.content.PackageMonitor(this) {
        private void update() {
            com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.getInstance().loadData();
        }

        public void onPackageAdded(java.lang.String str, int i) {
            update();
        }

        public void onPackageRemoved(java.lang.String str, int i) {
            update();
        }
    };
    private volatile boolean mIsLoadRefreshRateListData = false;
    private final android.content.Context mContext = com.oplus.settings.SettingsApplicationEx.getApplication();

    public interface ScreenRefreshRatePreLoadCallback {
        void onRefreshRatePreLoadComplete(java.util.List<com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem> list);
    }

    private ScreenRefreshRateAppPreLoad() {
    }

    public static com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad getInstance() {
        if (sInstance == null) {
            synchronized (com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.class) {
                try {
                    if (sInstance == null) {
                        sInstance = new com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad();
                    }
                } finally {
                }
            }
        }
        return sInstance;
    }

    private java.util.List<java.lang.String> getLauncherIntentList(android.content.pm.PackageManager packageManager, int i) {
        com.oplus.settings.utils.LogUtils.d(TAG, "getLauncherIntentList: begin");
        android.content.Intent intent = new android.content.Intent("android.intent.action.MAIN", (android.net.Uri) null);
        intent.addCategory("android.intent.category.LAUNCHER");
        final java.util.ArrayList arrayList = new java.util.ArrayList();
        packageManager.queryIntentActivitiesAsUser(intent, 786944, i).stream().forEach(new java.util.function.Consumer() {
            @Override
            public final void accept(java.lang.Object obj) {
                com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.lambda$getLauncherIntentList$1(arrayList, (android.content.pm.ResolveInfo) obj);
            }
        });
        com.oplus.settings.utils.LogUtils.d(TAG, "getLauncherIntentList: end");
        return arrayList;
    }

    private boolean isCurrentUser(int i, int i2) {
        return i == android.os.UserHandle.getUserId(i2);
    }

    public static void lambda$getLauncherIntentList$1(java.util.List list, android.content.pm.ResolveInfo resolveInfo) {
        list.add(resolveInfo.activityInfo.packageName);
    }

    public void lambda$loadData$0(java.util.List list) {
        sRefreshHighApplications = list;
        com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.ScreenRefreshRatePreLoadCallback screenRefreshRatePreLoadCallback = this.mScreenRefreshRatePreLoadCallback;
        if (screenRefreshRatePreLoadCallback != null) {
            screenRefreshRatePreLoadCallback.onRefreshRatePreLoadComplete(list);
        }
    }

    public java.util.List<com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem> backCustomerAppList() {
        com.oplus.settings.utils.LogUtils.d(TAG, "backCustomerAppList: begin");
        int currentUser = android.app.ActivityManager.getCurrentUser();
        android.content.pm.PackageManager packageManager = this.mContext.getPackageManager();
        java.util.List<android.content.pm.PackageInfo> installedPackages = packageManager.getInstalledPackages(currentUser);
        java.util.ArrayList arrayList = new java.util.ArrayList();
        java.util.Map accessControlAppsInfo = com.oplus.app.OPlusAccessControlManager.getInstance().getAccessControlAppsInfo("type_hide", com.oplus.app.OPlusAccessControlManager.USER_CURRENT);
        java.util.Map<java.lang.Integer, java.util.Map<java.lang.String, java.lang.Integer>> hideMultiApps = com.oplus.settings.feature.appmanager.AppManagerUtils.getHideMultiApps();
        java.util.List<java.lang.String> launcherIntentList = getLauncherIntentList(packageManager, currentUser);
        int dimensionPixelSize = this.mContext.getResources().getDimensionPixelSize(2131169095);
        for (android.content.pm.PackageInfo packageInfo : installedPackages) {
            if (!android.text.TextUtils.isEmpty(packageInfo.packageName) && !android.text.TextUtils.equals("com.oplus.camera", packageInfo.packageName) && isCurrentUser(currentUser, packageInfo.applicationInfo.uid) && !com.oplus.settings.feature.appmanager.AppManagerUtils.isHideApp(packageInfo.applicationInfo, accessControlAppsInfo, hideMultiApps)) {
                boolean contains = launcherIntentList.contains(packageInfo.packageName);
                android.content.pm.ApplicationInfo applicationInfo = packageInfo.applicationInfo;
                if ((applicationInfo.flags & 1) == 0 || contains) {
                    java.lang.String charSequence = applicationInfo.loadLabel(packageManager).toString();
                    if (!android.text.TextUtils.isEmpty(charSequence)) {
                        com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem refreshHighApplicationItem = new com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem();
                        refreshHighApplicationItem.setPackageName(packageInfo.packageName);
                        refreshHighApplicationItem.setUid(packageInfo.applicationInfo.uid);
                        android.graphics.drawable.Drawable loadIcon = packageInfo.applicationInfo.loadIcon(packageManager);
                        loadIcon.setBounds(0, 0, 36, 36);
                        refreshHighApplicationItem.setIcon(com.oplus.settings.utils.IconUtils.zoomDrawable(this.mContext, loadIcon, dimensionPixelSize, dimensionPixelSize));
                        refreshHighApplicationItem.setAppName(charSequence);
                        arrayList.add(refreshHighApplicationItem);
                    }
                }
            }
        }
        java.util.Collections.sort(arrayList, com.oplus.settings.feature.comparator.AppNameComparator.COMPLEX_COMPARATOR);
        com.oplus.settings.utils.LogUtils.d(TAG, "backCustomerAppList: end");
        return arrayList;
    }

    public java.util.List<com.oplus.settings.feature.display.refreshhigh.RefreshHighApplicationItem> getCustomerRefreshRateListData() {
        return sRefreshHighApplications;
    }

    public boolean getIsLoadCustomerRefreshRate() {
        return this.mIsLoadRefreshRateListData;
    }

    public void loadData() {
        com.oplus.settings.utils.ThreadPoolUtils.fetchAsync(new java.util.function.Supplier() {
            @Override
            public final java.lang.Object get() {
                return com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.this.backCustomerAppList();
            }
        }, new java.util.function.Consumer() {
            @Override
            public final void accept(java.lang.Object obj) {
                com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.this.lambda$loadData$0((java.util.List) obj);
            }
        });
    }

    public void register() {
        if (this.mHasRegister) {
            return;
        }
        this.mHasRegister = true;
        com.android.internal.content.PackageMonitor packageMonitor = this.mRefreshRatePackageMonitor;
        android.content.Context context = this.mContext;
        packageMonitor.register(context, context.getMainLooper(), false);
    }

    public void setCallback(com.oplus.settings.feature.display.refreshhigh.ScreenRefreshRateAppPreLoad.ScreenRefreshRatePreLoadCallback screenRefreshRatePreLoadCallback) {
        this.mScreenRefreshRatePreLoadCallback = screenRefreshRatePreLoadCallback;
    }

    public void setIsLoadCustomerRefreshRate(boolean z) {
        this.mIsLoadRefreshRateListData = z;
    }

    public void unregister() {
        if (this.mHasRegister) {
            this.mHasRegister = false;
            this.mRefreshRatePackageMonitor.unregister();
        }
    }
}

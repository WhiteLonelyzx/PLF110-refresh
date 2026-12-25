package com.plf110.refresh;

import android.content.ContentResolver;
import android.content.Context;
import android.os.Bundle;
import android.provider.Settings;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

/** 设置页刷新率四档（60/90/120/144）—— 由 LSPosed 注入 com.android.settings */
public class Hook implements IXposedHookLoadPackage {

    static final String TAG = "PLF110Rate";
    static final String SECURE_KEY = "oplus_customize_screen_refresh_rate";
    static final String CATEGORY_KEY = "refresh_rate_category";
    static final String FRAG_CLASS =
            "com.oplus.settings.feature.display.ScreenRefreshRateFragment";

    static final int[] VALUE = { 2, 1, 3, 4 };
    static final String[] TITLE = { "60 Hz", "90 Hz", "120 Hz", "144 Hz" };
    static final String[] DESC = {
            "省电 · 固定 60Hz",
            "均衡 · 固定 90Hz",
            "原生高刷 · 固定 120Hz",
            "超频 · 固定 144Hz（已验证稳定）"
    };

    static Hook sInstance;
    Object[] mRows;

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lpparam) throws Throwable {
        if (!"com.android.settings".equals(lpparam.packageName)) {
            return;
        }
        sInstance = this;
        ClassLoader cl = lpparam.classLoader;
        XposedBridge.log(TAG + ": loaded");
        XposedHelpers.findAndHookMethod(FRAG_CLASS, cl, "onCreate", Bundle.class, new OnCreateHook());
        XposedHelpers.findAndHookMethod(FRAG_CLASS, cl, "onPreferenceTreeClick",
                XposedHelpers.findClass("androidx.preference.Preference", cl), new ClickHook());
        XposedHelpers.findAndHookMethod(FRAG_CLASS, cl, "refreshOtherPref", Integer.TYPE, new RefreshHook());
    }

    static void writeMode(Context ctx, int value) {
        ContentResolver cr = ctx.getContentResolver();
        try {
            Settings.Secure.putInt(cr, SECURE_KEY, value);
            return;
        } catch (Throwable ignored) {
        }
        try {
            Class<?> sc = Class.forName("android.provider.Settings$Secure");
            Method m = sc.getMethod("putIntForUser", ContentResolver.class, String.class,
                    Integer.TYPE, Integer.TYPE);
            m.invoke(null, cr, SECURE_KEY, Integer.valueOf(value), Integer.valueOf(0));
        } catch (Throwable t) {
            XposedBridge.log(TAG + " writeMode failed: " + t);
        }
    }

    static int readMode(Context ctx) {
        ContentResolver cr = ctx.getContentResolver();
        try {
            return Settings.Secure.getInt(cr, SECURE_KEY, 0);
        } catch (Throwable ignored) {
        }
        try {
            Class<?> sc = Class.forName("android.provider.Settings$Secure");
            Method m = sc.getMethod("getIntForUser", ContentResolver.class, String.class,
                    Integer.TYPE, Integer.TYPE);
            Object r = m.invoke(null, cr, SECURE_KEY, Integer.valueOf(0), Integer.valueOf(0));
            return r instanceof Integer ? ((Integer) r).intValue() : -1;
        } catch (Throwable t) {
            return -1;
        }
    }

    int indexOf(Object pref) {
        if (pref == null || mRows == null) {
            return -1;
        }
        for (int i = 0; i < mRows.length; i++) {
            if (mRows[i] != null && mRows[i] == pref) {
                return i;
            }
        }
        return -1;
    }

    void rebuild(Object fragment) {
        Object screen = XposedHelpers.callMethod(fragment, "getPreferenceScreen");
        if (screen == null) {
            return;
        }
        Object category = XposedHelpers.callMethod(screen, "findPreference", CATEGORY_KEY);
        if (category == null) {
            category = screen;
        }
        Context ctx = (Context) XposedHelpers.callMethod(fragment, "getContext");
        if (ctx == null) {
            return;
        }
        Object simple = XposedHelpers.callMethod(category, "findPreference", "refresh_rate_simple");
        Object auto = XposedHelpers.callMethod(category, "findPreference", "refresh_rate_auto");
        Object high = XposedHelpers.callMethod(category, "findPreference", "refresh_rate_high");
        Object template = high != null ? high : (simple != null ? simple : auto);
        if (template == null) {
            XposedBridge.log(TAG + ": rows not found");
            return;
        }
        Object[] rows = new Object[4];
        rows[0] = simple != null ? simple : cloneRow(template, ctx);
        rows[1] = auto != null ? auto : cloneRow(template, ctx);
        rows[2] = high != null ? high : cloneRow(template, ctx);
        rows[3] = cloneRow(template, ctx);
        if (rows[3] != null) {
            try {
                XposedHelpers.callMethod(rows[3], "setKey", "plf_rate_144");
            } catch (Throwable ignored) {
            }
            try {
                XposedHelpers.callMethod(category, "addPreference", rows[3]);
            } catch (Throwable t) {
                XposedBridge.log(TAG + " addPreference failed: " + t);
            }
        }
        mRows = rows;
        for (int i = 0; i < rows.length; i++) {
            if (rows[i] == null) {
                continue;
            }
            try {
                XposedHelpers.callMethod(rows[i], "setTitle", TITLE[i]);
                XposedHelpers.callMethod(rows[i], "setOrder", Integer.valueOf(10 + i));
                XposedHelpers.callMethod(rows[i], "setSelectable", Boolean.TRUE);
            } catch (Throwable t) {
                XposedBridge.log(TAG + " style failed: " + t);
            }
        }
        markChecked(readMode(ctx));
        XposedBridge.log(TAG + ": 4 options ready");
    }

    Object cloneRow(Object template, Context ctx) {
        Class<?> cls = template.getClass();
        try {
            Constructor<?> c = cls.getConstructor(Context.class);
            c.setAccessible(true);
            return c.newInstance(ctx);
        } catch (Throwable ignored) {
        }
        try {
            Constructor<?> c = cls.getConstructor(Context.class, android.util.AttributeSet.class);
            c.setAccessible(true);
            return c.newInstance(ctx, null);
        } catch (Throwable ignored) {
        }
        try {
            Class<?> base = Class.forName("androidx.preference.Preference", true, cls.getClassLoader());
            return base.getConstructor(Context.class).newInstance(ctx);
        } catch (Throwable t) {
            XposedBridge.log(TAG + " cloneRow failed: " + t);
            return null;
        }
    }

    void markChecked(int mode) {
        if (mRows == null) {
            return;
        }
        for (int i = 0; i < mRows.length; i++) {
            Object row = mRows[i];
            if (row == null) {
                continue;
            }
            boolean on = (mode == VALUE[i]);
            try {
                XposedHelpers.callMethod(row, "setChecked", Boolean.valueOf(on));
            } catch (Throwable ignored) {
            }
            try {
                XposedHelpers.callMethod(row, "setSummary", on ? ("\u2713 当前使用 · " + DESC[i]) : DESC[i]);
            } catch (Throwable ignored) {
            }
        }
    }

    /** onCreate 之后：把三行替换成四行 */
    static class OnCreateHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) throws Throwable {
            try {
                Hook h = sInstance;
                if (h != null) {
                    h.rebuild(param.thisObject);
                }
            } catch (Throwable t) {
                XposedBridge.log(TAG + " rebuild failed: " + t);
            }
        }
    }

    /** 点击我们这四行：写入对应档位并拦截原逻辑 */
    static class ClickHook extends XC_MethodHook {
        @Override
        protected void beforeHookedMethod(MethodHookParam param) throws Throwable {
            Hook h = sInstance;
            if (h == null || param.args == null || param.args.length == 0) {
                return;
            }
            int idx = h.indexOf(param.args[0]);
            if (idx < 0) {
                return;
            }
            try {
                Context ctx = (Context) XposedHelpers.callMethod(param.args[0], "getContext");
                writeMode(ctx, VALUE[idx]);
                XposedBridge.log(TAG + ": set index " + VALUE[idx]);
            } catch (Throwable t) {
                XposedBridge.log(TAG + " click write failed: " + t);
            }
            h.markChecked(VALUE[idx]);
            param.setResult(Boolean.TRUE);
        }
    }

    /** 页面刷新时同步勾选状态 */
    static class RefreshHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) throws Throwable {
            Hook h = sInstance;
            if (h == null || param.args == null || param.args.length == 0) {
                return;
            }
            Object a = param.args[0];
            int mode = a instanceof Integer ? ((Integer) a).intValue() : -1;
            h.markChecked(mode);
        }
    }
}

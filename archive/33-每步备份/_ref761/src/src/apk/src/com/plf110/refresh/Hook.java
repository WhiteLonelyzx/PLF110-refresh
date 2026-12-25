package com.plf110.refresh;

import android.app.AlertDialog;
import android.content.ContentResolver;
import android.content.Context;
import android.content.DialogInterface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.widget.Toast;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

/**
 * PLF110 设置页刷新率扩展（v1.6）
 *
 * 依据（反编译本机 Settings.apk：com.oplus.settings.feature.display.zoom.ScreenRefreshEnum）：
 *   refresh_rate_auto  -> 存值 0（智能切换）
 *   refresh_rate_90Hz  -> 存值 1      refresh_rate_60Hz  -> 存值 2
 *   refresh_rate_120Hz -> 存值 3      refresh_rate_144Hz -> 存值 4
 *   refresh_rate_165Hz -> 存值 7（厂商原生 165 档）
 * 而 ScreenRefreshRateFragment.onPreferenceTreeClick()：
 *   refresh_rate_simple -> 2（60）  refresh_rate_auto -> 0（智能）  refresh_rate_high -> getMaxRefreshMode()
 * => 厂商那三行本来就是「智能切换 / 标准(60) / 高刷新率(120，开了 144 属性后会被框架自己升级成 144)」，
 *    v1.2~v1.5 把它们改名成「60/90/120」是错位的（点"90"其实是智能、点"120"其实是高刷新率）。
 *    这一版不再碰厂商那三行，只加我们自己的五行：90 / 120 / 144 / 150 / 165。
 */
public class Hook implements IXposedHookLoadPackage {

    static final String TAG = "PLF110Rate";
    static final String SECURE_KEY = "oplus_customize_screen_refresh_rate";
    static final String KEY_HIGH = "plf110_high_rate";
    static final String KEY_TRIAL = "plf110_high_trial_until";
    static final String KEY_TRUSTED = "plf110_high_trusted";
    static final String KEY_APPLIED = "plf110_high_applied";
    static final String KEY_STATE = "plf110_high_state";
    static final String CATEGORY_KEY = "refresh_rate_category";
    static final String FRAG_CLASS =
            "com.oplus.settings.feature.display.ScreenRefreshRateFragment";
    static final String TEMPLATE_KEY = "refresh_rate_high";

    /** 我们自己加的行：90 / 120 / 150 / 165（144 交给厂商那行"高刷新率"，避免两行都打勾） */
    static final String[] ROWKEY = { "plf_rate_90", "plf_rate_120", "plf_rate_150", "plf_rate_165" };
    static final int[] VALUE = { 1, 3, 4, 4 };
    static final int[] HIGH = { 144, 144, 150, 165 };
    static final String[] TITLE = { "90 Hz", "120 Hz", "150 Hz", "165 Hz" };
    static final String[] DESC = {
            "均衡 · 固定 90Hz",
            "原生高刷 · 固定 120Hz",
            "面板超频 · 首次切换有 1 分钟测试，不确认自动回退",
            "面板超频 · 只有体质好的屏能稳（首次有 1 分钟测试）"
    };
    /** 厂商自带的三行：我们也接管点击与命名，统一成「多少赫兹」格式，避免两行同时打勾 */
    static final String[] VKEY = { "refresh_rate_auto", "refresh_rate_simple", "refresh_rate_high" };
    static final int[] VVALUE = { 0, 2, 4 };
    static final String[] VTITLE = { "智能切换（自动）", "60 Hz", "144 Hz" };
    static final String[] VDESC = {
            "自动选择合适的屏幕刷新率",
            "标准刷新率 · 固定 60Hz",
            "超频 · 固定 144Hz（厂商高刷新率项，已验证稳定）"
    };
    /** 用户选的档位意图（0/1/2/3/4），用来纠正厂商"看到 120 就改写成 144"的行为 */
    static final String KEY_INTENT = "plf110_tier_intent";
    /** 显示顺序：智能切换在最上面，其余按数字从小到大 —— 60/90/120/144/150/165 */
    static final int[] VORDER = { 10, 11, 14 };
    static final int[] ORDER = { 12, 13, 15, 16 };
    static final int TEST_SECONDS = 60;

    static Hook sInstance;
    Object mFragment;
    Context mContext;
    Object[] mRows;
    long mLastFix;
    AlertDialog mDialog;
    Handler mHandler;
    Runnable mTick;
    int mLeft;
    int[] mPrev;

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lpparam) throws Throwable {
        if (!"com.android.settings".equals(lpparam.packageName)) {
            return;
        }
        sInstance = this;
        ClassLoader cl = lpparam.classLoader;
        XposedBridge.log(TAG + ": loaded (v1.6, own rows only)");
        XposedHelpers.findAndHookMethod(FRAG_CLASS, cl, "onCreate", Bundle.class, new OnCreateHook());
        XposedHelpers.findAndHookMethod(FRAG_CLASS, cl, "onPreferenceTreeClick",
                XposedHelpers.findClass("androidx.preference.Preference", cl), new ClickHook());
        XposedHelpers.findAndHookMethod(FRAG_CLASS, cl, "refreshOtherPref", Integer.TYPE, new RefreshHook());
    }

    /* ---------------- Settings.Secure 读写 ---------------- */

    static int readInt(Context ctx, String key, int def) {
        if (ctx == null) {
            return def;
        }
        ContentResolver cr = ctx.getContentResolver();
        try {
            return Settings.Secure.getInt(cr, key, def);
        } catch (Throwable ignored) {
        }
        try {
            Class<?> sc = Class.forName("android.provider.Settings$Secure");
            Method m = sc.getMethod("getIntForUser", ContentResolver.class, String.class,
                    Integer.TYPE, Integer.TYPE);
            Object r = m.invoke(null, cr, key, Integer.valueOf(def), Integer.valueOf(0));
            return r instanceof Integer ? ((Integer) r).intValue() : def;
        } catch (Throwable t) {
            return def;
        }
    }

    static void writeInt(Context ctx, String key, int value) {
        if (ctx == null) {
            return;
        }
        ContentResolver cr = ctx.getContentResolver();
        try {
            Settings.Secure.putInt(cr, key, value);
            return;
        } catch (Throwable ignored) {
        }
        try {
            Class<?> sc = Class.forName("android.provider.Settings$Secure");
            Method m = sc.getMethod("putIntForUser", ContentResolver.class, String.class,
                    Integer.TYPE, Integer.TYPE);
            m.invoke(null, cr, key, Integer.valueOf(value), Integer.valueOf(0));
        } catch (Throwable t) {
            XposedBridge.log(TAG + " writeInt failed: " + key + " " + t);
        }
    }

    static String readStr(Context ctx, String key, String def) {
        if (ctx == null) {
            return def;
        }
        ContentResolver cr = ctx.getContentResolver();
        try {
            String v = Settings.Secure.getString(cr, key);
            return v == null ? def : v;
        } catch (Throwable ignored) {
        }
        try {
            Class<?> sc = Class.forName("android.provider.Settings$Secure");
            Method m = sc.getMethod("getStringForUser", ContentResolver.class, String.class, Integer.TYPE);
            Object r = m.invoke(null, cr, key, Integer.valueOf(0));
            return r instanceof String ? (String) r : def;
        } catch (Throwable t) {
            return def;
        }
    }

    static void writeStr(Context ctx, String key, String value) {
        if (ctx == null) {
            return;
        }
        ContentResolver cr = ctx.getContentResolver();
        try {
            Settings.Secure.putString(cr, key, value);
            return;
        } catch (Throwable ignored) {
        }
        try {
            Class<?> sc = Class.forName("android.provider.Settings$Secure");
            Method m = sc.getMethod("putStringForUser", ContentResolver.class, String.class,
                    String.class, Integer.TYPE);
            m.invoke(null, cr, key, value, Integer.valueOf(0));
        } catch (Throwable t) {
            XposedBridge.log(TAG + " writeStr failed: " + key + " " + t);
        }
    }

    static void toast(Context ctx, String msg) {
        try {
            Toast.makeText(ctx, msg, Toast.LENGTH_SHORT).show();
        } catch (Throwable ignored) {
        }
    }

    /* ---------------- trusted ---------------- */

    static boolean trusted(Context ctx, int tier) {
        String csv = readStr(ctx, KEY_TRUSTED, "");
        for (String part : csv.split(",")) {
            if (part.trim().equals(String.valueOf(tier))) {
                return true;
            }
        }
        return false;
    }

    static void addTrusted(Context ctx, int tier) {
        String csv = readStr(ctx, KEY_TRUSTED, "");
        String needle = String.valueOf(tier);
        for (String part : csv.split(",")) {
            if (part.trim().equals(needle)) {
                return;
            }
        }
        writeStr(ctx, KEY_TRUSTED, csv.length() == 0 ? needle : (csv + "," + needle));
    }

    /** 应用某档：写框架档位 + 面板超频目标；trialSec > 0 时带自动回退 */
    static void applyTier(Context ctx, int tier, int trialSec) {
        long until = 0;
        if (trialSec > 0) {
            until = System.currentTimeMillis() / 1000L + trialSec;
        }
        // 7.5.11（审计 A3）：原来的循环条件写错（tier==144 时会取到 90/120 行的值）。
        // applyTier 只会被 150/165 调用，框架档位固定写 4（极高）；90/120/144 走 ClickHook 的普通档位分支。
        int value = 4;
        writeInt(ctx, KEY_HIGH, tier);
        writeInt(ctx, KEY_TRIAL, (int) until);
        writeInt(ctx, SECURE_KEY, value);
    }

    /* ---------------- 列表 ---------------- */

    int indexOfKey(Object pref) {
        if (pref == null) {
            return -1;
        }
        try {
            Object k = XposedHelpers.callMethod(pref, "getKey");
            if (k instanceof String) {
                for (int i = 0; i < ROWKEY.length; i++) {
                    if (ROWKEY[i].equals(k)) {
                        return i;
                    }
                }
            }
        } catch (Throwable ignored) {
        }
        return -1;
    }

    int indexOfVendor(Object pref) {
        if (pref == null) {
            return -1;
        }
        try {
            Object k = XposedHelpers.callMethod(pref, "getKey");
            if (k instanceof String) {
                for (int i = 0; i < VKEY.length; i++) {
                    if (VKEY[i].equals(k)) {
                        return i;
                    }
                }
            }
        } catch (Throwable ignored) {
        }
        return -1;
    }

    Object findPref(Object screen, String key) {
        if (screen == null) {
            return null;
        }
        try {
            return XposedHelpers.callMethod(screen, "findPreference", key);
        } catch (Throwable t) {
            return null;
        }
    }

    void style(Object row, boolean on, String desc, String suffix) {
        if (row == null) {
            return;
        }
        try {
            XposedHelpers.callMethod(row, "setChecked", Boolean.valueOf(on));
        } catch (Throwable ignored) {
        }
        try {
            XposedHelpers.callMethod(row, "setSummary",
                    on ? ("\u2713 当前使用 · " + desc + suffix) : (desc + suffix));
        } catch (Throwable ignored) {
        }
    }

    Object screenOf() {
        if (mFragment == null) {
            return null;
        }
        try {
            return XposedHelpers.callMethod(mFragment, "getPreferenceScreen");
        } catch (Throwable t) {
            return null;
        }
    }

    void rebuild(Object fragment) {
        Object screen = null;
        try {
            screen = XposedHelpers.callMethod(fragment, "getPreferenceScreen");
        } catch (Throwable ignored) {
        }
        if (screen == null) {
            return;
        }
        Context ctx = null;
        try {
            ctx = (Context) XposedHelpers.callMethod(fragment, "getContext");
        } catch (Throwable ignored) {
        }
        if (ctx == null) {
            return;
        }
        mFragment = fragment;
        mContext = ctx;
        Object category = null;
        try {
            category = XposedHelpers.callMethod(screen, "findPreference", CATEGORY_KEY);
        } catch (Throwable ignored) {
        }
        if (category == null) {
            category = screen;
        }
        Object template = null;
        try {
            template = XposedHelpers.callMethod(screen, "findPreference", TEMPLATE_KEY);
        } catch (Throwable ignored) {
        }
        if (template == null) {
            for (String k : new String[] { "refresh_rate_simple", "refresh_rate_auto" }) {
                try {
                    template = XposedHelpers.callMethod(screen, "findPreference", k);
                } catch (Throwable ignored) {
                }
                if (template != null) {
                    break;
                }
            }
        }
        if (template == null) {
            XposedBridge.log(TAG + ": 找不到模板行，放弃");
            return;
        }
        Object[] rows = new Object[ROWKEY.length];
        for (int i = 0; i < ROWKEY.length; i++) {
            Object row = null;
            try {
                row = XposedHelpers.callMethod(screen, "findPreference", ROWKEY[i]);
            } catch (Throwable ignored) {
            }
            boolean fresh = false;
            if (row == null) {
                row = cloneRow(template, ctx);
                fresh = true;
            }
            rows[i] = row;
            if (row == null) {
                continue;
            }
            try {
                XposedHelpers.callMethod(row, "setKey", ROWKEY[i]);
                XposedHelpers.callMethod(row, "setTitle", TITLE[i]);
                XposedHelpers.callMethod(row, "setSelectable", Boolean.TRUE);
                // 7.5.11（审计 C3）：别把我们的 key 持久化进 Settings 的 SharedPreferences
                XposedHelpers.callMethod(row, "setPersistent", Boolean.FALSE);
            } catch (Throwable t) {
                XposedBridge.log(TAG + " style " + ROWKEY[i] + " failed: " + t);
            }
            try {
                XposedHelpers.callMethod(row, "setOrder", Integer.valueOf(ORDER[i]));
            } catch (Throwable ignored) {
            }
            if (fresh) {
                try {
                    XposedHelpers.callMethod(category, "addPreference", row);
                } catch (Throwable t) {
                    XposedBridge.log(TAG + " addPreference " + ROWKEY[i] + " failed: " + t);
                }
            }
        }
        mRows = rows;
        markChecked(ctx);
        XposedBridge.log(TAG + ": own rows ready");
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

    Object[] currentRows() {
        Object screen = screenOf();
        if (screen == null) {
            return mRows;
        }
        Object[] rows = new Object[ROWKEY.length];
        for (int i = 0; i < ROWKEY.length; i++) {
            Object r = null;
            try {
                r = XposedHelpers.callMethod(screen, "findPreference", ROWKEY[i]);
            } catch (Throwable ignored) {
            }
            rows[i] = r != null ? r : (mRows != null && i < mRows.length ? mRows[i] : null);
        }
        return rows;
    }

    void markChecked(Context ctx) {
        if (ctx == null) {
            return;
        }
        Object screen = screenOf();
        int secure = readInt(ctx, SECURE_KEY, 0);
        int high = readInt(ctx, KEY_HIGH, 144);
        int applied = readInt(ctx, KEY_APPLIED, 0);
        String state = readStr(ctx, KEY_STATE, "");
        // 厂商三行：统一命名 + 按我们的规则打勾（144 只在这一行上）
        for (int i = 0; i < VKEY.length; i++) {
            Object row = findPref(screen, VKEY[i]);
            // 7.5.11（审计 A2）：这里原来兜底用 mRows[i]，但 mRows 存的是我们自己的行、i 是厂商行的下标，
            // 取不到时会把我们的行套上厂商文案 —— 直接跳过，不做错误兜底。
            if (row == null) {
                continue;
            }
            try {
                XposedHelpers.callMethod(row, "setTitle", VTITLE[i]);
                XposedHelpers.callMethod(row, "setOrder", Integer.valueOf(VORDER[i]));
            } catch (Throwable ignored) {
            }
            boolean on;
            if (VVALUE[i] == 0) {
                on = (secure == 0);
            } else if (VVALUE[i] == 4) {
                on = (secure == 4) && (high != 150) && (high != 165);
            } else {
                on = (secure == VVALUE[i]) && (high != 150) && (high != 165);
            }
            style(row, on, VDESC[i], "");
        }
        // 我们自己的四行
        Object[] rows = currentRows();
        if (rows == null) {
            return;
        }
        for (int i = 0; i < rows.length; i++) {
            Object row = rows[i];
            if (row == null) {
                continue;
            }
            boolean on;
            if (HIGH[i] == 144) {
                on = (secure == VALUE[i]) && (high != 150) && (high != 165);
            } else {
                on = (secure == 4) && (high == HIGH[i]);
            }
            String suffix = "";
            if (HIGH[i] != 144) {
                suffix = trusted(ctx, HIGH[i]) ? " · 已确认" : " · 未测试";
                if (high == HIGH[i]) {
                    if (applied == HIGH[i]) {
                        suffix += " · 已生效";
                    } else if (applied == 144 && "fail".equals(state)) {
                        suffix += " · 没切上去（已回退 144）";
                    } else {
                        suffix += " · 切换中…";
                    }
                }
            }
            try {
                XposedHelpers.callMethod(row, "setTitle", TITLE[i]);
                XposedHelpers.callMethod(row, "setOrder", Integer.valueOf(ORDER[i]));
            } catch (Throwable ignored) {
            }
            style(row, on, DESC[i], suffix);
        }
    }

    /* ---------------- 提示框 ---------------- */

    String testMessage(int left) {
        return "已切到超频档，正在测试。\n\n"
                + "· 画面正常（不花屏 / 不闪 / 不黑，触控和指纹都正常）-> 点【确认保留】，"
                + "以后切这档就不用再测，开机也会自动应用；\n"
                + "· 画面有问题 -> 点【立即回退】，或者什么都别做，倒计时结束会自动回到 144Hz。\n\n"
                + "剩余 " + left + " 秒";
    }

    String keepMessage(int tier) {
        return "已切到 " + tier + "Hz（这个档位之前确认过，不用再测试）。\n\n"
                + "· 看着正常就点【确认保留】关掉这个提示；\n"
                + "· 画面异常点【立即回退】马上回到 144Hz。";
    }

    void showDialog(Context ctx, int tier, int seconds) {
        stopTick();
        try {
            AlertDialog.Builder b = null;
            for (String name : new String[] {
                    "Theme_DeviceDefault_Dialog_Alert", "Theme_Material_Dialog_Alert",
                    "Theme_DeviceDefault_Light_Dialog_Alert", "Theme_Material_Light_Dialog_Alert",
                    "Theme_DeviceDefault_Dialog" }) {
                try {
                    Class<?> rs = Class.forName("android.R$style");
                    int id = rs.getField(name).getInt(null);
                    b = new AlertDialog.Builder(ctx, id);
                    break;
                } catch (Throwable ignored) {
                }
            }
            if (b == null) {
                b = new AlertDialog.Builder(ctx);
            }
            b.setTitle(seconds > 0 ? (tier + "Hz 超频测试") : (tier + "Hz 面板超频"));
            b.setMessage(seconds > 0 ? testMessage(seconds) : keepMessage(tier));
            // 7.5.11（审计 C2）：首次测试不能随手关掉（必须做选择）；已确认档位允许点外面关掉
            b.setCancelable(seconds == 0);
            b.setPositiveButton("确认保留", new ConfirmClick(this, ctx, tier));
            b.setNegativeButton("立即回退", new RevertClick(this, ctx));
            mDialog = b.create();
            mDialog.show();
        } catch (Throwable t) {
            XposedBridge.log(TAG + " dialog failed: " + t);
            if (seconds > 0) {
                revert(ctx);
            } else {
                toast(ctx, tier + "Hz 已切换（提示框没弹出，画面异常就点回 144Hz）");
            }
            return;
        }
        if (seconds > 0) {
            mLeft = seconds;
            if (mHandler == null) {
                mHandler = new Handler(Looper.getMainLooper());
            }
            mTick = new Tick(this, ctx);
            mHandler.postDelayed(mTick, 1000);
        }
    }

    void startTest(Context ctx, int tier) {
        applyTier(ctx, tier, TEST_SECONDS + 30);
        showDialog(ctx, tier, TEST_SECONDS);
    }

    void scheduleRecheck() {
        try {
            if (mHandler == null) {
                mHandler = new Handler(Looper.getMainLooper());
            }
            mHandler.postDelayed(new RecheckRun(this), 2500);
        } catch (Throwable ignored) {
        }
    }

    void stopTick() {
        mLeft = 0;
        if (mHandler != null && mTick != null) {
            try {
                mHandler.removeCallbacks(mTick);
            } catch (Throwable ignored) {
            }
        }
        if (mDialog != null) {
            try {
                mDialog.dismiss();
            } catch (Throwable ignored) {
            }
            mDialog = null;
        }
    }

    void revert(Context ctx) {
        stopTick();
        if (mPrev != null) {
            writeInt(ctx, SECURE_KEY, mPrev[0]);
            writeInt(ctx, KEY_HIGH, (mPrev[1] == 150 || mPrev[1] == 165) ? mPrev[1] : 144);
            writeInt(ctx, KEY_TRIAL, 0);
        } else {
            writeInt(ctx, SECURE_KEY, 4);
            writeInt(ctx, KEY_HIGH, 144);
            writeInt(ctx, KEY_TRIAL, 0);
        }
        toast(ctx, "已回退（超频档已取消）");
        markChecked(ctx);
    }

    /* ---------------- 具名内部类（d8 解析不了方法内匿名类） ---------------- */

    static class ConfirmClick implements DialogInterface.OnClickListener {
        final Hook hook;
        final Context ctx;
        final int tier;

        ConfirmClick(Hook h, Context c, int t) {
            hook = h;
            ctx = c;
            tier = t;
        }

        @Override
        public void onClick(DialogInterface d, int which) {
            addTrusted(ctx, tier);
            writeInt(ctx, KEY_TRIAL, 0);
            toast(ctx, tier + "Hz 已确认保留");
            hook.markChecked(ctx);
            hook.stopTick();
        }
    }

    static class RevertClick implements DialogInterface.OnClickListener {
        final Hook hook;
        final Context ctx;

        RevertClick(Hook h, Context c) {
            hook = h;
            ctx = c;
        }

        @Override
        public void onClick(DialogInterface d, int which) {
            hook.revert(ctx);
        }
    }

    static class Tick implements Runnable {
        final Hook hook;
        final Context ctx;

        Tick(Hook h, Context c) {
            hook = h;
            ctx = c;
        }

        @Override
        public void run() {
            hook.mLeft--;
            if (hook.mLeft <= 0) {
                hook.revert(ctx);
                return;
            }
            if (hook.mDialog != null && hook.mDialog.isShowing()) {
                try {
                    hook.mDialog.setMessage(hook.testMessage(hook.mLeft));
                } catch (Throwable ignored) {
                }
            }
            if (hook.mHandler != null) {
                hook.mHandler.postDelayed(this, 1000);
            }
        }
    }

    static class RecheckRun implements Runnable {
        final Hook hook;

        RecheckRun(Hook h) {
            hook = h;
        }

        @Override
        public void run() {
            try {
                if (hook.mContext != null) {
                    hook.markChecked(hook.mContext);
                }
            } catch (Throwable ignored) {
            }
        }
    }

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

    static class ClickHook extends XC_MethodHook {
        @Override
        protected void beforeHookedMethod(MethodHookParam param) throws Throwable {
            Hook h = sInstance;
            if (h == null || param.args == null || param.args.length == 0) {
                return;
            }
            int vidx = h.indexOfVendor(param.args[0]);
            if (vidx >= 0) {
                // 厂商自带的三行：我们接管，写它们真正的值（0/2/4），并按我们的规则打勾，
                // 免得厂商那套"看到 120 就改写成 144"和我们的行互相冲突、两行同时打勾
                try {
                    Context ctx = (Context) XposedHelpers.callMethod(param.args[0], "getContext");
                    writeInt(ctx, SECURE_KEY, VVALUE[vidx]);
                    writeInt(ctx, KEY_HIGH, 144);
                    writeInt(ctx, KEY_TRIAL, 0);
                    writeInt(ctx, KEY_INTENT, VVALUE[vidx]);
                    h.stopTick();
                    h.markChecked(ctx);
                    toast(ctx, VTITLE[vidx] + " 已切换");
                    XposedBridge.log(TAG + ": click vendor " + VKEY[vidx] + " value " + VVALUE[vidx]);
                } catch (Throwable t) {
                    XposedBridge.log(TAG + " vendor click failed: " + t);
                }
                param.setResult(Boolean.TRUE);
                return;
            }
            int idx = h.indexOfKey(param.args[0]);
            if (idx < 0) {
                return;   // 别的行：交给系统原逻辑
            }
            try {
                Context ctx = (Context) XposedHelpers.callMethod(param.args[0], "getContext");
                int tier = HIGH[idx];
                int curHigh = readInt(ctx, KEY_HIGH, 144);
                boolean inTest = (h.mDialog != null) && (h.mLeft > 0);
                // 7.5.11（审计 A4）：只有"这次点击确实会改变档位"时才记回退快照。
                // 已确认档位连点两次时 curHigh 已经等于 tier，再记就会把【立即回退】的目标变成这个超频档。
                if (!inTest && curHigh != tier) {
                    h.mPrev = new int[] {
                            readInt(ctx, SECURE_KEY, 0),
                            readInt(ctx, KEY_HIGH, 144),
                            readInt(ctx, KEY_TRIAL, 0)
                    };
                }
                if (tier <= 144) {
                    writeStr(ctx, KEY_STATE, "");
                    writeInt(ctx, SECURE_KEY, VALUE[idx]);
                    writeInt(ctx, KEY_HIGH, 144);
                    writeInt(ctx, KEY_TRIAL, 0);
                    writeInt(ctx, KEY_INTENT, VALUE[idx]);
                    h.stopTick();
                    h.markChecked(ctx);
                    toast(ctx, TITLE[idx] + " 已切换");
                } else if (trusted(ctx, tier)) {
                    writeStr(ctx, KEY_STATE, "pending");
                    applyTier(ctx, tier, 0);
                    h.markChecked(ctx);
                    h.showDialog(ctx, tier, 0);
                    h.scheduleRecheck();
                } else {
                    writeStr(ctx, KEY_STATE, "pending");
                    h.startTest(ctx, tier);
                }
                XposedBridge.log(TAG + ": click " + ROWKEY[idx] + " tier " + tier);
            } catch (Throwable t) {
                XposedBridge.log(TAG + " click failed: " + t);
            }
            param.setResult(Boolean.TRUE);
        }
    }

    static class RefreshHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) throws Throwable {
            Hook h = sInstance;
            if (h == null) {
                return;
            }
            try {
                Object ctx = XposedHelpers.callMethod(param.thisObject, "getContext");
                if (ctx instanceof Context) {
                    Context c = (Context) ctx;
                    h.mContext = c;
                    // 厂商的 get144hzRateMode() 会在"打开 144 属性"时把用户选的 120 改写成 144；
                    // 如果用户明确选了 120，这里纠正回来（只纠正这一个情况）
                    int intent = readInt(c, KEY_INTENT, -1);
                    if (intent == 3 && readInt(c, SECURE_KEY, 0) == 4) {
                        // 7.5.11（审计 C1）：节流，最多 10 秒纠正一次，避免和厂商来回写
                        long now = System.currentTimeMillis();
                        if (now - h.mLastFix > 10000L) {
                            h.mLastFix = now;
                            writeInt(c, SECURE_KEY, 3);
                            XposedBridge.log(TAG + ": 120 被厂商改写成 144，已改回 3");
                        }
                    }
                    h.markChecked(c);
                }
            } catch (Throwable ignored) {
            }
        }
    }
}

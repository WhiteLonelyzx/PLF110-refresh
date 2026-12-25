// SPDX-License-Identifier: GPL-2.0-only
/*
 * PLF110_144_Mode.c — OnePlus Ace 5 Racing Edition (PLF110 / project 24825)
 * runtime screen-overclock module: adds a 144Hz mode.
 *
 * Target:
 *   SoC     : MediaTek Dimensity 9400e (MT6989)
 *   Kernel  : 6.1.134-android14-11-o-gdc14497d02db (PLF110_16.0.3.500 CN01)
 *   Panels  : aa600,p,3,a0025,vdo,panel (CSOT) / aa600,p,7,a0025,vdo,panel (Tianma)
 *   Display : mediatek_v2 VDO, 1080x2392, DSC single port, 4-lane DSI
 *   Stock   : 30/60/90/120 Hz (change_fps_by_vfp_send_cmd, DDIC FCON reg 0x2F)
 *
 * Design notes (all ABI facts verified against the firmware's own .ko files and
 * the compiled kernel image; see tools/ for the extraction programs):
 *
 *  - The kernel lays module sections out with a mask-based algorithm
 *    (kernel/module/main.c:layout_sections), so absolute data-symbol offsets
 *    cannot be derived from the ELF file.  This module therefore never
 *    references panel *data* symbols: every struct mtk_panel_params pointer is
 *    captured at runtime from the kernel's own mtk_panel_ext.params.
 *
 *  - The panel *functions* we hook all live in one ELF section with
 *    lcm_get_modes, whose runtime address is panel->funcs->get_modes.  Their
 *    addresses are anchor + section-relative delta (layout independent).
 *    mtk_panel_ext_param_set is cross-checked against ext->funcs+0x40, an
 *    offset taken from mediatek-drm.ko's own call site (KCFI typeid 0x3cf3199f).
 *
 *  - Sticky link: every params table's dynamic_mipi_params is patched to
 *    switch_en=1, pll_clk=697, data_rate=1394 with a per-refresh dyn.vfp so
 *    30/60/90/120 Hz keep their exact refresh on the boosted link (the kernel's
 *    calc_vdo_timing consumes dyn.vfp while mipi_hopping_sta is set).  The GCE
 *    PLL switch is performed by mtk_dsi_clk_change(dsi, 1), which is reached
 *    through the kernel's own io_cmd table (MIPI_HOPPING=0x3c) -- never by
 *    calling that address directly, see the KCFI note below.  The data rate
 *    then never changes again on mode switches.
 *
 *  - KCFI (CONFIG_CFI_CLANG): our compiler/flags hash typeids exactly like the
 *    device build (verified: our io_cmd call sites expect 0xfa2253b1, which is
 *    the typeid mediatek-drm.ko puts in front of every mtk_*_io_cmd).  But an
 *    indirect call to a *static* helper that is only ever called directly has
 *    no typeid prefix at all -- mtk_dsi_clk_change is one of those (the 4 bytes
 *    before it are the previous function's `bl`).  Calling it directly made the
 *    check read 0x94000000, take brk #0x8228 -> cfi_handler -> die -> mrdump,
 *    i.e. a reboot ~90s into boot (fixed 09-23).  Hence: only call through
 *    table entries, and re-verify the expected typeid before every call.
 *
 *  - 144Hz reuses the 120Hz DDIC profile (get_mode_enum is forced to
 *    FHD_SDC120 and ext->params is pointed at a private copy of the 120Hz table
 *    with dyn.vfp=72), matching the reference implementation's "nearest
 *    verified DDIC profile" approach.
 *
 *  - The 144Hz mode object is appended to connector->modes inside fill_modes
 *    (kretprobe on drm_panel_get_modes, before drm_mode_prune_invalid) and is
 *    only published (worker rebuilds avail_modes/prop caps, then hotplug) once
 *    the CRTC avail_modes array covers the extra entry, so userspace can never
 *    select a mode index the kernel has no timing for.
 *
 *  - AOD: panel_doze_enable/disable kretprobes return every captured params
 *    table to the stock 1162 Mbps/lane link (preserving dyn.vfp) while dozing.
 *
 * Loading: insmod AFTER boot (display modules come from vendor_boot first
 * stage).  Root required.  Unsigned load is fine (MODULE_SIG_FORCE is off).
 * dry_run=1 probes and validates without touching any hardware.
 */
#define pr_fmt(fmt) "plf110_144_mode: " fmt

#include <linux/errno.h>
#include <linux/jiffies.h>
#include <linux/kernel.h>
#include <linux/kprobes.h>
#include <linux/module.h>
#include <linux/moduleparam.h>
#include <linux/mutex.h>
#include <linux/printk.h>
#include <linux/slab.h>
#include <linux/uaccess.h>
#include <linux/workqueue.h>

#include <asm/page.h>

#include <drm/drm_atomic_uapi.h>
#include <drm/drm_connector.h>
#include <drm/drm_crtc.h>
#include <drm/drm_device.h>
#include <drm/drm_modes.h>
#include <drm/drm_panel.h>
#include <drm/drm_probe_helper.h>

#include "plf110_panel_offsets.h"

/*
 * vermagic。默认是 ColorOS 16 C.60 的内核；
 * 为其它固件编译时可用 -DPLF110_VERMAGIC=\"<该固件 uname -r> SMP preempt mod_unload modversions aarch64\" 覆盖。
 * （KernelSU 的 insmod 会跳过 vermagic 比对，写对版本号只是更规范、便于排查。）
 */
#ifndef PLF110_VERMAGIC
#define PLF110_VERMAGIC \
	"6.1.134-android14-11-o-gdc14497d02db " \
	"SMP preempt mod_unload modversions aarch64"
#endif

/* ---- offsets verified by disassembling the device's mediatek-drm.ko ---- */
#define PLF110_DSI_OFF_PANEL		0x908	/* struct mtk_dsi.panel */
#define PLF110_DSI_OFF_EXT		0x910	/* struct mtk_dsi.ext */
#define PLF110_DSI_OFF_DATA_RATE	0xaa0	/* struct mtk_dsi.data_rate */
#define PLF110_DSI_OFF_D_RATE		0xaa8	/* struct mtk_dsi.d_rate */
#define PLF110_DSI_OFF_HOPPING		0xbec	/* struct mtk_dsi.mipi_hopping_sta */

#define PLF110_COMP_OFF_MTK_CRTC	0x40	/* mtk_ddp_comp.mtk_crtc */
#define PLF110_COMP_OFF_FUNCS		0x70	/* mtk_ddp_comp.funcs */
#define PLF110_FUNCS_OFF_IO_CMD		0x88	/* mtk_ddp_comp_funcs.io_cmd */

/* struct mtk_drm_crtc (from the DSI_SET_CRTC_AVAIL_MODES handler stores) */
#define PLF110_CRTC_OFF_AVAIL_MODES_NUM	0x1420
#define PLF110_CRTC_OFF_PANEL_PARAMS	0x1430	/* struct mtk_panel_params ** */

#define PLF110_EXT_OFF_FUNCS		0x0	/* mtk_panel_ext.funcs */
#define PLF110_EXT_OFF_PARAMS		0x8	/* mtk_panel_ext.params */
/* struct mtk_panel_funcs slots, confirmed by the panel .ko's own RELA table
 * (tools/verify_funcs_table.py) for both panels */
#define PLF110_FUNCS_OFF_EXT_PARAM_SET	0x40	/* mtk_panel_ext_param_set */
#define PLF110_FUNCS_OFF_EXT_PARAM_GET	0x48	/* mtk_panel_ext_param_get */
#define PLF110_FUNCS_OFF_DOZE_ENABLE	0xb0	/* panel_doze_enable */
#define PLF110_FUNCS_OFF_DOZE_DISABLE	0xb8	/* panel_doze_disable */

/* struct mtk_panel_params: dyn at 0x50 (12 x u32), dyn_fps right after */
#define PLF110_PARAMS_OFF_DYN		0x50
#define PLF110_PARAMS_OFF_VACT_FPS	0x84	/* dyn_fps.vact_timing_fps */
#define PLF110_DYN_OFF_SWITCH_EN	0x50
#define PLF110_DYN_OFF_PLL_CLK		0x54
#define PLF110_DYN_OFF_DATA_RATE	0x58
#define PLF110_DYN_OFF_VSA		0x60
#define PLF110_DYN_OFF_VBP		0x64
#define PLF110_DYN_OFF_VFP		0x68
#define PLF110_DYN_OFF_HSA		0x70
#define PLF110_DYN_OFF_HBP		0x74
#define PLF110_DYN_OFF_HFP		0x78

/* the 144Hz timing, pinned into every slot while retime is on:
 * 1280 x 2520 at 464.6 Mpx/s = 144.0Hz (porches copied from the 120Hz mode) */
#define PLF110_RETIME_VSA		2
#define PLF110_RETIME_VBP		72
#define PLF110_RETIME_HSA		4
#define PLF110_RETIME_HBP		16
#define PLF110_RETIME_HFP		180
#define PLF110_PARAMS_OFF_PLL_CLK	0x0
#define PLF110_PARAMS_OFF_DATA_RATE	0x4

/* enum mtk_ddp_io_cmd values (from mtk_drm_crtc_init_para disassembly) */
#define PLF110_IO_AVAIL_MODES		0x33
#define PLF110_IO_SCALING_MAPPING	0x34
#define PLF110_IO_FILL_PROP_CAPS	0x35
/*
 * MIPI_HOPPING.  mtk_drm_crtc.c uses MIPI_HOPPING exactly once (in
 * mtk_crtc_mipi_freq_switch) and the compiled mediatek-drm.ko contains
 * exactly one io_cmd call site with w2=0x3c, so this value is read off the
 * device binary instead of guessed from the header enum.
 */
#define PLF110_IO_MIPI_HOPPING		0x3c

/*
 * The fingerprint illumination commands, from the same enum (computed with
 * tools/ddp_enum.py against mtk_drm_ddp_comp.h; the parser reproduces the four
 * values above exactly, so these are trustworthy too).  The module only ever
 * *watches* them -- they are sent by the vendor display driver, and seeing them
 * is how we know whether the optical fingerprint got its bright zone.
 */
#define PLF110_IO_HBM_SET		0x2d	/* DSI_HBM_SET */
#define PLF110_IO_SET_DOZE		0x78	/* DSI_SET_DOZE (AOD on/off) */
#define PLF110_IO_LHBM_PRESSED_ICON	0x7a	/* OPLUS_OFP_SET_LHBM_PRESSED_ICON */

/*
 * KCFI typeid sitting in the 4 bytes in front of every mtk_*_io_cmd entry
 * (read from mediatek-drm.ko; all 20+ of them share it because they share
 * the ddp_comp_funcs::io_cmd prototype).  Checked before each call: a
 * foreign indirect call whose callee has no matching typeid traps with
 * brk -> cfi_handler -> panic, which is what wrecked the 09-23 build.
 */
#define PLF110_KCFI_IO_CMD		0xfa2253b1u

#define PLF110_FHD_SDC120		2	/* panel enum: 60=0 90=1 120=2 30=3 */

#define PLF110_BASE_DATA_RATE		1162
#define PLF110_BASE_PLL_CLK		581
#define PLF110_144_DATA_RATE		1399	/* 与作者 Stable-278/282 对齐 */
#define PLF110_144_PLL_CLK		700
/*
 * VFP for the 144Hz mode.  The injected mode has vtotal=2520 and
 * vtotal = vdisplay + vbp + vsa + dyn.vfp = 2392 + 72 + 2 + vfp, so vfp must be
 * 54 for the DSI timing MTK computes to match the mode (2520 lines at
 * 464.6 Mpx/s = 144.0Hz).  72 would give 2538 lines = 143.0Hz and would
 * disagree with the mode's own vtotal.
 */
#define PLF110_VFP_144HZ		54

/* stock VFP compensation on the sticky 1394 Mbps/lane link */
#define PLF110_VFP_30HZ			2392
#define PLF110_VFP_60HZ			3602
#define PLF110_VFP_90HZ			1586
#define PLF110_VFP_120HZ		577

/*
 * 165Hz: same geometry (htotal 1280, vtotal 2520), so only the pixel clock and
 * the DSI link rate change:
 *   clock = 165 * 1280 * 2520 = 532224 (kHz)
 *   data_rate scales with the clock: 1394 * 532224 / 464486 = 1597 -> 1600 Mbps/lane
 *   pll_clk is half the link rate:   1600 / 2 = 800
 * Runtime switchable through the "mode165" parameter (default 0 = 144Hz), so a
 * panel that cannot lock 165 can be put back without a rebuild.
 */
#define PLF110_165_DATA_RATE		1600
#define PLF110_165_PLL_CLK		800
#define PLF110_165_CLOCK		532224
#define PLF110_144_CLOCK		464486

/*
 * 150Hz: halfway step, to find where this panel stops being stable.
 *   clock = 150 * 1280 * 2520 = 483840 kHz
 *   link  = 1394 * 483840 / 464486 = 1452 Mbps/lane (pll 726)
 */
#define PLF110_150_CLOCK		483840
#define PLF110_150_DATA_RATE		1452
#define PLF110_150_PLL_CLK		726

/* 145Hz：给 144 留 1Hz 余量（链路沿用 150 的 1452/726，已验证可用） */
#define PLF110_145_CLOCK		467712
#define PLF110_145_DATA_RATE		1399
#define PLF110_145_PLL_CLK		700

/*
 * 160Hz（v8.0 第 1 步新增的档位）：clock = 160 * 1280 * 2520 = 516096 kHz。
 * 面板合法的离散链路只有 1162 / 1394 / 1452 / 1600（1548 不是合法值，不能线性
 * 插值），所以 160 档直接沿用 165 那档的 1600 Mbps/lane（pll 800）—— 链路给足
 * 比给不够安全。几何仍是 htotal 1280 / vtotal 2520、vfp 54，与 144 完全相同。
 */
/*
 * 158Hz（找 160/165 的边界用）：clock = 158 * 1280 * 2520 = 509,644,800 Hz。
 * 负载 509.645 Mpx/s × 12bpp / 4 lane = 1528.9 Mbps，1600 链路余量 4.4%，
 * 比 160（3.2%）和 165（0.2%）都宽 —— 如果 158 干净而 160 闪，就说明卡在带宽/时序上。
 */
#define PLF110_158_CLOCK		509645
#define PLF110_158_DATA_RATE		1600
#define PLF110_158_PLL_CLK		800

#define PLF110_160_CLOCK		516096
#define PLF110_160_DATA_RATE		1600
#define PLF110_160_PLL_CLK		800

static unsigned int g_data_rate = PLF110_144_DATA_RATE;
static unsigned int g_pll_clk = PLF110_144_PLL_CLK;
static unsigned int g_high_rate = 144;	/* 144 / 150 / 165 */
static bool g_mode165;

/*
 * v7.4.7: the 144Hz vertical porch is tunable at runtime.  It is the one knob
 * that changes the 144Hz effective timing without touching the DSI link, so a
 * panel/firmware that does not lock cleanly at the default vfp can be calibrated
 * live: write the value, then re-select the 144Hz mode so the panel driver picks
 * the rewritten table up.  Runtime only -- a reboot restores the default.
 */
static unsigned int g_vfp_144 = PLF110_VFP_144HZ;

/* the high-rate table (value 0 / 144 = the default 144Hz timing) */
struct plf110_hr {
	unsigned int rate;
	unsigned int clock;
	unsigned int data_rate;
	unsigned int pll_clk;
};

static const struct plf110_hr plf110_high_rates[] = {
	{ 144, PLF110_144_CLOCK, PLF110_144_DATA_RATE, PLF110_144_PLL_CLK },
	{ 145, PLF110_145_CLOCK, PLF110_145_DATA_RATE, PLF110_145_PLL_CLK },
	/* 8.0.3：150 / 165 已移除。面板 DDIC 只有 30/60/90/120 四档，
	 * 往这些帧率重定时只会花屏（实测）。这里删掉后，任何残留的 mode165=150/165
	 * 都会被 plf110_pick_rate() 回落到 144，等于在内核层兜了底。 */
};

/*
 * v8.0 第 1 步：145 / 160 / 165 三档的「参数表副本」清单。
 *
 * 老方案（上面的 plf110_high_rates[]）只改注入模式的 clock 和 DSI 链路，参数表
 * 永远只有一份 ext_144_buf；144 以上切过去掉回 120 的根本原因就是这个 —— 驱动
 * 手里没有与那个模式对应的 mtk_panel_params。这里为每档登记一份副本的时序参数，
 * 副本本身由 hi_build_tables_locked() 从 120Hz 原表整块复制后只改 dyn 四项。
 *
 * vfp 为什么三档都是 54：注入模式共用同一套几何 htotal 1280 / vtotal 2520，而
 * vtotal = vdisplay 2392 + vbp 72 + vsa 2 + dyn.vfp，所以 vfp 必须等于 54，面板
 * 才会真的按 1280x2520x<rate> 扫描（与 144 档完全同一套算术）。
 */
struct plf110_hi_rate {
	unsigned int rate;
	unsigned int clock;
	unsigned int data_rate;
	unsigned int pll_clk;
	unsigned int vfp;
};

#define PLF110_HI_SLOTS		1	/* 8.0.2: 只注入 145 一个真实档位 */

static const struct plf110_hi_rate plf110_hi_rates[PLF110_HI_SLOTS] = {
	{ 145, PLF110_145_CLOCK, PLF110_145_DATA_RATE, PLF110_145_PLL_CLK,
	  46 },	/* 1399链路 → vtotal 2512 → 145.0Hz（真实模式，表尾注入） */
};

/*
 * hi_enable：v8.0 高频档（145/160/165）总开关，默认 0。
 *
 *   0 = 完全关闭 —— 不分配、不构建任何高频参数表，除这条参数本身的读写以外
 *       没有任何代码路径会走到高频逻辑，144 及以下与 v7.6.1 逐字节等价；
 *   1 = 构建三份高频参数表副本（本步只建表；模式注入与 param_set 分发给后续步骤）。
 * 由 APK 在用户点选高频行时置 1，试用失败 / 崩溃自检时置回 0。
 */
static bool hi_enable;

#define PLF110_MAX_PARAMS		8

/* opaque kernel types: struct names must match the kernel for KCFI hashing */
struct mtk_dsi;
struct mtk_ddp_comp;
struct mtk_panel_ext;
struct cmdq_pkt;
struct mtk_drm_crtc;
enum mtk_ddp_io_cmd { PLF110_ENUM_PLACEHOLDER = 0 };

typedef int (*plf110_io_cmd_fn)(struct mtk_ddp_comp *comp,
				struct cmdq_pkt *handle,
				enum mtk_ddp_io_cmd cmd, void *params);

/* the high-rate mode (same geometry as 120Hz, different clock) */
static struct drm_display_mode plf110_mode_144 = {
	.clock = PLF110_144_CLOCK,
	.hdisplay = 1080,
	.hsync_start = 1260,
	.hsync_end = 1264,
	.htotal = 1280,
	.hskew = 0,
	.vdisplay = 2392,
	.vsync_start = 2464,
	.vsync_end = 2466,
	.vtotal = 2520,
	.vscan = 0,
	.type = DRM_MODE_TYPE_DRIVER,
};

/*
 * v8.0 第 2 步：145 / 160 / 165 三个独立的 drm_display_mode。
 *
 * 几何与 144 完全一致（只有 clock 不同），所以不重复抄几何：hi_prepare_modes()
 * 从 plf110_mode_144 复制一份，只改 clock 和名字 —— 以后改几何只改一处。
 *
 * 注入顺序 145 → 160 → 165，配合 place_hi_mode() 的「紧跟 PREFERRED 条目」，
 * 落下来的顺序正好是 drm_mode_sort() 会给出的降频序
 * （120, 165, 160, 145, 144, 90, 60, 30），因此第一次枚举和以后每次探测的
 * 索引一致（HWC 的 display id 与 crtc->avail_modes[]/panel_params[] 都按索引）。
 */
static struct drm_display_mode plf110_hi_modes[PLF110_HI_SLOTS];

static void hi_prepare_modes(void)
{
	int i;

	for (i = 0; i < PLF110_HI_SLOTS; i++) {
		memcpy(&plf110_hi_modes[i], &plf110_mode_144,
		       sizeof(struct drm_display_mode));
		INIT_LIST_HEAD(&plf110_hi_modes[i].head);
		plf110_hi_modes[i].clock = plf110_hi_rates[i].clock;
		plf110_hi_modes[i].status = MODE_OK;
		drm_mode_set_name(&plf110_hi_modes[i]);
	}
}

/* one captured ext_params table */
struct params_slot {
	void *addr;
	unsigned int fps;		/* 30/60/90/120 from dyn_fps */
	bool saved;
	u32 saved_switch_en;
	u32 saved_pll_clk;
	u32 saved_data_rate;
	u32 saved_vfp;
	/* retime also pins the porches, so they have to be saved and restored */
	u32 saved_vsa;
	u32 saved_vbp;
	u32 saved_hsa;
	u32 saved_hbp;
	u32 saved_hfp;
};

/* 7.6.1：私有副本缓冲区上限（ColorOS 17 的 mtk_panel_params 可能变长）。 */
#define PLF110_PARAMS_MAX	(128 * 1024)
static size_t plf110_params_copy_len(void);
static void hi_build_tables_locked(void);

/*
 * doze_hold（调试用，默认 0 = 现状）：
 *   0 → AOD/doze 期间把链路降回 1162（现有行为）；
 *   1 → doze 期间也保持 144/145 的目标链路（1394/1399），不降。
 * 用于验证「指纹解锁亮屏时 1162→1394 的链路 hop 是不是闪屏的来源」。
 */
static bool doze_hold;

/*
 * enum_spoof（调试用，默认 1 = 现状）：
 *   1 → get_mode_enum 把 ≥144 的模式报成 FHD_SDC120（当前行为）；
 *   0 → 不伪装，返回厂商自己算出的 mode enum。
 * 用来做 A/B：发绿是不是「按 120 的 gamma/参数点亮」造成的。
 */
static bool enum_spoof = true;

/*
 * v8.1 ofp_dbg：诊断开关（默认 0 = 关）。
 *
 * 1 = 在厂商下发 LHBM 按压图标命令（OPLUS_OFP_SET_LHBM_PRESSED_ICON, 0x7a）
 *     时，把 io_cmd 载荷的前 64 字节原样打进 dmesg。
 *     用途：确定载荷里「刷新率档位编码」的确切偏移 ——
 *     面板 ko 的 lhbm_pressed_icon_on_cmd_{60,90,120}hz 三个数组各 2376 字节，
 *     逐字节对比发现只有 cmd#5 的一个字节不同（寄存器 0xdf）：
 *        60Hz = 0x02, 90Hz = 0x01, 120Hz = 0x00
 *     144Hz 没有对应档位，实测 dmesg 显示 mode_id=2（=90Hz 档）——
 *     这就是「144Hz 下指纹高亮区闪一下/发绿」的最可能来源。
 *
 * 纯观测，不改任何东西。
 */
static unsigned int ofp_dbg;

/*
 * v8.1 ofp_aod（默认 0 = 关）：把 OFP 的**第二个入口**也纳入保护。
 *
 * 背景：厂商的 oplus_ofp_video_mode_aod_handle() 里有自己的一扇门 ——
 * 它取 drm_mode_vrefresh(panel->mode)，要求**正好是 30**（AOD 帧率），
 * 不满足就去 panel->funcs->get_mode_enum 重新取档位。
 * 我们注入的 144 模式让这个值变成 144，于是在 AOD 下按指纹会走进
 * 「非 30Hz」那条旁路，LHBM 的参数来源与 30Hz 原厂路径不同 -> 图标发绿/闪一下。
 *
 * 打开后：在 AOD 入口的调用深度内，把 drm_mode_vrefresh 的答案改成 30，
 * 让厂商走它验证过的 30Hz 原厂路径。
 *
 * 为什么默认关：AOD 路径要的是 30Hz，而 vref_ret 的规则是「>120 改成 120」，
 * 两者语义不同，必须分开计数、分开规则；而且改错会让 AOD 指纹**完全不亮**
 * （比发绿严重得多）。所以先做成默认关闭的开关，等真机 A/B 出结论再定默认值。
 *
 * 写 1 打开：echo 1 > /sys/module/plf110_144_mode/parameters/ofp_aod
 */
static bool ofp_aod;

/*
 * v8.2 aod_vfp_fix（默认 0，实验开关）：修正「AOD 指纹按下 → 亮屏」时
 * mtk_dsi_vdo_aod_ctrl() 写进 DSI VFP 寄存器的值。
 *
 * 事实（C.66 mediatek-drm.ko + aa600_p_3_a0025_vdo_panel.ko 反汇编 + 真机 dmesg）：
 *   面板回调 mtk_get_vdo_aod_param(0/1, &out) 在「回到亮屏」时返回一张固定
 *   参数表，CSOT 面板是 {porch_change_flag=3, dst_hfp=180, dst_vfp=72, ...}；
 *   mediatek-drm 随后调 mtk_dsi_porch_setting(type=0 → DSI VFP 寄存器 0x28, 72)。
 *   72 是原厂 120Hz 档的 vfp；我们的 144/145/160/165 档几何是 vtotal 2520
 *   （vfp=54）。于是 144 档亮屏瞬间 VFP 被写成 72 → 实际
 *   464486/(1280*2538) ≈ 143.0Hz，与 DRM mode 差 1Hz / 18 行，正好落在
 *   用户看到「闪一下 / 画面偏一下」的亮屏时刻。
 *
 * 打开后：kretprobe 挂面板 ko 的 mtk_get_vdo_aod_param（本地符号，kallsyms 可见），
 * 返回时若当前 active_fps >= 144 且返回表是 dst_hfp=180 / dst_vfp=72，就把
 * 表复制到模块私有缓冲、把 dst_vfp 改成 54，并让 *out 指向副本（原表不改）。
 * 其余表（进 AOD 的 dst_hfp=2100，或 30/60/90/120 档）一律不动。
 *
 * 写 1 打开：echo 1 > /sys/module/plf110_144_mode/parameters/aod_vfp_fix
 */
static bool aod_vfp_fix;

/* 面板回调返回表的大小：5 个 u32 头 + 20 条 {u32 len; u8 data[0x40]} */
#define PLF110_AOD_VFP_TBL_LEN		0x564
static u8 aod_vfp_buf[2][PLF110_AOD_VFP_TBL_LEN] __aligned(8);
static atomic_t aod_vfp_idx = ATOMIC_INIT(0);
static unsigned long aod_param_calls;
static unsigned long aod_param_fixes;
static struct kretprobe aod_param_probe;
static bool aod_param_ready;
static bool aod_param_fail_logged;

struct aod_param_cookie {
	void *out;
};

/* 前置声明：实现放在下面的参数回调区（那里紧挨 ofp_aod_set） */
static int arm_aod_probe(void);
static void disarm_aod_probe(void);

struct state_data {
	struct mutex lock;
	struct work_struct work;

	struct mtk_dsi *dsi;
	struct mtk_panel_ext *ext;
	struct drm_device *dev;
	struct drm_connector *conn;
	struct mtk_drm_crtc *crtc;

	/* panel module resolution */
	unsigned long panel_anchor;	/* runtime lcm_get_modes address */
	int panel_flavor;		/* 0 = p_3, 1 = p_7, 2+n = runtime n, -1 = unknown */
	unsigned int adapt_tries;	/* self-heal retry counter */
	bool panel_verified;		/* anchor <-> funcs cross-check passed */
	unsigned long addr_get_mode_enum;
	unsigned long addr_param_set;
	unsigned long addr_doze_enable;
	unsigned long addr_doze_disable;

	/* captured ext_params tables (runtime pointers, no static offsets) */
	struct params_slot slots[PLF110_MAX_PARAMS];
	int slot_count;
	bool params_imported;

	u8 ext_144_buf[PLF110_PARAMS_MAX] __aligned(8);
	bool ext_144_ready;

	/* v8.0 第 1 步：145/160/165 三档的参数表副本（hi_enable=1 时才分配） */
	u8 *hi_ext_buf[PLF110_HI_SLOTS];
	unsigned int hi_alloc[PLF110_HI_SLOTS];	/* 每份副本实际分配了多少字节 */
	unsigned int hi_ext_len;		/* 上次按 stride 复制了多少字节 */
	bool hi_ext_ready[PLF110_HI_SLOTS];
	unsigned int hi_builds;		/* 累计构建次数，diag 用 */

	/* v8.0 第 2 步：三个高频模式的注入状态（ticket / 索引 / 是否在模式表里） */
	bool hi_mode_live[PLF110_HI_SLOTS];
	bool hi_ticket_pending[PLF110_HI_SLOTS];
	unsigned int hi_mode_index[PLF110_HI_SLOTS];
	unsigned long hi_injections;
	int active_hi_slot;
	/* >=0: 当前框架选中的是第几档高频；-1: 不是高频 */

	/* number of modes the CRTC avail_modes array was last built with */
	unsigned int avail_count;
	/* diagnostics: what the last count_modes() actually saw */
	unsigned int stale_modes;
	unsigned int raw_modes;

	struct kretprobe enum_probe;
	struct kretprobe param_probe;
	struct kretprobe doze_en_probe;
	struct kretprobe doze_dis_probe;
	bool panel_hooks_ready;

	struct kprobe porch_probe;
	struct kretprobe panel_ext_probe;
	struct kprobe detect_probe;
	struct kretprobe get_modes_probe;
	struct kretprobe fill_probe;
	bool capture_hooks_ready;

	/* fingerprint (OFP) illumination fix + its instrumentation */
	struct kretprobe ofp_probe;
	struct kretprobe vref_probe;
	/*
	 * v8.1：OFP 有**两个**入口，插件以前只护住了第一个：
	 *   oplus_ofp_hbm_handle          —— 亮屏/指纹提亮路径（A.25 起才有 120Hz 门）
	 *   oplus_ofp_video_mode_aod_handle —— AOD（熄屏）路径（所有版本都有 30Hz 门）
	 * AOD 那条入口一直没人管，用户的「AOD 弹指纹图标发绿」正对应它。
	 */
	struct kretprobe aod_probe;
	/*
	 * v8.1：改 AOD 路径上的 drm_mode_vrefresh 返回值，需要**另一个**探针
	 * （内核支持同一函数上聚合多个 kprobe，见 kernel/kprobes.c
	 *   register_kprobe -> register_aggr_kprobe）。
	 * 不能复用 state.vref_probe —— 那个挂的是 vref_ret（>120 改 120），
	 * 而 AOD 路径要的是 30Hz，语义不同。
	 */
	struct kretprobe aod_vref_probe;
	bool aod_hooks_ready;
	int aod_depth;
	struct task_struct *aod_task;
	unsigned long aod_calls;
	unsigned long aod_fixes;
	struct kprobe iocmd_probe;
	bool iocmd_watch;
	struct kprobe vblank_probe;
	bool vblank_watch;
	bool ofp_hooks_ready;
	int ofp_depth;
	struct task_struct *ofp_task;
	unsigned int ofp_retry;
	unsigned long ofp_calls;
	unsigned long ofp_fixes;
	unsigned long ofp_lhbm_cmds;
	unsigned long ofp_hbm_cmds;
	unsigned long ofp_doze_cmds;

	/*
	 * v8.2 方案 B（fod_noswitch）：指纹窗口内把 120 档的 mode 改写回高频档，
	 * 让 ColorOS 的 144->120->144 这趟切档根本不发生 modeset。
	 */
	struct kretprobe mprop_probe;	/* drm_atomic_set_mode_prop_for_crtc */
	struct kretprobe mfor_probe;	/* drm_atomic_set_mode_for_crtc */
	struct kprobe fod_press_probe;	/* oplus_ofp_notify_fp_press */
	struct kprobe fod_uiready_probe;/* oplus_ofp_notify_uiready */
	bool fod_press_live;
	bool fod_uiready_live;
	bool fod_hooks_ready;
	unsigned long fod_until;	/* jiffies 截止时间，0 = 窗口关着 */
	unsigned long fod_arms;
	unsigned long fod_rewrites;

	bool captured;
	bool patched;
	bool dry_reported;
	/* our mode is in the kernel's avail_modes[] already */
	bool published_144;
	/* last publish decision, for the on-device diag dump */
	unsigned int last_count;
	unsigned int last_stale;
	unsigned int last_avail;
	int last_added;
	unsigned int probes_forced;
	bool boosted;
	bool rebuilt;
	bool exiting;
	/*
	 * module_init() finished.  The kernel parses module parameters
	 * *before* calling module_init(), so the parameter path must never
	 * touch work/timer structures until this is set -- scheduling a
	 * zeroed delayed_work hangs the kernel (observed once).
	 */
	bool ready;
	bool doze_active;
	unsigned int link_rate;

	int active_fps;
	unsigned long captures;
	unsigned long injections;
	unsigned long tickets;
	unsigned long enum_fixes;
	unsigned long param_fixes;
	unsigned int notify_tries;
	unsigned long mode_switches;	/* how often userspace changed the rate */
	/* a 144Hz "ticket" is parked in probed_modes for the next probe */
	bool ticket_pending;
	/* where the 144Hz entry sits in connector->modes (= HWC config id) */
	unsigned int mode_index;
	struct delayed_work notify_dwork;
	struct delayed_work adapt_dwork;
	char status[768];
};

static struct state_data state = {
	.lock = __MUTEX_INITIALIZER(state.lock),
	.panel_flavor = -1,
};

/*
 * Dry-run mode: capture the DSI, resolve the bound panel module and validate
 * every params table, but never touch the hardware.  First look on a device:
 *   insmod PLF110_144_Mode.ko dry_run=1
 * then: echo 0 > .../parameters/dry_run ; echo 1 > .../parameters/fake_mode
 */
static bool dry_run;

/*
 * Module-side log ring.  dmesg is not readable on this firmware (SELinux
 * blocks it even for root), so every decision that matters is mirrored here
 * and exported through the read-only `diag` parameter, which the Magisk
 * scripts copy to /data/local/tmp/plf110_status.txt.
 */
static char trace_buf[1024];
static unsigned int trace_len;

/*
 * Every line carries the seconds-since-boot, because the whole remaining
 * question about this module is *timing*: Android's HWC HAL enumerates the
 * connector's modes once, a few seconds into the boot, and never again -- so
 * whether our injection wins that race decides whether a display-stack restart
 * (a black flash) is needed at all.
 *
 * jiffies starts at INITIAL_JIFFIES (a negative value), so it has to be
 * subtracted before dividing by HZ -- otherwise every stamp reads ~199 days.
 */
#define TRACE(...)							\
	do {								\
		int _n = scnprintf(trace_buf + trace_len,		\
				   sizeof(trace_buf) - trace_len,	\
				   "[%us] ",				\
				   (unsigned int)((jiffies -		\
						   INITIAL_JIFFIES) / HZ)); \
		if (_n > 0)						\
			trace_len += (unsigned int)_n;			\
		_n = scnprintf(trace_buf + trace_len,			\
			       sizeof(trace_buf) - trace_len,		\
			       __VA_ARGS__);				\
		if (_n > 0)						\
			trace_len += (unsigned int)_n;			\
		if (trace_len >= sizeof(trace_buf) - 160)		\
			trace_len = 0;					\
	} while (0)

/* ---------------------------------------------------------------- */
/* safe kernel-memory access                                        */
/* ---------------------------------------------------------------- */

static int kn_read(void *dst, const void *src, size_t len)
{
	if (!src || (unsigned long)src < PAGE_SIZE)
		return -EINVAL;
	return copy_from_kernel_nofault(dst, src, len);
}

static u32 kn_read32(const void *p)
{
	u32 v = 0;

	if (kn_read(&v, p, sizeof(v)))
		return 0xdead0000;
	return v;
}

/* struct drm_display_mode stores htotal/vtotal as u16: read exactly 2 bytes */
static u16 kn_read16(const void *p)
{
	u16 v = 0;

	if (kn_read(&v, p, sizeof(v)))
		return 0;
	return v;
}

static unsigned int mode_refresh(const struct drm_display_mode *mode)
{
	u64 pixels;
	int clock;
	u16 htotal, vtotal;

	if (!mode)
		return 0;
	if (kn_read(&clock, &mode->clock, sizeof(clock)))
		return 0;
	htotal = kn_read16(&mode->htotal);
	vtotal = kn_read16(&mode->vtotal);
	if (clock <= 0 || !htotal || !vtotal)
		return 0;
	pixels = (u64)htotal * vtotal;
	return (unsigned int)(((u64)clock * 1000ULL + pixels / 2) / pixels);
}

/* ---------------------------------------------------------------- */
/* panel module resolution (layout-independent)                     */
/* ---------------------------------------------------------------- */

/*
 * ---------------------------------------------------------------------------
 * Runtime panel flavour table -- "flash and go" across firmware builds
 * ---------------------------------------------------------------------------
 *
 * The four panel functions this module needs live in the same ELF section as
 * lcm_get_modes (the anchor reached through panel->funcs->get_modes), so only
 * their section-relative deltas matter, and those deltas are decided by how
 * the vendor compiled its panel .ko -- not by the kernel's module layout.
 *
 * plf110_panel_offsets.h covers the stock firmware.  A different firmware
 * build may reorder those functions, which used to leave the module read-only
 * (verified=0).  The device kernel is built with CONFIG_KALLSYMS_ALL=y, so the
 * panel driver's own static symbols show up in /proc/kallsyms tagged with
 * their module name; panel_adapt.sh derives the real deltas on the device and
 * passes them here as
 *
 *   insmod PLF110_144_Mode.ko panel_flavors=set,enum,en,dis[;set,enum,...]
 *
 * verify_panel_flavor() then proves which candidate is the bound panel by
 * cross-checking against the kernel's own ext->funcs pointers, so a wrong or
 * stale candidate can never be used (the module just stays read-only).
 */
#define PLF110_MAX_FLAVORS	8
#define PLF110_FLAVOR_RT0	2	/* index of the first runtime candidate */

struct plf110_flavor {
	unsigned long d_set;
	unsigned long d_enum;
	unsigned long d_en;
	unsigned long d_dis;
};

static struct plf110_flavor rt_flavors[PLF110_MAX_FLAVORS];
static int rt_flavor_count;

static const char *panel_flavor_str(void)
{
	int f = READ_ONCE(state.panel_flavor);

	switch (f) {
	case -1:
		return "none";
	case 0:
		return "p_3";
	case 1:
		return "p_7";
	default:
		if (f - PLF110_FLAVOR_RT0 < PLF110_MAX_FLAVORS)
			return "auto";
		return "invalid";
	}
}

static int resolve_panel_module(struct drm_panel *panel)
{
	static const struct {
		unsigned long delta_get_mode_enum;
		unsigned long delta_param_set;
		unsigned long delta_doze_enable;
		unsigned long delta_doze_disable;
	} flavors[2] = {
		{
			PLF110_P3_DELTA_GET_MODE_ENUM,
			PLF110_P3_DELTA_MTK_PANEL_EXT_PARAM_SET,
			PLF110_P3_DELTA_PANEL_DOZE_ENABLE,
			PLF110_P3_DELTA_PANEL_DOZE_DISABLE,
		},
		{
			PLF110_P7_DELTA_GET_MODE_ENUM,
			PLF110_P7_DELTA_MTK_PANEL_EXT_PARAM_SET,
			PLF110_P7_DELTA_PANEL_DOZE_ENABLE,
			PLF110_P7_DELTA_PANEL_DOZE_DISABLE,
		},
	};
	struct drm_panel_funcs *funcs;
	void *get_modes;
	unsigned long anchor;
	int f;

	if (!panel || (unsigned long)panel < PAGE_SIZE)
		return -EINVAL;
	if (kn_read(&funcs, &panel->funcs, sizeof(funcs)))
		return -EFAULT;
	if (!funcs || (unsigned long)funcs < PAGE_SIZE)
		return -ENODEV;
	if (kn_read(&get_modes, &funcs->get_modes, sizeof(get_modes)))
		return -EFAULT;
	if (!get_modes || (unsigned long)get_modes < PAGE_SIZE)
		return -ENODEV;
	anchor = (unsigned long)get_modes;

	state.panel_anchor = anchor;

	/* Runtime candidates derived on the device (panel_adapt.sh) come first:
	 * they describe this firmware's own panel .ko.  verify_panel_flavor()
	 * decides which one is real. */
	if (READ_ONCE(rt_flavor_count) > 0) {
		state.panel_flavor = PLF110_FLAVOR_RT0;
		state.addr_get_mode_enum = anchor + rt_flavors[0].d_enum;
		state.addr_param_set = anchor + rt_flavors[0].d_set;
		state.addr_doze_enable = anchor + rt_flavors[0].d_en;
		state.addr_doze_disable = anchor + rt_flavors[0].d_dis;
		return 0;
	}

	/* Default to the p_3 deltas; verify_panel_flavor() cross-checks the
	 * derived ext_param_set address against the kernel's own
	 * ext->funcs->ext_param_set pointer and flips to p_7 if needed. */
	state.panel_flavor = 0;
	state.addr_get_mode_enum = anchor + flavors[0].delta_get_mode_enum;
	state.addr_param_set = anchor + flavors[0].delta_param_set;
	state.addr_doze_enable = anchor + flavors[0].delta_doze_enable;
	state.addr_doze_disable = anchor + flavors[0].delta_doze_disable;
	return 0;
}

/* Cross-check the anchor+delta derivation against the kernel's own funcs table
 * (ext->funcs->ext_param_set @0x40 and ->doze_enable @0xb0, offsets confirmed
 * from the panel .ko's relocation table for both panels).  On agreement the
 * flavor is proven, which also validates get_mode_enum (same ELF section).
 * param_set / doze hooks then use the funcs pointers directly. */
static bool verify_panel_flavor(void)
{
	struct mtk_panel_ext *ext = READ_ONCE(state.ext);
	void *funcs;
	unsigned long anchor = state.panel_anchor;
	void *fn_set = NULL, *fn_en = NULL, *fn_dis = NULL;
	int i, n;

	if (!ext || !anchor)
		return false;
	if (kn_read(&funcs, (char *)ext + PLF110_EXT_OFF_FUNCS, sizeof(funcs)) ||
	    !funcs)
		return false;
	if (kn_read(&fn_set, (void *)(funcs + PLF110_FUNCS_OFF_EXT_PARAM_SET),
		    sizeof(fn_set)))
		return false;
	kn_read(&fn_en, (void *)(funcs + PLF110_FUNCS_OFF_DOZE_ENABLE),
		sizeof(fn_en));
	kn_read(&fn_dis, (void *)(funcs + PLF110_FUNCS_OFF_DOZE_DISABLE),
		sizeof(fn_dis));
	if (!fn_set)
		return false;

	n = READ_ONCE(rt_flavor_count);

	/* Try the runtime candidates (this firmware's own panel .ko) first, then
	 * the two built-in tables as the stock fallback. */
	for (i = 0; i < n + 2; i++) {
		unsigned long delta_set, delta_enum, delta_en, delta_dis;
		int flavor;

		if (i < n) {
			delta_set = rt_flavors[i].d_set;
			delta_enum = rt_flavors[i].d_enum;
			delta_en = rt_flavors[i].d_en;
			delta_dis = rt_flavors[i].d_dis;
			flavor = PLF110_FLAVOR_RT0 + i;
		} else if (i == n) {
			delta_set = PLF110_P3_DELTA_MTK_PANEL_EXT_PARAM_SET;
			delta_enum = PLF110_P3_DELTA_GET_MODE_ENUM;
			delta_en = PLF110_P3_DELTA_PANEL_DOZE_ENABLE;
			delta_dis = PLF110_P3_DELTA_PANEL_DOZE_DISABLE;
			flavor = 0;
		} else {
			delta_set = PLF110_P7_DELTA_MTK_PANEL_EXT_PARAM_SET;
			delta_enum = PLF110_P7_DELTA_GET_MODE_ENUM;
			delta_en = PLF110_P7_DELTA_PANEL_DOZE_ENABLE;
			delta_dis = PLF110_P7_DELTA_PANEL_DOZE_DISABLE;
			flavor = 1;
		}

		if (anchor + delta_set != (unsigned long)fn_set)
			continue;
		/* second, independent consistency check: the doze_enable pointer
		 * must land where the section delta predicts */
		if (fn_en && anchor + delta_en != (unsigned long)fn_en)
			continue;

		state.panel_flavor = flavor;
		state.addr_get_mode_enum = anchor + delta_enum;
		state.addr_param_set = (unsigned long)fn_set;
		state.addr_doze_enable = fn_en ? (unsigned long)fn_en :
			anchor + delta_en;
		state.addr_doze_disable = fn_dis ? (unsigned long)fn_dis :
			anchor + delta_dis;
		state.panel_verified = true;
		pr_info("panel flavor %s verified (d_set=0x%lx d_enum=0x%lx, "
			"%d runtime candidate(s); param_set=0x%lx doze=0x%lx "
			"get_mode_enum=0x%lx)\n",
			panel_flavor_str(), delta_set, delta_enum, n,
			(unsigned long)fn_set, (unsigned long)fn_en,
			state.addr_get_mode_enum);
		return true;
	}

	pr_warn("panel flavor cross-check failed: funcs->ext_param_set=0x%lx, "
		"%d runtime candidate(s), built-in p_3=0x%lx p_7=0x%lx\n",
		(unsigned long)fn_set, n,
		anchor + PLF110_P3_DELTA_MTK_PANEL_EXT_PARAM_SET,
		anchor + PLF110_P7_DELTA_MTK_PANEL_EXT_PARAM_SET);
	return false;
}

/* ---------------------------------------------------------------- */
/* params tables: runtime capture + sticky-link patching            */
/* ---------------------------------------------------------------- */

/*
 * Silent overclock.
 *
 * retime=1 drives every refresh-rate slot (60/90/120) with the 144Hz timing, so
 * the panel scans at 144Hz even when the framework thinks it is at 60/120.
 * retime=0 (the default) leaves the stock timings completely alone and lets the
 * injected 144Hz mode be selected normally.
 *
 * Default is OFF on purpose: the retimed configuration changes the effective
 * timing of the stock modes, which is exactly the environment an in-display
 * optical fingerprint sensor has to work in, and a device was observed losing
 * its fingerprint enrolment while it was on.  The 144Hz mode itself does not
 * need it.
 */
static bool retime;
#define PLF110_VFP_120HZ_RETIMED	54

static unsigned int vfp_for_fps(unsigned int fps)
{
	/*
	 * retime=1 (default): the 60/90/120 slots are driven with the 144Hz
	 * timing as well, so ColorOS's refresh-rate manager cannot pull the
	 * panel down to 60Hz by selecting a lower slot -- which is exactly what
	 * it does a while after the screen comes on, leaving the display at 60
	 * until the next screen-off/on cycle.
	 *
	 * The 30Hz slot is deliberately left alone: its mode carries
	 * htotal=3200, so vfp alone cannot reach 144Hz there, and forcing it
	 * would need the horizontal porches that caused the top-of-screen
	 * corruption.
	 */
	if (READ_ONCE(retime) && fps != 30)
		return PLF110_VFP_120HZ_RETIMED;

	switch (fps) {
	case 30:
		return PLF110_VFP_30HZ;
	case 60:
		return PLF110_VFP_60HZ;
	case 90:
		return PLF110_VFP_90HZ;
	case 120:
		return PLF110_VFP_120HZ;
	case 144:
	case 150:
	case 165:
		return READ_ONCE(g_vfp_144);
	default:
		return 0;
	}
}

/*
 * Write the dynamic_mipi_params fields MTK takes the DSI timing from
 * (mtk_dsi_calc_vdo_timing(), mtk_dsi.c:2363-2390: each of these overrides the
 * corresponding mode value when non-zero).
 *
 * Only vfp is written.  An earlier build also pinned the horizontal porches
 * (hfp/hsa/hbp) to force htotal=1280 on every slot; that changed the panel's
 * horizontal blanking and produced visible corruption at the top of the screen
 * on real hardware, so it was reverted -- the panel's own horizontal timing must
 * be left alone.  vfp alone is enough: for the 120/90/60 slots
 * vtotal = 2392 + vbp + vsa + vfp = 2466 + 54 = 2520 lines, which at the boosted
 * 1394 Mbps/lane link (464.6 Mpx/s, htotal 1280) is 144.0Hz.
 */
static void write_dyn(void *params, u32 switch_en, u32 pll_clk,
		      u32 data_rate, u32 vfp)
{
	void *p = (void *)params;

	WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_SWITCH_EN), switch_en);
	WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_PLL_CLK), pll_clk);
	WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_DATA_RATE), data_rate);
	WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_VFP), vfp);
}

static struct params_slot *slot_find(void *addr)
{
	int i;

	for (i = 0; i < state.slot_count; i++) {
		if (state.slots[i].addr == addr)
			return &state.slots[i];
	}
	return NULL;
}

/* capture (and patch) one ext_params table.  Serialised by slot_lock because
 * both the param_set kretprobe (atomic) and the worker (process context) may
 * discover tables.  Returns the slot, or NULL if the table looks foreign. */
static DEFINE_SPINLOCK(slot_lock);

static struct params_slot *slot_capture_locked(void *addr, bool patch,
					      bool *added, u32 *new_fps)
{
	struct params_slot *s;
	u32 fps;

	if (!addr || (unsigned long)addr < PAGE_SIZE)
		return NULL;
	/*
	 * Never register the module's own private 144Hz copy as a stock table.
	 *
	 * The param_set hook points ext->params at that buffer while the 144Hz mode
	 * is selected, and the worker's "capture the table that is active right
	 * now" step reads ext->params -- so without this guard the module would
	 * record its own buffer as a 120Hz stock table, and the unload path could
	 * then hand the panel a pointer into module memory.
	 */
	if (addr == (void *)state.ext_144_buf)
		return NULL;
	/*
	 * v8.0：高频档的三份副本同理 —— vact_timing_fps 刻意保持 120（见
	 * hi_build_tables_locked），单看那个字段分不出来，所以必须按指针拒绝，
	 * 否则一旦高频档生效、worker 把「当前 ext->params」当候选登记，
	 * 就会把我们的副本记成「120Hz 原表」，回退时把指针指进模块内存。
	 */
	{
		int hi;

		for (hi = 0; hi < PLF110_HI_SLOTS; hi++)
			if (addr == (void *)state.hi_ext_buf[hi])
				return NULL;
	}
	s = slot_find(addr);
	if (!s) {
		if (state.slot_count >= PLF110_MAX_PARAMS)
			return NULL;
		fps = kn_read32((char *)addr + PLF110_PARAMS_OFF_VACT_FPS);
		if (fps != 30 && fps != 60 && fps != 90 && fps != 120)
			return NULL;
		s = &state.slots[state.slot_count++];
		s->addr = addr;
		s->fps = fps;
		s->saved = false;
		*added = true;
		*new_fps = fps;
	}
	if (patch) {
		if (!s->saved) {
			s->saved_switch_en = kn_read32((char *)addr +
					PLF110_DYN_OFF_SWITCH_EN);
			s->saved_pll_clk = kn_read32((char *)addr +
					PLF110_DYN_OFF_PLL_CLK);
			s->saved_data_rate = kn_read32((char *)addr +
					PLF110_DYN_OFF_DATA_RATE);
			s->saved_vfp = kn_read32((char *)addr +
					PLF110_DYN_OFF_VFP);
			s->saved_vsa = kn_read32((char *)addr +
					PLF110_DYN_OFF_VSA);
			s->saved_vbp = kn_read32((char *)addr +
					PLF110_DYN_OFF_VBP);
			s->saved_hsa = kn_read32((char *)addr +
					PLF110_DYN_OFF_HSA);
			s->saved_hbp = kn_read32((char *)addr +
					PLF110_DYN_OFF_HBP);
			s->saved_hfp = kn_read32((char *)addr +
					PLF110_DYN_OFF_HFP);
			s->saved = true;
		}
		if (state.doze_active && !READ_ONCE(doze_hold))
			write_dyn(addr, 1, PLF110_BASE_PLL_CLK,
				  PLF110_BASE_DATA_RATE, vfp_for_fps(s->fps));
		else
			write_dyn(addr, 1, g_pll_clk,
				  g_data_rate, vfp_for_fps(s->fps));
		state.patched = true;
	}
	return s;
}

static struct params_slot *slot_capture(void *addr, bool patch)
{
	struct params_slot *s;
	bool added = false;
	u32 fps = 0;
	unsigned long flags;
	u32 pll, rate;

	pll = kn_read32((char *)addr + PLF110_PARAMS_OFF_PLL_CLK);
	rate = kn_read32((char *)addr + PLF110_PARAMS_OFF_DATA_RATE);

	spin_lock_irqsave(&slot_lock, flags);
	s = slot_capture_locked(addr, patch, &added, &fps);
	spin_unlock_irqrestore(&slot_lock, flags);

	if (added)
		pr_info("captured params %uHz @0x%lx (pll=%u rate=%u)\n", fps,
			addr, pll, rate);
	return s;
}

static void patch_all_slots(u32 pll_clk, u32 data_rate)
{
	unsigned long flags;
	int i;

	spin_lock_irqsave(&slot_lock, flags);
	for (i = 0; i < state.slot_count; i++) {
		/* only tables we patched ourselves (originals saved) */
		if (!state.slots[i].saved)
			continue;
		write_dyn(state.slots[i].addr, 1, pll_clk, data_rate,
			  vfp_for_fps(state.slots[i].fps));
	}
	spin_unlock_irqrestore(&slot_lock, flags);
}

static void restore_all_slots(void)
{
	unsigned long flags;
	int i;

	spin_lock_irqsave(&slot_lock, flags);
	for (i = 0; i < state.slot_count; i++) {
		struct params_slot *s = &state.slots[i];
		void *p;

		if (!s->saved)
			continue;
		/* restore the porches too: retime pins the whole timing, so
		 * unloading has to put every field back to its stock value */
		p = s->addr;
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_VSA), s->saved_vsa);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_VBP), s->saved_vbp);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_HSA), s->saved_hsa);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_HBP), s->saved_hbp);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_HFP), s->saved_hfp);
		/* vfp last: the direct write below leaves it at the stock value */
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_VFP), s->saved_vfp);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_DATA_RATE),
			   s->saved_data_rate);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_PLL_CLK),
			   s->saved_pll_clk);
		WRITE_ONCE(*(u32 *)(p + PLF110_DYN_OFF_SWITCH_EN),
			   s->saved_switch_en);
	}
	spin_unlock_irqrestore(&slot_lock, flags);
}

/* Import every params table the kernel keeps in crtc->panel_params[].  The
 * array is built by DSI_SET_CRTC_AVAIL_MODES from connector->modes order, and
 * each entry self-identifies through dyn_fps.vact_timing_fps, so this gives us
 * all four stock tables (and the 120Hz one for the 144Hz copy) without any
 * dependency on panel module data offsets or on the user visiting 120Hz. */
static void import_kernel_params(void)
{
	void *arr;
	u32 num;
	int i;

	if (!state.crtc)
		return;
	num = kn_read32((char *)state.crtc + PLF110_CRTC_OFF_AVAIL_MODES_NUM);
	if (!num || num > 16)
		return;
	if (kn_read(&arr, (char *)state.crtc + PLF110_CRTC_OFF_PANEL_PARAMS,
		    sizeof(arr)) || !arr)
		return;

	for (i = 0; i < num; i++) {
		void *p = NULL;

		if (kn_read(&p, (char *)arr + sizeof(void *) * i, sizeof(p)))
			break;
		if (p)
			slot_capture(p, false);   /* capture only: stock tables stay untouched */
	}
}

static int io_cmd_checked(int cmd, void *params);

/*
 * Link rate policy: STOCK unless the 144Hz mode is the one userspace selected.
 *
 * The first design kept the link boosted (1394 Mbps/lane) the whole time and
 * compensated every stock mode's vfp, so that switching refresh rates never
 * re-locked the PLL.  On a real device that turned out to be too invasive: with
 * the link boosted for *all* modes, the in-display optical fingerprint stopped
 * working (disabling the module restored it), because the DDIC derives its
 * internal timing from the link rate and the sensor drives the panel into a
 * special high-brightness state.
 *
 * So the boost now only exists while the 144Hz mode is active: stock modes run
 * on the stock link with stock timings (bit-for-bit what the vendor driver does),
 * and selecting 144Hz switches the link for as long as it is selected.
 */
static bool boost_wanted;	/* set by the param_set hook */

/*
 * v8.0 第 4 步：当前该用哪一份参数表副本、以及对应的时序。
 *
 * 选中 145/160/165 且开关打开、副本就绪 -> 用那一档的副本（145 走 1402 链路、
 * 160/165 走 1600）；否则仍用 144 那一份（1394），144 及以下的行为与 v7.6.1 一致。
 * 参考实现（Yunnijian PMB110）是按目标模式切链路的，我们这里等价：
 * 由 param_set 记下 active_hi_slot，worker 再按它决定链路。
 */
/* hi_vfp：现场标定用的 vfp 覆盖值（0 = 用表里的默认值）。定义在 update_link 之前。 */
static unsigned int g_hi_vfp;

static void resolve_boost_target(u8 **buf_out, u32 *pll_out, u32 *rate_out,
				 u32 *vfp_out)
{
	int slot = READ_ONCE(state.active_hi_slot);

	if (slot >= 0 && slot < PLF110_HI_SLOTS && READ_ONCE(hi_enable) &&
	    state.hi_ext_ready[slot] && state.hi_ext_buf[slot]) {
		*buf_out = state.hi_ext_buf[slot];
		*pll_out = plf110_hi_rates[slot].pll_clk;
		*rate_out = plf110_hi_rates[slot].data_rate;
		*vfp_out = plf110_hi_rates[slot].vfp;
		return;
	}
	*buf_out = state.ext_144_buf;
	*pll_out = READ_ONCE(g_pll_clk);
	*rate_out = READ_ONCE(g_data_rate);
	/* hi_vfp 覆盖必须在这里也生效：update_link() 每次都会用这个值重写 dyn，
	 * 之前只在 hi_target_set 里生效 → 一进 worker 就被改回 54。 */
	*vfp_out = READ_ONCE(g_hi_vfp) ? READ_ONCE(g_hi_vfp) :
		    READ_ONCE(g_vfp_144);
}

static void update_link(void)
{
	bool boost = READ_ONCE(boost_wanted) &&
		     (!state.doze_active || READ_ONCE(doze_hold));
	u8 *tbl = NULL;
	u32 pll = 0, rate = 0, vfp = 0;
	u32 want;
	u32 before, live, hop;
	int en;
	int ret;

	resolve_boost_target(&tbl, &pll, &rate, &vfp);
	want = boost ? rate : PLF110_BASE_DATA_RATE;

	if (!state.dsi || !state.slot_count || READ_ONCE(dry_run) ||
	    !READ_ONCE(state.panel_verified))
		return;

	/*
	 * v8.0（照作者的做法：先指表、再切链路）：
	 * 「链路已经是目标值」不代表参数表也对 —— 实测开机后会出现
	 * hopping=0 / dyn.vfp=0 但 link=1394 的半吊子态（框架通过某条不经过
	 * param_set 的路径恢复了模式），此时如果因为 link_rate==want 早退，
	 * 指针就永远修不回来，144 会闪着跑。所以先把指针和 dyn 修好再判断链路。
	 */
	if (boost && tbl && state.ext) {
		void *cur = NULL;
		bool fix_cur = true;

		if (!kn_read(&cur, (char *)state.ext + PLF110_EXT_OFF_PARAMS,
			     sizeof(cur)) && cur == (void *)tbl)
			fix_cur = false;
		if (fix_cur)
			WRITE_ONCE(*(struct mtk_panel_ext **)
				   ((char *)state.ext + PLF110_EXT_OFF_PARAMS),
				   (struct mtk_panel_ext *)tbl);
		/* 私有副本的 dyn 永远按目标档重写一遍（幂等） */
		write_dyn(tbl, 1, pll, rate, vfp);
	}

	if (state.link_rate == want)
		return;
	/* nothing to do at boot while we are already on the stock link */
	if (!state.boosted && want == PLF110_BASE_DATA_RATE)
		return;

	before = kn_read32((char *)state.dsi + PLF110_DSI_OFF_DATA_RATE);

	if (boost) {
		/*
		 * The switch reads ext->params->dyn (mtk_dsi.c:6466), so the table
		 * that is *active* has to be our 144Hz copy.  param_set does that
		 * when userspace selects the mode, but the vendor can put a stock
		 * table back in between (an AOD cycle calls ext_param_set for its
		 * 30Hz table, for instance) -- and then the boost would read a stock
		 * dyn.data_rate of 0 and do nothing, leaving the panel on the stock
		 * link while the framework believes it is at 144Hz.  Point it back
		 * for as long as the 144Hz mode is the selected one.
		 */
		if (state.ext && tbl) {
			void *cur = NULL;

			if (!kn_read(&cur,
				     (char *)state.ext + PLF110_EXT_OFF_PARAMS,
				     sizeof(cur)) &&
			    cur != (void *)tbl)
				WRITE_ONCE(*(struct mtk_panel_ext **)
					   ((char *)state.ext +
					    PLF110_EXT_OFF_PARAMS),
					   (struct mtk_panel_ext *)tbl);
		}
		/* only this private copy carries the boosted values -- every stock
		 * table is left exactly as the vendor wrote it */
		write_dyn(tbl, 1, pll, rate, vfp);
		/* en = 1: "enter MIPI hopping", i.e. take the rate from the active
		 * table's dyn.data_rate (mtk_dsi.c:6465-6468) */
		en = 1;
	} else {
		/*
		 * Leaving the 144Hz mode has to be a real "leave MIPI hopping":
		 * mtk_dsi_clk_change(dsi, 0) takes the *else* branch, asks
		 * mtk_dsi_default_rate() for the stock rate and clears
		 * dsi->mipi_hopping_sta (mtk_dsi.c:6448, 6469-6471) -- which is also
		 * what makes mtk_dsi_calc_vdo_timing() program the mode's own
		 * porches again instead of the (zero) dyn ones.
		 *
		 * Passing 1 here, as this module did until build 26, is a silent
		 * no-op: with a stock table the en=1 branch reads dyn.data_rate,
		 * which is 0, hits "data_rate is 0" and returns -- *after* having
		 * set mipi_hopping_sta = 1.  Measured on the device after switching
		 * 144 -> 120:  data_rate=1394  d_rate=0  hopping=1  link=1162
		 * i.e. the panel was left running on the boosted link in a mode the
		 * PHY was never provisioned for, with the module reporting success.
		 * That is the constant frame dropping that only re-selecting 144Hz
		 * cleared.
		 */
		en = 0;
	}

	/*
	 * mtk_dsi_clk_change() refuses to do anything at all unless the *active*
	 * table has dyn.switch_en == 1 (mtk_dsi.c:6450).  While 144Hz is selected
	 * the active table is our private copy, which has it set; on the way back
	 * the panel driver has already pointed ext->params at a stock table, where
	 * the vendor leaves switch_en at 0.  Flip that one bit for the call and
	 * put it straight back: pll_clk/data_rate/vfp and every porch stay exactly
	 * as the vendor wrote them, so 30/60/90/120 remain bit-for-bit stock.
	 */
	{
		void *cur = NULL;
		void *p = NULL;
		u32 saved_en = 0;
		bool flipped = false;

		if (state.ext &&
		    !kn_read(&cur, (char *)state.ext + PLF110_EXT_OFF_PARAMS,
			     sizeof(cur)) && cur) {
			p = (char *)cur + PLF110_DYN_OFF_SWITCH_EN;
			saved_en = kn_read32(p);
			if (!saved_en) {
				WRITE_ONCE(*(u32 *)p, 1);
				flipped = true;
			}
		}

		ret = io_cmd_checked(PLF110_IO_MIPI_HOPPING, &en);

		if (flipped)
			WRITE_ONCE(*(u32 *)p, saved_en);
	}

	if (ret) {
		/* No fake success: the switch did not happen, so the link is still
		 * where it was and link_rate has to keep saying so.  (A refused
		 * call latches, and the module stops touching the link from here
		 * on -- see io_cmd_resolve().) */
		pr_err("link switch refused at mode change\n");
		return;
	}

	/*
	 * And verify what the DSI really did, because "the call returned 0" is
	 * not the same as "the PLL moved": dsi->data_rate is the live rate, and
	 * mipi_hopping_sta tells which timing source MTK will use from now on.
	 * A mismatch is reported instead of being papered over.
	 */
	live = kn_read32((char *)state.dsi + PLF110_DSI_OFF_DATA_RATE);
	hop = kn_read32((char *)state.dsi + PLF110_DSI_OFF_HOPPING);

	/*
	 * Success is not "the rate equals a constant we guessed": mtk_dsi_default_rate()
	 * may legitimately hand back a *per-mode* rate (the vendor's dynamic-MIPI
	 * feature lets the low-refresh modes run on their own rate, e.g. below the
	 * 1162 of 120Hz), and that is its business.  What must hold is that the
	 * boosted rate is gone and MIPI hopping is off.
	 */
	if (boost) {
		if (live != READ_ONCE(g_data_rate) || !hop) {
			pr_err("boost did not take: dsi->data_rate=%u hopping=%u\n",
			       live, hop);
			state.link_rate = live;
			state.boosted = (live == READ_ONCE(g_data_rate));
			return;
		}
		state.boosted = true;
	} else {
		if (hop || live == READ_ONCE(g_data_rate)) {
			pr_err("link switch did not take: dsi->data_rate=%u "
			       "hopping=%u (wanted stock)\n", live, hop);
			state.link_rate = live;
			state.boosted = true;
			return;
		}
		state.boosted = false;
	}

	state.link_rate = live;
	TRACE("link %u -> %u Mbps/lane (%s, hopping=%u)\n", before, live,
	      boost ? "144Hz mode active" : "stock modes", hop);
}


/* ---------------------------------------------------------------- */
/* io_cmd plumbing                                                  */
/* ---------------------------------------------------------------- */

/*
 * Every call this module makes into foreign code goes through the kernel's
 * own dispatch table (ddp_comp->funcs->io_cmd) and never through a raw
 * function address.  Reason: a raw address may point at a function that
 * clang gave no KCFI typeid prefix (a static helper that is only ever called
 * directly, e.g. mtk_dsi_clk_change), and the indirect call check would then
 * compare our expected typeid against whatever instruction happens to sit in
 * the 4 bytes before the entry -> brk #0x8228 -> cfi_handler -> die ->
 * panic/reboot.  That is exactly what happened on 09-23.
 *
 * ddp_comp_funcs::io_cmd is a table entry, so every mtk_*_io_cmd does carry
 * a typeid (0xfa2253b1 for all of them).  We re-check that word before every
 * call and refuse to call when it does not match, so any future ABI drift
 * degrades into "module stays inert and logs" instead of a reboot loop.
 */
static bool io_cmd_verified;	/* typeid check passed at least once */
static bool io_cmd_refused;	/* typeid check failed; already logged */
static unsigned int publish_logs;	/* bounded publish-check logging */
static unsigned int hotplug_kicks;	/* bounded re-probe kicks */

static int io_cmd_resolve(plf110_io_cmd_fn *out, u32 *typeid_out)
{
	struct mtk_ddp_comp *comp = (struct mtk_ddp_comp *)state.dsi;
	void *funcs;
	plf110_io_cmd_fn fn;
	u32 typeid;

	if (!comp)
		return -ENODEV;
	if (kn_read(&funcs, (char *)comp + PLF110_COMP_OFF_FUNCS,
		    sizeof(funcs)) || !funcs)
		return -ENODEV;
	if (kn_read(&fn, (char *)funcs + PLF110_FUNCS_OFF_IO_CMD,
		    sizeof(fn)) || !fn || (unsigned long)fn < PAGE_SIZE)
		return -ENODEV;
	if (kn_read(&typeid, (char *)fn - sizeof(typeid), sizeof(typeid)))
		return -EFAULT;

	if (typeid_out)
		*typeid_out = typeid;
	if (typeid != PLF110_KCFI_IO_CMD) {
		if (!io_cmd_refused) {
			WRITE_ONCE(io_cmd_refused, true);
			pr_err("io_cmd typeid 0x%08x != 0x%08x (fn=%px); "
			       "refusing every io_cmd, module stays inert\n",
			       typeid, PLF110_KCFI_IO_CMD, fn);
		}
		return -EPROTO;
	}
	WRITE_ONCE(io_cmd_verified, true);
	if (out)
		*out = fn;
	return 0;
}

static int io_cmd_checked(int cmd, void *params)
{
	plf110_io_cmd_fn fn;
	int ret;

	ret = io_cmd_resolve(&fn, NULL);
	if (ret)
		return ret;
	fn((struct mtk_ddp_comp *)state.dsi, NULL,
	   (enum mtk_ddp_io_cmd)cmd, params);
	return 0;
}

static void io_cmd(int cmd, void *params)
{
	(void)io_cmd_checked(cmd, params);
}

/*
 * Drive a connector probe from our own context.  Caller must hold
 * dev->mode_config.mutex (drm_helper_probe_single_connector_modes requires it,
 * and MTK's DSI_FILL_MODE_BY_CONNETOR io_cmd does the same thing at
 * mtk_dsi.c:12498).  This is the deterministic path for injection: the probe
 * runs the panel's get_modes, where our kretprobe adds the 144Hz mode.
 */
static int force_probe(struct drm_connector *conn)
{
	if (!conn)
		return -ENODEV;
	return drm_helper_probe_single_connector_modes(conn, 0, 0);
}

/* read the io_cmd callee's KCFI typeid without touching the refusal latch */
static u32 io_cmd_typeid(void)
{
	struct mtk_ddp_comp *comp = (struct mtk_ddp_comp *)state.dsi;
	void *funcs;
	plf110_io_cmd_fn fn;

	if (!comp)
		return 0;
	if (kn_read(&funcs, (char *)comp + PLF110_COMP_OFF_FUNCS, sizeof(funcs)) ||
	    !funcs)
		return 0;
	if (kn_read(&fn, (char *)funcs + PLF110_FUNCS_OFF_IO_CMD, sizeof(fn)) ||
	    !fn)
		return 0;
	return kn_read32((char *)fn - sizeof(u32));
}

static void rebuild_driver_modes(void)
{
	if (!state.dsi || !state.crtc)
		return;
	io_cmd(PLF110_IO_AVAIL_MODES, state.crtc);
	io_cmd(PLF110_IO_SCALING_MAPPING, state.crtc);
	io_cmd(PLF110_IO_FILL_PROP_CAPS, state.crtc);
}

static void notify_mode_change(void)
{
	if (state.dev)
		drm_kms_helper_hotplug_event(state.dev);
}

/* ---------------------------------------------------------------- */
/* mode injection                                                   */
/* ---------------------------------------------------------------- */

/*
 * DRM marks every existing mode MODE_STALE before a probe and prunes the stale
 * ones at the end of it, so *during* a fill the list holds stale entries next
 * to the freshly added ones.  Counting those stale entries is what broke the
 * first on-device attempt: has_144_mode() saw last fill's copy of our own mode
 * and skipped the re-injection, while the count the injection gate compared
 * against was inflated to stale+fresh.  Every count below therefore ignores
 * stale entries -- this was the "no 144Hz" bug of 2026-09-23 (2nd round).
 */
static bool mode_is_live(const struct drm_display_mode *m)
{
	int status = 0;

	if (!m)
		return false;
	if (kn_read(&status, &m->status, sizeof(status)))
		return false;
	return status != MODE_STALE;
}

static unsigned int count_modes(struct drm_connector *conn)
{
	struct drm_display_mode *m;
	unsigned int n = 0, stale = 0;

	list_for_each_entry(m, &conn->modes, head) {
		if (mode_is_live(m))
			n++;
		else
			stale++;
	}
	WRITE_ONCE(state.stale_modes, stale);
	WRITE_ONCE(state.raw_modes, n + stale);
	return n;
}

/*
 * 这个帧率是不是「本步注入的高频模式」。用于把 145/160/165 从「144 那条」里摘出
 * 去：老代码用 refresh >= 144 找注入的模式（mode165 会把那条重定时到 165），
 * 第 2 步之后 165 可能是独立注入的一条，不区分的话 has_144_mode() 会在只有 165、
 * 没有 144 时返回真，144 就再也补不回来了。
 * mode165 在 hi_enable=1 时已被拒绝（见 mode165_set），所以这里不会和老的
 * 「重定时到 165」撞车。
 */
/* 帧率对应的 hi 槽位；不是高频档返回 -1 */
static int hi_slot_for_fps(unsigned int rate)
{
	int i;

	for (i = 0; i < PLF110_HI_SLOTS; i++)
		if (plf110_hi_rates[i].rate == rate)
			return i;
	return -1;
}

static bool hi_rate_is_live(unsigned int rate)
{
	int i;

	for (i = 0; i < PLF110_HI_SLOTS; i++)
		if (state.hi_mode_live[i] && plf110_hi_rates[i].rate == rate)
			return true;
	return false;
}

/* the live high-rate entry (>=144Hz), or NULL */
static struct drm_display_mode *find_144_mode(struct drm_connector *conn)
{
	struct drm_display_mode *m;

	if (!conn)
		return NULL;
	list_for_each_entry(m, &conn->modes, head) {
		unsigned int r;

		if (!mode_is_live(m))
			continue;
		r = mode_refresh(m);
		if (r < 144 || hi_rate_is_live(r))
			continue;
		return m;
	}
	return NULL;
}

static bool has_144_mode(struct drm_connector *conn)
{
	return find_144_mode(conn) != NULL;
}

/* Bounded diagnostic: dump the mode list (index/refresh/status) a few times, so
 * an on-device problem can be read straight out of the exported log. */
static void log_mode_list(const char *tag, struct drm_connector *conn)
{
	static unsigned int budget = 16;
	struct drm_display_mode *m;
	char buf[192];
	int n;
	unsigned int i = 0;

	if (!budget || !conn)
		return;
	budget--;
	n = scnprintf(buf, sizeof(buf), "%s: avail=%u modes=", tag,
		      state.crtc ? kn_read32((char *)state.crtc +
					     PLF110_CRTC_OFF_AVAIL_MODES_NUM)
				 : 0);
	list_for_each_entry(m, &conn->modes, head) {
		int status = 0;
		u32 type = kn_read32((char *)m +
				     offsetof(struct drm_display_mode, type));

		kn_read(&status, &m->status, sizeof(status));
		n += scnprintf(buf + n, sizeof(buf) - (size_t)n,
			       " [%u r=%u st=%d%s]", i++, mode_refresh(m),
			       status,
			       (type & DRM_MODE_TYPE_PREFERRED) ? "P" : "");
		if (n > (int)sizeof(buf) - 24)
			break;
	}
	pr_info("%s\n", buf);
}

/*
 * Where our entry has to sit in connector->modes.
 *
 * Position is not cosmetic here, it *is* the mode index the whole display stack
 * agrees on:
 *  - drm_mode_getconnector() copies connector->modes to userspace in list order
 *    (drm_connector.c:2724), and the HWC HAL turns that order into its display
 *    config ids;
 *  - DSI_SET_CRTC_AVAIL_MODES builds crtc->avail_modes[] and crtc->panel_params[]
 *    from the very same order, one ext_param_get() call per index
 *    (mtk_dsi.c:13046-13057).
 *
 * And that index has to stay put: the HAL reads the list once, a few seconds
 * into the boot, then caches the ids.  A mode simply appended to the tail would
 * sit last for that first scan but *second* after any later probe, because
 * drm_helper_probe_single_connector_modes() ends with drm_mode_sort()
 * (drm_probe_helper.c:641) and drm_mode_compare() (drm_modes.c:1365) orders by
 * PREFERRED first, then resolution, then descending vrefresh -- 144Hz outranks
 * every stock mode.
 *
 * The panel marks exactly one mode PREFERRED: the 120Hz one
 * (aa600_p_3_a0025_vdo_panel.c:1542, mode[2] = disp_mode_120Hz).  Keeping our
 * entry immediately behind it is therefore not a compromise: it is exactly
 * where the kernel's own sort puts it, so the first scan and every later scan
 * agree, the stock index 0 stays the default timing the DSI driver uses
 * (DSI_GET_TIMING returns list_first_entry(), mtk_dsi.c:12493), and the stock
 * modes 30/60/90/120 stay contiguous.
 *
 * Returns the resulting index.
 */
static unsigned int place_144_mode(struct drm_connector *conn,
				   struct drm_display_mode *me)
{
	struct drm_display_mode *m, *last_pref = NULL;
	unsigned int idx = 0;

	if (!conn || !me)
		return 0;

	list_for_each_entry(m, &conn->modes, head) {
		if (kn_read32((char *)m + offsetof(struct drm_display_mode, type)) &
		    DRM_MODE_TYPE_PREFERRED)
			last_pref = m;
	}

	if (last_pref && last_pref != me &&
	    me->head.prev != &last_pref->head)
		list_move(&me->head, &last_pref->head);

	list_for_each_entry(m, &conn->modes, head) {
		if (m == me)
			break;
		idx++;
	}
	return idx;
}

/* gfp must be GFP_ATOMIC when called from the kretprobe context */
static int add_144_mode(struct drm_connector *conn, gfp_t gfp)
{
	struct drm_display_mode *mode;

	if (has_144_mode(conn))
		return 0;

	mode = kmalloc(sizeof(*mode), gfp);
	if (!mode)
		return -ENOMEM;
	memcpy(mode, &plf110_mode_144, sizeof(*mode));
	INIT_LIST_HEAD(&mode->head);
	mode->status = MODE_OK;
	drm_mode_set_name(mode);

	/*
	 * Straight into connector->modes -- NOT into probed_modes.
	 *
	 * This is the fix for "144Hz only shows up after the display stack has
	 * been restarted".  drm_helper_probe_single_connector_modes() is the
	 * connector's .fill_modes, and drm_mode_getconnector() calls it *inside*
	 * DRM_IOCTL_MODE_GETCONNECTOR whenever userspace asks for the mode count
	 * (drm_connector.c:2708); it copies connector->modes out immediately
	 * afterwards, in the same ioctl and under the same mode_config.mutex
	 * (drm_connector.c:2724).  drm_mode_probed_add() only fills probed_modes,
	 * which drm_connector_list_update() merges into modes on the *next* probe
	 * (drm_modes.c:1411) -- and for the HWC HAL there is no next probe.
	 * Measured on this device: the fill at t+8s reported count=4, the fill at
	 * t+13s reported 5, and the HAL had already cached the 4.
	 */
	list_add_tail(&mode->head, &conn->modes);
	WRITE_ONCE(state.mode_index, place_144_mode(conn, mode));
	state.injections++;
	TRACE("144Hz injected into connector->modes at index %u (total %lu)\n",
	      state.mode_index, state.injections);
	return 1;
}

/*
 * The "ticket": a second copy of the mode in connector->probed_modes.
 *
 * A probe starts by marking *every* entry of connector->modes MODE_STALE, and
 * ends with drm_mode_prune_invalid(dev, &connector->modes, true)
 * (drm_probe_helper.c:614), which frees every entry that is still not MODE_OK.
 * The only thing that turns one back into MODE_OK is
 * drm_connector_list_update(): a probed mode that matches an existing entry
 * copies itself over it and is then destroyed (drm_modes.c:1411-1459).  The
 * panel's own modes get that treatment for free, because its .get_modes() adds
 * them on every probe; our entry has no such source, so without a ticket it is
 * stale at the next probe, pruned, and freed -- and if it happens to be the
 * active mode at that moment the CRTC is left holding a freed
 * drm_display_mode.  That is not theory: it is the freeze/reboot and the
 * "144Hz disappeared again" reports of 2026-09-23, and it strikes on the first
 * re-probe (screen off/on, ESD recovery, any HWC re-enumeration).
 *
 * One ticket per probe is enough, so ticket_pending (cleared by fill_entry,
 * i.e. at the start of each probe) bounds the list.  A ticket that finds no
 * match is simply moved into modes by drm_connector_list_update(), and a second
 * one would then just merge its type bits into that entry.
 */
static void add_144_ticket(struct drm_connector *conn, gfp_t gfp)
{
	struct drm_display_mode *mode;

	if (!conn || READ_ONCE(state.ticket_pending))
		return;

	mode = kmalloc(sizeof(*mode), gfp);
	if (!mode)
		return;
	memcpy(mode, &plf110_mode_144, sizeof(*mode));
	INIT_LIST_HEAD(&mode->head);
	mode->status = MODE_OK;
	drm_mode_set_name(mode);
	drm_mode_probed_add(conn, mode);
	WRITE_ONCE(state.ticket_pending, true);
	state.tickets++;
}

/*
 * Keep the mode in the list, in the right place, and guarded for the next
 * probe.  Called from the probe-completion hook and from publish_modes().
 * Returns 1 when the mode was newly added.
 */
static int ensure_144_mode(struct drm_connector *conn, gfp_t gfp)
{
	struct drm_display_mode *me;
	int added;

	if (!conn)
		return 0;

	added = add_144_mode(conn, gfp);
	me = find_144_mode(conn);
	if (me)
		WRITE_ONCE(state.mode_index, place_144_mode(conn, me));
	add_144_ticket(conn, gfp);
	return added;
}

/* ---------------------------------------------------------------- */
/* v8.0 第 2 步：145 / 160 / 165 三个高频模式的注入                  */
/* ---------------------------------------------------------------- */

/*
 * 只在 hi_enable=1 且三份参数表副本（第 1 步）都就绪时才注入。
 *
 * 为什么不先注入、等参数表到了再说：没有参数表的模式出现在列表里，框架一切过去
 * 就会因为驱动取不到 mtk_panel_params 而回退 120（2026-11-13 实测），用户看到的是
 * 「切 165 闪一下又回 120」。所以宁可整个高频档都不出现。
 */
static bool hi_modes_ready(void)
{
	int i;

	if (!READ_ONCE(hi_enable))
		return false;
	for (i = 0; i < PLF110_HI_SLOTS; i++)
		if (!state.hi_ext_ready[i])
			return false;
	return true;
}

static struct drm_display_mode *find_hi_mode(struct drm_connector *conn,
					     unsigned int rate)
{
	struct drm_display_mode *m;

	if (!conn)
		return NULL;
	list_for_each_entry(m, &conn->modes, head) {
		if (mode_is_live(m) && mode_refresh(m) == rate)
			return m;
	}
	return NULL;
}

/*
 * 把一条高频模式挪到 PREFERRED（120Hz）条目后面 —— 和 place_144_mode() 同一个
 * 理由：drm_mode_sort() 排的是「PREFERRED 优先、同分辨率按 vrefresh 降序」，
 * 而 145 → 160 → 165 依次插到 PREFERRED 后面，最终正好落成
 * 120, 165, 160, 145, 144, 90, 60, 30 —— 就是内核自己排完的样子。
 * 顺序稳，索引才稳：HWC 的 display id 和 crtc->avail_modes[]/panel_params[] 都按
 * 索引对齐，第一次枚举与后续探测必须一致（README 里 2026-09-23 的教训）。
 */
static unsigned int place_hi_mode(struct drm_connector *conn,
				  struct drm_display_mode *me)
{
	struct drm_display_mode *m;
	unsigned int idx = 0;

	if (!conn || !me)
		return 0;

	/*
	 * v8.0：高频模式一律排到表尾（和作者 lenluxue 的 move_slot_to_tail 一致）。
	 *
	 * 为什么不能像 144 那样插在 PREFERRED 后面：那样会把厂商的 stock 模式整体
	 * 往后挤（90 从 2 变 7、60 从 3 变 8、30 从 4 变 9），而 MTK 自己的
	 * mtk_dsi_mode_change_index() 是按索引查表的 —— 实测 dmesg 里开始出现
	 * 「not support dst mode:2 / :4 / :6」，切换要么被拒、要么面板掉回 120。
	 * 排到表尾后 stock 索引保持 0..4 不变，高频档落在 5..N。
	 *
	 * drm_mode_sort() 每次探测都会把它们按 vrefresh 降序排到前面，所以这个函数
	 * 必须由 ensure_hi_modes() 在每次探测结束后再调一次（fill_ret 就在排序之后）。
	 */
	if (me->head.prev != &conn->modes) {
		list_move_tail(&me->head, &conn->modes);
	}

	list_for_each_entry(m, &conn->modes, head) {
		if (m == me)
			break;
		idx++;
	}
	return idx;
}

/* gfp must be GFP_ATOMIC when called from the kretprobe context */
static int add_hi_mode(struct drm_connector *conn, int slot, gfp_t gfp)
{
	const struct plf110_hi_rate *hr = &plf110_hi_rates[slot];
	struct drm_display_mode *mode;

	if (!conn || find_hi_mode(conn, hr->rate))
		return 0;

	mode = kmalloc(sizeof(*mode), gfp);
	if (!mode)
		return -ENOMEM;
	memcpy(mode, &plf110_hi_modes[slot], sizeof(*mode));
	INIT_LIST_HEAD(&mode->head);
	mode->status = MODE_OK;
	drm_mode_set_name(mode);

	/* 与 144 完全一样的理由：直接进 modes，不走 probed_modes（见 add_144_mode） */
	list_add_tail(&mode->head, &conn->modes);
	place_hi_mode(conn, mode);
	WRITE_ONCE(state.hi_mode_live[slot], true);
	state.hi_injections++;
	TRACE("%uHz mode injected at index %u (total %lu)\n", hr->rate,
	      state.hi_mode_index[slot], state.hi_injections);
	return 1;
}

/* 每个高频模式一张 ticket，否则下一次探测会把它标 STALE 后 prune 掉 */
static void add_hi_ticket(struct drm_connector *conn, int slot, gfp_t gfp)
{
	const struct plf110_hi_rate *hr = &plf110_hi_rates[slot];
	struct drm_display_mode *mode;

	if (!conn || READ_ONCE(state.hi_ticket_pending[slot]))
		return;

	mode = kmalloc(sizeof(*mode), gfp);
	if (!mode)
		return;
	memcpy(mode, &plf110_hi_modes[slot], sizeof(*mode));
	INIT_LIST_HEAD(&mode->head);
	mode->status = MODE_OK;
	drm_mode_set_name(mode);
	drm_mode_probed_add(conn, mode);
	WRITE_ONCE(state.hi_ticket_pending[slot], true);
	state.tickets++;
}

/*
 * 统一数一遍三条高频模式此刻的真实索引。
 *
 * 不能在插入的循环里顺手记：145 挪到 index 1 之后，160 也挪到 1，145 就被挤到 2
 * 了 —— 第一版就是这么把三条全记成 1 的。所以顺序全部排完之后再走一遍列表。
 * 只数 live 条目（探测进行中会有 STALE 的影子条目，它们不进 avail_modes[]）。
 */
static void hi_reindex(struct drm_connector *conn)
{
	struct drm_display_mode *m;
	unsigned int idx = 0;
	int i;

	if (!conn)
		return;
	list_for_each_entry(m, &conn->modes, head) {
		unsigned int r;

		if (!mode_is_live(m))
			continue;
		r = mode_refresh(m);
		for (i = 0; i < PLF110_HI_SLOTS; i++) {
			if (state.hi_mode_live[i] &&
			    plf110_hi_rates[i].rate == r) {
				WRITE_ONCE(state.hi_mode_index[i], idx);
				break;
			}
		}
		idx++;
	}
}

static int ensure_hi_modes(struct drm_connector *conn, gfp_t gfp)
{
	int i, added = 0;

	if (!conn || !hi_modes_ready())
		return 0;

	/*
	 * 升序走一遍：每次 place_hi_mode() 都把这条挪到 PREFERRED 后面，三条都走完
	 * 结果就是降频序。重复调用是幂等的（顺序与上半句一样）。
	 */
	for (i = 0; i < PLF110_HI_SLOTS; i++) {
		struct drm_display_mode *me;
		int a;

		a = add_hi_mode(conn, i, gfp);
		if (a > 0)
			added += a;
		me = find_hi_mode(conn, plf110_hi_rates[i].rate);
		if (me)
			place_hi_mode(conn, me);
		add_hi_ticket(conn, i, gfp);
	}
	hi_reindex(conn);
	return added;
}

/*
 * 摘掉三个高频模式（hi_enable=0 / 卸载时）。和 144 一样「只 detach 不 free」：
 * 如果其中一条正被 CRTC 的原子状态引用着，kfree 就是 2026-09-23 那次冻结的
 * 来源；泄漏几个 drm_display_mode 是这个取舍里便宜的一边。
 */
static void remove_hi_modes(struct drm_connector *conn)
{
	struct drm_display_mode *m, *tmp;
	unsigned int n = 0;
	int i;

	if (!conn)
		return;

	list_for_each_entry_safe(m, tmp, &conn->modes, head) {
		for (i = 0; i < PLF110_HI_SLOTS; i++) {
			if (mode_refresh(m) != plf110_hi_rates[i].rate)
				continue;
			if (!state.hi_mode_live[i])
				continue;
			list_del(&m->head);
			n++;
			break;
		}
	}
	list_for_each_entry_safe(m, tmp, &conn->probed_modes, head) {
		for (i = 0; i < PLF110_HI_SLOTS; i++) {
			if (mode_refresh(m) != plf110_hi_rates[i].rate)
				continue;
			list_del(&m->head);
			n++;
			break;
		}
	}

	for (i = 0; i < PLF110_HI_SLOTS; i++) {
		WRITE_ONCE(state.hi_ticket_pending[i], false);
		WRITE_ONCE(state.hi_mode_live[i], false);
		WRITE_ONCE(state.hi_mode_index[i], 0);
	}
	if (n)
		pr_info("detached %u injected high-rate mode(s)\n", n);
}

/*
 * Drop our entry on unload.  It is detached but deliberately NOT freed: if it
 * is the active mode the CRTC's atomic state still points at it, and freeing it
 * is exactly the use-after-free that froze a device on 2026-09-23.  A leaked
 * drm_display_mode at rmmod time is the cheap side of that trade.
 *
 * Any ticket still parked in probed_modes has to go too, or the next probe
 * would merge it back into modes and the mode would return after unload.
 */
static void remove_144_mode(struct drm_connector *conn)
{
	struct drm_display_mode *m, *t;
	unsigned int n = 0;

	list_for_each_entry_safe(m, t, &conn->modes, head) {
		if (mode_refresh(m) == 144) {
			list_del(&m->head);
			n++;
		}
	}
	list_for_each_entry_safe(m, t, &conn->probed_modes, head) {
		if (mode_refresh(m) == 144) {
			list_del(&m->head);
			n++;
		}
	}
	WRITE_ONCE(state.ticket_pending, false);
	if (n)
		pr_info("detached %u injected 144Hz mode(s)\n", n);
}

/* ---------------------------------------------------------------- */
/* DSI capture                                                      */
/* ---------------------------------------------------------------- */

static bool capture_valid_dsi(struct mtk_dsi *dsi)
{
	void *ext_addr;
	void *params_addr;
	u32 d_rate;
	u32 fps;

	if (!dsi || (unsigned long)dsi < PAGE_SIZE)
		return false;
	if (kn_read(&ext_addr, (char *)dsi + PLF110_DSI_OFF_EXT,
		    sizeof(ext_addr)))
		return false;
	if (!ext_addr || ext_addr < PAGE_SIZE)
		return false;
	if (kn_read(&params_addr, (char *)ext_addr + PLF110_EXT_OFF_PARAMS,
		    sizeof(params_addr)))
		return false;
	if (!params_addr || params_addr < PAGE_SIZE)
		return false;
	fps = kn_read32((char *)params_addr + PLF110_PARAMS_OFF_VACT_FPS);
	if (fps != 30 && fps != 60 && fps != 90 && fps != 120)
		return false;
	if (kn_read32((char *)params_addr + PLF110_PARAMS_OFF_DATA_RATE) !=
	    PLF110_BASE_DATA_RATE)
		return false;
	d_rate = kn_read32((char *)dsi + PLF110_DSI_OFF_D_RATE);
	if (d_rate != 0)
		return false;

	WRITE_ONCE(state.dsi, dsi);
	WRITE_ONCE(state.ext, (struct mtk_panel_ext *)ext_addr);
	return true;
}

/* ---------------------------------------------------------------- */
/* worker                                                           */
/* ---------------------------------------------------------------- */

static int register_panel_hooks(void);
static int register_ofp_hooks(void);
static void register_iocmd_probe(void);
static void register_vblank_probe(void);
static void register_param_get_probe(void);
static void frame_stats_reset(unsigned int fps);

/* how often the post-boot re-notify chain runs, and how far apart */
#define PLF110_NOTIFY_FIRST_MS	6000
#define PLF110_NOTIFY_MS	5000
#define PLF110_NOTIFY_TRIES	8

/*
 * Make userspace see the 144Hz mode, and make the kernel able to use it.
 *
 * Caller must hold state.lock; we take mode_config.mutex here.
 * Returns true when something was published or a probe kick was raised.
 */
static bool publish_modes(void)
{
	unsigned int count, stale;
	u32 avail;
	int added = 0;
	bool publish = false;
	bool kick = false;

	if (!state.dsi || !state.crtc || !state.conn || !state.ext_144_ready)
		return false;

	/*
	 * v7.4.2: never advertise the 144Hz mode before the panel flavour has been
	 * cross-checked against this firmware's panel driver.  Without that proof
	 * no panel hooks are registered, so a mode advertised anyway could be
	 * selected by userspace while the panel driver keeps using its stock
	 * (120Hz) parameters -- exactly the black/garbled screen case.  Stay
	 * invisible until the structure is proven.
	 */
	if (!READ_ONCE(state.panel_verified))
		return false;

	mutex_lock(&state.dev->mode_config.mutex);

	count = count_modes(state.conn);
	stale = READ_ONCE(state.stale_modes);

	/*
	 * If our mode is missing, drive a connector probe ourselves before
	 * doing anything else.  MTK does exactly this in the
	 * DSI_FILL_MODE_BY_CONNETOR io_cmd (mtk_dsi.c:12498) with
	 * mode_config.mutex held, and we hold it here too.  The probe runs the
	 * panel's get_modes, where our kretprobe adds the 144Hz mode, so
	 * injection no longer depends on userspace or on a hotplug happening to
	 * trigger a probe.
	 */
	if (!has_144_mode(state.conn) && !stale) {
		state.probes_forced++;
		force_probe(state.conn);
		count = count_modes(state.conn);
		stale = READ_ONCE(state.stale_modes);
		TRACE("forced probe #%u -> count=%u stale=%u has144=%u\n",
		      state.probes_forced, count, stale,
		      has_144_mode(state.conn));
	}

	if (!has_144_mode(state.conn))
		added = ensure_144_mode(state.conn, GFP_KERNEL);
	/*
	 * v8.0 第 2 步：hi_enable=1 时补注入 145/160/165（开机、启用开关、上一轮
	 * 探测漏掉都会走到这里）；hi_enable=0 时 ensure_hi_modes() 立即返回 0，
	 * 144 及以下的路径与 v7.6.1 完全一致。
	 */
	if (hi_modes_ready()) {
		int hi_added = ensure_hi_modes(state.conn, GFP_KERNEL);

		if (hi_added > 0)
			added += hi_added;
	}
	if (added > 0)
		count = count_modes(state.conn);
	avail = kn_read32((char *)state.crtc + PLF110_CRTC_OFF_AVAIL_MODES_NUM);

	state.last_count = count;
	state.last_stale = stale;
	state.last_avail = avail;
	state.last_added = added;

	/*
	 * The kernel rebuilds crtc->avail_modes[] from connector->modes inside
	 * DSI_SET_CRTC_AVAIL_MODES (mtk_dsi.c:12969), so a rebuild is what makes
	 * the new mode usable.  Deciding *when* to rebuild is the whole trick:
	 *
	 *  - "added" means our mode just entered the list.  This is the case
	 *    that was missing for a long time: the kernel's array can hold the
	 *    SAME number of entries as a list with a *different* set of modes
	 *    (it was built before we injected), so comparing counts alone says
	 *    "nothing to do" and 144Hz stays invisible.
	 *  - avail != count catches the array simply being behind.
	 *  - published_144 stops a per-probe re-injection from turning into a
	 *    hotplug loop: once our mode is in the kernel's array, later probes
	 *    re-adding a fresh copy need no rebuild.
	 *
	 * Never rebuild while stale duplicates are present: the kernel does not
	 * skip them and would build panel params for dead entries.  A
	 * probe-triggered worker run happens right after, when it is clean.
	 */
	if (!stale) {
		if (added > 0 && !state.published_144)
			publish = true;
		else if (avail != count)
			publish = true;
	}

	if (publish) {
		rebuild_driver_modes();
		WRITE_ONCE(state.avail_count, count);
		state.rebuilt = true;
		state.published_144 = true;
		TRACE("published %u modes (avail was %u, stale=%u, added=%d)\n",
		      count, avail, stale, added);
		pr_info("published %u modes (avail was %u, stale=%u, added=%d)\n",
			count, avail, stale, added);
	} else if (!has_144_mode(state.conn) && hotplug_kicks < 6) {
		hotplug_kicks++;
		kick = true;
		TRACE("mode missing; kicked probe #%u\n", hotplug_kicks);
		pr_info("no 144Hz in the mode list yet; kicked probe #%u\n",
			hotplug_kicks);
	} else {
		publish_logs++;
		if (publish_logs <= 8) {
			TRACE("check count=%u stale=%u avail=%u added=%d "
			      "published=%u -> no rebuild\n", count, stale, avail,
			      added, state.published_144);
		}
	}

	mutex_unlock(&state.dev->mode_config.mutex);
	if (publish || kick)
		notify_mode_change();
	return publish || kick;
}

/*
 * Post-boot re-notify chain.
 *
 * The kernel exposes the new mode immediately, but userspace is the one that
 * has to re-enumerate the connector, and SurfaceFlinger only does that when it
 * sees a hotplug uevent.  Our first hotplug is raised a few seconds into the
 * boot, i.e. possibly before SurfaceFlinger's uevent listener is up -- which is
 * exactly what happened on 2026-09-23: the kernel connector listed 144Hz while
 * SurfaceFlinger still only knew the four stock modes.  So repeat the
 * notification a few times, repairing the mode list each round.
 */
static void notify_worker(struct work_struct *work)
{
	(void)work;
	if (READ_ONCE(state.exiting))
		return;

	mutex_lock(&state.lock);
	if (!READ_ONCE(dry_run)) {
		if (state.dsi && state.slot_count)
			update_link();
		(void)publish_modes();
	}
	mutex_unlock(&state.lock);

	if (!READ_ONCE(dry_run))
		notify_mode_change();

	state.notify_tries++;
	TRACE("re-notify #%d (hotplug raised)\n", state.notify_tries);
	if (state.notify_tries < PLF110_NOTIFY_TRIES)
		queue_delayed_work_on(WORK_CPU_UNBOUND, system_wq,
				      &state.notify_dwork,
				      msecs_to_jiffies(PLF110_NOTIFY_MS));
}

static void worker(struct work_struct *work)
{
	struct mtk_dsi *dsi;
	void *cur_params;

	if (READ_ONCE(state.exiting))
		return;

	dsi = READ_ONCE(state.dsi);
	if (dsi && !READ_ONCE(state.captured)) {
		WRITE_ONCE(state.captured, true);
		state.captures++;
		if (!kn_read(&state.crtc, (char *)dsi + PLF110_COMP_OFF_MTK_CRTC,
			     sizeof(state.crtc)))
			pr_info("captured dsi=%px crtc=%px\n", dsi, state.crtc);
	}

	mutex_lock(&state.lock);

	/*
	 * Self-heal the anchor.  A module (re)load that happens long after the
	 * panel probe ran -- the service loop re-loading the module after a
	 * manual rmmod, for instance -- never sees the probe we hook, so
	 * lcm_get_modes was never captured and the module would stay read-only
	 * forever.  struct mtk_dsi still points at the bound panel, so resolve
	 * the anchor from there.
	 */
	if (!READ_ONCE(state.panel_anchor) && dsi) {
		struct drm_panel *bound = NULL;

		if (!kn_read(&bound, (char *)dsi + PLF110_DSI_OFF_PANEL,
			     sizeof(bound)) && bound &&
		    !resolve_panel_module(bound))
			pr_info("panel anchor re-resolved from dsi->panel=%px\n",
				bound);
	}

	if (state.panel_anchor && state.ext && !state.panel_verified)
		verify_panel_flavor();

	/* import all four stock tables from crtc->panel_params[] */
	if (state.crtc && !state.params_imported) {
		import_kernel_params();
		if (state.slot_count)
			state.params_imported = true;
	}

	/* capture the params table of the mode that is active right now */
	if (state.ext && !kn_read(&cur_params,
				  (char *)state.ext + PLF110_EXT_OFF_PARAMS,
				  sizeof(cur_params)) && cur_params)
		slot_capture(cur_params, false);   /* capture only */

	/*
	 * NOTE: the stock tables are deliberately never patched any more.  The
	 * earlier design rewrote every table's dyn fields and compensated each
	 * stock mode's vfp so the link could stay boosted across refresh-rate
	 * switches; that broke the in-display optical fingerprint (disabling the
	 * module restored it).  Stock modes now run with stock timings on the
	 * stock link, and only the private 144Hz copy carries the boosted values.
	 */

	/* build the private 144Hz table from the captured 120Hz one */
	if (!state.ext_144_ready && !READ_ONCE(dry_run)) {
		int i;

		for (i = 0; i < state.slot_count; i++) {
			if (state.slots[i].fps != 120)
				continue;
			if (kn_read(state.ext_144_buf,
				    (void *)state.slots[i].addr,
				    plf110_params_copy_len()))
				break;
			write_dyn(state.ext_144_buf, 1,
				  READ_ONCE(g_pll_clk), READ_ONCE(g_data_rate),
				  READ_ONCE(g_vfp_144));
			state.ext_144_ready = true;
			pr_info("144Hz params copy built from %uHz table "
				"@0x%lx\n", state.slots[i].fps,
				state.slots[i].addr);
			break;
		}
	}

	if (READ_ONCE(dry_run)) {
		u32 typeid = 0;
		int rc = io_cmd_resolve(NULL, &typeid);

		/* nothing below this point may run while dry_run is set: the
		 * mode injection, the table writes and the PLL switch all live
		 * after it, so a dry run is guaranteed to be inert. */
		if (!state.dry_reported) {
			state.dry_reported = true;
			pr_info("dry run: panel=%s anchor=0x%lx "
				"get_mode_enum=0x%lx param_set=0x%lx slots=%d "
				"io_cmd=%s (0x%08x) (no hardware changes made)\n",
				panel_flavor_str(),
				state.panel_anchor, state.addr_get_mode_enum,
				state.addr_param_set, state.slot_count,
				rc ? "UNSAFE" : "ok", typeid);
		}
		scnprintf(state.status, sizeof(state.status),
			"dry_run=1 captured=%u panel=%s anchor=0x%lx "
			"slots=%d verified=%u io_cmd=%s dtbo=untouched",
			state.captured,
			panel_flavor_str(),
			state.panel_anchor, state.slot_count,
			state.panel_verified, rc ? "UNSAFE" : "ok");
		mutex_unlock(&state.lock);
		return;
	}

	/*
	 * v8.0 第 1 步：hi_enable=1 时补建 145/160/165 三份参数表副本。
	 * 开机时 hi_enable 参数可能在面板捕获之前就被写入，这里保证捕获完成
	 * 之后一定会补上；hi_enable=0（默认）时这一段一次都不执行。
 * 放在 dry_run 的早退之后，dry_run 仍然保证「连表都不建」。
	 */
	if (READ_ONCE(hi_enable) && state.slot_count) {
		int hi;

		for (hi = 0; hi < PLF110_HI_SLOTS; hi++)
			if (!state.hi_ext_ready[hi])
				break;
		if (hi < PLF110_HI_SLOTS)
			hi_build_tables_locked();
	}

	if (state.dsi && state.slot_count)
		update_link();

	if (state.panel_verified && !state.panel_hooks_ready) {
		int ret = register_panel_hooks();

		if (ret)
			pr_err("panel hooks failed: %d\n", ret);
	}

	/* the fingerprint workaround, retried while the display module settles */
	if (!READ_ONCE(dry_run)) {
		if (!state.ofp_hooks_ready && state.ofp_retry < 8) {
			state.ofp_retry++;
			if (!register_ofp_hooks())
				state.ofp_retry = 0;
		}
		/* v8.1：开机就把 AOD 入口的 probe 装上（ofp_aod 默认 0，则不装） */
		if (READ_ONCE(ofp_aod) && !state.aod_hooks_ready)
			arm_aod_probe();
		register_iocmd_probe();
		register_vblank_probe();
		register_param_get_probe();
	}

	(void)publish_modes();

	scnprintf(state.status, sizeof(state.status),
		"installed=%u captured=%u verified=%u imported=%u patched=%u "
		"boosted=%u rebuilt=%u modes=%u avail=%u slots=%d doze=%u "
		"rate=%u dtbo=untouched",
		state.rebuilt, state.captured, state.panel_verified,
		state.params_imported, state.patched, state.boosted,
		state.rebuilt, state.avail_count, state.avail_count,
		state.slot_count, state.doze_active, state.link_rate);

	mutex_unlock(&state.lock);
}

/* ---------------------------------------------------------------- */
/* capture hooks (mediatek-drm symbols, unique)                     */
/* ---------------------------------------------------------------- */

static int porch_pre(struct kprobe *p, struct pt_regs *regs)
{
	struct mtk_dsi *dsi = (struct mtk_dsi *)regs->regs[0];

	(void)p;
	if (!dsi)
		return 0;
	if (READ_ONCE(state.dsi) == dsi)
		return 0;
	if (capture_valid_dsi(dsi))
		schedule_work(&state.work);
	return 0;
}

struct pex_data {
	struct mtk_dsi *dsi;
};

static int pex_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct pex_data *d = (struct pex_data *)ri->data;

	d->dsi = (struct mtk_dsi *)regs->regs[0];
	return 0;
}

static int pex_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct pex_data *d = (struct pex_data *)ri->data;

	(void)regs;
	if (!d->dsi || READ_ONCE(state.dsi) == d->dsi)
		return 0;
	if (capture_valid_dsi(d->dsi))
		schedule_work(&state.work);
	return 0;
}

/*
 * Put the 144Hz mode into the connector, always in the position the kernel's own
 * sort would pick (see place_144_mode()).
 *
 * Called from the probe-completion hook, i.e. after the vendor panel driver has
 * added its own modes, which is the right moment: the 144Hz entry then becomes
 * the first non-preferred mode of the list, and the stock 120Hz entry keeps both
 * the index the HAL already knows and its role as the default timing.
 */
static void inject_144_early(struct drm_connector *conn)
{
	if (!conn || READ_ONCE(dry_run) || READ_ONCE(io_cmd_refused))
		return;
	if (READ_ONCE(state.conn) && state.conn != conn)
		return;
	if (!READ_ONCE(state.conn)) {
		WRITE_ONCE(state.conn, conn);
		TRACE("connector captured: %px\n", conn);
	}
	/*
	 * Append only -- NEVER remove here.
	 *
	 * Removing the mode in this path (an earlier build did) is a
	 * use-after-free: while the 144Hz mode is the active one, the CRTC's
	 * atomic state holds a pointer to this very drm_display_mode, so
	 * kfree()ing it leaves the DRM core dereferencing freed memory --
	 * observed on a device as a freeze and reboot.  Keeping the entry alive is
	 * the ticket's job (see add_144_ticket()).
	 */
	(void)ensure_144_mode(conn, GFP_ATOMIC);

	/*
	 * v8.0：模板 clock 才是真值。探测结束时的 ticket 合并会用旧的
	 * drm_display_mode 覆盖我们刚重定时的那份副本（方案 A 的重定时就是这样被
	 * 撤销的：hi_target 改完 150，下一次探测又变回 144）。这里每次探测后
	 * 都按模板校正一次，保证框架手里那条永远是当前目标档。
	 */
	{
		struct drm_display_mode *me = find_144_mode(conn);

		if (me && kn_read32(&me->clock) != (u32)plf110_mode_144.clock) {
			WRITE_ONCE(me->clock, plf110_mode_144.clock);
			drm_mode_set_name(me);
			TRACE("injected mode clock re-synced to %u kHz\n",
			      (unsigned int)plf110_mode_144.clock);
		}
	}
	/* v8.0 第 2 步：hi_enable=1（且参数表副本就绪）时同时注入 145/160/165，
	 * 否则这里一行都不做 */
	(void)ensure_hi_modes(conn, GFP_ATOMIC);
}

static int detect_pre(struct kprobe *p, struct pt_regs *regs)
{
	struct drm_connector *conn = (struct drm_connector *)regs->regs[0];

	(void)p;
	if (!conn)
		return 0;
	if (!READ_ONCE(state.dev))
		WRITE_ONCE(state.dev, conn->dev);
	schedule_work(&state.work);
	return 0;
}

struct pgm_data {
	struct drm_panel *panel;
	struct drm_connector *conn;
};

static int pgm_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct pgm_data *d = (struct pgm_data *)ri->data;

	d->panel = (struct drm_panel *)regs->regs[0];
	d->conn = (struct drm_connector *)regs->regs[1];
	return 0;
}

static int pgm_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct pgm_data *d = (struct pgm_data *)ri->data;
	int ret;

	(void)regs;
	if (!d->conn || !d->panel)
		return 0;

	if (!READ_ONCE(state.dev))
		WRITE_ONCE(state.dev, d->conn->dev);

	if (!READ_ONCE(state.panel_anchor)) {
		ret = resolve_panel_module(d->panel);
		if (ret)
			return 0;
		WRITE_ONCE(state.conn, d->conn);
		pr_info("panel anchor (lcm_get_modes) = 0x%lx\n",
			state.panel_anchor);
		schedule_work(&state.work);
		return 0;
	}

	if (!READ_ONCE(state.conn))
		WRITE_ONCE(state.conn, d->conn);

	/*
	 * Inject here, inside the probe, with no gate on the params machinery.
	 *
	 * Two gates used to delay this and both were mistakes:
	 *  - "avail >= count+1" (the kernel's array can already cover one more
	 *    entry) was a deadlock: avail=4, live count=4, gate wants 5.  The
	 *    fear behind it was unfounded anyway -- mtk_drm_crtc_get_mode_by_index()
	 *    clamps "idx >= avail_modes_num" back to 0 (mtk_drm_crtc.c:12389).
	 *  - "ext_144_ready" delayed injection until the params tables had been
	 *    imported and the private copy built.  The mode itself needs none of
	 *    that, and the delay is what let Android's HWC HAL do its one and only
	 *    mode scan before the mode existed -- which then forced a display-stack
	 *    restart (a black flash) to make it visible.
	 *
	 * A mode added here is fresh, so this fill's drm_mode_prune_invalid() keeps
	 * it and userspace reads it as soon as the probe returns.
	 */
	schedule_work(&state.work);
	return 0;
}

/*
 * Connector probe completion hook.
 *
 * drm_helper_probe_single_connector_modes() is mtk_dsi_connector_funcs
 * .fill_modes (mtk_dsi.c:5008).  When it returns, every stale entry has been
 * pruned, so connector->modes is exactly what userspace is about to read --
 * the only moment in the probe cycle where injecting a mode is both safe and
 * durable.  This is what makes 144Hz actually show up (and what the first
 * on-device attempt was missing: it only injected inside the fill, so the
 * mode was pruned one probe later and never reached userspace).
 */
struct fill_data {
	struct drm_connector *conn;
};

static int fill_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct fill_data *d = (struct fill_data *)ri->data;

	d->conn = (struct drm_connector *)regs->regs[0];
	/*
	 * A probe has just started, and drm_connector_list_update() at its end
	 * will consume exactly one ticket for our mode -- so the next ticket is
	 * due now.  Clearing this here (rather than counting in the return hook)
	 * keeps at most one ticket parked per probe cycle.
	 */
	WRITE_ONCE(state.ticket_pending, false);
	{
		int i;

		for (i = 0; i < PLF110_HI_SLOTS; i++)
			WRITE_ONCE(state.hi_ticket_pending[i], false);
	}
	return 0;
}

static int fill_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct fill_data *d = (struct fill_data *)ri->data;

	(void)regs;
	/* no gates beyond "is the module live": see inject_144_early() */
	inject_144_early(d->conn);
	TRACE("probe done: conn=%px count=%u stale=%u has144=%u idx=%u\n",
	      d->conn, d->conn ? count_modes(d->conn) : 0,
	      READ_ONCE(state.stale_modes),
	      d->conn ? has_144_mode(d->conn) : 0,
	      READ_ONCE(state.mode_index));
	if (d->conn)
		log_mode_list("probe done", d->conn);
	schedule_work(&state.work);
	return 0;
}

/* ---------------------------------------------------------------- */
/* panel hooks (registered by address after verification)           */
/* ---------------------------------------------------------------- */

/* --- AOD / doze: hold the stock link rate while dozing --- */

static int doze_en_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	(void)regs;
	WRITE_ONCE(state.doze_active, true);
	schedule_work(&state.work);
	return 0;
}

static int doze_dis_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	(void)regs;
	WRITE_ONCE(state.doze_active, false);
	schedule_work(&state.work);
	return 0;
}

struct enum_data {
	struct drm_display_mode *mode;
};

static int enum_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct enum_data *d = (struct enum_data *)ri->data;

	d->mode = (struct drm_display_mode *)regs->regs[0];
	return 0;
}

static int enum_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct enum_data *d = (struct enum_data *)ri->data;

	/*
	 * retime=1: the DDIC is always told to use the verified 120Hz profile,
	 * because every rate slot is driven with the 144Hz timing (see
	 * vfp_for_fps()); telling the panel "60Hz" while scanning 144 lines
	 * would use the wrong internal compensation tables.  This is also what
	 * keeps ColorOS's refresh-rate manager from pulling the panel down:
	 * whenever it selects a lower slot, that slot now runs 144Hz too.
	 */
	if (d->mode && READ_ONCE(retime)) {
		regs->regs[0] = PLF110_FHD_SDC120;
		state.enum_fixes++;
	} else if (d->mode && READ_ONCE(enum_spoof) &&
		   mode_refresh(d->mode) >= 144) {
		/*
		 * 和作者完全同构的一步：**任何** ≥144 的档（144 本身、以及被就地重定时
		 * 成 145/150/158/160/165 的那条模式）都必须告诉 DDIC「用已验证的 120Hz
		 * profile」。原来只对 ==144 生效，重定时成 150 之后条件不成立，面板
		 * 拿到一个它不认识的档位 → 内部补偿错 → 花屏。这正是 144 能对齐而
		 * 150 对不齐的差别。
		 */
		/*
		 * v8.0 第 4 步：145/160/165 也要走这条已验证的 DDIC 命令路径。
		 * 参考实现（Yunnijian PMB110）同样是「新档映射到一个已验证的 DDIC
		 * 索引」—— 他们映射到自家 165，我们这块屏只有 120 这条是验证过的，
		 * 所以 144 和高频档统一答 FHD_SDC120：面板内部补偿表按 120 走，
		 * 宿主时序由我们的参数表决定。原来只认 144，145/160/165 会拿到
		 * 厂商按 vrefresh 算出来的（未经验证的）索引。
		 */
		regs->regs[0] = PLF110_FHD_SDC120;
		state.enum_fixes++;
	}
	return 0;
}

struct param_data {
	struct drm_connector *conn;
	unsigned int idx;
};

static int param_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct param_data *d = (struct param_data *)ri->data;

	d->conn = (struct drm_connector *)regs->regs[1];
	d->idx = (unsigned int)regs->regs[2];
	return 0;
}

static int param_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct param_data *d = (struct param_data *)ri->data;
	struct drm_display_mode *m;
	struct mtk_panel_ext *ext;
	void *params;
	unsigned int vref;
	int fps = 0;
	unsigned int i = 0;

	(void)regs;
	if (!d->conn || !READ_ONCE(state.panel_verified))
		return 0;

	list_for_each_entry(m, &d->conn->modes, head) {
		if (i++ == d->idx)
			break;
	}
	if (i <= d->idx)
		return 0;

	vref = mode_refresh(m);
	switch (vref) {
	case 60:
		fps = 60;
		break;
	case 90:
		fps = 90;
		break;
	case 120:
		fps = 120;
		break;
	case 30:
		fps = 30;
		break;
	case 144:
		fps = 144;
		break;
	/*
	 * 150/165 are the optional overclocks built from the same geometry
	 * (htotal 1280, vtotal 2520) by raising only the pixel clock and the DSI
	 * link rate -- see plf110_high_rates[].  They have to be mapped here as
	 * well, otherwise active_fps would keep reporting the last 144 value while
	 * the panel actually scans faster, and the boost/link bookkeeping below
	 * (fps >= 144) would never re-arm the 1600 Mbps/lane link on the next
	 * mode change.
	 */
	case 145:
		fps = 145;
		break;
	case 160:
		fps = 160;
		break;
	case 150:
		fps = 150;
		break;
	case 165:
		fps = 165;
		break;
	default:
		return 0;
	}

	/*
	 * v8.0：记下当前是不是高频档。hi_enable 关闭时要用它拒绝「正在高频上关开关」；
	 * 第 4 步的参数表分发也按这个槽位选表。
	 */
	{
		int slot = hi_slot_for_fps((unsigned int)fps);

		if (slot >= 0 && READ_ONCE(hi_enable))
			WRITE_ONCE(state.active_hi_slot, slot);
		else
			WRITE_ONCE(state.active_hi_slot, -1);
	}

	ext = READ_ONCE(state.ext);
	if (!ext)
		return 0;

	if (fps >= 144) {
		/*
		 * v8.0 第 4 步：按档位分发参数表。
		 *   145/160/165 且开关打开、副本就绪 -> 用那一档的完整副本；
		 *   否则（144、或者高频还没就绪）-> 仍用 144 那一份，行为与 v7.6.1 一致。
		 * 这里只改指针，不动任何厂商原表（原表一个字节都不写）。
		 */
		int slot = hi_slot_for_fps((unsigned int)fps);
		void *tbl = NULL;

		if (slot >= 0 && READ_ONCE(hi_enable) && state.hi_ext_ready[slot] &&
		    state.hi_ext_buf[slot])
			tbl = (void *)state.hi_ext_buf[slot];
		else if (state.ext_144_ready)
			tbl = (void *)state.ext_144_buf;

		if (tbl)
			WRITE_ONCE(*(struct mtk_panel_ext **)
				   ((char *)ext + PLF110_EXT_OFF_PARAMS),
				   (struct mtk_panel_ext *)tbl);
		state.param_fixes++;
	} else if (kn_read(&params,
			   (char *)ext + PLF110_EXT_OFF_PARAMS,
			   sizeof(params)) == 0 && params) {
		/* capture only -- the stock table must stay exactly as the vendor
		 * wrote it, because the fingerprint sensor and the vendor's own
		 * display logic depend on the stock timings */
		slot_capture(params, false);
	}

	/*
	 * The link follows the selected mode: boosted while the 144Hz mode is
	 * active, stock otherwise.  This is what keeps the panel bit-for-bit
	 * stock for 30/60/90/120 (which is the environment the in-display
	 * fingerprint needs) while still giving a real 144Hz mode.
	 */
	if (READ_ONCE(boost_wanted) != (fps >= 144)) {
		WRITE_ONCE(boost_wanted, fps >= 144);
		TRACE("mode %d selected -> link %s\n", fps,
		      fps >= 144 ? "boost request" : "stock request");
		schedule_work(&state.work);
	}

	/*
	 * A mode change makes the frame-timing numbers below describe the new
	 * mode, so start them over -- and log the change itself, because a mode
	 * that userspace keeps re-selecting (or that the framework fights over)
	 * shows up here as a burst of these lines, which is exactly the pattern
	 * behind "the screen stutters even though the panel is at the right
	 * rate".
	 */
	if (state.active_fps != fps) {
		frame_stats_reset((unsigned int)fps);
		state.mode_switches++;
		TRACE("mode -> %dHz (change #%lu)\n", fps, state.mode_switches);
	}

	WRITE_ONCE(state.active_fps, fps);
	return 0;
}

/* ---------------------------------------------------------------- */
/* register / unregister                                            */
/* ---------------------------------------------------------------- */

static int register_panel_hooks(void)
{
	int ret;

	if (state.panel_hooks_ready || !state.panel_verified)
		return 0;

	state.enum_probe.kp.addr =
		(kprobe_opcode_t *)state.addr_get_mode_enum;
	state.enum_probe.handler = enum_ret;
	state.enum_probe.entry_handler = enum_entry;
	state.enum_probe.maxactive = 16;
	state.enum_probe.data_size = sizeof(struct enum_data);
	ret = register_kretprobe(&state.enum_probe);
	if (ret) {
		pr_err("register_kretprobe(get_mode_enum@0x%lx) failed: %d\n",
			state.addr_get_mode_enum, ret);
		return ret;
	}

	state.param_probe.kp.addr =
		(kprobe_opcode_t *)state.addr_param_set;
	state.param_probe.handler = param_ret;
	state.param_probe.entry_handler = param_entry;
	state.param_probe.maxactive = 16;
	state.param_probe.data_size = sizeof(struct param_data);
	ret = register_kretprobe(&state.param_probe);
	if (ret) {
		pr_err("register_kretprobe(param_set@0x%lx) failed: %d\n",
			state.addr_param_set, ret);
		unregister_kretprobe(&state.enum_probe);
		return ret;
	}

	state.doze_en_probe.kp.addr = (kprobe_opcode_t *)state.addr_doze_enable;
	state.doze_en_probe.handler = doze_en_ret;
	state.doze_en_probe.maxactive = 8;
	ret = register_kretprobe(&state.doze_en_probe);
	if (ret) {
		pr_warn("register_kretprobe(panel_doze_enable@0x%lx) failed: "
			"%d (AOD keeps the boosted link)\n",
			state.addr_doze_enable, ret);
		memset(&state.doze_en_probe, 0, sizeof(state.doze_en_probe));
	}

	state.doze_dis_probe.kp.addr = (kprobe_opcode_t *)state.addr_doze_disable;
	state.doze_dis_probe.handler = doze_dis_ret;
	state.doze_dis_probe.maxactive = 8;
	ret = register_kretprobe(&state.doze_dis_probe);
	if (ret) {
		pr_warn("register_kretprobe(panel_doze_disable@0x%lx) failed: "
			"%d\n", state.addr_doze_disable, ret);
		memset(&state.doze_dis_probe, 0, sizeof(state.doze_dis_probe));
	}

	state.panel_hooks_ready = true;
	pr_info("panel hooks ready (get_mode_enum=0x%lx param_set=0x%lx "
		"doze_en=0x%lx doze_dis=0x%lx)\n", state.addr_get_mode_enum,
		state.addr_param_set, state.addr_doze_enable,
		state.addr_doze_disable);
	return 0;
}

static void unregister_panel_hooks(void)
{
	if (!state.panel_hooks_ready)
		return;
	if (state.doze_dis_probe.kp.addr)
		unregister_kretprobe(&state.doze_dis_probe);
	if (state.doze_en_probe.kp.addr)
		unregister_kretprobe(&state.doze_en_probe);
	unregister_kretprobe(&state.param_probe);
	unregister_kretprobe(&state.enum_probe);
	state.panel_hooks_ready = false;
}

static int register_capture_hooks(void)
{
	int ret;

	state.porch_probe.symbol_name = "mtk_dsi_porch_setting";
	state.porch_probe.pre_handler = porch_pre;
	ret = register_kprobe(&state.porch_probe);
	if (ret)
		goto out;

	state.panel_ext_probe.kp.symbol_name = "mtk_dsi_get_panel_ext";
	state.panel_ext_probe.handler = pex_ret;
	state.panel_ext_probe.entry_handler = pex_entry;
	state.panel_ext_probe.maxactive = 16;
	state.panel_ext_probe.data_size = sizeof(struct pex_data);
	ret = register_kretprobe(&state.panel_ext_probe);
	if (ret)
		goto unreg_porch;

	state.detect_probe.symbol_name = "mtk_dsi_connector_detect";
	state.detect_probe.pre_handler = detect_pre;
	ret = register_kprobe(&state.detect_probe);
	if (ret)
		goto unreg_pex;

	state.get_modes_probe.kp.symbol_name = "drm_panel_get_modes";
	state.get_modes_probe.handler = pgm_ret;
	state.get_modes_probe.entry_handler = pgm_entry;
	state.get_modes_probe.maxactive = 16;
	state.get_modes_probe.data_size = sizeof(struct pgm_data);
	ret = register_kretprobe(&state.get_modes_probe);
	if (ret)
		goto unreg_detect;

	state.fill_probe.kp.symbol_name =
		"drm_helper_probe_single_connector_modes";
	state.fill_probe.handler = fill_ret;
	state.fill_probe.entry_handler = fill_entry;
	state.fill_probe.maxactive = 16;
	state.fill_probe.data_size = sizeof(struct fill_data);
	ret = register_kretprobe(&state.fill_probe);
	if (ret)
		goto unreg_get_modes;

	state.capture_hooks_ready = true;

	/* Optional, and never fatal: if the vendor's OFP symbols are not there (a
	 * different display build) the module keeps working, only the fingerprint
	 * workaround stays off.  Retried from the worker. */
	if (!register_ofp_hooks())
		state.ofp_retry = 0;
	else
		state.ofp_retry = 1;
	return 0;

unreg_get_modes:
	unregister_kretprobe(&state.get_modes_probe);
unreg_detect:
	unregister_kprobe(&state.detect_probe);
unreg_pex:
	unregister_kretprobe(&state.panel_ext_probe);
unreg_porch:
	unregister_kprobe(&state.porch_probe);
out:
	return ret;
}

static void unregister_capture_hooks(void)
{
	if (!state.capture_hooks_ready)
		return;
	unregister_kretprobe(&state.fill_probe);
	unregister_kretprobe(&state.get_modes_probe);
	unregister_kprobe(&state.detect_probe);
	unregister_kretprobe(&state.panel_ext_probe);
	unregister_kprobe(&state.porch_probe);
	state.capture_hooks_ready = false;
}

/* ---------------------------------------------------------------- */
/* fingerprint (optical in-display sensor) illumination             */
/* ---------------------------------------------------------------- */

/*
 * Why 144Hz broke the fingerprint, and what this does about it.
 *
 * The panel DTSI declares  oplus,ofp-fp-type = <0xA10>  for both panels of this
 * device (oplus6989_24825_display.dtsi:36 and :61), i.e. LOCAL_HBM (BIT(4)) +
 * VIDEO_MODE_AOD_FOD (BIT(9)) + VIDEO_MODE_30HZ_AOD (BIT(11)).
 *
 * With the 30Hz-AOD bit set, the vendor's HBM handler gates the *entire*
 * fingerprint illumination on the display running at exactly 120Hz
 * (oplus_display_onscreenfingerprint.c:1395):
 *
 *	if (oplus_ofp_video_mode_30hz_aod_is_enabled()) {
 *		if (refresh_rate == 120)
 *			oplus_ofp_set_panel_hbm(crtc, true);
 *		else
 *			OFP_INFO("refresh not 120fps\n");
 *	} else {
 *		oplus_ofp_set_panel_hbm(crtc, true);
 *	}
 *
 * and  refresh_rate  is  drm_mode_vrefresh(&mtk_crtc->base.state->adjusted_mode)
 * (line 1384).  The compiler inlined the predicate, so the compiled
 * mediatek-drm.ko really is:
 *
 *	16fd74:  bl   drm_mode_vrefresh          <- the refresh we can rewrite
 *	...
 *	16fe14:  tbz  w8, #0x3, 0x16fe20         <- fp_type BIT(11) (30Hz AOD)
 *	16fe18:  cmp  w21, #0x78                 <- ... == 120 ?
 *	16fe1c:  b.ne 0x16fecc                   <- "refresh not 120fps"
 *	16fe28:  bl   oplus_ofp_set_panel_hbm    <- the one that lights the sensor
 *	16fe60:  bl   oplus_ofp_set_panel_hbm    <- the unconditional branch
 *
 * So on this device: at 120Hz the panel enters HBM / LHBM pressed-icon mode and
 * the optical sensor under the screen sees the bright zone it needs; at 144Hz
 * the handler logs "refresh not 120fps", never calls set_panel_hbm, the screen
 * stays at AOD brightness, and the fingerprint reports "moved away too fast" --
 * exactly what the device did.  Selecting 120Hz made it work again, which is the
 * same statement from the other side.
 *
 * The fix is to answer that one call as if the display were at 120Hz: a
 * kretprobe on drm_mode_vrefresh() rewrites 144 -> 120, but only
 *   - while we are inside oplus_ofp_hbm_handle (flag armed by its own kretprobe),
 *   - on the same task that entered it,
 *   - once per invocation, and
 *   - only for our own 144Hz mode's value,
 * so nothing else in the kernel (least of all what userspace reads) changes.
 * Everything downstream then follows the vendor's known-good 120Hz path
 * verbatim -- delays, AOD-off ordering and the LHBM pressed-icon table (which is
 * already picked as the 120Hz one, because our get_mode_enum hook reports the
 * 144Hz mode as FHD_SDC120).
 *
 * `ofp_fix` turns it off at runtime (echo 0 > .../parameters/ofp_fix) in case the
 * fingerprint ever behaves better without it.
 */
static bool ofp_fix = true;


static int ofp_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	(void)regs;
	if (state.ofp_depth++ == 0)
		WRITE_ONCE(state.ofp_task, current);
	state.ofp_calls++;
	return 0;
}

static int ofp_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	(void)regs;
	if (state.ofp_depth > 0 && --state.ofp_depth == 0)
		WRITE_ONCE(state.ofp_task, NULL);
	return 0;
}


/*
 * v8.1：AOD 入口（oplus_ofp_video_mode_aod_handle）的进出计数。
 * 与 ofp_entry/ofp_ret 分开维护：AOD 要的是 30Hz，亮屏路径要的是 120Hz，
 * 两者不能共用一套规则。
 */
static int aod_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	(void)regs;
	if (state.aod_depth++ == 0)
		WRITE_ONCE(state.aod_task, current);
	state.aod_calls++;
	return 0;
}

static int aod_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	(void)regs;
	if (state.aod_depth > 0 && --state.aod_depth == 0)
		WRITE_ONCE(state.aod_task, NULL);
	return 0;
}

/*
 * v8.1：AOD 路径专用的 drm_mode_vrefresh 改写。
 * 只在 AOD 入口深度内、同一任务、且返回值不等于 30 时改一次。
 */
static int aod_vref_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	if (!READ_ONCE(ofp_aod) || state.aod_depth <= 0)
		return 0;
	if (READ_ONCE(state.aod_task) != current)
		return 0;		/* 别的任务的 commit，不归我们管 */
	if ((unsigned int)regs->regs[0] == 30)
		return 0;		/* 已经是 AOD 帧率，原厂路径 */
	regs->regs[0] = 30;
	state.aod_fixes++;
	WRITE_ONCE(state.aod_task, NULL);	/* one-shot */
	TRACE("FP(AOD): oplus_ofp_video_mode_aod_handle asked for the refresh "
	      "-> answered 30, so the AOD path stays on the vendor's 30Hz "
	      "branch\n");
	return 0;
}

static int vref_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	(void)ri;
	if (!READ_ONCE(ofp_fix) || state.ofp_depth <= 0)
		return 0;
	if (READ_ONCE(state.ofp_task) != current)
		return 0;		/* another task's commit: not ours to touch */
	/*
	 * v8.0：原来只认 144，145/160/165 时厂商 OFP 会拿到 165 之类的值 ——
	 * 而它的 HBM 门要求 vrefresh 精确等于 120（作者源码里就是这么修的）。
	 * 所以把「所有 >120 的答案」统一改成 120，只在这一条指纹调用链里生效。
	 */
	if ((unsigned int)regs->regs[0] <= 120)
		return 0;
	regs->regs[0] = 120;
	state.ofp_fixes++;
	/* one-shot: only the handler's own gate is answered, nested calls that
	 * follow get the real value */
	WRITE_ONCE(state.ofp_task, NULL);
	TRACE("FP: oplus_ofp_hbm_handle asked for the refresh -> answered 120 "
	      "(real 144), so the sensor gets its HBM/LHBM zone\n");
	return 0;
}

/* ---------------------------------------------------------------- */
/* v8.2 方案 B：指纹窗口里不真的切到 120Hz（fod_noswitch）            */
/* ---------------------------------------------------------------- */

/*
 * 真机日志（2026-12-20，PLK110 / ColorOS 17 / 144Hz）：
 *
 *   按指纹    UdfpsHelperExtImpl: requestRefreshRate: 1
 *             VRR [OPlusExternalRefreshRateManager]: ... change to 120hz for fingerprint
 *             RefreshRate: Refresh rate changing from 144.00002 to 120.00001
 *   认证成功  UdfpsHelperExtImpl: requestRefreshRate: 0
 *             ~100ms 后 RefreshRate: Refresh rate changing from 120.00001 to 144.00002
 *
 * 144 与 120 在本机是两个独立的 DRM mode（clock 464486 vs 387072，几何完全
 * 相同：htotal 1280 / vtotal 2520 / vfp 54），所以每一趟都是完整 modeset
 * （关屏 -> 重配 DSI/面板 -> 开屏），这就是解锁瞬间的闪。原厂 30Hz AOD 不闪，
 * 是因为它只是同一个 mode 内的 porch 变化，不走 modeset。
 *
 * 方案 B：窗口内把用户态下发的 120 模式改写成当前高频模式。
 * 改写点在 drm_atomic_set_mode_prop_for_crtc() / drm_atomic_set_mode_for_crtc()
 * 返回之后 —— 此时 crtc_state->mode 已经填好、还没进
 * drm_atomic_helper_check_modeset()，新旧 mode 完全相等 → 内核不置
 * mode_changed → 不下发 modeset：
 *   - 面板保持 144Hz，闪屏消失；
 *   - 系统侧（SurfaceFlinger/HWC）仍然以为切到了 120，投票流程照常走完；
 *   - 解锁后 SF 投回 144 的那次 commit 与当前 mode 相等，同样不触发 modeset。
 *
 * 只改写「原厂 120 档」这一个 mode（几何 + clock 全等才认），且只在窗口内，
 * 所以 145/160/165/90/60/30 以及用户在窗口外手动选 120 都不受影响。
 *
 * 默认 0：它的代价是指纹窗口内面板跑 144、而框架按 120 排帧。
 */
static bool fod_noswitch;

/* 窗口长度：从按下 / 指纹图标就绪算起，覆盖「按指纹 -> 认证 -> 投回 144」 */
#define PLF110_FOD_WINDOW_MS	2500
/* 原厂 120Hz 档的 clock（与高频档只差这一个值） */
#define PLF110_MODE_120_CLOCK	387072

struct fod_mode_data {
	struct drm_crtc_state *cstate;
};

static bool fod_window_open(void)
{
	unsigned long until = READ_ONCE(state.fod_until);

	if (!READ_ONCE(fod_noswitch) || !until)
		return false;
	return time_before(jiffies, until);
}

/* oplus_ofp_notify_fp_press / oplus_ofp_notify_uiready 的入口：开窗口 */
static int fod_arm_pre(struct kprobe *p, struct pt_regs *regs)
{
	(void)regs;
	if (!READ_ONCE(fod_noswitch))
		return 0;
	WRITE_ONCE(state.fod_until,
		   jiffies + msecs_to_jiffies(PLF110_FOD_WINDOW_MS));
	state.fod_arms++;
	if (READ_ONCE(ofp_dbg))
		TRACE("FOD window armed by %s\n", p->symbol_name);
	return 0;
}

/*
 * 我们自己注入的高频模式对象 —— 就是 HWC 枚举到、之后又原样发回来的那一个。
 * 从它抄字段（而不是抄模板），连 flags 一起对齐，保证改完之后 drm_mode_equal()
 * 与当前已提交的 mode 完全相等。
 */
static struct drm_display_mode *fod_high_mode(void)
{
	struct drm_connector *conn = READ_ONCE(state.conn);
	struct drm_display_mode *m, *hit = NULL;
	u32 want = READ_ONCE(plf110_mode_144.clock);

	if (!conn || !want)
		return NULL;
	list_for_each_entry(m, &conn->modes, head) {
		if ((u32)kn_read32(&m->clock) == want)
			hit = m;
	}
	return hit;
}

/* dst 是 crtc_state->mode 的私有副本，可以就地改 */
static void fod_keep_high_rate(struct drm_display_mode *dst, const char *tag)
{
	struct drm_display_mode *src;

	if (!dst)
		return;
	if (kn_read32(&dst->clock) != PLF110_MODE_120_CLOCK ||
	    kn_read16(&dst->htotal) != 1280 || kn_read16(&dst->vtotal) != 2520 ||
	    kn_read16(&dst->hdisplay) != 1080 ||
	    kn_read16(&dst->vdisplay) != 2392)
		return;

	src = fod_high_mode();
	if (!src || src == dst)
		return;

	dst->clock = src->clock;
	dst->hdisplay = src->hdisplay;
	dst->hsync_start = src->hsync_start;
	dst->hsync_end = src->hsync_end;
	dst->htotal = src->htotal;
	dst->hskew = src->hskew;
	dst->vdisplay = src->vdisplay;
	dst->vsync_start = src->vsync_start;
	dst->vsync_end = src->vsync_end;
	dst->vtotal = src->vtotal;
	dst->vscan = src->vscan;
	dst->flags = src->flags;

	state.fod_rewrites++;
	TRACE("FOD: %s 120Hz -> %uHz kept on the panel (no modeset)\n",
	      tag, mode_refresh(src));
}

static int fod_mode_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct fod_mode_data *d = (struct fod_mode_data *)ri->data;

	d->cstate = (struct drm_crtc_state *)regs->regs[0];
	return 0;
}

static int fod_mode_apply(struct kretprobe_instance *ri, struct pt_regs *regs,
			  const char *tag)
{
	struct fod_mode_data *d = (struct fod_mode_data *)ri->data;

	if ((int)regs->regs[0])
		return 0;	/* 设置失败：state 里的 mode 不可信 */
	if (!fod_window_open() || !d->cstate)
		return 0;
	fod_keep_high_rate(&d->cstate->mode, tag);
	return 0;
}

static int fod_mprop_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	return fod_mode_apply(ri, regs, "mode prop");
}

static int fod_mfor_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	return fod_mode_apply(ri, regs, "set mode");
}

static int register_fod_hooks(void)
{
	int ret;

	if (state.fod_hooks_ready || READ_ONCE(dry_run))
		return 0;

	state.mprop_probe.kp.symbol_name = "drm_atomic_set_mode_prop_for_crtc";
	state.mprop_probe.entry_handler = fod_mode_entry;
	state.mprop_probe.handler = fod_mprop_ret;
	state.mprop_probe.maxactive = 8;
	state.mprop_probe.data_size = sizeof(struct fod_mode_data);
	ret = register_kretprobe(&state.mprop_probe);
	if (ret)
		return ret;

	/* 老式 setcrtc 路径走的是这一个（两条路都堵上，成本为零） */
	state.mfor_probe.kp.symbol_name = "drm_atomic_set_mode_for_crtc";
	state.mfor_probe.entry_handler = fod_mode_entry;
	state.mfor_probe.handler = fod_mfor_ret;
	state.mfor_probe.maxactive = 8;
	state.mfor_probe.data_size = sizeof(struct fod_mode_data);
	ret = register_kretprobe(&state.mfor_probe);
	if (ret) {
		unregister_kretprobe(&state.mprop_probe);
		return ret;
	}

	/* 两个厂商入口都装：手指按下那一刻 / 指纹图标就绪那一刻 */
	state.fod_press_probe.symbol_name = "oplus_ofp_notify_fp_press";
	state.fod_press_probe.pre_handler = fod_arm_pre;
	state.fod_press_live = !register_kprobe(&state.fod_press_probe);

	state.fod_uiready_probe.symbol_name = "oplus_ofp_notify_uiready";
	state.fod_uiready_probe.pre_handler = fod_arm_pre;
	state.fod_uiready_live = !register_kprobe(&state.fod_uiready_probe);

	state.fod_hooks_ready = true;
	pr_info("fod_noswitch hooks armed (markers: press=%u uiready=%u)\n",
		state.fod_press_live, state.fod_uiready_live);
	return 0;
}

static void unregister_fod_hooks(void)
{
	if (!state.fod_hooks_ready)
		return;
	if (state.fod_press_live) {
		unregister_kprobe(&state.fod_press_probe);
		state.fod_press_live = false;
	}
	if (state.fod_uiready_live) {
		unregister_kprobe(&state.fod_uiready_probe);
		state.fod_uiready_live = false;
	}
	unregister_kretprobe(&state.mfor_probe);
	unregister_kretprobe(&state.mprop_probe);
	state.fod_hooks_ready = false;
	WRITE_ONCE(state.fod_until, 0);
}

/* watch the vendor's own illumination commands: DSI_HBM_SET / LHBM pressed
 * icon / DSI_SET_DOZE.  Purely observational -- nothing is modified. */
static int iocmd_pre(struct kprobe *p, struct pt_regs *regs)
{
	(void)p;
	switch ((int)regs->regs[2]) {
	case PLF110_IO_LHBM_PRESSED_ICON:
		state.ofp_lhbm_cmds++;
		if (READ_ONCE(ofp_dbg) == 2 && state.dsi) {
			pr_info("OFPDBG LHBM@fps=%u rate=%u hop=%u vfp144=%u\n",
				READ_ONCE(state.active_fps),
				kn_read32((char *)state.dsi + PLF110_DSI_OFF_DATA_RATE),
				kn_read32((char *)state.dsi + PLF110_DSI_OFF_HOPPING),
				READ_ONCE(g_vfp_144));
		}
		/*
		 * v8.1 诊断：把 LHBM 按压图标的命令载荷原样打出来，
		 * 用来定位「刷新率档位编码」那个字节在载荷里的确切位置。
		 * 纯观测，不修改任何数据。
		 */
		if (READ_ONCE(ofp_dbg)) {
			void *par = (void *)regs->regs[3];
			u8 raw[64];

			if (par && !kn_read(raw, par, sizeof(raw))) {
				int i;
				char hex[sizeof(raw) * 2 + 1];

				for (i = 0; i < (int)sizeof(raw); i++)
					scnprintf(hex + i * 2, 3, "%02x", raw[i]);
				pr_info("OFPDBG LHBM_ICON payload[%d]=%s\n",
					(int)sizeof(raw), hex);
				pr_info("OFPDBG LHBM_ICON fps=%u link=%u\n",
					READ_ONCE(state.active_fps),
					READ_ONCE(state.link_rate));
			}
		}
		break;
	case PLF110_IO_HBM_SET:
		state.ofp_hbm_cmds++;
		break;
	case PLF110_IO_SET_DOZE:
		state.ofp_doze_cmds++;
		break;
	default:
		break;
	}
	return 0;
}

/*
 * mtk_dsi_io_cmd is static in the vendor driver, but we already hold its
 * address (it is the funcs->io_cmd entry we call ourselves), so this probe is
 * placed by address and needs no symbol lookup.
 */
static void register_iocmd_probe(void)
{
	plf110_io_cmd_fn fn;

	if (state.iocmd_watch || READ_ONCE(dry_run))
		return;
	if (io_cmd_resolve(&fn, NULL) || !fn)
		return;
	state.iocmd_probe.addr = (kprobe_opcode_t *)fn;
	state.iocmd_probe.pre_handler = iocmd_pre;
	if (register_kprobe(&state.iocmd_probe)) {
		pr_info("io_cmd watch unavailable\n");
		return;
	}
	state.iocmd_watch = true;
	pr_info("watching the fingerprint illumination io_cmds\n");
}

/*
 * v8.2 aod_vfp_fix：mtk_dsi_vdo_aod_ctrl() 通过面板 ko 的
 * mtk_get_vdo_aod_param(int aod_en, void **out) 拿参数表；我们在它返回后
 * 把 *out 换成模块私有副本（dst_vfp 72 -> 54），其余字段原样保留。
 */
static int aod_param_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct aod_param_cookie *ck = (struct aod_param_cookie *)ri->data;

	ck->out = (void *)regs->regs[1];
	return 0;
}

static int aod_param_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct aod_param_cookie *ck = (struct aod_param_cookie *)ri->data;
	void *out = ck->out;
	void *tbl = NULL;
	u32 hdr[3];
	unsigned int fps;
	unsigned int newvfp;
	u8 *copy;
	int idx;

	(void)regs;
	if (!out)
		return 0;
	aod_param_calls++;
	if (!READ_ONCE(aod_vfp_fix))
		return 0;
	if (kn_read(&tbl, out, sizeof(tbl)) || !tbl)
		return 0;
	if ((unsigned long)tbl < 0xffff000000000000UL)
		return 0;
	if (kn_read(hdr, tbl, sizeof(hdr)))
		return 0;
	/*
	 * 只认「回到亮屏」那张表：CSOT 面板 = porch_change_flag 3,
	 * dst_hfp 180, dst_vfp 72。进 AOD（dst_hfp=2100）或其它表不动。
	 */
	if (hdr[1] != 180 || hdr[2] != 72)
		return 0;
	fps = (unsigned int)READ_ONCE(state.active_fps);
	if (fps < 144)
		return 0;
	idx = (int)(atomic_inc_return(&aod_vfp_idx) & 1);
	copy = aod_vfp_buf[idx];
	if (kn_read(copy, tbl, PLF110_AOD_VFP_TBL_LEN))
		return 0;
	/*
	 * 跟随当前注入档自己的 dyn.vfp：144=54、145=46（vtotal 2512），
	 * hi_vfp / vfp144 调过的话也一并跟随，不再写死 54。
	 */
	newvfp = READ_ONCE(g_vfp_144);
	if (newvfp < 16 || newvfp > 1024)
		newvfp = PLF110_VFP_144HZ;
	((u32 *)copy)[2] = newvfp;
	WRITE_ONCE(*((void **)out), copy);
	aod_param_fixes++;
	if (aod_param_fixes <= 4)
		pr_info("aod_vfp_fix: vdo aod table vfp %u -> %u (fps=%u, #%lu)\n",
			hdr[2], newvfp, fps, aod_param_fixes);
	return 0;
}

static void register_aod_param_hook(void)
{
	int ret;

	if (aod_param_ready || READ_ONCE(dry_run))
		return;
	memset(&aod_param_probe, 0, sizeof(aod_param_probe));
	aod_param_probe.kp.symbol_name = "mtk_get_vdo_aod_param";
	aod_param_probe.entry_handler = aod_param_entry;
	aod_param_probe.handler = aod_param_ret;
	aod_param_probe.maxactive = 4;
	aod_param_probe.data_size = sizeof(struct aod_param_cookie);
	ret = register_kretprobe(&aod_param_probe);
	if (ret) {
		if (!aod_param_fail_logged) {
			aod_param_fail_logged = true;
			pr_info("aod_vfp_fix: mtk_get_vdo_aod_param not probeable yet (%d); will retry\n",
				ret);
		}
		return;
	}
	aod_param_ready = true;
	pr_info("aod_vfp_fix hook armed on mtk_get_vdo_aod_param (fix=%s)\n",
		aod_vfp_fix ? "on" : "off");
}

static void unregister_aod_param_hook(void)
{
	if (!aod_param_ready)
		return;
	unregister_kretprobe(&aod_param_probe);
	aod_param_ready = false;
	pr_info("aod_vfp_fix hook removed: calls=%lu fixes=%lu\n",
		aod_param_calls, aod_param_fixes);
}

/* best effort: the display module may load after us, so this is retried from the
 * worker and is never allowed to fail module init */
static int register_ofp_hooks(void)
{
	int ret;

	/* v8.2：fod_noswitch 的钩子独立于 ofp_fix，先装（drm 核心符号一定在） */
	register_fod_hooks();
	/* v8.2：AOD 唤醒 porch 修正（面板 ko 符号，可能晚于本模块加载，失败会重试） */
	register_aod_param_hook();

	if (state.ofp_hooks_ready || READ_ONCE(dry_run))
		return 0;

	state.ofp_probe.kp.symbol_name = "oplus_ofp_hbm_handle";
	state.ofp_probe.entry_handler = ofp_entry;
	state.ofp_probe.handler = ofp_ret;
	state.ofp_probe.maxactive = 16;
	state.ofp_probe.data_size = 8;
	ret = register_kretprobe(&state.ofp_probe);
	if (ret)
		return ret;

	state.vref_probe.kp.symbol_name = "drm_mode_vrefresh";
	state.vref_probe.handler = vref_ret;
	state.vref_probe.maxactive = 32;
	ret = register_kretprobe(&state.vref_probe);
	if (ret) {
		unregister_kretprobe(&state.ofp_probe);
	disarm_aod_probe();
		return ret;
	}

	state.ofp_hooks_ready = true;
	pr_info("fingerprint hooks armed: the 144Hz mode reports 120Hz to the "
		"vendor's HBM gate, so the optical sensor still gets lit%s\n",
		ofp_fix ? "" : " (ofp_fix=0: instrumentation only)");
	return 0;
}

static void unregister_ofp_hooks(void)
{
	if (state.ofp_hooks_ready) {
		unregister_kretprobe(&state.vref_probe);
		unregister_kretprobe(&state.ofp_probe);
		state.ofp_hooks_ready = false;
	}
	if (state.iocmd_watch) {
		unregister_kprobe(&state.iocmd_probe);
		state.iocmd_watch = false;
	}
	if (state.vblank_watch) {
		unregister_kprobe(&state.vblank_probe);
		state.vblank_watch = false;
	}
	unregister_fod_hooks();
	unregister_aod_param_hook();
	WRITE_ONCE(state.ofp_task, NULL);
	state.ofp_depth = 0;
}

/* ---------------------------------------------------------------- */
/* real frame timing: is the panel really scanning at the mode's rate? */
/* ---------------------------------------------------------------- */

/*
 * Everything about this module is easier to argue about with a measurement than
 * with a log line, and the one number that matters is the panel's *actual* frame
 * interval.  mtk_crtc_vblank_irq(struct drm_crtc *) (mtk_drm_crtc.c:17070) runs
 * once per hardware vsync, i.e. exactly once per displayed frame, so a kprobe
 * there gives the real scan rate: ~6.9ms for 144Hz, 8.3ms for 120, 11.1ms for
 * 90, 16.7ms for 60, 33.3ms for 30.
 *
 * That is how "144Hz is real" was confirmed in the first place, and it is what
 * settles whether a stutter is the panel doing the wrong thing (intervals not
 * matching the selected mode) or userspace asking for something the panel is
 * not doing.
 */
static u64 frame_prev_ns;
static unsigned long frames;
static unsigned long frame_sum_us;
static unsigned long frame_gaps;	/* discontinuities (screen off / idle) */
static unsigned int frame_stats_fps;	/* which mode these numbers describe */
static u32 frame_last_us, frame_min_us, frame_max_us;
static unsigned long frame_hist[6];	/* <5 5-8 8-11 11-15 15-19 >=19 ms */

static unsigned int frame_bucket(u32 us)
{
	if (us < 5000)
		return 0;
	if (us < 8000)
		return 1;
	if (us < 11000)
		return 2;
	if (us < 15000)
		return 3;
	if (us < 19000)
		return 4;
	return 5;
}

static int vblank_pre(struct kprobe *p, struct pt_regs *regs)
{
	struct drm_crtc *crtc = (struct drm_crtc *)regs->regs[0];
	u64 now;
	u32 d;

	(void)p;
	/* struct mtk_drm_crtc has drm_crtc base as its first member (offset 0),
	 * so state.crtc can be compared directly */
	if (state.crtc && crtc && crtc != (struct drm_crtc *)state.crtc)
		return 0;

	now = ktime_get_ns();
	if (frame_prev_ns) {
		d = (u32)((now - frame_prev_ns) / 1000ULL);
		/*
		 * Anything above 100ms is not a frame: the display was off,
		 * suspended or the vblank interrupt was masked (which is exactly
		 * what video-idle does at low refresh rates).  Counting it would
		 * only pollute min/max, so treat it as a discontinuity.
		 */
		if (d >= 100000) {
			frame_gaps++;
			frame_prev_ns = now;
			frames++;
			return 0;
		}
		if (d) {
			frame_last_us = d;
			frame_sum_us += d;
			if (!frame_min_us || d < frame_min_us)
				frame_min_us = d;
			if (d > frame_max_us)
				frame_max_us = d;
			frame_hist[frame_bucket(d)]++;
		}
	}
	frame_prev_ns = now;
	frames++;
	return 0;
}

/* The counters describe the mode that is selected *now*, so they are reset every
 * time userspace picks a different one -- otherwise a dump mixes 144Hz frames
 * with 60Hz ones and the histogram says nothing. */
static void frame_stats_reset(unsigned int fps)
{
	frames = 0;
	frame_sum_us = 0;
	frame_gaps = 0;
	frame_prev_ns = 0;
	frame_last_us = frame_min_us = frame_max_us = 0;
	memset(frame_hist, 0, sizeof(frame_hist));
	frame_stats_fps = fps;
}

/*
 * ext_param_get 钩子（照作者的做法）。
 *
 * MTK 在"按索引取面板参数表"时走这个回调。作者的实现：对自定义档先用 stock
 * 120 的索引去取原表，然后把 *params 换成自己的表 —— 这样 MTK 后续所有依赖
 * 参数表的路径（时序计算、doze、ESD、亮度补偿）都拿到正确的表，而不是厂商
 * 的默认表。我们只拦 param_set 时，这条路径拿到的还是默认表，于是面板按默认
 * 速率跑、框架按新档排帧 → 错配 → 花屏，正是 150 一直对不齐的原因。
 *
 * 用 kretprobe 实现同样的替换，避免替换 funcs 指针带来的 KCFI 风险。
 */
struct plf110_get_data {
	void **params_pp;
	unsigned int mode;
};

/* ext_get_hook：0（默认）= 不启用 ext_param_get 替换；1 = 启用（实验性，有彩点风险） */
static unsigned int ext_get_hook;


static int ext_get_hook_set(const char *val, const struct kernel_param *kp)
{
	unsigned int v = 0;
	const char *s = val;

	(void)kp;
	if (!s || !*s)
		return -EINVAL;
	while (*s >= '0' && *s <= '9')
		v = v * 10 + (unsigned int)(*s++ - '0');
	WRITE_ONCE(ext_get_hook, v);
	pr_info("ext_get_hook -> %u\n", v);
	return 0;
}

static int ext_get_hook_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n", READ_ONCE(ext_get_hook));
}

static const struct kernel_param_ops ext_get_hook_ops = {
	.set = ext_get_hook_set,
	.get = ext_get_hook_get,
};

/* v8.1 ofp_dbg：0=关（默认），1=打开 LHBM 载荷诊断 */
static int ofp_dbg_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n", READ_ONCE(ofp_dbg));
}

static int ofp_dbg_set(const char *val, const struct kernel_param *kp)
{
	unsigned int v;

	(void)kp;
	if (!val || !val[0])
		return -EINVAL;
	if (kstrtouint(val, 0, &v))
		return -EINVAL;
	WRITE_ONCE(ofp_dbg, v);
	pr_info("ofp_dbg -> %u\n", v);
	return 0;
}

static const struct kernel_param_ops ofp_dbg_ops = {
	.set = ofp_dbg_set,
	.get = ofp_dbg_get,
};
module_param_cb(ext_get_hook, &ext_get_hook_ops, NULL, 0644);
module_param_cb(ofp_dbg, &ofp_dbg_ops, NULL, 0644);

static struct kretprobe plf110_get_probe;
static bool plf110_get_watch;
static unsigned long plf110_addr_get;
static atomic_t plf110_get_hits = ATOMIC_INIT(0);

static struct drm_display_mode *nth_conn_mode(struct drm_connector *conn,
					      unsigned int idx)
{
	struct drm_display_mode *m;
	unsigned int i = 0;

	if (!conn)
		return NULL;
	list_for_each_entry(m, &conn->modes, head) {
		if (i == idx)
			return m;
		i++;
	}
	return NULL;
}

static int plf110_get_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct plf110_get_data *d = (struct plf110_get_data *)ri->data;

	d->params_pp = (void **)regs->regs[2];
	d->mode = (unsigned int)regs->regs[3];
	return 0;
}

static int plf110_get_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct plf110_get_data *d = (struct plf110_get_data *)ri->data;
	struct drm_connector *conn = READ_ONCE(state.conn);
	struct drm_display_mode *m;

	if ((long)regs->regs[0] < 0 || !d->params_pp)
		return 0;
	if (!READ_ONCE(state.ext_144_ready) || !conn)
		return 0;
	if (READ_ONCE(state.active_fps) < 144 && !READ_ONCE(boost_wanted))
		return 0;
	m = nth_conn_mode(conn, d->mode);
	if (!m || mode_refresh(m) < 144)
		return 0;
	WRITE_ONCE(*d->params_pp, state.ext_144_buf);
	atomic_inc(&plf110_get_hits);
	return 0;
}

static void register_param_get_probe(void)
{
	struct mtk_panel_ext *ext = READ_ONCE(state.ext);
	void *funcs = NULL, *fn = NULL;

	/*
	 * 默认关闭：实测在 150 档上启用它会让面板出现彩点、亮度被拉到最高 ——
	 * 说明替换发生在不该替换的调用路径上（作者的原版会校验 panel/connector
	 * 指针并只对自定义模式生效）。保留代码，等下一轮按他的条件收紧后再开。
	 */
	if (!READ_ONCE(ext_get_hook))
		return;
	if (plf110_get_watch || READ_ONCE(dry_run))
		return;
	if (!ext)
		return;
	if (kn_read(&funcs, (char *)ext + PLF110_EXT_OFF_FUNCS, sizeof(funcs)) ||
	    !funcs)
		return;
	if (kn_read(&fn, (char *)funcs + PLF110_FUNCS_OFF_EXT_PARAM_GET,
		    sizeof(fn)) || !fn)
		return;
	plf110_addr_get = (unsigned long)fn;
	plf110_get_probe.kp.addr = (kprobe_opcode_t *)fn;
	plf110_get_probe.entry_handler = plf110_get_entry;
	plf110_get_probe.handler = plf110_get_ret;
	plf110_get_probe.maxactive = 4;
	plf110_get_probe.data_size = sizeof(struct plf110_get_data);
	if (register_kretprobe(&plf110_get_probe)) {
		pr_err("ext_param_get hook failed (addr=0x%lx)\n", plf110_addr_get);
		return;
	}
	plf110_get_watch = true;
	pr_info("ext_param_get hooked at 0x%lx\n", plf110_addr_get);
}

static void register_vblank_probe(void)
{
	if (state.vblank_watch || READ_ONCE(dry_run))
		return;
	state.vblank_probe.symbol_name = "mtk_crtc_vblank_irq";
	state.vblank_probe.pre_handler = vblank_pre;
	if (register_kprobe(&state.vblank_probe)) {
		pr_info("frame-timing probe unavailable\n");
		return;
	}
	state.vblank_watch = true;
	pr_info("measuring the panel's real frame interval\n");
}

/* ---------------------------------------------------------------- */
/* sysfs                                                            */
/* ---------------------------------------------------------------- */

static int fake_mode_set(const char *value, const struct kernel_param *kp)
{
	bool requested;

	(void)kp;
	if ((value[0] == '1' || value[0] == 'Y' || value[0] == 'y') &&
	    (value[1] == '\0' || value[1] == '\n'))
		requested = true;
	else if ((value[0] == '0' || value[0] == 'N' || value[0] == 'n') &&
		 (value[1] == '\0' || value[1] == '\n'))
		requested = false;
	else
		return -EINVAL;

	if (requested) {
		WRITE_ONCE(state.rebuilt, false);
		schedule_work(&state.work);
		notify_mode_change();
	}
	return 0;
}

static int fake_mode_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	buffer[0] = READ_ONCE(state.rebuilt) ? '1' : '0';
	buffer[1] = '\n';
	buffer[2] = '\0';
	return 2;
}

static const struct kernel_param_ops fake_mode_ops = {
	.set = fake_mode_set,
	.get = fake_mode_get,
};

/*
 * mode165: 0 = inject the 144Hz timing (default), 1 = inject 165Hz.
 *
 * Only the pixel clock and the DSI link rate change (the geometry, including
 * vtotal 2520 and the DDIC's 120Hz profile, stays exactly as for 144Hz):
 *   165Hz  -> mode clock 532224 kHz, link 1600 Mbps/lane, pll 800
 * Writing it rewrites the injected mode object, the private params copy and
 * every captured slot, then rebuilds the mode list and hotplugs the display.
 * Everything is runtime state: a reboot (or echo 0) is back to 144Hz.
 */
/*
 * Re-point every published copy of the injected mode at the current high-rate
 * clock.  add_144_mode() only ever adds an entry, so switching between 144 and
 * 165 has to rewrite the mode objects that are already in connector->modes --
 * otherwise the list keeps advertising 144 while the DSI link runs at 1600.
 */
static void retime_injected_mode(void)
{
	struct drm_connector *conn = READ_ONCE(state.conn);
	struct drm_display_mode *m;
	unsigned int clock = READ_ONCE(plf110_high_rates[0].clock);
	int i;

	for (i = 0; i < ARRAY_SIZE(plf110_high_rates); i++) {
		if (plf110_high_rates[i].rate == READ_ONCE(g_high_rate)) {
			clock = plf110_high_rates[i].clock;
			break;
		}
	}

	if (!conn)
		return;
	list_for_each_entry(m, &conn->modes, head) {
		unsigned int r = mode_refresh(m);

		/*
		 * 8.0.1：名单必须覆盖所有会被重定时的档位，否则切回去时模式对象
		 * 会卡在上一档（实测：145 → 144 时 145 不在名单里，模式一直是 145）。
		 */
		if (r != 144 && r != 145 && r != 150 && r != 158 && r != 160 &&
		    r != 165)
			continue;
		WRITE_ONCE(m->clock, clock);
		drm_mode_set_name(m);
		pr_info("injected mode re-timed to %u kHz -> %u Hz\n", clock,
			mode_refresh(m));
	}
}

static const struct plf110_hr *plf110_pick_rate(unsigned int want)
{
	int i;

	for (i = 0; i < ARRAY_SIZE(plf110_high_rates); i++) {
		if (plf110_high_rates[i].rate == want)
			return &plf110_high_rates[i];
	}
	return &plf110_high_rates[0];
}

static int mode165_set(const char *value, const struct kernel_param *kp)
{
	const struct plf110_hr *hr;
	unsigned int want = 0;

	(void)kp;
	if (!value || !value[0])
		return -EINVAL;
	if (value[0] == '1' && (value[1] == '\0' || value[1] == '\n'))
		want = 165;	/* back-compat: the old boolean */
	else {
		/* tiny decimal parser: kstrtouint is not in the CRC table */
		unsigned int v = 0;
		int n = 0;

		while (value[n] >= '0' && value[n] <= '9' && n < 6) {
			v = v * 10 + (unsigned int)(value[n] - '0');
			n++;
		}
		if (!n)
			return -EINVAL;
		want = v;
	}
	if (want == 1)
		want = 165;

	/*
	 * v8.0：hi_enable=1 时高频档归注入的独立模式管，老的「把 144 那条重定时
	 * 到 165」不能再动它（两者同时改同一个注入模式会让 refresh 变成 165，
	 * find_144_mode() 就再也找不到 144 了）。写 144/0 仍然放行：service.sh 的
	 * 保险逻辑每轮都会把它清回 144，不能让它报错刷屏。
	 */
	if (READ_ONCE(hi_enable) && want != 144) {
		pr_info("mode165 -> %u refused: v8.0 高频请走 hi_enable\n", want);
		return -EBUSY;
	}

	hr = plf110_pick_rate(want);

	WRITE_ONCE(g_high_rate, hr->rate);
	WRITE_ONCE(g_mode165, hr->rate != 144);
	WRITE_ONCE(g_data_rate, hr->data_rate);
	WRITE_ONCE(g_pll_clk, hr->pll_clk);
	/* 145 档用 46（1399 链路 → vtotal 2512 → 145.0Hz）；144 用 54。
	 * 不写这里的话 update_link 会一直用 54，145 会停在 144.6。 */
	WRITE_ONCE(g_vfp_144, hr->rate == 145 ? 46 : PLF110_VFP_144HZ);
	plf110_mode_144.clock = hr->clock;
	drm_mode_set_name(&plf110_mode_144);
	retime_injected_mode();

	if (!READ_ONCE(dry_run)) {
		mutex_lock(&state.lock);
		if (state.slot_count)
			patch_all_slots(READ_ONCE(g_pll_clk), READ_ONCE(g_data_rate));
		mutex_unlock(&state.lock);
	}
	WRITE_ONCE(state.rebuilt, false);
	schedule_work(&state.work);
	notify_mode_change();
	pr_info("high rate -> %u Hz (clock %u kHz, link %u Mbps/lane, pll %u)\n",
		hr->rate, hr->clock, READ_ONCE(g_data_rate),
		READ_ONCE(g_pll_clk));
	return 0;
}

static int mode165_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n", READ_ONCE(g_high_rate));
}

static const struct kernel_param_ops mode165_ops = {
	.set = mode165_set,
	.get = mode165_get,
};

/*
 * hi_target：v8.0 方案 A —— 不新增模式，而是把**已有的那个注入模式**（索引 1，
 * 一直是 144 那条）就地重定时到 150/158/160/165，并同步私有参数表副本与链路。
 *
 * 为什么这样：MTK 自己的 mtk_dsi_mode_change_index() 只认厂商那套索引。我们之前
 * 把高频档作为新模式插进表里（索引 5..9），dmesg 就报
 *   [DISP]mtk_dsi_mode_change_index, error: not support dst mode:6/7/8
 * 结果就是「框架切过去了、MTK 拒绝把面板切过去」→ 系统到了、屏幕没到 → 花屏。
 * 而 2026-11-07 老路径的 150 之所以正常，正是因为它是**就地重定时**（索引不变）。
 *
 * 写 144 就是回到已验证的 144 时序；写别的值就切到那一档。
 * 切换后需要重选一次模式（selector 会做），否则框架缓存里还是旧 clock。
 */
/*
 * hi_vfp：高频档垂直前廊的运行时覆盖（0 = 用表里的值）。
 *
 * 这块面板的真实行数并不等于 "2466 + dyn.vfp" —— 实测 vfp=54 时 150Hz 档的
 * 帧周期是 6795µs（147Hz），把 vfp 减到 27 才回到 6710µs（149Hz，肉眼已不花屏）。
 * 所以每档的 vfp 需要现场标定，而不是照公式算。写 hz 档之前先写它。
 */
static int hi_vfp_set(const char *val, const struct kernel_param *kp)
{
	unsigned int v = 0;
	const char *s = val;
	int n = 0;

	(void)kp;
	if (!s || !*s)
		return -EINVAL;
	while (*s >= '0' && *s <= '9' && n < 5) {
		v = v * 10 + (unsigned int)(*s - '0');
		s++;
		n++;
	}
	if (!n)
		return -EINVAL;
	WRITE_ONCE(g_hi_vfp, v);
	pr_info("hi_vfp -> %u (0 = use table value)\n", v);
	return 0;
}

static int hi_vfp_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n", READ_ONCE(g_hi_vfp));
}

static const struct kernel_param_ops hi_vfp_ops = {
	.set = hi_vfp_set,
	.get = hi_vfp_get,
};
module_param_cb(hi_vfp, &hi_vfp_ops, NULL, 0644);

static int hi_target_set(const char *val, const struct kernel_param *kp)
{
	unsigned int want = 0;
	unsigned int pll, rate, vfp;
	int slot = -1;
	const char *s = val;
	int n = 0;

	(void)kp;
	if (!s || !*s)
		return -EINVAL;
	while (*s >= '0' && *s <= '9' && n < 6) {
		want = want * 10 + (unsigned int)(*s - '0');
		s++;
		n++;
	}
	if (!n)
		return -EINVAL;

	if (want == 0 || want == 144) {
		pll = PLF110_144_PLL_CLK;
		rate = PLF110_144_DATA_RATE;
		vfp = READ_ONCE(g_vfp_144);
		plf110_mode_144.clock = PLF110_144_CLOCK;
	} else {
		slot = hi_slot_for_fps(want);
		if (slot < 0)
			return -EINVAL;
		pll = plf110_hi_rates[slot].pll_clk;
		rate = plf110_hi_rates[slot].data_rate;
		vfp = plf110_hi_rates[slot].vfp;
		/* hi_vfp：现场标定用的覆盖值（0 = 用表里的默认值） */
		if (READ_ONCE(g_hi_vfp) >= 8 && READ_ONCE(g_hi_vfp) <= 1024)
			vfp = READ_ONCE(g_hi_vfp);
		plf110_mode_144.clock = plf110_hi_rates[slot].clock;
	}

	WRITE_ONCE(g_high_rate, want == 0 ? 144 : want);
	WRITE_ONCE(g_pll_clk, pll);
	WRITE_ONCE(g_data_rate, rate);
	/* 目标档自己的 vfp 必须同时写进 g_vfp_144：update_link() 每轮都用它重写 dyn，
	 * 否则 145 会被改回 144 的 54，实际扫描就停在 144.6。 */
	WRITE_ONCE(g_vfp_144, vfp);

	drm_mode_set_name(&plf110_mode_144);
	/* 把已经发布到 connector->modes 的那条模式对象一起改掉 */
	retime_injected_mode();

	mutex_lock(&state.lock);
	/*
	 * 私有副本跟着改：param_set 的 fps>=144 分支永远指向 ext_144_buf，
	 * 所以这里改的就是面板实际拿到的时序。active_hi_slot 保持 -1，
	 * 让 update_link() 走 g_pll_clk/g_data_rate 这条已验证的老路。
	 */
	if (state.ext_144_ready)
		write_dyn(state.ext_144_buf, 1, pll, rate, vfp);
	WRITE_ONCE(state.active_hi_slot, -1);
	WRITE_ONCE(state.rebuilt, false);
	mutex_unlock(&state.lock);

	schedule_work(&state.work);
	notify_mode_change();
	pr_info("hi_target -> %u Hz (clock %u kHz, link %u Mbps/lane, pll %u, vfp %u)\n",
		want == 0 ? 144 : want, plf110_mode_144.clock, rate, pll, vfp);
	return 0;
}

static int hi_target_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n", READ_ONCE(g_high_rate));
}

static const struct kernel_param_ops hi_target_ops = {
	.set = hi_target_set,
	.get = hi_target_get,
};
module_param_cb(hi_target, &hi_target_ops, NULL, 0644);

/*
 * dry_run is the master safety switch: 1 = capture/validate only, 0 = live.
 * Writing it also kicks the worker, so `echo 0 > .../parameters/dry_run`
 * activates the module immediately instead of waiting for the next hotplug
 * ("0"/"n"/"f" -> off, anything else -> on, like param_set_bool).
 */
static int dry_run_set(const char *val, const struct kernel_param *kp)
{
	bool v = true;

	(void)kp;
	if (!val || !val[0])
		return -EINVAL;
	if (val[0] == '0' || val[0] == 'n' || val[0] == 'N' || val[0] == 'f' ||
	    val[0] == 'F')
		v = false;
	WRITE_ONCE(dry_run, v);
	pr_info("dry_run -> %u (%s)\n", v,
		v ? "inert: capture/validate only" : "live: display writes on");
	schedule_work(&state.work);
	return 0;
}

static int dry_run_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	buffer[0] = READ_ONCE(dry_run) ? '1' : '0';
	buffer[1] = '\n';
	buffer[2] = '\0';
	return 2;
}

static const struct kernel_param_ops dry_run_ops = {
	.set = dry_run_set,
	.get = dry_run_get,
};

/*
 * ofp_fix: keep the optical fingerprint working while 144Hz is selected (see
 * the fingerprint section above).  Runtime switchable, because "the vendor's
 * HBM gate sees 120Hz" is a workaround, not a documented feature: if the
 * fingerprint ever behaves better with it off, it is one echo away.
 */
static int ofp_fix_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	buffer[0] = READ_ONCE(ofp_fix) ? '1' : '0';
	buffer[1] = '\n';
	buffer[2] = '\0';
	return 2;
}

static int ofp_fix_set(const char *val, const struct kernel_param *kp)
{
	bool v;

	(void)kp;
	if (!val || !val[0])
		return -EINVAL;
	v = !(val[0] == '0' || val[0] == 'n' || val[0] == 'N' ||
	      val[0] == 'f' || val[0] == 'F');
	WRITE_ONCE(ofp_fix, v);
	pr_info("ofp_fix -> %u (%s)\n", v,
		v ? "fingerprint reports 120Hz to the vendor HBM gate"
		  : "raw refresh handed to the fingerprint path");
	return 0;
}

static const struct kernel_param_ops ofp_fix_ops = {
	.set = ofp_fix_set,
	.get = ofp_fix_get,
};

/*
 * v8.1：装/卸 AOD 入口的 probe。
 * ofp_aod 可以随时写，所以装卸必须能独立于开机流程做。
 */
static int arm_aod_probe(void)
{
	int ret;

	if (state.aod_hooks_ready)
		return 0;
	state.aod_probe.kp.symbol_name = "oplus_ofp_video_mode_aod_handle";
	state.aod_probe.entry_handler = aod_entry;
	state.aod_probe.handler = aod_ret;
	state.aod_probe.maxactive = 16;
	state.aod_probe.data_size = 8;
	ret = register_kretprobe(&state.aod_probe);
	if (ret) {
		/* 装不上不算失败：这层保护本来就是可选的 */
		pr_warn("AOD OFP probe not armed: %d\n", ret);
		return ret;
	}

	/*
	 * v8.1 修复：改刷新率要挂在 drm_mode_vrefresh 上，
	 * 而 vref_probe 已经占了同一个函数（挂的是 vref_ret，>120 改 120）。
	 * 内核支持同一函数上的聚合 kprobe（register_aggr_kprobe），
	 * 所以这里再挂一个不会冲突，两个 handler 都会跑。
	 */
	state.aod_vref_probe.kp.symbol_name = "drm_mode_vrefresh";
	state.aod_vref_probe.handler = aod_vref_ret;
	state.aod_vref_probe.maxactive = 32;
	ret = register_kretprobe(&state.aod_vref_probe);
	if (ret) {
		pr_warn("AOD vrefresh probe not armed: %d\n", ret);
		unregister_kretprobe(&state.aod_probe);
		return ret;
	}

	state.aod_hooks_ready = true;
	pr_info("AOD OFP hook armed: the AOD path answers 30Hz to the "
		"vendor's AOD gate\n");
	return 0;
}

static void disarm_aod_probe(void)
{
	if (!state.aod_hooks_ready)
		return;
	unregister_kretprobe(&state.aod_vref_probe);
	unregister_kretprobe(&state.aod_probe);
	state.aod_hooks_ready = false;
	state.aod_depth = 0;
	WRITE_ONCE(state.aod_task, NULL);
	pr_info("AOD OFP hook disarmed\n");
}

/*
 * v8.1 ofp_aod：运行时开关，写 1 立刻装上 AOD 入口的 probe，写 0 立刻卸掉。
 * 用自定义 ops 而不是简单 module_param(bool)，就是因为「参数改了要立刻生效」。
 */
static int ofp_aod_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	buffer[0] = READ_ONCE(ofp_aod) ? '1' : '0';
	buffer[1] = '\n';
	buffer[2] = '\0';
	return 2;
}

static int ofp_aod_set(const char *val, const struct kernel_param *kp)
{
	bool v;
	int ret;

	(void)kp;
	if (!val || !val[0])
		return -EINVAL;
	v = !(val[0] == '0' || val[0] == 'n' || val[0] == 'N' ||
	      val[0] == 'f' || val[0] == 'F');
	WRITE_ONCE(ofp_aod, v);
	if (v) {
		ret = arm_aod_probe();
		if (ret) {
			/*
			 * 装不上就**明确失败**：不能默默把参数记成 1，
			 * 否则用户以为保护已经生效，实际并没有。
			 */
			WRITE_ONCE(ofp_aod, false);
			pr_err("ofp_aod -> 0 (AOD probes failed to arm: %d; "
			       "the AOD path keeps the vendor's refresh)\n",
			       ret);
			return -EINVAL;
		}
	} else {
		disarm_aod_probe();
	}
	pr_info("ofp_aod -> %u (%s)\n", v,
		v ? "AOD fingerprint path answers 30Hz"
		  : "AOD fingerprint path sees the real refresh");
	return 0;
}

static const struct kernel_param_ops ofp_aod_ops = {
	.set = ofp_aod_set,
	.get = ofp_aod_get,
};

/*
 * Read-only full diagnostic dump.  Everything the module knows about the
 * connector and its own decisions, computable at read time, so it can be
 * pulled on a device where dmesg is unavailable:
 *   cat /sys/module/plf110_144_mode/parameters/diag
 */
/* pixel rate = data_rate(Mbps/lane) * 4 lanes / 12 bpp (DSC 2:1 on 24bpp) */
static unsigned int effective_refresh(void)
{
	void *cur = NULL;
	u32 rate, vfp;
	u64 pix_khz;
	u32 vtotal;

	/* the live link rate (dsi->data_rate), not the table's static one: the
	 * sticky-link value lives in dyn.data_rate, which is why reading the
	 * static field used to report 1162 here */
	rate = state.dsi ? kn_read32((char *)state.dsi + PLF110_DSI_OFF_DATA_RATE)
			 : 0;
	if (!rate || !state.ext)
		return 0;
	if (kn_read(&cur, (char *)state.ext + PLF110_EXT_OFF_PARAMS,
		    sizeof(cur)) || !cur)
		return 0;
	vfp = kn_read32((char *)cur + PLF110_DYN_OFF_VFP);
	if (!vfp)
		return 0;
	pix_khz = (u64)rate * 1000ULL / 3ULL;	/* 4 lanes / 12 bpp */
	vtotal = 2392 + 72 + 2 + vfp;		/* vdisplay + vbp + vsa + vfp */
	return (unsigned int)(pix_khz * 1000ULL / (1280ULL * vtotal));
}

static int diag_get(char *buffer, const struct kernel_param *kp)
{
	struct drm_connector *conn = READ_ONCE(state.conn);
	struct drm_display_mode *m;
	unsigned int i = 0;
	u32 avail = state.crtc ?
		kn_read32((char *)state.crtc + PLF110_CRTC_OFF_AVAIL_MODES_NUM)
		: 0;
	u32 active_rate = 0, active_vfp = 0;
	int n = 0;
	int j;

	/* what the panel is actually being programmed with right now: the table
	 * ext->params points at (the one MTK takes the DSI timing from) */
	if (state.ext) {
		void *cur = NULL;

		if (!kn_read(&cur, (char *)state.ext + PLF110_EXT_OFF_PARAMS,
			     sizeof(cur)) && cur) {
			active_rate = kn_read32((char *)cur +
						PLF110_PARAMS_OFF_DATA_RATE);
			active_vfp = kn_read32((char *)cur +
					       PLF110_DYN_OFF_VFP);
		}
	}

	(void)kp;
	n += scnprintf(buffer + n, 4096 - n,
		"panel=%s verified=%u slots=%d dry_run=%u\n"
		"ptr dsi=%px crtc=%px conn=%px dev=%px ext=%px\n"
		"state rebuilt=%u published_144=%u avail_count=%u "
		"injections=%lu probes_forced=%u kicks=%u\n"
		"retime=%u (120Hz slot dyn.vfp=%u -> %s)\n"
		"last count=%u stale=%u avail=%u added=%d\n"
		"kernel avail_modes_num=%u  io_cmd typeid=0x%08x want=0x%08x\n"
		"active table: rate=%u dyn.vfp=%u -> effective refresh ~%u Hz\n"
		"has_144=%u  mode_index=%u  tickets=%lu pending=%u\n"
		"fingerprint: fix=%u hooks=%u calls=%lu fixed=%lu "
		"lhbm_cmd=%lu hbm_cmd=%lu doze_cmd=%lu\n"
		"fingerprint AOD: ofp_aod=%u hooks=%u calls=%lu fixed=%lu\n"
		"aod_vfp_fix: on=%u hook=%u table_calls=%lu vfp_fixes=%lu\n"
		"fod_noswitch: on=%u hooks=%u (press=%u uiready=%u) "
		"window=%u arms=%lu rewrites=%lu\n"
		"frame timing: mode=%uHz frames=%lu gaps=%lu last=%uus avg=%uus "
		"min=%uus max=%uus -> real ~%u Hz   hist(ms)=[<5:%lu 5-8:%lu "
		"8-11:%lu 11-15:%lu 15-19:%lu >=19:%lu]  mode_changes=%lu\n",
		panel_flavor_str(),
		state.panel_verified, state.slot_count, READ_ONCE(dry_run),
		state.dsi, state.crtc, state.conn, state.dev, state.ext,
		state.rebuilt, state.published_144, state.avail_count,
		state.injections, state.probes_forced, hotplug_kicks,
		READ_ONCE(retime), vfp_for_fps(120),
		READ_ONCE(retime) ? "144Hz effective" : "stock 120Hz",
		state.last_count, state.last_stale, state.last_avail,
		state.last_added, avail, io_cmd_typeid(), PLF110_KCFI_IO_CMD,
		active_rate, active_vfp, effective_refresh(),
		conn ? has_144_mode(conn) : 0, state.mode_index, state.tickets,
		READ_ONCE(state.ticket_pending),
		READ_ONCE(ofp_fix), state.ofp_hooks_ready, state.ofp_calls,
		state.ofp_fixes, state.ofp_lhbm_cmds, state.ofp_hbm_cmds,
		state.ofp_doze_cmds,
		READ_ONCE(ofp_aod), state.aod_hooks_ready, state.aod_calls,
		state.aod_fixes,
		READ_ONCE(aod_vfp_fix) ? 1 : 0, aod_param_ready,
		aod_param_calls, aod_param_fixes,
		READ_ONCE(fod_noswitch) ? 1 : 0, state.fod_hooks_ready,
		state.fod_press_live, state.fod_uiready_live,
		fod_window_open() ? 1 : 0, state.fod_arms,
		state.fod_rewrites,
		frame_stats_fps, frames, frame_gaps, frame_last_us,
		frames ? (unsigned int)(frame_sum_us / frames) : 0,
		frame_min_us, frame_max_us,
		frame_last_us ? 1000000 / frame_last_us : 0,
		frame_hist[0], frame_hist[1], frame_hist[2], frame_hist[3],
		frame_hist[4], frame_hist[5], state.mode_switches);

	if (conn) {
		n += scnprintf(buffer + n, 4096 - n, "connector modes:\n");
		list_for_each_entry(m, &conn->modes, head) {
			int status = 0;

			kn_read(&status, &m->status, sizeof(status));
			n += scnprintf(buffer + n, 4096 - n,
				       "  [%u] %ux%u r=%u clock=%d ht=%u vt=%u "
				       "st=%d\n", i++, kn_read16(&m->hdisplay),
				       kn_read16(&m->vdisplay), mode_refresh(m),
				       (int)kn_read32(&m->clock),
				       kn_read16(&m->htotal),
				       kn_read16(&m->vtotal), status);
			if (n > 3200)
				break;
		}
	} else {
		n += scnprintf(buffer + n, 4096 - n, "connector modes: none\n");
	}

	n += scnprintf(buffer + n, 4096 - n,
		       "hi: enable=%u built=%u/%u len=%u ready=%u/%u/%u "
		       "(per-tier params copies)\n",
		       READ_ONCE(hi_enable) ? 1 : 0, state.hi_builds,
		       PLF110_HI_SLOTS, state.hi_ext_len,
		       state.hi_ext_ready[0] ? 1 : 0,
		       state.hi_ext_ready[1] ? 1 : 0,
		       state.hi_ext_ready[2] ? 1 : 0);
	n += scnprintf(buffer + n, 4096 - n,
		       "hi modes: injected=%lu active=%d slots=",
		       state.hi_injections, READ_ONCE(state.active_hi_slot));
	for (j = 0; j < PLF110_HI_SLOTS; j++)
		n += scnprintf(buffer + n, 4096 - n, "%u:idx%u%s%s ", 
			       plf110_hi_rates[j].rate, state.hi_mode_index[j],
			       state.hi_mode_live[j] ? "L" : "-",
			       state.hi_ticket_pending[j] ? "T" : "-");
	n += scnprintf(buffer + n, 4096 - n, "\n");
	n += scnprintf(buffer + n, 4096 - n, "trace:\n%s", trace_buf);
	return n;
}

static const struct kernel_param_ops diag_ops = {
	.get = diag_get,
};

/*
 * retime: make the refresh-rate slot the user picks at maximum (the 120Hz one)
 * actually run at 144Hz.  See the comment on vfp_for_fps() for the arithmetic.
 * Writing it re-applies the sticky-link values immediately.
 */
static int retime_set(const char *val, const struct kernel_param *kp)
{
	bool v = true;

	(void)kp;
	if (!val || !val[0])
		return -EINVAL;
	if (val[0] == '0' || val[0] == 'n' || val[0] == 'N' || val[0] == 'f' ||
	    val[0] == 'F')
		v = false;
	WRITE_ONCE(retime, v);

	if (!READ_ONCE(dry_run)) {
		u32 rate = state.link_rate == PLF110_BASE_DATA_RATE ?
			PLF110_BASE_DATA_RATE : READ_ONCE(g_data_rate);

		mutex_lock(&state.lock);
		if (state.slot_count)
			patch_all_slots(rate / 2, rate);
		mutex_unlock(&state.lock);
	}

	TRACE("retime -> %u (120Hz slot dyn.vfp=%u)\n", v, vfp_for_fps(120));
	pr_info("retime -> %u: the 120Hz slot now runs at %s\n", v,
		v ? "144Hz" : "120Hz");
	schedule_work(&state.work);
	return 0;
}

static int retime_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	buffer[0] = READ_ONCE(retime) ? '1' : '0';
	buffer[1] = '\n';
	buffer[2] = '\0';
	return 2;
}

static const struct kernel_param_ops retime_ops = {
	.set = retime_set,
	.get = retime_get,
};

static int status_get(char *buffer, const struct kernel_param *kp)
{
	int n;
	int i;

	(void)kp;
	n = scnprintf(buffer, 4096,
		"%s captures=%lu injections=%lu enum_fixes=%lu param_fixes=%lu "
		"panel=%s anchor=0x%lx verified=%u slots=%d dsi=%px ext=%px "
		"dev=%px data_rate=%u d_rate=%u hopping=%u active_fps=%d "
		"doze=%u link=%u avail=%u stale=%u raw=%u dry_run=%u io_cmd=%s "
		"notify=%u retime=%u fps=",
		state.status, state.captures, state.injections,
		state.enum_fixes, state.param_fixes,
		panel_flavor_str(),
		state.panel_anchor, state.panel_verified, state.slot_count,
		state.dsi, state.ext, state.dev,
		state.dsi ? kn_read32((char *)state.dsi +
				      PLF110_DSI_OFF_DATA_RATE) : 0,
		state.dsi ? kn_read32((char *)state.dsi +
				      PLF110_DSI_OFF_D_RATE) : 0,
		state.dsi ? kn_read32((char *)state.dsi +
				      PLF110_DSI_OFF_HOPPING) : 0,
		state.active_fps, state.doze_active, state.link_rate,
		state.avail_count, READ_ONCE(state.stale_modes),
		READ_ONCE(state.raw_modes), READ_ONCE(dry_run),
		READ_ONCE(io_cmd_refused) ? "REFUSED" :
		READ_ONCE(io_cmd_verified) ? "ok" : "pending",
		state.notify_tries, READ_ONCE(retime));

	for (i = 0; i < state.slot_count && n < 4000; i++)
		n += scnprintf(buffer + n, 4096 - n, "%u%s",
			       state.slots[i].fps,
			       i + 1 < state.slot_count ? "," : "");
	n += scnprintf(buffer + n, 4096 - n, "\n");
	return n;
}

static const struct kernel_param_ops status_ops = {
	.get = status_get,
};

module_param_cb(fake_mode, &fake_mode_ops, NULL, 0644);
module_param_cb(status, &status_ops, NULL, 0444);
module_param_cb(diag, &diag_ops, NULL, 0444);
module_param_cb(retime, &retime_ops, NULL, 0644);
module_param_cb(dry_run, &dry_run_ops, NULL, 0644);
module_param_cb(ofp_fix, &ofp_fix_ops, NULL, 0644);
module_param_cb(ofp_aod, &ofp_aod_ops, NULL, 0644);
module_param(doze_hold, bool, 0644);
module_param(enum_spoof, bool, 0644);
/*
 * v8.2 方案 B：指纹解锁窗口内，把 ColorOS 投过来的 120Hz 档改写成当前高频档，
 * 让 144->120->144 这趟切档一次 modeset 都不发生（面板保持 144）。
 * 默认 0；写 1 立即生效、写 0 立即失效（窗口随之作废）。
 */
module_param(fod_noswitch, bool, 0644);
MODULE_PARM_DESC(fod_noswitch,
		 "fingerprint unlock never switches to 120Hz (no modeset, default 0)");
/*
 * v8.2：指纹按下唤醒时，把面板 mtk_get_vdo_aod_param 返回表里的 dst_vfp
 * 从 120 档的 72 改成当前高频档的 54，避免亮屏瞬间 DSI VFP 与 144 模式失配。
 */
module_param(aod_vfp_fix, bool, 0644);
MODULE_PARM_DESC(aod_vfp_fix,
		 "fix the DSI VFP written by mtk_dsi_vdo_aod_ctrl on 144Hz wake (default 0)");
MODULE_PARM_DESC(doze_hold, "debug: keep the boosted link while dozing (0=default hold base link, 1=keep)");
/*
 * vfp144: the vertical porch of the injected 144Hz timing (default 54).
 * Writing it rewrites the private 144Hz params copy; re-select the 144Hz mode
 * afterwards (sh setrate.sh 4) so the panel driver picks the new table up.
 * Runtime only -- a reboot restores the default.
 */
static int vfp144_set(const char *val, const struct kernel_param *kp)
{
	unsigned int v = 0;
	const char *p = val;
	int n = 0;

	(void)kp;
	if (!p || !*p)
		return -EINVAL;
	while (*p >= '0' && *p <= '9' && n < 6) {
		v = v * 10 + (unsigned int)(*p - '0');
		p++;
		n++;
	}
	if (!n || v < 16 || v > 1024)
		return -EINVAL;

	WRITE_ONCE(g_vfp_144, v);
	if (!READ_ONCE(dry_run) && state.ext_144_ready) {
		mutex_lock(&state.lock);
		write_dyn(state.ext_144_buf, 1, READ_ONCE(g_pll_clk),
			  READ_ONCE(g_data_rate), v);
		mutex_unlock(&state.lock);
	}
	pr_info("vfp144 -> %u (re-select the 144Hz mode to apply)\n", v);
	return 0;
}

static int vfp144_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n", READ_ONCE(g_vfp_144));
}

static const struct kernel_param_ops vfp144_ops = {
	.set = vfp144_set,
	.get = vfp144_get,
};
module_param_cb(vfp144, &vfp144_ops, NULL, 0644);

/*
 * ---------------------------------------------------------------- *
 * v8.0 第 1 步：145 / 160 / 165 三档的高频参数表副本                *
 * ---------------------------------------------------------------- *
 *
 * 每份副本都从已捕获的 120Hz 原表按 stride（= 结构体真实大小，
 * plf110_params_copy_len()）整块复制 —— 这样 ColorOS 17 加长结构体后新增的字段
 * （亮度等）也一并带过来 —— 然后只改 dyn 的 switch_en / pll_clk / data_rate / vfp
 * 四项，厂商原表一个字节都不动。
 *
 * 调用者必须持有 state.lock。hi_enable=0（默认）时没有任何路径会调用这里。
 */
static void hi_free_tables_locked(void)
{
	void *cur = NULL;
	int i;

	/*
	 * 自保：如果 ext->params 此刻正指着某份副本（第 4 步的 param_set 分发会
	 * 造成这种状态），先把它交还给 120Hz 原表再释放 —— 否则关闭/卸载之后
	 * DSI 驱动会读到已经 kfree 掉的模块内存。
	 */
	if (state.ext && state.slot_count &&
	    !kn_read(&cur, (char *)state.ext + PLF110_EXT_OFF_PARAMS,
		     sizeof(cur)) && cur) {
		for (i = 0; i < PLF110_HI_SLOTS; i++) {
			int j;

			if (cur != (void *)state.hi_ext_buf[i])
				continue;
			for (j = 0; j < state.slot_count; j++) {
				if (state.slots[j].fps != 120)
					continue;
				WRITE_ONCE(*(struct mtk_panel_ext **)
					   ((char *)state.ext +
					    PLF110_EXT_OFF_PARAMS),
					   (struct mtk_panel_ext *)
					   state.slots[j].addr);
				break;
			}
			break;
		}
	}

	for (i = 0; i < PLF110_HI_SLOTS; i++) {
		state.hi_ext_ready[i] = false;
		kfree(state.hi_ext_buf[i]);
		state.hi_ext_buf[i] = NULL;
		state.hi_alloc[i] = 0;
	}
	state.hi_ext_len = 0;
}

static void hi_build_tables_locked(void)
{
	struct params_slot *base = NULL;
	size_t len = plf110_params_copy_len();
	int i;

	if (len < 256 || len > PLF110_PARAMS_MAX) {
		pr_err("hi: implausible params stride %zu, refusing\n", len);
		return;
	}
	for (i = 0; i < state.slot_count; i++) {
		if (state.slots[i].fps == 120) {
			base = &state.slots[i];
			break;
		}
	}
	if (!base) {
		pr_info("hi: 120Hz stock table not captured yet, deferred\n");
		return;
	}

	for (i = 0; i < PLF110_HI_SLOTS; i++) {
		const struct plf110_hi_rate *hr = &plf110_hi_rates[i];
		u8 *buf = state.hi_ext_buf[i];

		/*
		 * 按 stride 分配（不是固定 128KB）：size 是运行期值，clang 会走
		 * __kmalloc 而不是 kmalloc_large —— 后者不在本模块的符号 CRC 表里，
		 * 引用它会导致加载时 "unknown symbol / no version"。
		 * stride 只会变长（系统结构体加字段），变长时重新分配。
		 */
		if (state.hi_alloc[i] < len) {
			void *cur = NULL;

			/*
			 * 如果 ext->params 正指着这份副本（第 4 步的分发会），先换回 120Hz
			 * 原表再释放 —— 否则 DSI 驱动会读到已经 free 掉的内存。
			 */
			if (buf && state.ext &&
			    !kn_read(&cur, (char *)state.ext + PLF110_EXT_OFF_PARAMS,
				     sizeof(cur)) && cur == (void *)buf) {
				int j;

				for (j = 0; j < state.slot_count; j++)
					if (state.slots[j].fps == 120)
						break;
				if (j < state.slot_count)
					WRITE_ONCE(*(struct mtk_panel_ext **)
						   ((char *)state.ext +
						    PLF110_EXT_OFF_PARAMS),
						   (struct mtk_panel_ext *)
						   state.slots[j].addr);
			}
			if (buf) {
				state.hi_ext_ready[i] = false;
				kfree(buf);
				buf = NULL;
				state.hi_ext_buf[i] = NULL;
				state.hi_alloc[i] = 0;
			}
			buf = kmalloc(len, GFP_KERNEL);
			if (!buf) {
				pr_err("hi: no memory for %uHz params copy\n",
				       hr->rate);
				continue;
			}
			state.hi_ext_buf[i] = buf;
			state.hi_alloc[i] = (unsigned int)len;
		}
		if (kn_read(buf, (void *)base->addr, len)) {
			pr_err("hi: reading the %uHz base table failed\n",
			       base->fps);
			continue;
		}
		write_dyn(buf, 1, hr->pll_clk, hr->data_rate, hr->vfp);
		/*
		 * dyn_fps.vact_timing_fps 保持 120，不写成本档真实帧率。
		 *
		 * 作者源码（同一台 PLF110）在这里写的是 120，注释说得很清楚：这个字段
		 * 会被厂商的 timing / seed / 亮度 / HBM 策略读走，只能声明一块屏**真实
		 * 存在**的面板档位 —— 我们的面板只有 30/60/90/120 四档，写成 145/165
		 * 会让厂商代码去查一个不存在的 profile（历史上亮度失灵就是这么来的）。
		 * 宿主侧的扫描率由我们的 dyn.vfp + 链路决定，不靠这个字段。
		 *
		 * 「副本被误登记成 stock 槽位」的问题改用指针判定解决（见 slot_capture）。
		 */
		WRITE_ONCE(*(u32 *)(buf + PLF110_PARAMS_OFF_VACT_FPS), 120);
		state.hi_ext_ready[i] = true;
		state.hi_builds++;
		pr_info("hi: %uHz params copy built from %uHz table @0x%lx "
			"(stride %zu, pll %u, link %u Mbps/lane, vfp %u)\n",
			hr->rate, base->fps, (unsigned long)base->addr, len,
			hr->pll_clk, hr->data_rate, hr->vfp);
	}
	state.hi_ext_len = (unsigned int)len;
}

/*
 * hi_enable：v8.0 高频档（145/160/165）总开关，默认 0。
 *
 *   写 1 = 构建三份高频参数表副本（本步只建表；模式注入与分发在后续步骤）；
 *   写 0 = 释放副本，高频路径回到完全不活动的状态。
 * 144 及以下不经过这条开关，行为与 v7.6.1 一致。
 */
static int hi_enable_set(const char *val, const struct kernel_param *kp)
{
	bool v = true;
	int i, built = 0;

	(void)kp;
	if (!val || !val[0])
		return -EINVAL;
	if (val[0] == '0' || val[0] == 'n' || val[0] == 'N' || val[0] == 'f' ||
	    val[0] == 'F')
		v = false;

	WRITE_ONCE(hi_enable, v);

	/*
	 * module parameters are parsed *before* module_init(), so the mutex and
	 * the worker are still zeroed memory at that point (see the "ready"
	 * comment in state_data).  Only record the value here; the worker builds
	 * the tables as soon as the panel capture has finished.
	 */
	if (!READ_ONCE(state.ready)) {
		pr_info("hi_enable -> %u (recorded, tables build after init)\n",
			v ? 1 : 0);
		return 0;
	}

	if (READ_ONCE(dry_run)) {
		pr_info("hi_enable -> %u (dry_run: nothing built)\n", v ? 1 : 0);
		return 0;
	}

	mutex_lock(&state.lock);
	if (v) {
		hi_build_tables_locked();
	} else {
		int slot = READ_ONCE(state.active_hi_slot);

		/*
		 * 当前正跑在高频档时不许关：那条 drm_display_mode 还被 CRTC 的原子
		 * 状态引用着，摘掉它虽然不 free（不会 UAF），但会让框架拿着一个不在
		 * 模式表里的模式，下一次探测按索引找就会错位。先切回 144 再关。
		 */
		if (slot >= 0 && slot < PLF110_HI_SLOTS) {
			mutex_unlock(&state.lock);
			pr_info("hi_enable -> 0 refused: still on %uHz\n",
				plf110_hi_rates[slot].rate);
			return -EBUSY;
		}
		/*
		 * 摘除要拿着 mode_config.mutex（和卸载时的 remove_144_mode 一致）：
		 * conn->modes 同时被探测/排序路径修改，裸改会和它抢链表。
		 */
		if (state.dev)
			mutex_lock(&state.dev->mode_config.mutex);
		remove_hi_modes(state.conn);
		if (state.dev)
			mutex_unlock(&state.dev->mode_config.mutex);
		hi_free_tables_locked();
	}
	for (i = 0; i < PLF110_HI_SLOTS; i++)
		if (state.hi_ext_ready[i])
			built++;
	mutex_unlock(&state.lock);

	schedule_work(&state.work);
	pr_info("hi_enable -> %u: high-rate params %s (%d/%d)\n", v ? 1 : 0,
		v ? "armed" : "disabled", built, PLF110_HI_SLOTS);
	return 0;
}

static int hi_enable_get(char *buffer, const struct kernel_param *kp)
{
	(void)kp;
	return scnprintf(buffer, PAGE_SIZE, "%u\n",
			 READ_ONCE(hi_enable) ? 1 : 0);
}

static const struct kernel_param_ops hi_enable_ops = {
	.set = hi_enable_set,
	.get = hi_enable_get,
};
module_param_cb(hi_enable, &hi_enable_ops, NULL, 0644);

module_param_cb(mode165, &mode165_ops, NULL, 0644);

/*
 * panel_flavors -- runtime candidate deltas, normally passed by
 * panel_adapt.sh at insmod time (see the runtime flavour table above).
 *
 *   <set>,<enum>,<en>,<dis>[;<set>,<enum>,<en>,<dis>...]   (hex, no 0x)
 *
 * Writing re-runs the panel checks; an empty value clears the table and falls
 * back to the built-in tables.  Parsed without any allocation and without new
 * symbol imports (hex_u32 below), so the module's __versions table is
 * unchanged.
 */
static bool hex_u32(const char *p, unsigned long *out)
{
	unsigned long v = 0;
	int n = 0;

	if (!p)
		return false;
	if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X'))
		p += 2;
	while (*p && *p != ',' && *p != ';' && *p != ' ' && *p != '\n' &&
	       *p != '\t') {
		unsigned int d;

		if (*p >= '0' && *p <= '9')
			d = *p - '0';
		else if (*p >= 'a' && *p <= 'f')
			d = *p - 'a' + 10;
		else if (*p >= 'A' && *p <= 'F')
			d = *p - 'A' + 10;
		else
			return false;
		v = (v << 4) | d;
		if (++n > 8)
			return false;
		p++;
	}
	if (!n)
		return false;
	*out = v;
	return true;
}

static int panel_flavors_set(const char *value, const struct kernel_param *kp)
{
	unsigned long v[4];
	const char *p = value;
	int n = 0;

	(void)kp;
	memset(rt_flavors, 0, sizeof(rt_flavors));
	if (p) {
		while (*p && n < PLF110_MAX_FLAVORS) {
			int k;

			while (*p == ' ' || *p == ',' || *p == ';' ||
			       *p == '\n' || *p == '\t')
				p++;
			if (!*p)
				break;
			for (k = 0; k < 4; k++) {
				/* values are separated by ',' and groups by
				 * ';' -- skip either before parsing, otherwise
				 * only the first value of a group would parse */
				while (*p == ' ' || *p == ',' || *p == ';' ||
				       *p == '\n' || *p == '\t')
					p++;
				if (!hex_u32(p, &v[k]))
					goto out;
				while (*p && *p != ',' && *p != ';' &&
				       *p != ' ' && *p != '\n' && *p != '\t')
					p++;
				while (*p == ' ' || *p == '\t')
					p++;
			}
			rt_flavors[n].d_set = v[0];
			rt_flavors[n].d_enum = v[1];
			rt_flavors[n].d_en = v[2];
			rt_flavors[n].d_dis = v[3];
			n++;
			while (*p == ' ' || *p == ',' || *p == ';' ||
			       *p == '\n' || *p == '\t')
				p++;
		}
	}
out:
	WRITE_ONCE(rt_flavor_count, n);
	WRITE_ONCE(state.panel_verified, false);
	state.adapt_tries = 0;

	/*
	 * At load time (this handler runs before module_init) state.work and
	 * state.adapt_dwork are not initialised yet -- only record the table
	 * and let module_init() schedule the first adapt round.  Later writes
	 * (from the service loop or a shell) restart the checks.
	 */
	if (READ_ONCE(state.ready)) {
		if (state.panel_anchor)
			schedule_work(&state.work);
		queue_delayed_work_on(WORK_CPU_UNBOUND, system_wq,
				      &state.adapt_dwork,
				      msecs_to_jiffies(500));
	}
	pr_info("panel_flavors -> %d runtime candidate(s)%s\n", n,
		READ_ONCE(state.ready) ? "" : " (pre-init: stored only)");
	return 0;
}

static int panel_flavors_get(char *buffer, const struct kernel_param *kp)
{
	int i, off = 0;

	(void)kp;
	off += scnprintf(buffer + off, PAGE_SIZE - off, "%d",
			 READ_ONCE(rt_flavor_count));
	for (i = 0; i < READ_ONCE(rt_flavor_count); i++)
		off += scnprintf(buffer + off, PAGE_SIZE - off, " %lx,%lx,%lx,%lx",
				 rt_flavors[i].d_set, rt_flavors[i].d_enum,
				 rt_flavors[i].d_en, rt_flavors[i].d_dis);
	off += scnprintf(buffer + off, PAGE_SIZE - off, "\n");
	return off;
}

static const struct kernel_param_ops panel_flavors_ops = {
	.set = panel_flavors_set,
	.get = panel_flavors_get,
};
module_param_cb(panel_flavors, &panel_flavors_ops, NULL, 0644);

/* ---------------------------------------------------------------- */

/*
 * Retry loop for the anchor + flavour proof.  At boot the panel probe may not
 * have run yet, and a late module reload may have missed it entirely, so keep
 * poking until the anchor is found and verified -- or give up quietly after
 * PLF110_ADAPT_TRIES rounds, in which case the module simply stays read-only.
 * A write to the panel_flavors parameter restarts the loop.
 */
#define PLF110_ADAPT_MS		2000
#define PLF110_ADAPT_TRIES	45

static void adapt_worker(struct work_struct *work)
{
	struct mtk_dsi *dsi = READ_ONCE(state.dsi);

	if (READ_ONCE(state.exiting))
		return;

	if (!READ_ONCE(state.panel_anchor)) {
		/* 1) direct route: struct mtk_dsi still points at the bound
		 *    panel, so the anchor can be read without any probe */
		if (dsi) {
			struct drm_panel *bound = NULL;

			if (!kn_read(&bound,
				     (char *)dsi + PLF110_DSI_OFF_PANEL,
				     sizeof(bound)) && bound)
				resolve_panel_module(bound);
		}

		/* 2) indirect route: raise the hotplug event again so
		 *    userspace re-scans the connector and the panel probe we
		 *    hook runs once more (the notify worker stops after
		 *    PLF110_NOTIFY_TRIES rounds, so restart it here) */
		state.notify_tries = 0;
		queue_delayed_work_on(WORK_CPU_UNBOUND, system_wq,
				      &state.notify_dwork, 0);
	}

	if (dsi)
		schedule_work(&state.work);

	state.adapt_tries++;
	if (!READ_ONCE(state.panel_verified) &&
	    state.adapt_tries < PLF110_ADAPT_TRIES)
		queue_delayed_work_on(WORK_CPU_UNBOUND, system_wq,
				      &state.adapt_dwork,
				      msecs_to_jiffies(PLF110_ADAPT_MS));
}

static int __init plf110_144_mode_init(void)
{
	int ret;

	INIT_WORK(&state.work, worker);
	INIT_DELAYED_WORK(&state.notify_dwork, notify_worker);
	INIT_DELAYED_WORK(&state.adapt_dwork, adapt_worker);

	/* v8.0 第 2 步：145/160/165 的模式模板（几何从 144 抄，只换 clock） */
	hi_prepare_modes();
	/* 零初始化的 state 会让它等于 0（= 145 档），必须显式标成「没有高频」 */
	WRITE_ONCE(state.active_hi_slot, -1);

	ret = register_capture_hooks();
	if (ret) {
		pr_err("capture hooks failed (%d); load after boot.\n", ret);
		return -EAGAIN;
	}

	scnprintf(state.status, sizeof(state.status),
		"installed=0 captured=0 ready=0 dtbo=untouched");
	pr_info("loaded; waiting for panel anchor + DSI capture%s\n",
		dry_run ? " (dry run)" : "");

	/* userspace has to be told about the new mode after it is up */
	queue_delayed_work_on(WORK_CPU_UNBOUND, system_wq, &state.notify_dwork,
			      msecs_to_jiffies(PLF110_NOTIFY_FIRST_MS));

	/* keep looking for the panel anchor and the flavour proof */
	queue_delayed_work_on(WORK_CPU_UNBOUND, system_wq, &state.adapt_dwork,
			      msecs_to_jiffies(PLF110_ADAPT_MS));

	/* from here on a panel_flavors write may schedule work itself */
	WRITE_ONCE(state.ready, true);
	return 0;
}

static void __exit plf110_144_mode_exit(void)
{
	struct mtk_panel_ext *ext;
	void *cur_params;

	mutex_lock(&state.lock);
	state.exiting = true;
	mutex_unlock(&state.lock);

	unregister_capture_hooks();
	unregister_panel_hooks();
	unregister_ofp_hooks();
	cancel_delayed_work_sync(&state.notify_dwork);
	cancel_delayed_work_sync(&state.adapt_dwork);
	flush_work(&state.work);

	ext = state.ext;

	/* Drop the 144Hz entry and rebuild the CRTC tables with the stock
	 * modes, so userspace can no longer ask for an index the kernel no
	 * longer knows. */
	if (state.conn && state.dev) {
		mutex_lock(&state.dev->mode_config.mutex);
		remove_144_mode(state.conn);
		/* v8.0 第 2 步：卸载时同样摘掉高频模式（detach，不 free） */
		remove_hi_modes(state.conn);
		WRITE_ONCE(state.avail_count, count_modes(state.conn));
		if (state.dsi && state.crtc)
			rebuild_driver_modes();
		mutex_unlock(&state.dev->mode_config.mutex);
		notify_mode_change();
	}

	/*
	 * Hand ext->params back to a stock table.
	 *
	 * The param_set hook redirects it at the module's private 144Hz copy while
	 * that mode is selected, and that copy lives in this module -- leaving the
	 * pointer behind after rmmod would leave the DSI driver reading freed
	 * module memory on the next mode change.  (The stock tables themselves are
	 * never written, so there is nothing else to roll back.)
	 */
	if (ext && state.dsi && state.slot_count) {
		void *cur = NULL;

		if (!kn_read(&cur, (char *)ext + PLF110_EXT_OFF_PARAMS,
			     sizeof(cur)) &&
		    cur == (void *)state.ext_144_buf) {
			int i, pick = 0;

			for (i = 0; i < state.slot_count; i++)
				if (state.slots[i].fps == 120)
					pick = i;
			WRITE_ONCE(*(struct mtk_panel_ext **)
				   ((char *)ext + PLF110_EXT_OFF_PARAMS),
				   (struct mtk_panel_ext *)
				   state.slots[pick].addr);
			pr_info("ext->params restored to the stock %uHz table\n",
				state.slots[pick].fps);
		}
	}

	/* v8.0 第 1 步：释放高频参数表副本（ext->params 已在上方复位） */
	mutex_lock(&state.lock);
	hi_free_tables_locked();
	mutex_unlock(&state.lock);

	if (state.patched && ext && state.dsi) {
		int en = 1;

		/* bring the link back to the stock rate first */
		if (!kn_read(&cur_params,
			     (char *)ext + PLF110_EXT_OFF_PARAMS,
			     sizeof(cur_params)) && cur_params)
			slot_capture(cur_params, false);
		patch_all_slots(PLF110_BASE_PLL_CLK, PLF110_BASE_DATA_RATE);
		if (io_cmd_checked(PLF110_IO_MIPI_HOPPING, &en))
			pr_err("link restore refused at unload\n");
		restore_all_slots();
	}

	pr_info("unloaded captures=%lu injections=%lu enum_fixes=%lu "
		"param_fixes=%lu slots=%d\n", state.captures, state.injections,
		state.enum_fixes, state.param_fixes, state.slot_count);
}

module_init(plf110_144_mode_init);
module_exit(plf110_144_mode_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("PLF110 port");
MODULE_DESCRIPTION("PLF110 (OnePlus Ace5 Racing) runtime 144Hz display mode");
MODULE_INFO(name, "plf110_144_mode");
MODULE_INFO(depends, "");
MODULE_INFO(vermagic, PLF110_VERMAGIC);

__visible struct module __this_module
__section(".gnu.linkonce.this_module") = {
	.name = "plf110_144_mode",
	.init = init_module,
#ifdef CONFIG_MODULE_UNLOAD
	.exit = cleanup_module,
#endif
	.arch = MODULE_ARCH_INIT,
};

static const struct modversion_info ____versions[]
__used __section("__versions") = {
	{ 0xea759d7f, "module_layout" },
	{ 0x92997ed8, "_printk" },
	{ 0x4531ab62, "copy_from_kernel_nofault" },
	{ 0x4829a47e, "memcpy" },
	{ 0xdcb764ad, "memset" },
	{ 0x96848186, "scnprintf" },
	{ 0xd5977bfb, "mutex_lock" },
	{ 0xed55cabd, "mutex_unlock" },
	{ 0x407f8acf, "drm_kms_helper_hotplug_event" },
	{ 0x6dc86f5a, "drm_helper_probe_single_connector_modes" },
	{ 0x0472cf3b, "register_kprobe" },
	{ 0xeb78b1ed, "unregister_kprobe" },
	{ 0x79345cb9, "register_kretprobe" },
	{ 0xce598ef2, "unregister_kretprobe" },
	{ 0x732ac580, "queue_work_on" },
	{ 0x15ba50a6, "jiffies" },
	{ 0xb43f9365, "ktime_get" },
	{ 0xbf57e89e, "queue_delayed_work_on" },
	{ 0xf8beca97, "cancel_delayed_work_sync" },
	{ 0x253af43d, "delayed_work_timer_fn" },
	{ 0x79cf5987, "init_timer_key" },
	{ 0x2d3385d3, "system_wq" },
	{ 0x4735ac17, "flush_work" },
	{ 0xeb233a45, "__kmalloc" },
	{ 0xb78e7543, "kmalloc_trace" },
	{ 0x0f15b38a, "kmalloc_caches" },
	{ 0x037a0cba, "kfree" },
	{ 0x4a35d30d, "drm_mode_set_name" },
	{ 0x88f2da8e, "drm_mode_probed_add" },
	{ 0xe1537255, "__list_del_entry_valid" },
	{ 0x68f31cbd, "__list_add_valid" },
	{ 0x091a089b, "param_ops_bool" },
	{ 0x34db050b, "_raw_spin_lock_irqsave" },
	{ 0xd35cce70, "_raw_spin_unlock_irqrestore" },
	{ 0xc2c193d2, "__stack_chk_fail" },
};


/*
 * 7.6.1（修 ColorOS 17 上 >120Hz 亮度调节失灵）：用 4 个参数表之间的最小地址差
 * 估算 struct mtk_panel_params 的真实大小。ColorOS 16 时它是 66584；新系统如果加了
 * 字段，只拷 66584 会把新增字段（亮度等相关）留成 0，表现为高刷下亮度条没反应。
 * 上限 128KB；估不出来就退回 66584（行为与旧版一致）。
 */
static size_t plf110_params_copy_len(void)
{
	unsigned long best = 0;
	int i, j;

	for (i = 0; i < state.slot_count; i++) {
		for (j = 0; j < state.slot_count; j++) {
			unsigned long a = (unsigned long)state.slots[i].addr;
			unsigned long b = (unsigned long)state.slots[j].addr;
			unsigned long d = a > b ? a - b : b - a;

			if (d && (!best || d < best))
				best = d;
		}
	}
	if (best >= PLF110_PARAMS_SIZE && best <= PLF110_PARAMS_MAX) {
		if (best != PLF110_PARAMS_SIZE)
			pr_info("plf110: params stride %lu (was %u) -> copy %lu bytes\n",
				best, (unsigned)PLF110_PARAMS_SIZE, best);
		return (size_t)best;
	}
	return PLF110_PARAMS_SIZE;
}

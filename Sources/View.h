#ifndef YB_VIEW_H
#define YB_VIEW_H
#include "Memory.h"
#define WIDTH 436
#define HEIGHT 604
#define MINI_W 174
#define MINI_H 58
#define TINY_W 92
#define TINY_H 38
#define HITS 40
typedef unsigned int Color;

typedef struct {
    double x, y;
} Pt;

enum { LEFT = 0, CENTER = 1, RIGHT = 2 };

enum {
    NONE,
    MINI,
    SETTINGS,
    CLOSE,
    PERIOD,
    FILTER,
    REFRESH,
    PREV,
    NEXT,
    ACTIVITY,
    CHART,
    INTERVAL1,
    INTERVAL2,
    INTERVAL3,
    SHOWMINI,
    COMPACT,
    ALERT,
    FREE,
    MENUTEXT,
    EXIT,
    RESET,
    ABOUT,
    APP = 30,
    LOCK = 40,
    QUIT = 50
};

typedef struct {
    int tag;
    double x, y, w, h;
    const char *hint;
} Hit;

typedef struct {
    Hit list[HITS];
    int count;
} HitMap;

typedef struct {
    Memory mem;
    Bytes selfBytes;
    History history;
    AppRow apps[VISIBLE_MAX];
    int count, page, interval, hover, focus, pressed;
    double cursorX;
    bool settings, showMini, compact, alert, freeMode, menuText, longRange, hiddenOnly;
    char notice[192];
} Model;

typedef struct Painter Painter;

struct Painter {
    void *ctx;
    Model *s;
    HitMap *map;
};

static void box(Painter *, double, double, double, double, double, Color, double);
static void ybOutline(Painter *, double, double, double, double, double, Color, double);
static void line(Painter *, double, double, double, double, double, Color);
static void arc(Painter *, double, double, double, double, double, double, Color);
static void trace(Painter *, Pt *, int, double, Color, double);
static double label(Painter *, const char *, double, double, double, double, int, Color, int);
static void appIcon(Painter *, int, double, double, double);
static void brand(Painter *, double, double, double);

static const Color ink = 0x18253B;
static const Color sub = 0x5C6D85;
static const Color dim = 0x738399;
static const Color blue = 0x356BF6;
static const Color faint = 0xE9EFF6;
static const Color pale = 0xECF2FF;
static const Color white = 0xFFFFFF;
static const Color canvas = 0xF3F6FB;
static const Color violet = 0x9982ED;
static const Color teal = 0x30B9AD;
static const Color red = 0xDF5349;

static Color accent(int level) {
    return level == 1 ? 0x14996F : level == 2 ? 0xCC7814 : level == 4 ? red : dim;
}

static Color tint(int level) {
    return level == 1 ? 0xE4F7EF : level == 2 ? 0xFFF1D9 : level == 4 ? 0xFFECEA : canvas;
}

static int miniW(Model *s) {
    return s->compact ? TINY_W : MINI_W;
}

static int miniH(Model *s) {
    return s->compact ? TINY_H : MINI_H;
}

static Hit hitAt(const HitMap *m, double x, double y) {
    for (int i = m->count - 1; i >= 0; --i) {
        Hit h = m->list[i];
        if (x >= h.x && y >= h.y && x < h.x + h.w && y < h.y + h.h)
            return h;
    }
    return (Hit){0};
}

static void hit(Painter *p, int tag, double x, double y, double w, double h, const char *hint) {
    if (p->map && p->map->count < HITS)
        p->map->list[p->map->count++] = (Hit){tag, x, y, w, h, hint};
    if (tag == p->s->focus && tag != CHART)
        ybOutline(p, x, y, w, h, 7, blue, 1.5);
}

static bool hot(Painter *p, int key) {
    return p->s->hover == key || p->s->pressed == key;
}

static void dot(Painter *p, double x, double y, double r, Color c) {
    box(p, x - r, y - r, 2 * r, 2 * r, r, c, 1);
}

static void text(Painter *p, const char *v, double x, double y, double width, double size, int weight,
                 Color c) {
    label(p, v, x, y, width, size, weight, c, LEFT);
}

static void cent(Painter *p, const char *v, double x, double y, double width, double size, int weight,
                 Color c) {
    label(p, v, x, y, width, size, weight, c, CENTER);
}

static void alignR(Painter *p, const char *v, double x, double y, double width, double size, int weight,
                   Color c) {
    label(p, v, x, y, width, size, weight, c, RIGHT);
}

static void card(Painter *p, double x, double y, double w, double h, double r) {
    box(p, x, y + 1, w, h, r, 0x1C426A, .035);
    box(p, x, y, w, h, r, white, 1);
    ybOutline(p, x + .5, y + .5, w - 1, h - 1, r - .5, 0xE2E9F4, 1);
}

static void glyph(Painter *p, int tag, double x, double y, Color c) {
#define seg(X, Y, A, B) line(p, x + (X), y + (Y), x + (A), y + (B), 1.55, c)
    switch (tag) {
    case MINI:
        ybOutline(p, x - 8, y - 6, 16, 12, 3, c, 1.45);
        box(p, x - .5, y - .5, 6, 4.2, 1, c, 1);
        break;
    case SETTINGS:
        seg(-7, -4, 7, -4);
        seg(-7, 4, 7, 4);
        dot(p, x - 3, y - 4, 2.85, c);
        dot(p, x - 3, y - 4, 1.3, white);
        dot(p, x + 3, y + 4, 2.85, c);
        dot(p, x + 3, y + 4, 1.3, white);
        break;
    case CLOSE:
        seg(-5, -5, 5, 5);
        seg(5, -5, -5, 5);
        break;
    case PREV:
        seg(2, -4, -2, 0);
        seg(-2, 0, 2, 4);
        break;
    case NEXT:
        seg(-2, -4, 2, 0);
        seg(2, 0, -2, 4);
        break;
    case REFRESH:
        arc(p, x, y, 6, 2, 323, 1.5, c);
        seg(1.2, -3.4, 5.2, -3.4);
        seg(5.2, -7.4, 5.2, -3.4);
        break;
    case ACTIVITY:
        seg(-4, 4, 4, -4);
        seg(-2, -4, 4, -4);
        seg(4, -4, 4, 2);
        break;
    case LOCK:
    case LOCK + 1:
        arc(p, x, y - 2, 3, 180, 360, 1.35, c);
        seg(-3, -2, -3, 0);
        if (tag == LOCK) {
            seg(3, -2, 3, 0);
            box(p, x - 5, y - 1, 10, 8, 2, c, 1);
            dot(p, x, y + 2.5, 1, white);
        } else
            ybOutline(p, x - 4.5, y, 9, 6.5, 1.8, c, 1.3);
        break;
    }
#undef seg
}

static void action(Painter *p, int key, double x, double y, const char *hint, bool enabled, bool selected) {
    if (enabled && (hot(p, key) || selected))
        box(p, x - 15, y - 14, 30, 28, 8, selected ? pale : 0xE9EEF6, 1);
    glyph(p, key == SETTINGS && p->s->settings ? PREV : key, x, y,
          enabled ? (selected ? blue : sub) : 0xC6CEDA);
    if (enabled)
        hit(p, key, x - 15, y - 14, 30, 28, hint);
}

static void chart(Painter *p, double x, double y, double w, double h, bool small) {
    Model *s = p->s;
    Sample a[CHART_MAX];
    Pt points[CHART_MAX];
    double seconds = small || !s->longRange ? 300 : 1800;
    int n = historyPlot(&s->history, seconds, small ? 36 : CHART_MAX, a);
    if (!small) {
        for (int k = 0; k < 3; k++)
            line(p, x, y + k * h / 2, x + w, y + k * h / 2, .7, 0xEEF2F8);
        hit(p, CHART, x - 4, y - 4, w + 8, h + 8, "移动光标查看历史用量");
    }
    if (!n || !s->mem.total) {
        if (!small)
            cent(p, "暂无内存数据", x, y + h / 2, w, 12, 400, dim);
        return;
    }
    double hi = a[0].value, lo = hi;
    for (int i = 0; i < n; i++) {
        hi = fmax(hi, a[i].value);
        lo = fmin(lo, a[i].value);
    }
    double span = fmax(.075 * s->mem.total, (hi - lo) * 1.35);
    double mid = clamp((hi + lo) / 2, span * .5, s->mem.total - span * .5);
    int nearest = 0;
    for (int i = 0; i < n; i++) {
        double xp = x + w * (1 - (a[0].t - a[i].t) / seconds);
        double yp = y + h * clamp(.5 + (mid - a[i].value) / span, .04, .96);
        points[i] = (Pt){xp, yp};
        if (fabs(xp - s->cursorX) < fabs(points[nearest].x - s->cursorX))
            nearest = i;
    }
    Color col = s->mem.level >= 2 ? accent(s->mem.level) : blue;
    if (n > 1)
        trace(p, points, n, y + h, col, small ? 1.65 : 2.1);
    if (!small && a[0].t - a[n - 1].t < seconds * .18)
        text(p, "正在记录趋势…", x + 1, y + h * .5, w * .65, 11, 400, dim);
    if (!small && s->hover == CHART) {
        double xx = points[nearest].x, bx = clamp(xx - 62, x, x + w - 124);
        line(p, xx, y, xx, y + h, 1, 0xAABFEF);
        char size[32], tip[80];
        amount(size, a[nearest].value);
        int dt = (int)lround(a[0].t - a[nearest].t);
        if (dt >= 60)
            snprintf(tip, sizeof(tip), "%d 分前   %s", dt / 60, size);
        else if (dt)
            snprintf(tip, sizeof(tip), "%d 秒前   %s", dt, size);
        else
            snprintf(tip, sizeof(tip), "现在   %s", size);
        box(p, bx, y - 16, 124, 23, 7, ink, .96);
        cent(p, tip, bx, y - 4.5, 124, 11, 500, white);
    } else
        nearest = 0;
    Pt t = points[nearest];
    if (!small) {
        box(p, t.x - 7, t.y - 7, 14, 14, 7, col, .13);
        dot(p, t.x, t.y, 4.5, white);
    }
    dot(p, t.x, t.y, small ? 2.1 : 3.1, col);
}

static void mini(Painter *p) {
    Model *s = p->s;
    Memory m = s->mem;
    double w = miniW(s), h = miniH(s), y = h / 2, x = s->compact ? 20 : 28, r = s->compact ? 10 : 16;
    box(p, 0, 0, w, h, s->compact ? 19 : 18, white, .985);
    ybOutline(p, .5, .5, w - 1, h - 1, s->compact ? 18.5 : 17.5, 0xDEE6F3, 1);
    Color c = m.level >= 2 ? accent(m.level) : blue;
    double sw = s->compact ? 3 : 4, rate = m.total ? (double)m.used / m.total : 0;
    arc(p, x, y, r, 0, 360, sw, 0xE6ECF8);
    if (rate > 0)
        arc(p, x, y, r, -90, -90 + 360 * rate, sw, c);
    dot(p, x, y, s->compact ? 2.6 : 3.9, accent(m.level));
    char val[32] = "—";
    if (m.total) {
        if (s->freeMode && !s->compact)
            amount(val, m.total - m.used);
        else
            snprintf(val, sizeof(val), "%d%%", percent(m));
    }
    if (s->compact)
        cent(p, val, 33, y, 51, 15, 650, ink);
    else {
        text(p, val, 55, 20.5, 73, s->freeMode ? 14 : 19, 650, ink);
        text(p, s->freeMode ? "估算可用" : pressureName(m.level), 55, 39.5, 70, 10.5, 500, accent(m.level));
        chart(p, s->freeMode ? 126 : 113, 17, s->freeMode ? 34 : 47, 24, true);
    }
}

static void segment(Painter *p, int tag, double x, double y, double w, const char *v, bool on) {
    if (on) {
        box(p, x, y + 1, w, 22, 6, 0x153768, .07);
        box(p, x, y, w, 22, 6, white, 1);
        ybOutline(p, x + .35, y + .35, w - .7, 21.3, 5.8, 0xE0E6EE, .7);
    }
    cent(p, v, x, y + 11, w, 11.5, on ? 600 : 450, on ? ink : hot(p, tag) ? blue : sub);
    hit(p, tag, x, y, w, 22, v);
}

static void overview(Painter *p) {
    Model *s = p->s;
    Memory m = s->mem;
    card(p, 14, 54, 408, 257, 17);
    text(p, "已用内存", 32, 81, 65, 13, 550, sub);
    box(p, 100, 70.5, 75, 21, 10.5, tint(m.level), 1);
    dot(p, 112, 81, 3, accent(m.level));
    text(p, pressureName(m.level), 121, 81, 52, 11.2, 550, accent(m.level));
    box(p, 290, 68, 114, 26, 8, 0xF0F3F8, 1);
    segment(p, PERIOD, 292, 70, 52, "5 分钟", !s->longRange);
    segment(p, PERIOD + 100, 344, 70, 58, "30 分钟", s->longRange);
    char v[32] = "—", total[40] = "", swap[32] = "—";
    if (m.total) {
        snprintf(v, sizeof(v), "%.2f", (double)m.used / GB);
        snprintf(total, sizeof(total), "/ %.0f GB", (double)m.total / GB);
        if (m.swapValid)
            amount(swap, m.swap);
    }
    double a = label(p, v, 30, 118, 158, 39, 650, ink, LEFT);
    text(p, total, 38 + a, 124, 88, 16, 500, dim);
    double b = label(p, swap, 317, 124, 87, 13, 600, ink, RIGHT);
    alignR(p, "交换空间", 322 - b, 124, 71, 12, 450, sub);
    chart(p, 33, 150, 369, 57, false);
    text(p, s->longRange ? "30 分钟前" : "5 分钟前", 32, 221, 105, 10.5, 400, dim);
    alignR(p, "现在", 338, 221, 66, 10.5, 400, dim);
    Color c[] = {blue, violet, teal, 0xD7E0EE};
    const char *t[] = {"应用", "系统固定", "压缩", "估算可用"};
    Bytes vals[] = {m.app, m.wired, m.compressed, m.total - m.used};
    double pos = 32;
    int active = 0;
    for (int i = 0; i < 4; i++)
        if (vals[i])
            active++;
    if (!active)
        box(p, 32, 239, 372, 8, 4, faint, 1);
    for (int i = 0; i < 4; i++) {
        if (vals[i]) {
            double width = (372 - 3 * (active - 1)) * (double)vals[i] / m.total;
            box(p, pos, 239, width, 8, fmin(4, width / 2), c[i], 1);
            pos += width + 3;
        }
        double x = 32 + 96 * i;
        dot(p, x + 3, 265, 3.35, c[i]);
        text(p, t[i], x + 12, 265, 77, 11.5, 450, sub);
        if (m.total)
            amount(v, vals[i]);
        else
            strcpy(v, "—");
        text(p, v, x, 286, 86, 14, 600, ink);
    }
}

static void appsPanel(Painter *p) {
    Model *s = p->s;
    card(p, 14, 323, 408, 267, 17);
    char str[64];
    text(p, "应用占用", 32, 349, 76, 15, 600, ink);
    snprintf(str, sizeof(str), "%d", s->count);
    box(p, 102, 340, 26, 18, 7, canvas, 1);
    cent(p, str, 102, 349, 26, 11, 550, sub);
    if (hot(p, FILTER) || s->hiddenOnly)
        box(p, 274, 336, 94, 26, 8, pale, 1);
    Color fc = s->hiddenOnly ? blue : sub;
    ybOutline(p, 284, 343, 12, 12, 3, s->hiddenOnly ? blue : 0xC7D1DF, 1.2);
    if (s->hiddenOnly) {
        box(p, 284, 343, 12, 12, 3, blue, 1);
        line(p, 287, 349, 289, 351, 1.5, white);
        line(p, 289, 351, 293, 346.5, 1.5, white);
    }
    text(p, "仅已隐藏", 303, 349, 63, 12, 500, fc);
    hit(p, FILTER, 274, 336, 94, 26, "只看用 ⌘H 隐藏的应用");
    action(p, REFRESH, 391, 349, "刷新内存与列表", true, false);
    if (!s->count) {
        cent(p, s->hiddenOnly ? "没有已隐藏的应用" : "没有可列出的应用", 30, 437, 376, 14, 550, ink);
        cent(p, s->hiddenOnly ? "取消上方筛选，查看全部应用" : "此处仅列出当前用户的窗口应用", 30, 462, 376,
             12, 400, sub);
    }
    for (int row = 0; row < ROWS; row++) {
        int k = s->page * ROWS + row;
        if (k >= s->count)
            break;
        AppRow *r = &s->apps[k];
        double y = 394 + row * 44;
        if (hot(p, APP + row))
            box(p, 23, y - 20, 390, 40, 9, canvas, 1);
        appIcon(p, r->pid, 30, y - 15, 30);
        double w = label(p, r->name, 69, y, r->hidden ? 109 : 148, 13.5, 550, ink, LEFT);
        if (r->hidden) {
            box(p, 75 + w, y - 8.5, 39, 17, 5, canvas, 1);
            cent(p, "隐藏", 75 + w, y, 39, 10, 500, dim);
        }
        if (r->known)
            amount(str, r->bytes);
        else
            strcpy(str, "—");
        alignR(p, str, 218, y, 91, 13.5, 550, ink);
        hit(p, APP + row, 24, y - 20, 288, 40, "切换到这个应用");
        if (r->blocked) {
            cent(p, "系统保留", 323, y, 81, 11.5, 500, dim);
        } else if (r->pending) {
            cent(p, "等待退出…", 322, y, 82, 11.5, 500, dim);
        } else {
            if (hot(p, LOCK + row))
                box(p, 317, y - 13, 28, 26, 7, pale, 1);
            glyph(p, r->locked ? LOCK : LOCK + 1, 331, y - 1,
                  r->locked || hot(p, LOCK + row) ? blue : 0xA1B0C3);
            hit(p, LOCK + row, 317, y - 14, 28, 28, r->locked ? "取消保护" : "保护此应用，防止误退");
            if (canRequest(r)) {
                bool h = hot(p, QUIT + row);
                box(p, 353, y - 12, 51, 24, 7, h ? 0xFFEBE9 : canvas, 1);
                cent(p, "退出", 353, y, 51, 12, 500, h ? red : sub);
                hit(p, QUIT + row, 352, y - 14, 53, 28, "确认后请求正常退出");
            } else
                cent(p, "已保护", 353, y, 51, 11.5, 500, dim);
        }
    }
    line(p, 32, 548, 404, 548, 1, faint);
    if (s->notice[0])
        text(p, s->notice, 32, 568, 267, 11.5, 500, blue);
    else {
        text(p, "活动监视器", 32, 568, 72, 12, 500, hot(p, ACTIVITY) ? blue : sub);
        glyph(p, ACTIVITY, 104, 568, hot(p, ACTIVITY) ? blue : dim);
        hit(p, ACTIVITY, 25, 554, 93, 28, "打开系统活动监视器");
    }
    int pages = pageCount(s->count);
    action(p, PREV, 316, 568, "上一页", s->page > 0, false);
    snprintf(str, sizeof(str), "%d / %d", s->page + 1, pages);
    cent(p, str, 331, 568, 48, 12, 500, sub);
    action(p, NEXT, 393, 568, "下一页", s->page + 1 < pages, false);
}

static void toggle(Painter *p, int tag, double y, const char *title, const char *info, bool on) {
    text(p, title, 33, y - 9, 299, 14, 550, ink);
    text(p, info, 33, y + 12, 301, 11.5, 400, sub);
    box(p, 362, y - 11.5, 41, 23, 11.5, on ? blue : 0xCBD5E3, 1);
    dot(p, on ? 391.5 : 373.5, y, 9, white);
    hit(p, tag, 25, y - 26, 386, 52, title);
}

static void options(Painter *p) {
    Model *s = p->s;
    card(p, 14, 54, 408, 266, 17);
    toggle(p, SHOWMINI, 89, "桌面浮窗", "拖动定位，单击打开面板，右键查看更多操作", s->showMini);
    line(p, 32, 121, 404, 121, 1, faint);
    toggle(p, COMPACT, 154, "精简浮窗", "只显示占用比例和压力颜色", s->compact);
    line(p, 32, 186, 404, 186, 1, faint);
    toggle(p, FREE, 219, "显示估算可用内存", "在标准浮窗中用可用容量替代占用比例", s->freeMode);
    line(p, 32, 251, 404, 251, 1, faint);
    toggle(p, ALERT, 284, "内存压力提醒", "压力升高时临时显示浮窗，恢复后自动收起", s->alert);
    card(p, 14, 332, 408, 142, 17);
    text(p, "采样间隔", 33, 358, 116, 14, 550, ink);
    text(p, "收起面板后暂停扫描应用", 33, 381, 168, 11.5, 400, sub);
    box(p, 229, 355, 175, 26, 8, 0xF0F3F8, 1);
    segment(p, INTERVAL1, 231, 357, 54, "2 秒", s->interval == 2);
    segment(p, INTERVAL2, 285, 357, 54, "5 秒", s->interval == 5);
    segment(p, INTERVAL3, 339, 357, 63, "10 秒", s->interval == 10);
    line(p, 32, 402, 404, 402, 1, faint);
    toggle(p, MENUTEXT, 437, "菜单栏百分比", "关闭后仅显示余白图标", s->menuText);
    box(p, 14, 490, 197, 40, 12, hot(p, RESET) ? pale : white, 1);
    cent(p, "重置浮窗位置", 14, 510, 197, 13, 550, blue);
    hit(p, RESET, 14, 490, 197, 40, "移动到主屏幕右上角");
    box(p, 225, 490, 197, 40, 12, hot(p, EXIT) ? 0xFFEAE7 : white, 1);
    cent(p, "退出余白", 225, 510, 197, 13, 550, red);
    hit(p, EXIT, 225, 490, 197, 40, "关闭余白和浮窗");
    char self[32] = "—", foot[100];
    if (s->selfBytes)
        amount(self, s->selfBytes);
    snprintf(foot, sizeof(foot), "余白自身占用   %s", self);
    text(p, foot, 25, 564, 193, 12, 500, sub);
    alignR(p, "统计口径与使用说明  ↗", 211, 564, 198, 12, 450, hot(p, ABOUT) ? blue : sub);
    hit(p, ABOUT, 246, 548, 170, 32, "了解内存指标和数据范围");
}

static void mainPanel(Painter *p) {
    Model *s = p->s;
    p->map->count = 0;
    box(p, 0, 0, WIDTH, HEIGHT, 21, canvas, 1);
    ybOutline(p, .5, .5, WIDTH - 1, HEIGHT - 1, 20.5, 0xDEE6EF, 1);
    if (s->settings) {
        action(p, SETTINGS, 30, 27, "返回", true, false);
        text(p, "偏好设置", 51, 27, 146, 16, 650, ink);
    } else {
        brand(p, 21, 15, 24);
        text(p, "余白", 52, 27, 44, 17, 650, ink);
        line(p, 99, 21, 99, 33, 1, 0xCFD8E4);
        text(p, "内存监视器", 112, 27, 100, 12.5, 450, sub);
        action(p, SETTINGS, 363, 27, "偏好设置  ⌘,", true, false);
    }
    action(p, MINI, 324, 27, s->showMini ? "隐藏浮窗" : "显示浮窗", true, s->showMini);
    line(p, 383, 20, 383, 34, 1, 0xD9E0EB);
    action(p, CLOSE, 403, 27, "收起面板  Esc", true, false);
    if (s->settings)
        options(p);
    else {
        overview(p);
        appsPanel(p);
    }
}
#endif

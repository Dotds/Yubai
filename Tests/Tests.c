// Portable tests. No macOS access or application termination.
// The checks must execute even when the compiler defines NDEBUG in an optimized build.
#ifdef NDEBUG
#undef NDEBUG
#endif
#include "View.h"
#include <assert.h>

static int checks, draws;
#define CHECK(a)                                                                                           \
    do {                                                                                                   \
        assert(a);                                                                                         \
        checks++;                                                                                          \
    } while (0)

static void bounds(double x, double y, double w, double h) {
    CHECK(isfinite(x) && isfinite(y) && isfinite(w) && isfinite(h));
    CHECK(x >= -0.01 && y >= -0.01 && w >= 0 && h >= 0 && x + w <= WIDTH + .01 && y + h <= HEIGHT + .01);
    draws++;
}

static void box(Painter *p, double x, double y, double w, double h, double r, Color c, double a) {
    bounds(x, y, w, h);
}

static void ybOutline(Painter *p, double x, double y, double w, double h, double r, Color c, double a) {
    bounds(x, y, w, h);
}

static void line(Painter *p, double x, double y, double u, double v, double sw, Color c) {
    bounds(x, y, 0, 0);
    bounds(u, v, 0, 0);
}

static void arc(Painter *p, double x, double y, double r, double a, double e, double sw, Color c) {
    bounds(x - r, y - r, 2 * r, 2 * r);
}

static void trace(Painter *p, Pt *t, int n, double b, Color c, double sw) {
    CHECK(n > 1 && n <= CHART_MAX);
    for (int i = 0; i < n; i++) {
        bounds(t[i].x, t[i].y, 0, 0);
        CHECK(t[i].y <= b);
        if (i)
            CHECK(t[i - 1].x >= t[i].x);
    }
}

static double label(Painter *p, const char *v, double x, double y, double w, double size, int wt, Color c,
                    int align) {
    bounds(x, y, w, 0);
    CHECK(v && size > 0);
    return fmin(w, size * .6 * strlen(v));
}

static void appIcon(Painter *p, int pid, double x, double y, double d) {
    bounds(x, y, d, d);
}

static void brand(Painter *p, double x, double y, double d) {
    bounds(x, y, d, d);
}

static void testSamples(void) {
    Memory m = usage(8 * GB, 4096, 1026294, 0, 364380, 219676, 1, true, 384 * MB);
    CHECK(m.used == m.app + m.wired + m.compressed);
    CHECK(percent(m) == 77);
    CHECK(m.compressed == 219676ull * 4096 && m.swap == 384 * MB);
    m = usage(16 * GB, 16384, 128000, 3000, 1234, 1024, 2, false, 0);
    CHECK(m.app == 125000 * 16384ull && m.level == 2 && !m.swapValid);
    m = usage(GB, 4096, 2, 5, 100, 120, 9, true, 1024);
    CHECK(m.app == 0 && m.level == 0 && m.used < GB);
    m = usage(8 * GB, 16384, 8000000, 9, 600000, 500, 4, true, 0);
    CHECK(m.used == m.total && percent(m) == 100 && m.level == 4);
    CHECK(percent((Memory){0}) == 0);
    char v[32];
    amount(v, 0);
    CHECK(!strcmp(v, "0 MB"));
    amount(v, 1);
    CHECK(!strcmp(v, "<1 MB"));
    amount(v, GB * 3 / 2);
    CHECK(!strcmp(v, "1.50 GB"));
    for (int i = 0; i < 10000; i++) {
        uint64_t installed = ((uint64_t)1 << (i % 10)) * GB;
        m = usage(installed, i & 1 ? 4096 : 16384, rand() % 1000000, rand() % 1000000, rand() % 100000,
                  rand() % 155000, i % 7, i % 2, i * MB);
        CHECK(m.used <= installed && m.used == m.app + m.wired + m.compressed);
        CHECK(percent(m) >= 0 && percent(m) <= 100);
    }
}

static void testHistory(void) {
    History h = {0};
    Sample a[CHART_MAX] = {0};
    CHECK(historyPlot(&h, 300, 10, a) == 0);
    for (int i = 0; i < 10000; i++)
        record(&h, 2 * i, i);
    CHECK(h.count == HISTORY && historyGet(&h, 0).value == 9999);
    CHECK(historyGet(&h, HISTORY - 1).value == 10000 - HISTORY);
    CHECK(historyPlot(&h, 0, CHART_MAX, a) == 0);
    CHECK(historyPlot(&h, -1, CHART_MAX, a) == 0);
    CHECK(historyPlot(&h, NAN, CHART_MAX, a) == 0);
    CHECK(historyPlot(&h, 60, 0, a) == 0);
    CHECK(historyPlot(&h, 60, 1, a) == 1 && a[0].value == 9999);
    int n = historyPlot(&h, 1800, CHART_MAX, a);
    CHECK(n == CHART_MAX && a[0].value == 9999 && a[n - 1].value == 9099);
    for (int i = 1; i < n; i++)
        CHECK(a[i].t < a[i - 1].t);
    n = historyPlot(&h, 300, CHART_MAX, a);
    CHECK(n == 151);
    record(&h, 19998.5, 123);
    CHECK(historyGet(&h, 0).value == 123 && h.count == HISTORY);
    record(&h, 20090, 456);
    CHECK(h.count == 1 && historyGet(&h, 0).value == 456);
    record(&h, 42, 654);
    CHECK(h.count == 1 && historyGet(&h, 0).value == 654);
}

static void testManagement(void) {
    AppRow r = {.pid = 131};
    CHECK(canRequest(&r));
    r.locked = true;
    CHECK(!canRequest(&r));
    r.locked = false;
    r.blocked = true;
    CHECK(!canRequest(&r));
    r.blocked = false;
    r.pending = true;
    CHECK(!canRequest(&r));
    r.pending = false;
    r.pid = 1;
    CHECK(!canRequest(&r) && !canRequest(NULL));
    AppRow a[4] = {{.pid = 5, .known = true, .bytes = 9},
                   {.pid = 2, .known = true, .bytes = 9},
                   {.pid = 3, .known = true, .bytes = 10},
                   {.pid = 4}};
    CHECK(containsMainPID(a, 4, 2) && !containsMainPID(a, 4, 1) && !containsMainPID(a, 0, 2));
    CHECK(shouldShowAlert(true, false, false, 1, 2));
    CHECK(!shouldShowAlert(true, false, false, 2, 2));
    CHECK(shouldShowAlert(true, false, false, 2, 4));
    CHECK(shouldShowAlert(true, false, true, 4, 2));
    CHECK(!shouldShowAlert(true, false, true, 4, 1));
    CHECK(!shouldShowAlert(true, true, false, 1, 4));
    CHECK(!shouldShowAlert(false, false, true, 1, 4));
    qsort(a, 4, sizeof(AppRow), bySize);
    CHECK(a[0].pid == 3 && a[1].pid == 2 && a[2].pid == 5 && a[3].pid == 4);
    const char *b[] = {"/A.app", "/A.app/B.app", "/C.app", NULL};
    CHECK(matchBundle("/A.app/X", b, 4) == 0 && matchBundle("/A.app/B.app/Y", b, 4) == 1);
    CHECK(matchBundle("/A.app.old/X", b, 4) == -1 && matchBundle("/D.app/B.app/X", b, 4) == -1);
    CHECK(pageCount(0) == 1 && pageCount(4) == 1 && pageCount(5) == 2 && pageCount(256) == 64);
}

static void testViews(void) {
    Model s = {.count = 6, .showMini = true, .menuText = true, .interval = 5};
    s.mem = usage(8 * GB, 4096, 1026294, 0, 364380, 219676, 1, true, 384 * MB);
    for (int i = 0; i < ROWS; i++)
        s.apps[i] = (AppRow){.known = true, .pid = 200 + i, .bytes = 134 * MB, .name = "窗口"};
    s.apps[1].locked = true;
    s.apps[2].blocked = true;
    s.apps[3].pending = true;
    for (int k = 0; k < 901; k++)
        record(&s.history, k * 2, GB * 4 + (k % 100) * MB);
    HitMap map = {0};
    Painter p = {NULL, &s, &map};
    mainPanel(&p);
    CHECK(hitAt(&map, 374, 394).tag == QUIT);
    CHECK(hitAt(&map, 374, 438).tag == 0 && hitAt(&map, 374, 482).tag == 0 &&
          hitAt(&map, 374, 526).tag == 0);
    CHECK(hitAt(&map, 330, 438).tag == LOCK + 1 && hitAt(&map, 330, 482).tag == NONE);
    CHECK(hitAt(&map, 390, 568).tag == NEXT && hitAt(&map, 315, 568).tag == NONE);
    CHECK(hitAt(&map, 306, 80).tag == PERIOD && hitAt(&map, 377, 80).tag == PERIOD + 100);
    for (int i = 0; i < 256; i++) {
        s.settings = i & 1;
        s.longRange = i & 2;
        s.compact = i & 4;
        s.freeMode = i & 8;
        s.hiddenOnly = i & 16;
        s.hover = i & 32 ? CHART : NONE;
        s.cursorX = i * 2;
        if (i == 128)
            s.mem = (Memory){0};
        if (i % 13 == 0)
            s.count = 0;
        else
            s.count = 6;
        mainPanel(&p);
        CHECK(map.count > 0 && map.count < HITS);
        for (int k = 0; k < map.count; k++) {
            Hit h = map.list[k];
            CHECK(hitAt(&map, h.x + h.w / 2, h.y + h.h / 2).tag == h.tag);
        }
        mini(&p);
    }
}

int main(void) {
    testSamples();
    testHistory();
    testManagement();
    testViews();
    printf("OK | %d checks | %d rendered primitives | usage, history, controls, app protection\n", checks,
           draws);
    return 0;
}

#ifndef YB_MEMORY_H
#define YB_MEMORY_H
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <stdlib.h>

#define MB (1024ull * 1024)
#define GB (1024ull * MB)
#define HISTORY 920
#define CHART_MAX 184
#define ROWS 4
#define VISIBLE_MAX 256
typedef uint64_t Bytes;

typedef struct {
    Bytes total, used, app, wired, compressed, swap;
    int level; // 0 unavailable, 1 normal, 2 warning, 4 critical
    bool swapValid;
} Memory;

static Bytes lesser(Bytes a, Bytes b) {
    return a < b ? a : b;
}

static Memory usage(Bytes total, Bytes page, uint32_t internal, uint32_t purgeable, uint32_t wired,
                    uint32_t compressed, int pressure, bool hasSwap, Bytes swap) {
    Memory m = {0};
    m.total = total;
    m.wired = lesser(total, wired * page);
    m.compressed = lesser(total - m.wired, compressed * page);
    m.app =
        lesser(total - m.wired - m.compressed, (internal > purgeable ? internal - purgeable : 0) * page);
    m.used = m.wired + m.compressed + m.app;
    m.swap = swap;
    m.swapValid = hasSwap;
    m.level = (pressure == 1 || pressure == 2 || pressure == 4) ? pressure : 0;
    return m;
}

static int percent(Memory m) {
    return m.total ? (int)lround(100.0 * m.used / m.total) : 0;
}

static void amount(char buf[32], Bytes bytes) {
    if (bytes >= GB)
        snprintf(buf, 32, "%.2f GB", (double)bytes / GB);
    else if (bytes > 0 && bytes < MB)
        snprintf(buf, 32, "<1 MB");
    else
        snprintf(buf, 32, "%.0f MB", (double)bytes / MB);
}

static const char *pressureName(int level) {
    switch (level) {
    case 1:
        return "压力正常";
    case 2:
        return "压力偏高";
    case 4:
        return "压力很高";
    default:
        return "压力未知";
    }
}

typedef struct {
    double t;
    Bytes value;
} Sample;

typedef struct {
    Sample samples[HISTORY];
    int count, next;
} History;

static Sample historyGet(const History *h, int age) {
    return h->samples[(h->next + HISTORY - 1 - age) % HISTORY];
}

static void record(History *h, double t, Bytes used) {
    if (h->count && (t < historyGet(h, 0).t || t - historyGet(h, 0).t > 65))
        h->count = h->next = 0;
    if (h->count && t - historyGet(h, 0).t < 1.85) {
        h->samples[(h->next + HISTORY - 1) % HISTORY].value = used;
        return;
    }
    h->samples[h->next] = (Sample){t, used};
    h->next = (h->next + 1) % HISTORY;
    if (h->count < HISTORY)
        h->count++;
}

// Reduce the graph to one recent sample per display column. Preserve actual timestamps.
static int historyPlot(const History *h, double seconds, int bins, Sample *out) {
    if (!h->count || bins < 1 || !isfinite(seconds) || seconds <= 0)
        return 0;
    if (bins > CHART_MAX)
        bins = CHART_MAX;
    double t = historyGet(h, 0).t;
    int n = 0, last = -1;
    for (int k = 0; k < h->count; k++) {
        Sample a = historyGet(h, k);
        if (t - a.t > seconds)
            break;
        int bin = (int)((t - a.t) / seconds * (bins - 1) + 0.00001);
        if (bin != last) {
            out[n++] = a;
            last = bin;
        }
    }
    return n;
}

typedef struct {
    int pid, count;
    Bytes bytes;
    bool known, locked, hidden, blocked, pending;
    char name[1024];
} AppRow;

// Closing a warning widget dismisses that level. Show it again only on escalation or a new episode.
static bool shouldShowAlert(bool enabled, bool pinned, bool alreadyVisible, int previous, int current) {
    if (!enabled || pinned || current < 2)
        return false;
    return alreadyVisible || current > previous;
}

static bool containsMainPID(const AppRow *rows, int n, int pid) {
    for (int i = 0; i < n; i++)
        if (rows[i].pid == pid)
            return true;
    return false;
}

static int bySize(const void *a, const void *b) {
    const AppRow *x = a, *y = b;
    if (x->known != y->known)
        return x->known ? -1 : 1;
    if (x->bytes != y->bytes)
        return x->bytes > y->bytes ? -1 : 1;
    return (x->pid > y->pid) - (x->pid < y->pid);
}

static bool canRequest(const AppRow *r) {
    return r && r->pid > 1 && !r->blocked && !r->locked && !r->pending;
}

static int pageCount(int n) {
    return n <= 0 ? 1 : (n + ROWS - 1) / ROWS;
}

static double clamp(double a, double lo, double hi) {
    return fmin(fmax(a, lo), fmax(lo, hi));
}

static int matchBundle(const char *path, const char *const *bundles, int n) {
    int best = -1;
    size_t len = 0;
    for (int i = 0; i < n; i++) {
        const char *b = bundles[i];
        if (!b || !*b)
            continue;
        size_t k = strlen(b);
        if (k > len && strncmp(b, path, k) == 0 && path[k] == '/') {
            len = k;
            best = i;
        }
    }
    return best;
}
#endif

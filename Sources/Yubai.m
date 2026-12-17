// 余白 | Native macOS memory monitor, all data stays on this Mac.
#import <Cocoa/Cocoa.h>
#include "DarwinMemory.h"
#include "View.h"

static Model state;
static HitMap controls;
static NSRunningApplication *running[VISIBLE_MAX];
static int runningCount;
static NSRunningApplication *pending[VISIBLE_MAX];
static double deadline[VISIBLE_MAX];
static NSWindow *panel;
static NSPanel *floating;
static NSStatusItem *status;
static NSTimer *timer;
static double lastScan, noticeEnd, lastScroll;
static bool temporary, inAlert, isDown, moved, trackingFloat;
static int downAction;
static NSPoint startMouse, startWindow;
static NSRunningApplication *downApp;
static NSUserDefaults *prefs;
static NSApplication *app;

static double now(void) {
    return [NSDate timeIntervalSinceReferenceDate];
}

static NSString *str(const char *s) {
    return [NSString stringWithUTF8String:s] ?: @"—";
}

static NSRunningApplication *lookup(int pid) {
    for (int i = 0; i < runningCount; i++)
        if ([running[i] processIdentifier] == pid)
            return running[i];
    return nil;
}

static void repaint(void) {
    [[panel contentView] setNeedsDisplay:YES];
}

static void notifyUser(const char *msg) {
    snprintf(state.notice, sizeof(state.notice), "%s", msg);
    noticeEnd = now() + 4.5;
    repaint();
}

static NSString *lockKey(NSRunningApplication *r) {
    return [@"keep." stringByAppendingString:[r bundleIdentifier] ?: [[r bundleURL] path] ?: [r localizedName] ?: @"unknown"];
}

static bool reserved(NSRunningApplication *r) {
    NSString *b = [r bundleIdentifier];
    return !r || [r processIdentifier] <= 1 || [r processIdentifier] == getpid() ||
           [r activationPolicy] != NSApplicationActivationPolicyRegular ||
           [b isEqualToString:@"com.apple.finder"] || [b isEqualToString:@"com.apple.loginwindow"] ||
           [b isEqualToString:@"com.apple.dock"] || [b isEqualToString:@"com.apple.systemuiserver"];
}

static bool waiting(NSRunningApplication *r) {
    for (int i = 0; i < VISIBLE_MAX; i++)
        if (pending[i] && [pending[i] isEqual:r])
            return true;
    return false;
}

static void updatePending(void) {
    for (int i = 0; i < VISIBLE_MAX; i++)
        if (pending[i]) {
            bool done = [pending[i] isTerminated];
            if (done || now() >= deadline[i]) {
                notifyUser(done ? "应用已退出，内存数据将随系统更新" : "仍在运行，请查看应用的保存提示");
                pending[i] = nil;
                lastScan = 0;
            }
        }
}

static void clearApps(void) {
    for (int i = 0; i < runningCount; i++)
        running[i] = nil;
    runningCount = state.count = 0;
}

static void scanApps(void) {
    int oldFocus = state.focus;
    int oldIndex = state.page * ROWS + oldFocus % 10;
    int focusedPid = (oldFocus >= APP && oldFocus < QUIT + ROWS && oldIndex < state.count)
                         ? state.apps[oldIndex].pid
                         : 0;
    clearApps();
    NSArray *all = [[NSWorkspace sharedWorkspace] runningApplications];
    // Keep path storage alive throughout the scan. Use only the current user's processes.
    __attribute__((objc_precise_lifetime)) NSString *paths[VISIBLE_MAX] = {nil};
    const char *roots[VISIBLE_MAX] = {0};
    int n = 0;
    for (NSUInteger i = 0; i < [all count] && n < VISIBLE_MAX; i++) {
        NSRunningApplication *r = [all objectAtIndex:i];
        int pid = [r processIdentifier];
        if (pid <= 1 || pid == getpid() || [r activationPolicy] != NSApplicationActivationPolicyRegular ||
            [r isTerminated])
            continue;
        running[n] = r;
        paths[n] = [[r bundleURL] path];
        roots[n] = [paths[n] UTF8String];
        AppRow *row = &state.apps[n];
        *row = (AppRow){.pid = pid,
                        .hidden = [r isHidden],
                        .blocked = reserved(r),
                        .locked = [prefs boolForKey:lockKey(r)],
                        .pending = waiting(r)};
        const char *name = [[r localizedName] UTF8String];
        snprintf(row->name, sizeof(row->name), "%s", name ?: "App");
        row->known = footprint(pid, &row->bytes);
        row->count = row->known ? 1 : 0;
        n++;
    }
    runningCount = n;
    // Do PID comparisons on the in-memory rows before sorting or filtering.
    int want = proc_listpids(PROC_UID_ONLY, getuid(), NULL, 0);
    if (want > 0 && n > 0) {
        int cap = (int)lesser(1024 * 1024, (Bytes)want + 1024);
        int *ids = malloc(cap);
        int count = ids ? proc_listpids(PROC_UID_ONLY, getuid(), ids, cap) / (int)sizeof(int) : 0;
        for (int i = 0; i < count; i++) {
            int pid = ids[i];
            if (pid <= 1 || pid == getpid() || containsMainPID(state.apps, n, pid))
                continue;
            char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
            if (proc_pidpath(pid, path, sizeof(path)) <= 0)
                continue;
            int owner = matchBundle(path, roots, n);
            Bytes bytes = 0;
            if (owner >= 0 && state.apps[owner].known && footprint(pid, &bytes)) {
                state.apps[owner].bytes += bytes;
                state.apps[owner].count++;
            }
        }
        free(ids);
    }
    if (state.hiddenOnly) {
        int k = 0;
        for (int i = 0; i < n; i++)
            if (state.apps[i].hidden)
                state.apps[k++] = state.apps[i];
        n = k;
    }
    qsort(state.apps, n, sizeof(AppRow), bySize);
    state.count = n;
    state.page = (int)clamp(state.page, 0, pageCount(n) - 1);
    if (focusedPid && (oldIndex >= n || state.apps[oldIndex].pid != focusedPid))
        state.focus = 0;
    lastScan = now();
}

// Most controls are drawn directly into one flipped view, with no per-frame animation.
static NSColor *color(Color c, double alpha) {
    return [NSColor colorWithSRGBRed:((c >> 16) & 255) / 255.0
                               green:((c >> 8) & 255) / 255.0
                                blue:(c & 255) / 255.0
                               alpha:alpha];
}

static void box(Painter *p, double x, double y, double w, double h, double r, Color c, double a) {
    [color(c, a) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, y, w, h) xRadius:r yRadius:r] fill];
}

static void pen(NSBezierPath *b, Color c, double sw) {
    [color(c, 1) setStroke];
    [b setLineWidth:sw];
    [b setLineCapStyle:1];
    [b setLineJoinStyle:1];
    [b stroke];
}

static void ybOutline(Painter *p, double x, double y, double w, double h, double r, Color c, double sw) {
    pen([NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, y, w, h) xRadius:r yRadius:r], c, sw);
}

static void line(Painter *p, double x, double y, double u, double v, double sw, Color c) {
    NSBezierPath *b = [NSBezierPath bezierPath];
    [b moveToPoint:NSMakePoint(x, y)];
    [b lineToPoint:NSMakePoint(u, v)];
    pen(b, c, sw);
}

static void arc(Painter *p, double x, double y, double r, double a, double end, double sw, Color c) {
    NSBezierPath *b = [NSBezierPath bezierPath];
    [b appendBezierPathWithArcWithCenter:NSMakePoint(x, y) radius:r startAngle:a endAngle:end clockwise:NO];
    pen(b, c, sw);
}

static void trace(Painter *p, Pt *t, int n, double bottom, Color col, double sw) {
    NSBezierPath *b = [NSBezierPath bezierPath];
    [b moveToPoint:NSMakePoint(t[0].x, t[0].y)];
    double top = t[0].y;
    for (int i = 1; i < n; i++) {
        double mid = (t[i].x + t[i - 1].x) / 2;
        [b curveToPoint:NSMakePoint(t[i].x, t[i].y)
            controlPoint1:NSMakePoint(mid, t[i - 1].y)
            controlPoint2:NSMakePoint(mid, t[i].y)];
        top = fmin(top, t[i].y);
    }
    pen(b, col, sw);
    [b lineToPoint:NSMakePoint(t[n - 1].x, bottom)];
    [b lineToPoint:NSMakePoint(t[0].x, bottom)];
    [b closePath];
    [NSGraphicsContext saveGraphicsState];
    [b addClip];
    NSGradient *g = [[NSGradient alloc] initWithStartingColor:color(col, .22) endingColor:color(col, .012)];
    [g drawFromPoint:NSMakePoint(0, top) toPoint:NSMakePoint(0, bottom) options:0];
    [NSGraphicsContext restoreGraphicsState];
}

static double label(Painter *p, const char *value, double x, double cy, double width, double size,
                    int weight, Color c, int align) {
    NSString *v = str(value);
    double wt = weight >= 650   ? .34
                : weight >= 600 ? .3
                : weight >= 550 ? .265
                : weight >= 500 ? .23
                : weight >= 450 ? .09
                                : 0;
    NSFont *f = (value[0] >= '0' && value[0] <= '9')
                    ? [NSFont monospacedDigitSystemFontOfSize:size weight:wt]
                    : [NSFont systemFontOfSize:size weight:wt];
    NSDictionary *attrs = @{NSFontAttributeName : f, NSForegroundColorAttributeName : color(c, 1)};
    NSSize sz = [v sizeWithAttributes:attrs];
    if (sz.width > width) {
        NSString *base = v;
        NSUInteger hi = [v length], lo = 0;
        while (hi > lo) {
            NSUInteger mid = (hi + lo + 1) / 2;
            NSString *cut = [[base substringToIndex:mid] stringByAppendingString:@"…"];
            if ([cut sizeWithAttributes:attrs].width <= width)
                lo = mid;
            else
                hi = mid - 1;
        }
        v = [[base substringToIndex:lo] stringByAppendingString:@"…"];
        sz = [v sizeWithAttributes:attrs];
    }
    if (align == CENTER)
        x += (width - sz.width) / 2;
    else if (align == RIGHT)
        x += width - sz.width;
    [v drawAtPoint:NSMakePoint(round(x * 2) / 2, round(2 * cy - sz.height) / 2) withAttributes:attrs];
    return sz.width;
}

static void appIcon(Painter *p, int pid, double x, double y, double d) {
    NSImage *img = [lookup(pid) icon];
    if (img)
        [img drawInRect:NSMakeRect(x, y, d, d)
                  fromRect:NSMakeRect(0, 0, 0, 0)
                 operation:2
                  fraction:1
            respectFlipped:YES
                     hints:nil];
    else {
        box(p, x + 2, y + 2, d - 4, d - 4, 7, pale, 1);
        glyph(p, MINI, x + d / 2, y + d / 2, blue);
    }
}

static void brand(Painter *p, double x, double y, double d) {
    double k = d / 24;
    Color cs[] = {0x96C0FF, 0x5C90FF, 0x2B5AE8};
    for (int i = 0; i < 3; i++) {
        double a = x + (3 + i * 6.9) * k, b = y + (13.8 + i * 3.1) * k;
        line(p, a, b, a + 4.5 * k, b - 10 * k, 5.3 * k, cs[i]);
    }
}

@interface OverviewWindow : NSWindow
@end
@implementation OverviewWindow

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return YES;
}

@end
@interface DeskPanel : NSPanel
@end
@implementation DeskPanel

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

@end
@interface Controller : NSObject <NSApplicationDelegate>
- (void)tick:(id)sender;
- (void)statusAction:(id)sender;
- (void)menuAction:(NSMenuItem *)sender;
@end
static Controller *controller;

static void setTimer(void) {
    [timer invalidate];
    timer = [NSTimer scheduledTimerWithTimeInterval:state.interval
                                             target:controller
                                           selector:@selector(tick:)
                                           userInfo:nil
                                            repeats:YES];
    [timer setTolerance:state.interval * .15];
}

static NSRect available(NSPoint point) {
    NSArray *screens = [NSScreen screens];
    for (NSUInteger i = 0; i < [screens count]; i++) {
        NSScreen *s = [screens objectAtIndex:i];
        NSRect r = [s frame];
        if (point.x >= r.origin.x && point.x < NSMaxX(r) && point.y >= r.origin.y && point.y < NSMaxY(r))
            return [s visibleFrame];
    }
    return [[NSScreen mainScreen] visibleFrame];
}

static void place(NSWindow *w, NSPoint origin) {
    NSSize size = [w frame].size;
    NSRect full = available(NSMakePoint(origin.x + size.width / 2, origin.y + size.height / 2));
    origin.x = round(clamp(origin.x, full.origin.x, NSMaxX(full) - size.width));
    origin.y = round(clamp(origin.y, full.origin.y, NSMaxY(full) - size.height));
    [w setFrameOrigin:origin];
}

static void remember(NSWindow *w) {
    NSPoint o = [w frame].origin;
    BOOL f = (w == floating);
    [prefs setBool:YES forKey:f ? @"posF" : @"posP"];
    [prefs setDouble:o.x forKey:f ? @"fx" : @"px"];
    [prefs setDouble:o.y forKey:f ? @"fy" : @"py"];
}

static void repairPositions(void) {
    NSRect r = [[NSScreen mainScreen] visibleFrame];
    double x = NSMaxX(r) - WIDTH - 22, y = NSMaxY(r) - HEIGHT - 16;
    if ([prefs boolForKey:@"posP"]) {
        x = [prefs doubleForKey:@"px"];
        y = [prefs doubleForKey:@"py"];
    }
    place(panel, NSMakePoint(x, y));
    double fx = NSMaxX(r) - miniW(&state) - 20, fy = NSMaxY(r) - miniH(&state) - 18;
    if ([prefs boolForKey:@"posF"]) {
        fx = [prefs doubleForKey:@"fx"];
        fy = [prefs doubleForKey:@"fy"];
    }
    place(floating, NSMakePoint(fx, fy));
}

// Keep the default floating widget clear of the inspector while both are visible.
static void avoidOverlap(void) {
    if (![panel isVisible] || ![floating isVisible])
        return;
    NSRect a = [panel frame], f = [floating frame];
    if (NSMaxX(a) <= f.origin.x || NSMaxX(f) <= a.origin.x || NSMaxY(a) <= f.origin.y ||
        NSMaxY(f) <= a.origin.y)
        return;
    NSRect r = available(NSMakePoint(f.origin.x + f.size.width / 2, f.origin.y + f.size.height / 2));
    if (f.origin.x - WIDTH - 14 >= r.origin.x)
        a.origin.x = f.origin.x - WIDTH - 14;
    else if (NSMaxX(f) + 14 + WIDTH <= NSMaxX(r))
        a.origin.x = NSMaxX(f) + 14;
    else if (NSMaxY(r) - NSMaxY(f) > HEIGHT + 14)
        a.origin.y = NSMaxY(f) + 14;
    else if (f.origin.y - r.origin.y > HEIGHT + 14)
        a.origin.y = f.origin.y - HEIGHT - 14;
    place(panel, a.origin);
}

static void displayWidget(void) {
    if (state.showMini || temporary) {
        if (![floating isVisible]) {
            [floating orderFrontRegardless];
            avoidOverlap();
        }
        [[floating contentView] setNeedsDisplay:YES];
    } else if ([floating isVisible])
        [floating orderOut:nil];
}

static void refresh(bool force) {
    updatePending();
    Memory old = state.mem;
    state.mem = readMemory();
    if (state.mem.total)
        record(&state.history, now(), state.mem.used);
    temporary = shouldShowAlert(state.alert, state.showMini, temporary, old.level, state.mem.level);
    if (now() > noticeEnd)
        state.notice[0] = 0;
    NSStatusBarButton *b = [status button];
    if (state.menuText)
        [b setTitle:state.mem.total ? [NSString stringWithFormat:@" %d%%", percent(state.mem)] : @" —"];
    else
        [b setTitle:@""];
    char used[32] = "—", remain[32] = "—";
    if (state.mem.total) {
        amount(used, state.mem.used);
        amount(remain, state.mem.total - state.mem.used);
    }
    NSString *info = [NSString stringWithFormat:@"余白 · %@\n已用 %@，估算可用 %@",
                                                str(pressureName(state.mem.level)), str(used), str(remain)];
    [b setToolTip:info];
    [[floating contentView] setAccessibilityLabel:info];
    if ([panel isVisible] && (force || ([panel occlusionState] & NSWindowOcclusionStateVisible))) {
        if (state.settings)
            footprint(getpid(), &state.selfBytes);
        if (!state.settings && !isDown && !inAlert && (force || now() - lastScan >= 9.6))
            scanApps();
        repaint();
    }
    displayWidget();
}

static void hidePanel(void) {
    [panel orderOut:nil];
    state.settings = false;
    state.focus = state.hover = state.pressed = 0;
    controls.count = 0;
    clearApps();
    state.page = 0;
    state.notice[0] = 0;
}

static void showPanel(bool settings) {
    state.settings = settings;
    state.focus = state.hover = 0;
    state.page = 0;
    [app activateIgnoringOtherApps:YES];
    [panel makeKeyAndOrderFront:nil];
    [panel makeFirstResponder:[panel contentView]];
    refresh(true);
    avoidOverlap();
}

static void togglePanel(void) {
    if ([panel isVisible] && ([panel occlusionState] & NSWindowOcclusionStateVisible))
        hidePanel();
    else
        showPanel(false);
}

static void setWidget(bool on) {
    temporary = false;
    state.showMini = on;
    [prefs setBool:!on forKey:@"hideFloat"];
    displayWidget();
    repaint();
}

static void openActivity(void) {
    BOOL ok = [[NSWorkspace sharedWorkspace] launchAppWithBundleIdentifier:@"com.apple.ActivityMonitor"
                                                                   options:0
                                            additionalEventParamDescriptor:nil
                                                          launchIdentifier:NULL];
    if (ok)
        hidePanel();
    else {
        showPanel(false);
        notifyUser("请用聚焦搜索打开「活动监视器」");
    }
}

static void requestQuit(NSRunningApplication *r, AppRow *row) {
    if (!canRequest(row) || reserved(r) || [prefs boolForKey:lockKey(r)] || [r isTerminated] || waiting(r))
        return;
    NSString *name = [r localizedName] ?: @"此应用";
    NSAlert *alert = [NSAlert new];
    [alert setMessageText:[NSString stringWithFormat:@"要退出「%@」吗？", name]];
    char val[32] = "占用未知";
    if (row->known)
        amount(val, row->bytes);
    [alert setInformativeText:[NSString stringWithFormat:@"当前统计约 "
                                                         @"%@"
                                                         @"。请先保存文稿。余白只会请求正常退出，应用可能要"
                                                         @"求你确认保存。实际可用内存变化由系统决定。",
                                                         str(val)]];
    if ([r icon])
        [alert setIcon:[r icon]];
    [[alert addButtonWithTitle:@"取消"] setKeyEquivalent:@"\r"];
    [alert addButtonWithTitle:@"请求退出"];
    inAlert = true;
    NSInteger result = [alert runModal];
    inAlert = false;
    if (result != 1001)
        return;
    NSRunningApplication *latest =
        [NSRunningApplication runningApplicationWithProcessIdentifier:[r processIdentifier]];
    if ([r isTerminated] || ![r isEqual:latest] || reserved(latest) || [prefs boolForKey:lockKey(latest)]) {
        notifyUser("应用状态已变更，未发送退出请求");
    } else if ([r terminate]) {
        for (int i = 0; i < VISIBLE_MAX; i++)
            if (!pending[i]) {
                pending[i] = r;
                deadline[i] = now() + 18;
                break;
            }
        notifyUser("已请求退出，请留意保存提示");
    } else
        notifyUser("应用未接受请求，请切换到应用查看");
    refresh(true);
}

static void about(void) {
    NSAlert *alert = [NSAlert new];
    [alert setMessageText:[NSString
                              stringWithFormat:@"余白  %@  ·  内存监视器",
                                               [[NSBundle mainBundle]
                                                   objectForInfoDictionaryKey:@"CFBundleShortVersionString"]
                                                   ?: @""]];
    [alert setInformativeText:@"压力颜色来自系统，绿色正常、橙色偏高、红色很高，灰色表示暂时无法读取。占用"
                              @"高但压力正常时通常无需处理。\n\n估算可用 = 物理内存 − "
                              @"已用，含可回收的文件缓存。交换空间是磁盘用量。曲线按实际变化自动调整纵轴，"
                              @"移入可读数。容量按 1024 "
                              @"进位。\n\n列表按可读取的内存占用排序，合并应用包内的辅助进程，可能遗漏外部"
                              @"服务。锁定只防止在余白内误退。点应用名称可切换过去。\n\n浮窗可拖动，右键打"
                              @"开菜单。所有采样只保留在本机内存中，退出即清空。"];
    [alert addButtonWithTitle:@"知道了"];
    inAlert = true;
    [alert runModal];
    inAlert = false;
}

static AppRow *rowFor(int tag) {
    int pos = tag % 10 + state.page * ROWS;
    return pos >= 0 && pos < state.count ? &state.apps[pos] : NULL;
}

static void switchPage(int delta) {
    state.page = (int)clamp(state.page + delta, 0, pageCount(state.count) - 1);
    state.focus = state.hover = 0;
    repaint();
}

static void perform(int key, NSRunningApplication *expected) {
    if (inAlert)
        return;
    if (key >= APP && key < QUIT + ROWS) {
        AppRow *r = rowFor(key);
        if (!r)
            return;
        NSRunningApplication *target = lookup(r->pid);
        if (!target || [target isTerminated] || ![target isEqual:expected]) {
            notifyUser("列表已更新，请重新选择");
            refresh(true);
            return;
        }
        if (key >= QUIT)
            requestQuit(target, r);
        else if (key >= LOCK && !reserved(target)) {
            r->locked = !r->locked;
            [prefs setBool:r->locked forKey:lockKey(target)];
            notifyUser(r->locked ? "已保护，余白将禁止退出此应用" : "已取消保护");
        } else if (key < LOCK) {
            if ([target activateWithOptions:3])
                hidePanel();
            else
                notifyUser("无法切换，请从程序坞打开");
        }
        repaint();
        return;
    }
    switch (key) {
    case MINI:
    case SHOWMINI:
        setWidget(!state.showMini);
        break;
    case CLOSE:
        hidePanel();
        break;
    case SETTINGS:
        state.settings = !state.settings;
        state.hover = state.focus = 0;
        if (state.settings) {
            clearApps();
            footprint(getpid(), &state.selfBytes);
        } else
            refresh(true);
        break;
    case PERIOD:
    case PERIOD + 100:
        state.longRange = key != PERIOD;
        [prefs setBool:state.longRange forKey:@"longRange"];
        break;
    case FILTER:
        state.hiddenOnly = !state.hiddenOnly;
        state.page = 0;
        refresh(true);
        break;
    case REFRESH:
        refresh(true);
        notifyUser("已更新应用占用");
        break;
    case PREV:
        switchPage(-1);
        break;
    case NEXT:
        switchPage(1);
        break;
    case ACTIVITY:
        openActivity();
        break;
    case INTERVAL1:
    case INTERVAL2:
    case INTERVAL3:
        state.interval = key == INTERVAL1 ? 2 : key == INTERVAL2 ? 5 : 10;
        [prefs setInteger:state.interval forKey:@"interval"];
        setTimer();
        break;
    case COMPACT: {
        state.compact = !state.compact;
        [prefs setBool:state.compact forKey:@"compact"];
        NSRect r = [floating frame];
        double w = miniW(&state), h = miniH(&state);
        [floating setFrame:NSMakeRect(NSMaxX(r) - w, NSMaxY(r) - h, w, h) display:YES];
        place(floating, [floating frame].origin);
        remember(floating);
        avoidOverlap();
        break;
    }
    case FREE:
        state.freeMode = !state.freeMode;
        [prefs setBool:state.freeMode forKey:@"freeMode"];
        break;
    case MENUTEXT:
        state.menuText = !state.menuText;
        [prefs setBool:!state.menuText forKey:@"iconOnly"];
        refresh(false);
        break;
    case ALERT:
        state.alert = !state.alert;
        [prefs setBool:state.alert forKey:@"alert"];
        temporary = state.alert && !state.showMini && state.mem.level >= 2;
        displayWidget();
        break;
    case RESET:
        [prefs setBool:NO forKey:@"posF"];
        repairPositions();
        setWidget(true);
        avoidOverlap();
        break;
    case ABOUT:
        about();
        break;
    case EXIT:
        [app terminate:nil];
        break;
    }
    repaint();
    [[floating contentView] setNeedsDisplay:YES];
}

enum { OPEN_PANEL = 201, TOGGLE_WIDGET, OPEN_PREFS };

static void menuEntry(NSMenu *menu, NSString *name, int tag) {
    NSMenuItem *item = [menu addItemWithTitle:name action:@selector(menuAction:) keyEquivalent:@""];
    [item setTarget:controller];
    [item setTag:tag];
}

static NSMenu *actions(void) {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"余白"];
    menuEntry(menu, @"打开内存面板", OPEN_PANEL);
    menuEntry(menu, (state.showMini || temporary) ? @"隐藏浮窗" : @"显示浮窗", TOGGLE_WIDGET);
    menuEntry(menu, state.compact ? @"切换为标准浮窗" : @"切换为精简浮窗", COMPACT);
    menuEntry(menu, @"浮窗移回右上角", RESET);
    [menu addItem:[NSMenuItem separatorItem]];
    menuEntry(menu, @"活动监视器", ACTIVITY);
    menuEntry(menu, @"偏好设置…", OPEN_PREFS);
    menuEntry(menu, @"退出余白", EXIT);
    return menu;
}

static int keyAt(NSView *v, NSEvent *e) {
    NSPoint pt = [v convertPoint:[e locationInWindow] fromView:nil];
    state.cursorX = pt.x;
    return hitAt(&controls, pt.x, pt.y).tag;
}

@interface Dashboard : NSView
@end
@implementation Dashboard

- (BOOL)isFlipped {
    return YES;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (void)drawRect:(NSRect)dirty {
    @autoreleasepool {
        Painter painter = {NULL, &state, &controls};
        if ([self window] == floating)
            mini(&painter);
        else
            mainPanel(&painter);
    }
}

- (void)mouseMoved:(NSEvent *)event {
    if ([self window] == floating)
        return;
    int key = keyAt(self, event);
    if (key != state.hover || key == CHART) {
        state.hover = key;
        state.focus = 0;
        repaint();
        const char *hint = NULL;
        for (int i = 0; i < controls.count; i++)
            if (controls.list[i].tag == key)
                hint = controls.list[i].hint;
        if (key >= APP && key < APP + ROWS && rowFor(key)) {
            AppRow *r = rowFor(key);
            [self setToolTip:[NSString
                                 stringWithFormat:@"%@ · %d 个可读进程，点击切换", str(r->name), r->count]];
        } else
            [self setToolTip:hint && key != CHART ? str(hint) : nil];
    }
}

- (void)rightMouseDown:(NSEvent *)event {
    [NSMenu popUpContextMenu:actions() withEvent:event forView:self];
}

- (void)mouseDown:(NSEvent *)event {
    if ([event modifierFlags] & NSEventModifierFlagControl) {
        [self rightMouseDown:event];
        return;
    }
    trackingFloat = [self window] == floating;
    isDown = true;
    moved = false;
    startMouse = [NSEvent mouseLocation];
    startWindow = [[self window] frame].origin;
    downAction = trackingFloat ? 0 : keyAt(self, event);
    state.pressed = downAction;
    state.focus = 0;
    AppRow *row = downAction >= APP && downAction < QUIT + ROWS ? rowFor(downAction) : NULL;
    downApp = row ? lookup(row->pid) : nil;
    [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!isDown || downAction)
        return;
    NSPoint m = [NSEvent mouseLocation];
    double dx = m.x - startMouse.x, dy = m.y - startMouse.y;
    if (!moved && dx * dx + dy * dy < 9)
        return;
    moved = true;
    place([self window], NSMakePoint(startWindow.x + dx, startWindow.y + dy));
}

- (void)mouseUp:(NSEvent *)event {
    if (!isDown)
        return;
    isDown = false;
    state.pressed = 0;
    if (moved)
        remember([self window]);
    else if (trackingFloat)
        togglePanel();
    else if (downAction && keyAt(self, event) == downAction)
        perform(downAction, downApp);
    downApp = nil;
    downAction = 0;
    repaint();
}

- (void)scrollWheel:(NSEvent *)e {
    if ([self window] == floating || state.settings || now() - lastScroll < .32)
        return;
    NSPoint pt = [self convertPoint:[e locationInWindow] fromView:nil];
    if (pt.y > 323 && fabs([e scrollingDeltaY]) > .75) {
        switchPage([e scrollingDeltaY] < 0 ? 1 : -1);
        lastScroll = now();
    }
}

- (void)keyDown:(NSEvent *)e {
    NSString *c = [[e charactersIgnoringModifiers] lowercaseString];
    if ([e modifierFlags] & NSEventModifierFlagCommand) {
        if ([c isEqualToString:@"q"]) {
            [app terminate:nil];
            return;
        }
        if ([c isEqualToString:@"w"]) {
            hidePanel();
            return;
        }
        if ([c isEqualToString:@","]) {
            showPanel(true);
            return;
        }
        if ([c isEqualToString:@"r"]) {
            refresh(true);
            return;
        }
    }
    if ([e keyCode] == 53) {
        if (state.settings)
            perform(SETTINGS, nil);
        else
            hidePanel();
        return;
    }
    if (!state.settings && ([e keyCode] == 123 || [e keyCode] == 124)) {
        switchPage([e keyCode] == 123 ? -1 : 1);
        return;
    }
    if ([e keyCode] == 48 && controls.count) {
        int d = ([e modifierFlags] & NSEventModifierFlagShift) ? -1 : 1;
        int i = d == 1 ? -1 : 0;
        for (int k = 0; k < controls.count; k++)
            if (controls.list[k].tag == state.focus)
                i = k;
        do {
            i = (i + d + controls.count) % controls.count;
        } while (controls.list[i].tag == CHART);
        state.focus = controls.list[i].tag;
        repaint();
        return;
    }
    if (([e keyCode] == 36 || [e keyCode] == 49) && state.focus && ![e isARepeat]) {
        AppRow *row = state.focus >= APP && state.focus < QUIT + ROWS ? rowFor(state.focus) : NULL;
        perform(state.focus, row ? lookup(row->pid) : nil);
    }
}

@end

static void configure(NSWindow *w, BOOL widget) {
    [w setTitle:widget ? @"余白浮窗" : @"余白 · 内存监视器"];
    [w setReleasedWhenClosed:NO];
    [w setOpaque:NO];
    [w setHasShadow:YES];
    [w setHidesOnDeactivate:NO];
    [w setBackgroundColor:[NSColor clearColor]];
    [w setLevel:widget ? NSFloatingWindowLevel : NSNormalWindowLevel];
    [w setCollectionBehavior:NSWindowCollectionBehaviorCanJoinAllSpaces |
                             NSWindowCollectionBehaviorFullScreenAuxiliary];
    [w setAcceptsMouseMovedEvents:!widget];
    NSSize sz = [w frame].size;
    Dashboard *v = [[Dashboard alloc] initWithFrame:NSMakeRect(0, 0, sz.width, sz.height)];
    [w setContentView:v];
    if (widget)
        [v setToolTip:@"单击展开或收起 · 拖动定位 · 右键设置"];
}

@implementation Controller

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    prefs = [NSUserDefaults standardUserDefaults];
    state.interval = (int)[prefs integerForKey:@"interval"];
    if (state.interval != 2 && state.interval != 10)
        state.interval = 5;
    state.compact = [prefs boolForKey:@"compact"];
    state.alert = [prefs boolForKey:@"alert"];
    state.showMini = ![prefs boolForKey:@"hideFloat"];
    state.menuText = ![prefs boolForKey:@"iconOnly"];
    state.freeMode = [prefs boolForKey:@"freeMode"];
    state.longRange = [prefs boolForKey:@"longRange"];
    panel = [[OverviewWindow alloc] initWithContentRect:NSMakeRect(0, 0, WIDTH, HEIGHT)
                                              styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    floating = [[DeskPanel alloc] initWithContentRect:NSMakeRect(0, 0, miniW(&state), miniH(&state))
                                            styleMask:NSWindowStyleMaskNonactivatingPanel
                                              backing:NSBackingStoreBuffered
                                                defer:NO];
    configure(panel, NO);
    configure(floating, YES);
    repairPositions();
    status = [[NSStatusBar systemStatusBar] statusItemWithLength:-1.0];
    NSStatusBarButton *b = [status button];
    [b setTarget:self];
    [b setAction:@selector(statusAction:)];
    [b sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
    NSImage *icon = [NSImage imageWithSize:NSMakeSize(17, 17)
                                   flipped:YES
                            drawingHandler:^BOOL(NSRect dest) {
                                for (int i = 0; i < 3; i++)
                                    line(NULL, 2 + i * 4.8, 10 + i * 2, 5 + i * 4.8, 3 + i * 2, 3.2, 0);
                                return YES;
                            }];
    [icon setTemplate:YES];
    [b setImage:icon];
    [b setImagePosition:NSImageLeft];
    [self start];
}

- (void)start {
    showPanel(false);
    setTimer();
}

- (void)tick:(id)sender {
    @autoreleasepool {
        refresh(false);
    }
}

- (void)statusAction:(id)sender {
    NSEvent *e = [app currentEvent];
    if ([e type] == NSEventTypeRightMouseUp || ([e modifierFlags] & NSEventModifierFlagControl))
        [status popUpStatusItemMenu:actions()];
    else if (!inAlert)
        togglePanel();
}

- (void)menuAction:(NSMenuItem *)sender {
    if (inAlert)
        return;
    int tag = (int)[sender tag];
    if (tag == OPEN_PANEL)
        showPanel(false);
    else if (tag == TOGGLE_WIDGET)
        setWidget(!(state.showMini || temporary));
    else if (tag == OPEN_PREFS)
        showPanel(true);
    else
        perform(tag, nil);
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    if (panel && !inAlert)
        showPanel(false);
    return YES;
}

- (void)applicationDidChangeScreenParameters:(NSNotification *)note {
    if (panel && floating) {
        repairPositions();
        avoidOverlap();
    }
}

@end

int main(int argc, const char *argv[]) {
    if (argc == 2 && strcmp(argv[1], "--self-test") == 0)
        return memorySelfTest();
    @autoreleasepool {
        app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory]; // accessory, no Dock icon
        controller = [Controller new];
        [app setDelegate:controller];
        [app run];
    }
    return 0;
}

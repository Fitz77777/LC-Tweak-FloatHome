#import "FHHider.h"
#import "FHRuntime.h"

#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>

static NSString *const FHHideCollapsedDockKey = @"LCHideCollapsedDock";
static NSString *const FHDockShowSelector = @"showDock";
static NSString *const FHDockShowFromHiddenSelector = @"showDockFromHidden";
static NSString *const FHDockToggleVisibilitySelector = @"toggleDockVisibility";
static NSString *const FHDockHideSelector = @"hideDock";
static NSString *const FHDockRemoveRunningAppSelector = @"removeRunningApp:";
static NSString *const FHDockAddRunningAppSelector = @"addRunningAppWithInfo:appUUID:view:";
static NSString *const FHDockSetCollapsedSelector = @"setIsCollapsed:";
static NSString *const FHDockSetHiddenSelector = @"setIsDockHidden:";
static NSString *const FHDockHideToSideSelector = @"hideDockToSide";
static NSString *const FHDockNotifyCollapseSelector = @"notifyDockCollapseChanged";
static NSString *const FHWindowMaximizeSelector = @"maximizeWindow";
static NSString *const FHWindowIsMaximizedSelector = @"isMaximized";
static NSString *const FHWindowUpdateConstraintsSelector = @"updateVerticalConstraints";

static char FHMaximizedStateKey;
static char FHCornerRadiusStateKey;

static IMP FHOriginalShowDock;
static IMP FHOriginalShowFromHidden;
static IMP FHOriginalToggleDock;
static IMP FHOriginalHideDock;
static IMP FHOriginalRemoveRunningApp;
static IMP FHOriginalAddRunningApp;
static IMP FHOriginalDidAddSubview;
static IMP FHOriginalSetupDecoratedView;
static BOOL FHDockHooksInstalled;
static BOOL FHWindowHookInstalled;
static BOOL FHSetupHookInstalled;

static NSString *const FHDockSurfaceHostingNeedle = @"HostingView";
static NSString *const FHDockSurfaceAnyViewNeedle = @"AnyView";
static NSString *const FHDecoratedSetupSelector = @"setupDecoratedView";

static BOOL FHMethodAcceptsArguments(Class cls, NSString *selectorName, NSUInteger count) {
    Method method = class_getInstanceMethod(cls, NSSelectorFromString(selectorName));
    if (!method) {
        return NO;
    }
    return method_getNumberOfArguments(method) == (unsigned int)(count + 2);
}

static void FHReplaceMethod(Class cls, NSString *selectorName, IMP replacement, IMP *original) {
    Method method = class_getInstanceMethod(cls, NSSelectorFromString(selectorName));
    if (!method) {
        return;
    }
    if (original) {
        *original = method_getImplementation(method);
    }
    method_setImplementation(method, replacement);
}

@interface FHHider ()

@property (nonatomic, assign, readwrite) BOOL suppressed;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL applying;
@property (nonatomic, assign) BOOL refreshScheduled;
@property (nonatomic, assign) BOOL savedStateValid;
@property (nonatomic, strong, nullable) NSNumber *savedCollapsed;
@property (nonatomic, strong, nullable) NSNumber *savedDockHidden;
@property (nonatomic, strong, nullable) id savedHideCollapsed;
@property (nonatomic, weak, nullable) UIView *dockSurface;
@property (nonatomic, assign) BOOL dockSurfaceWasHidden;
@property (nonatomic, assign) BOOL dockSurfaceWasInteractive;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSValue *, NSNumber *> *staleWindowSince;
@property (nonatomic, strong, nullable) NSMutableSet<NSValue *> *windowsSeenRunning;
@property (nonatomic, strong, nullable) NSMutableSet<NSValue *> *windowsBeingCleaned;

- (void)scheduleRefresh;
- (void)applyWindowPass;
- (void)enforceDockHidden;
- (void)hideChromeForController:(UIViewController *)controller;
- (void)captureWindowStateIfNeeded:(UIViewController *)controller;
- (void)reconcileTerminatedWindows:(NSArray<UIViewController *> *)controllers;
- (void)hideDockSurface;
- (void)restoreDockSurface;
- (void)adoptDockSurface:(UIView *)surface;
- (nullable UIView *)findDockSurface;
- (void)prepareWindowImmediately:(UIViewController *)window;
- (void)installDecoratedSetupHook;

@end

#pragma mark - Dock hooks

static void FHShowDockHook(id dock, SEL command) {
    FHHider *hider = [FHHider shared];
    if (hider.suppressed) {
        [hider enforceDockHidden];
    } else if (FHOriginalShowDock) {
        ((void (*)(id, SEL))FHOriginalShowDock)(dock, command);
    }
    [hider scheduleRefresh];
}

static void FHShowFromHiddenHook(id dock, SEL command) {
    FHHider *hider = [FHHider shared];
    if (hider.suppressed) {
        [hider enforceDockHidden];
    } else if (FHOriginalShowFromHidden) {
        ((void (*)(id, SEL))FHOriginalShowFromHidden)(dock, command);
    }
    [hider scheduleRefresh];
}

static void FHToggleDockHook(id dock, SEL command) {
    FHHider *hider = [FHHider shared];
    if (hider.suppressed) {
        [hider enforceDockHidden];
    } else if (FHOriginalToggleDock) {
        ((void (*)(id, SEL))FHOriginalToggleDock)(dock, command);
    }
    [hider scheduleRefresh];
}

static void FHHideDockHook(id dock, SEL command) {
    if (FHOriginalHideDock) {
        ((void (*)(id, SEL))FHOriginalHideDock)(dock, command);
    }
    [[FHHider shared] scheduleRefresh];
}

static void FHRemoveRunningAppHook(id dock, SEL command, id uuid) {
    if (FHOriginalRemoveRunningApp) {
        ((void (*)(id, SEL, id))FHOriginalRemoveRunningApp)(dock, command, uuid);
    }
    [[FHHider shared] scheduleRefresh];
}

static void FHAddRunningAppHook(id dock, SEL command, id appInfo, id uuid, id view) {
    if (FHOriginalAddRunningApp) {
        ((void (*)(id, SEL, id, id, id))FHOriginalAddRunningApp)(dock, command, appInfo, uuid, view);
    }
    [[FHHider shared] scheduleRefresh];
}

// The dock is a SwiftUI hosting view attached directly to the key window.
// Hiding the view itself keeps it out of sight even when Swift calls
// showDock() without going through the Objective-C method table.
static BOOL FHDockSurfaceCandidate(UIView *view, UIWindow *window) {
    if (!view || !window || view.superview != window) {
        return NO;
    }
    if (view == window.rootViewController.view) {
        return NO;
    }
    NSString *class = NSStringFromClass(view.class);
    if ([class rangeOfString:FHDockSurfaceHostingNeedle].location == NSNotFound ||
        [class rangeOfString:FHDockSurfaceAnyViewNeedle].location == NSNotFound) {
        return NO;
    }
    CGRect frame = view.frame;
    CGFloat width = CGRectGetWidth(window.bounds);
    CGFloat height = CGRectGetHeight(window.bounds);
    BOOL touchesEdge = CGRectGetMinX(frame) <= 12.0 ||
                       CGRectGetMaxX(frame) >= width - 12.0 ||
                       CGRectGetMinY(frame) <= 12.0 ||
                       CGRectGetMaxY(frame) >= height - 12.0;
    BOOL narrow = CGRectGetWidth(frame) < 220.0 || CGRectGetHeight(frame) < 220.0;
    return touchesEdge && narrow;
}

static void FHDidAddSubviewHook(UIWindow *window, SEL command, UIView *subview) {
    if (FHOriginalDidAddSubview) {
        ((void (*)(id, SEL, id))FHOriginalDidAddSubview)(window, command, subview);
    }
    FHHider *hider = [FHHider shared];
    if (!hider.armed || window.windowLevel != UIWindowLevelNormal) {
        return;
    }
    if (FHDockSurfaceCandidate(subview, window)) {
        [hider adoptDockSurface:subview];
    }
}

static void FHSetupDecoratedViewHook(UIViewController *window, SEL command) {
    if (FHOriginalSetupDecoratedView) {
        ((void (*)(id, SEL))FHOriginalSetupDecoratedView)(window, command);
    }
    [[FHHider shared] prepareWindowImmediately:window];
}

// Add an override to UIWindow instead of swizzling UIView, so only window
// subview attach events are observed.
static void FHInstallWindowHook(void) {
    if (FHWindowHookInstalled) {
        return;
    }
    SEL selector = NSSelectorFromString(@"didAddSubview:");
    Method inherited = class_getInstanceMethod(UIWindow.class, selector);
    if (!inherited) {
        return;
    }
    IMP original = method_getImplementation(inherited);
    BOOL added = class_addMethod(UIWindow.class, selector,
                                 (IMP)FHDidAddSubviewHook, method_getTypeEncoding(inherited));
    if (added) {
        FHOriginalDidAddSubview = original;
    } else {
        Method own = class_getInstanceMethod(UIWindow.class, selector);
        if (!own) {
            return;
        }
        FHOriginalDidAddSubview = method_getImplementation(own);
        method_setImplementation(own, (IMP)FHDidAddSubviewHook);
    }
    FHWindowHookInstalled = YES;
}

@implementation FHHider

+ (instancetype)shared {
    static FHHider *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[FHHider alloc] init];
    });
    return instance;
}

- (BOOL)start {
    if (_started) {
        return YES;
    }
    if (FHDockHooksInstalled) {
        _started = YES;
        return YES;
    }

    Class dockClass = FHClassWithSuffix(@"MultitaskDockManager");
    if (!dockClass) {
        return NO;
    }
    // showDock is the only reliable way to stop LC from presenting the dock
    // again. Everything else is optional so a renamed helper does not turn
    // the whole feature off.
    if (!FHMethodAcceptsArguments(dockClass, FHDockShowSelector, 0)) {
        NSLog(@"[FloatHome] LiveContainer multitask dock API changed; suppression disabled.");
        return NO;
    }

    FHReplaceMethod(dockClass, FHDockShowSelector, (IMP)FHShowDockHook, &FHOriginalShowDock);
    if (FHMethodAcceptsArguments(dockClass, FHDockShowFromHiddenSelector, 0)) {
        FHReplaceMethod(dockClass, FHDockShowFromHiddenSelector,
                        (IMP)FHShowFromHiddenHook, &FHOriginalShowFromHidden);
    }
    if (FHMethodAcceptsArguments(dockClass, FHDockToggleVisibilitySelector, 0)) {
        FHReplaceMethod(dockClass, FHDockToggleVisibilitySelector,
                        (IMP)FHToggleDockHook, &FHOriginalToggleDock);
    }
    if (FHMethodAcceptsArguments(dockClass, FHDockHideSelector, 0)) {
        FHReplaceMethod(dockClass, FHDockHideSelector, (IMP)FHHideDockHook, &FHOriginalHideDock);
    }
    if (FHMethodAcceptsArguments(dockClass, FHDockRemoveRunningAppSelector, 1)) {
        FHReplaceMethod(dockClass, FHDockRemoveRunningAppSelector,
                        (IMP)FHRemoveRunningAppHook, &FHOriginalRemoveRunningApp);
    }
    if (FHMethodAcceptsArguments(dockClass, FHDockAddRunningAppSelector, 3)) {
        FHReplaceMethod(dockClass, FHDockAddRunningAppSelector,
                        (IMP)FHAddRunningAppHook, &FHOriginalAddRunningApp);
    }

    FHInstallWindowHook();
    [self installDecoratedSetupHook];
    FHDockHooksInstalled = YES;
    _started = YES;
    return YES;
}

- (void)refresh {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refresh];
        });
        return;
    }
    if (!self.armed) {
        [self setSuppressed:NO];
        return;
    }
    if (![self start]) {
        [self setSuppressed:NO];
        return;
    }
    // The decorated window class can load after the first start; retry here.
    FHInstallWindowHook();
    [self installDecoratedSetupHook];

    NSArray<UIViewController *> *controllers = FHMultitaskWindowControllers();
    [self reconcileTerminatedWindows:controllers];
    if (controllers.count == 0) {
        [self setSuppressed:NO];
        return;
    }

    if (!self.suppressed) {
        // Hide the dock as soon as any task exists, even before its window
        // becomes visible. Double-tap brings it back temporarily.
        [self setSuppressed:YES];
        return;
    }

    // Pick up tasks that appeared while suppression was already active and
    // keep their window chrome hidden.
    [self applyWindowPass];
    [self enforceDockHidden];
}

- (void)restore {
    self.armed = NO;
    [self setSuppressed:NO];
}

- (void)setSuppressed:(BOOL)suppressed {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setSuppressed:suppressed];
        });
        return;
    }
    if (_suppressed == suppressed) {
        return;
    }
    _suppressed = suppressed;
    if (suppressed) {
        NSLog(@"[FloatHome] hiding LiveContainer multitask chrome");
        [self applySuppression];
    } else {
        NSLog(@"[FloatHome] restoring LiveContainer multitask chrome");
        [self removeSuppression];
    }
}

#pragma mark Suppression

- (id)dock {
    Class dockClass = FHClassWithSuffix(@"MultitaskDockManager");
    if (!dockClass) {
        return nil;
    }
    return FHCallObject((id)dockClass, @"shared");
}

- (void)captureSavedState {
    if (_savedStateValid) {
        return;
    }
    id dock = [self dock];
    if (dock) {
        _savedCollapsed = @(FHCallBool(dock, @"isCollapsed"));
        _savedDockHidden = FHObjectResponds(dock, @"isDockHidden")
            ? @(FHCallBool(dock, @"isDockHidden"))
            : nil;
    }
    NSUserDefaults *shared = FHSharedDefaults();
    if (shared) {
        _savedHideCollapsed = [shared objectForKey:FHHideCollapsedDockKey];
    }
    _savedStateValid = YES;
}

- (void)enforceDockHidden {
    id dock = [self dock];
    FHCallVoidWithBool(dock, FHDockSetCollapsedSelector, YES);
    FHCallVoidWithBool(dock, FHDockSetHiddenSelector, YES);
    FHCallVoid(dock, FHDockHideToSideSelector);
    [self hideDockSurface];
}

- (void)applySuppression {
    if (self.applying || !self.armed) {
        return;
    }
    self.applying = YES;
    @try {
        [self captureSavedState];

        id dock = [self dock];
        // Collapse before presenting so the dock never flashes at full size.
        NSUserDefaults *shared = FHSharedDefaults();
        if (shared) {
            [shared setBool:YES forKey:FHHideCollapsedDockKey];
        }
        FHCallVoidWithBool(dock, FHDockSetCollapsedSelector, YES);

        // Some LiveContainer builds call showDock() from Swift without going
        // through the Objective-C method table. Bring the dock up ourselves
        // so its own isVisible flag is YES, then collapse, fade and slide it
        // off-screen. Later showDock() calls then return early on their own.
        SEL showSelector = NSSelectorFromString(FHDockShowSelector);
        if (dock && showSelector != NULL && [dock respondsToSelector:showSelector]) {
            if (FHOriginalShowDock) {
                ((void (*)(id, SEL))FHOriginalShowDock)(dock, showSelector);
            } else {
                ((void (*)(id, SEL))objc_msgSend)(dock, showSelector);
            }
        }
        [self enforceDockHidden];
        [self applyWindowPass];
        FHCallVoid(dock, FHDockNotifyCollapseSelector);
    } @finally {
        self.applying = NO;
    }

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.suppressed || strongSelf.applying) {
            return;
        }
        [strongSelf applyWindowPass];
        [strongSelf enforceDockHidden];
        FHCallVoid([strongSelf dock], FHDockNotifyCollapseSelector);
    });
}

- (void)applyWindowPass {
    for (UIViewController *controller in FHMultitaskWindowControllers()) {
        if (!FHMultitaskWindowVisible(controller)) {
            continue;
        }
        [self captureWindowStateIfNeeded:controller];
        if (!FHCallBool(controller, FHWindowIsMaximizedSelector)) {
            FHCallVoid(controller, FHWindowMaximizeSelector);
        }
        [self hideChromeForController:controller];
    }
}

- (void)captureWindowStateIfNeeded:(UIViewController *)controller {
    if (objc_getAssociatedObject(controller, &FHMaximizedStateKey)) {
        return;
    }
    BOOL wasMaximized = FHCallBool(controller, FHWindowIsMaximizedSelector);
    objc_setAssociatedObject(controller, &FHMaximizedStateKey,
                             @(wasMaximized), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *view = FHCallObject(controller, @"view");
    CGFloat radius = view.layer.cornerRadius;
    objc_setAssociatedObject(controller, &FHCornerRadiusStateKey,
                             @(radius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - Terminated task recovery

// LiveContainer keeps a terminated multitask window in MultitaskDockManager.
// Its App list then finds that stale window, brings it to the front and never
// launches a new process. Close the stale window through LC's own manual-close
// path so the dock entry and the window are both removed.
- (void)reconcileTerminatedWindows:(NSArray<UIViewController *> *)controllers {
    if (!self.armed) {
        return;
    }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        return;
    }
    if (!self.staleWindowSince) {
        self.staleWindowSince = [NSMutableDictionary dictionary];
    }
    if (!self.windowsSeenRunning) {
        self.windowsSeenRunning = [NSMutableSet set];
    }
    if (!self.windowsBeingCleaned) {
        self.windowsBeingCleaned = [NSMutableSet set];
    }

    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    NSMutableSet<NSValue *> *current = [NSMutableSet set];

    for (UIViewController *controller in controllers) {
        NSValue *key = [NSValue valueWithPointer:(__bridge const void *)controller];
        [current addObject:key];
        if ([self.windowsBeingCleaned containsObject:key]) {
            continue;
        }
        id scene = FHCallObject(controller, @"appSceneVC");
        if (!FHObjectResponds(scene, @"isAppRunning")) {
            continue;
        }
        BOOL running = FHCallBool(scene, @"isAppRunning");
        if (running) {
            [self.windowsSeenRunning addObject:key];
            [self.staleWindowSince removeObjectForKey:key];
            continue;
        }
        NSNumber *since = self.staleWindowSince[key];
        if (!since) {
            self.staleWindowSince[key] = @(now);
            continue;
        }
        BOOL knownRunning = [self.windowsSeenRunning containsObject:key];
        NSTimeInterval grace = knownRunning ? 1.0 : 5.0;
        if (now - since.doubleValue < grace) {
            continue;
        }
        [self.windowsBeingCleaned addObject:key];
        [self.staleWindowSince removeObjectForKey:key];
        [self.windowsSeenRunning removeObject:key];
        id title = FHCallObject(controller, @"title");
        NSLog(@"[FloatHome] cleaning terminated task %@", title ?: @"?");
        FHCallVoid(controller, @"closeWindow");
        // Also run LC's scene cleanup in case the extension never delivered
        // its own interruption callback; this frees the container registration.
        FHCallVoid(scene, @"appTerminationCleanUp");
    }

    for (NSValue *key in [self.staleWindowSince.allKeys copy]) {
        if (![current containsObject:key]) {
            [self.staleWindowSince removeObjectForKey:key];
        }
    }
    for (NSValue *key in [self.windowsSeenRunning copy]) {
        if (![current containsObject:key]) {
            [self.windowsSeenRunning removeObject:key];
        }
    }
    for (NSValue *key in [self.windowsBeingCleaned copy]) {
        if (![current containsObject:key]) {
            [self.windowsBeingCleaned removeObject:key];
        }
    }
}

- (void)hideChromeForController:(UIViewController *)controller {
    UIView *bar = FHCallObject(controller, @"navigationBar");
    if ([bar isKindOfClass:UIView.class]) {
        bar.hidden = YES;
    }
    UIView *handle = FHCallObject(controller, @"resizeHandle");
    if ([handle isKindOfClass:UIView.class]) {
        handle.hidden = YES;
    }
    UIView *view = FHCallObject(controller, @"view");
    if ([view isKindOfClass:UIView.class]) {
        view.layer.cornerRadius = 0;
        view.layer.borderWidth = 0;
    }
}

#pragma mark - SwiftUI dock surface

- (UIView *)findDockSurface {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.windowLevel != UIWindowLevelNormal) {
                continue;
            }
            for (UIView *view in window.subviews) {
                if (FHDockSurfaceCandidate(view, window)) {
                    return view;
                }
            }
        }
    }
    return nil;
}

- (void)hideDockSurface {
    if (!self.armed) {
        return;
    }
    UIView *surface = self.dockSurface;
    if (!surface || surface.superview == nil) {
        surface = [self findDockSurface];
        if (!surface) {
            return;
        }
        self.dockSurfaceWasHidden = surface.hidden;
        self.dockSurfaceWasInteractive = surface.userInteractionEnabled;
        self.dockSurface = surface;
    }
    surface.hidden = YES;
    surface.userInteractionEnabled = NO;
}

- (void)adoptDockSurface:(UIView *)surface {
    if (!surface || !self.armed) {
        return;
    }
    if (self.dockSurface != surface) {
        self.dockSurfaceWasHidden = surface.hidden;
        self.dockSurfaceWasInteractive = surface.userInteractionEnabled;
        self.dockSurface = surface;
    }
    surface.hidden = YES;
    surface.userInteractionEnabled = NO;
}

- (void)restoreDockSurface {
    UIView *surface = self.dockSurface;
    if (!surface) {
        return;
    }
    surface.hidden = self.dockSurfaceWasHidden;
    surface.userInteractionEnabled = self.dockSurfaceWasInteractive;
    self.dockSurface = nil;
}

#pragma mark - Immediate window preparation

- (void)prepareWindowImmediately:(UIViewController *)window {
    if (!self.armed || !window) {
        return;
    }
    [self captureWindowStateIfNeeded:window];
    [self hideChromeForController:window];
    [self hideDockSurface];

    if (!FHCallBool(window, FHWindowIsMaximizedSelector)) {
        UIView *view = FHCallObject(window, @"view");
        if (view.window) {
            FHCallVoid(window, FHWindowMaximizeSelector);
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!self.armed) {
                    return;
                }
                if (!FHCallBool(window, FHWindowIsMaximizedSelector)) {
                    FHCallVoid(window, FHWindowMaximizeSelector);
                }
            });
        }
    } else {
        FHCallVoid(window, FHWindowUpdateConstraintsSelector);
    }
}

- (void)installDecoratedSetupHook {
    if (FHSetupHookInstalled) {
        return;
    }
    Class windowClass = FHClassWithSuffix(@"DecoratedAppSceneViewController");
    if (!windowClass || !FHMethodAcceptsArguments(windowClass, FHDecoratedSetupSelector, 0)) {
        return;
    }
    FHReplaceMethod(windowClass, FHDecoratedSetupSelector,
                    (IMP)FHSetupDecoratedViewHook, &FHOriginalSetupDecoratedView);
    FHSetupHookInstalled = YES;
}

- (void)removeSuppression {
    if (self.applying) {
        return;
    }
    [self restoreDockSurface];
    if (!_savedStateValid && !FHDockHooksInstalled) {
        return;
    }
    self.applying = YES;
    @try {
        if (_savedStateValid) {
            NSUserDefaults *shared = FHSharedDefaults();
            if (shared) {
                if (_savedHideCollapsed) {
                    [shared setObject:_savedHideCollapsed forKey:FHHideCollapsedDockKey];
                } else {
                    [shared removeObjectForKey:FHHideCollapsedDockKey];
                }
            }

            id dock = [self dock];
            if (_savedCollapsed) {
                FHCallVoidWithBool(dock, FHDockSetCollapsedSelector, [_savedCollapsed boolValue]);
            }
            if (_savedDockHidden) {
                FHCallVoidWithBool(dock, FHDockSetHiddenSelector, [_savedDockHidden boolValue]);
            }

            for (UIViewController *controller in FHMultitaskWindowControllers()) {
                NSNumber *wasMaximized = objc_getAssociatedObject(controller, &FHMaximizedStateKey);
                if (!wasMaximized) {
                    continue;
                }
                NSNumber *radius = objc_getAssociatedObject(controller, &FHCornerRadiusStateKey);
                if (![wasMaximized boolValue] &&
                    FHCallBool(controller, FHWindowIsMaximizedSelector)) {
                    FHCallVoid(controller, FHWindowMaximizeSelector);
                }
                UIView *view = FHCallObject(controller, @"view");
                if (radius && [view isKindOfClass:UIView.class]) {
                    view.layer.cornerRadius = [radius doubleValue];
                }
                UIView *bar = FHCallObject(controller, @"navigationBar");
                if ([bar isKindOfClass:UIView.class]) {
                    bar.hidden = NO;
                }
                UIView *handle = FHCallObject(controller, @"resizeHandle");
                if ([handle isKindOfClass:UIView.class]) {
                    handle.hidden = NO;
                }
                FHCallVoid(controller, FHWindowUpdateConstraintsSelector);
                objc_setAssociatedObject(controller, &FHMaximizedStateKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(controller, &FHCornerRadiusStateKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }

            // Restore the dock only when at least one task remains, so an
            // empty LiveContainer home stays as clean as before.
            if (FHMultitaskWindowControllers().count > 0) {
                FHCallVoid(dock, FHDockShowFromHiddenSelector);
                FHCallVoid(dock, FHDockShowSelector);
            }
            FHCallVoid(dock, FHDockNotifyCollapseSelector);
        }
    } @finally {
        self.applying = NO;
    }

    _savedStateValid = NO;
    _savedCollapsed = nil;
    _savedDockHidden = nil;
    _savedHideCollapsed = nil;
}

#pragma mark Refresh debounce

- (void)scheduleRefresh {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self scheduleRefresh];
        });
        return;
    }
    if (self.applying || self.refreshScheduled) {
        return;
    }
    self.refreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        strongSelf.refreshScheduled = NO;
        [strongSelf refresh];
    });
}

@end

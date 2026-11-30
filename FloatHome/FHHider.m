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
static BOOL FHDockHooksInstalled;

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
@property (nonatomic, assign, readwrite) BOOL peeking;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL applying;
@property (nonatomic, assign) BOOL refreshScheduled;
@property (nonatomic, assign) BOOL savedStateValid;
@property (nonatomic, strong, nullable) NSNumber *savedCollapsed;
@property (nonatomic, strong, nullable) NSNumber *savedDockHidden;
@property (nonatomic, strong, nullable) id savedHideCollapsed;
@property (nonatomic, strong, nullable) NSTimer *peekTimer;

- (void)scheduleRefresh;
- (void)applyWindowPass;
- (void)enforceDockHidden;
- (void)hideChromeForController:(UIViewController *)controller;
- (BOOL)hasAnyTask;
- (void)schedulePeekEnd;
- (void)peekTimerFired:(NSTimer *)timer;

@end

#pragma mark - Dock hooks

static void FHShowDockHook(id dock, SEL command) {
    FHHider *hider = [FHHider shared];
    if (hider.suppressed && !hider.peeking) {
        [hider enforceDockHidden];
    } else if (FHOriginalShowDock) {
        ((void (*)(id, SEL))FHOriginalShowDock)(dock, command);
    }
    [hider scheduleRefresh];
}

static void FHShowFromHiddenHook(id dock, SEL command) {
    FHHider *hider = [FHHider shared];
    if (hider.suppressed && !hider.peeking) {
        [hider enforceDockHidden];
    } else if (FHOriginalShowFromHidden) {
        ((void (*)(id, SEL))FHOriginalShowFromHidden)(dock, command);
    }
    [hider scheduleRefresh];
}

static void FHToggleDockHook(id dock, SEL command) {
    FHHider *hider = [FHHider shared];
    if (hider.suppressed && !hider.peeking) {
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

    NSArray<UIViewController *> *controllers = FHMultitaskWindowControllers();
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
    if (!self.peeking) {
        [self enforceDockHidden];
    }
}

- (void)restore {
    self.armed = NO;
    [self setSuppressed:NO];
}

- (BOOL)hasAnyTask {
    return FHMultitaskWindowControllers().count > 0;
}

- (BOOL)peekDock {
    if (!NSThread.isMainThread || !self.armed) {
        return NO;
    }
    [self refresh];
    if (![self hasAnyTask]) {
        return NO;
    }
    if (self.peeking) {
        [self endPeek];
        return YES;
    }

    self.peeking = YES;
    id dock = [self dock];
    FHCallVoidWithBool(dock, FHDockSetCollapsedSelector, NO);
    FHCallVoidWithBool(dock, FHDockSetHiddenSelector, NO);
    FHCallVoid(dock, FHDockShowFromHiddenSelector);
    FHCallVoid(dock, FHDockShowSelector);
    [self applyWindowPass];
    [self schedulePeekEnd];
    return YES;
}

- (void)endPeek {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self endPeek];
        });
        return;
    }
    [self.peekTimer invalidate];
    self.peekTimer = nil;
    if (!self.peeking) {
        return;
    }
    self.peeking = NO;
    if (self.suppressed && [self hasAnyTask]) {
        [self enforceDockHidden];
        [self applyWindowPass];
    }
}

- (void)schedulePeekEnd {
    [self.peekTimer invalidate];
    self.peekTimer = [NSTimer scheduledTimerWithTimeInterval:4.0
                                                      target:self
                                                    selector:@selector(peekTimerFired:)
                                                    userInfo:nil
                                                     repeats:NO];
}

- (void)peekTimerFired:(NSTimer *)timer {
    [self endPeek];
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
        if (!strongSelf.peeking) {
            [strongSelf enforceDockHidden];
            FHCallVoid([strongSelf dock], FHDockNotifyCollapseSelector);
        }
    });
}

- (void)applyWindowPass {
    for (UIViewController *controller in FHMultitaskWindowControllers()) {
        if (!FHMultitaskWindowVisible(controller)) {
            continue;
        }
        if (!objc_getAssociatedObject(controller, &FHMaximizedStateKey)) {
            BOOL wasMaximized = FHCallBool(controller, FHWindowIsMaximizedSelector);
            objc_setAssociatedObject(controller, &FHMaximizedStateKey,
                                     @(wasMaximized), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UIView *view = FHCallObject(controller, @"view");
            CGFloat radius = view.layer.cornerRadius;
            objc_setAssociatedObject(controller, &FHCornerRadiusStateKey,
                                     @(radius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (!FHCallBool(controller, FHWindowIsMaximizedSelector)) {
            FHCallVoid(controller, FHWindowMaximizeSelector);
        }
        [self hideChromeForController:controller];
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

- (void)removeSuppression {
    if (self.applying) {
        return;
    }
    [self.peekTimer invalidate];
    self.peekTimer = nil;
    self.peeking = NO;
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

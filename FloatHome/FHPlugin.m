#import "FHPlugin.h"

#import "FHDot.h"
#import "FHExit.h"
#import "FHHider.h"
#import "FHRuntime.h"
#import "FHSettings.h"
#import "FHSwitcher.h"

typedef NS_ENUM(NSInteger, FHPluginMode) {
    FHPluginModeInactive = 0,
    FHPluginModeHost,
    FHPluginModeGuest,
};

@interface FHPlugin ()

@property (nonatomic, assign) FHPluginMode mode;
@property (nonatomic, strong) FHDotController *dotController;
@property (nonatomic, strong) FHHider *hider;
@property (nonatomic, strong) FHSwitcher *switcher;
@property (nonatomic, strong, nullable) NSTimer *hostTimer;
@property (nonatomic, assign) NSInteger attachAttempts;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL observing;
@property (nonatomic, strong) NSMutableArray<id> *observers;

@end

@implementation FHPlugin

+ (instancetype)shared {
    static FHPlugin *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[FHPlugin alloc] init];
    });
    return instance;
}

- (instancetype)init {
    if ((self = [super init])) {
        _mode = FHPluginModeInactive;
        _observers = [NSMutableArray array];
    }
    return self;
}

- (void)start {
    if (self.started) {
        return;
    }
    self.started = YES;

    if (FHIsLiveProcess()) {
        // The host paints the dot for multitask guests. A second copy here
        // would create duplicate controls inside the same screen.
        return;
    }
    if (!FHIsLiveContainerProcess()) {
        return;
    }
    if (NSClassFromString(@"FMManager") != Nil) {
        NSLog(@"[FloatHome] LCFloatingMenu is present; staying dormant to avoid duplicate controls.");
        return;
    }

    if (FHHasGuestInfo()) {
        self.mode = FHPluginModeGuest;
    } else if (FHIsHostUI()) {
        self.mode = FHPluginModeHost;
    } else {
        return;
    }
    NSLog(@"[FloatHome] started %@ (%@) %@", FHPluginVersion, FHPluginBuildCommit,
          self.mode == FHPluginModeHost ? @"host" : @"guest");

    self.hider = [FHHider shared];
    self.switcher = [[FHSwitcher alloc] init];
    self.dotController = [[FHDotController alloc] init];
    __weak typeof(self) weakSelf = self;
    self.dotController.onTap = ^{
        [weakSelf handleTap];
    };
    self.dotController.onDoubleTap = ^{
        [weakSelf handleDoubleTap];
    };
    self.dotController.onLongPress = ^{
        [weakSelf handleLongPress];
    };

    [self installObservers];
    [self tryAttach];
}

#pragma mark Attach

- (void)tryAttach {
    if (!self.dotController) {
        return;
    }
    if ([self.dotController attach]) {
        self.attachAttempts = 0;
        [self.switcher dismissImmediately];
        [self applyEnabledState];
        return;
    }
    self.attachAttempts++;
    if (self.attachAttempts > 80) {
        NSLog(@"[FloatHome] Could not find a foreground scene for the dot.");
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf tryAttach];
    });
}

- (void)installObservers {
    if (self.observing) {
        return;
    }
    self.observing = YES;

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    NSMutableArray<id> *observers = self.observers;
    __weak typeof(self) weakSelf = self;

    void (^foregroundBlock)(NSNotification *) = ^(NSNotification *note) {
        [weakSelf handleForeground];
    };
    [observers addObject:[center addObserverForName:UIApplicationDidBecomeActiveNotification
                                             object:nil
                                              queue:NSOperationQueue.mainQueue
                                         usingBlock:foregroundBlock]];
    [observers addObject:[center addObserverForName:UISceneDidActivateNotification
                                             object:nil
                                              queue:NSOperationQueue.mainQueue
                                         usingBlock:foregroundBlock]];

    [observers addObject:[center addObserverForName:FHSettingsWillOpenNotification
                                             object:nil
                                              queue:NSOperationQueue.mainQueue
                                         usingBlock:^(NSNotification *note) {
        [weakSelf.switcher dismissImmediately];
        [weakSelf.dotController setDotHidden:YES];
    }]];
    [observers addObject:[center addObserverForName:FHSettingsDidCloseNotification
                                             object:nil
                                              queue:NSOperationQueue.mainQueue
                                         usingBlock:^(NSNotification *note) {
        [weakSelf.dotController setDotHidden:NO];
        [weakSelf applyEnabledState];
    }]];
    [observers addObject:[center addObserverForName:FHSettingsDidChangeNotification
                                             object:nil
                                              queue:NSOperationQueue.mainQueue
                                         usingBlock:^(NSNotification *note) {
        [weakSelf applyEnabledState];
    }]];
}

- (void)handleForeground {
    if (!self.dotController) {
        return;
    }
    if (!self.dotController.attached || !self.dotController.sceneAlive) {
        [self.switcher dismissImmediately];
        [self tryAttach];
        return;
    }
    [self refreshMultitaskState];
}

#pragma mark Enabled state

- (void)applyEnabledState {
    BOOL enabled = FHPluginEnabled();
    FHDotView *dot = self.dotController.dotView;
    dot.compact = !enabled;

    if (self.mode != FHPluginModeHost) {
        return;
    }

    if (!enabled) {
        self.hider.armed = NO;
        [self stopHostTimer];
        [self.switcher dismissImmediately];
        [self.hider restore];
        return;
    }

    BOOL ready = dot != nil && self.dotController.sceneAlive;
    self.hider.armed = ready;
    if (ready) {
        [self startHostTimer];
        [self refreshMultitaskState];
    } else {
        [self stopHostTimer];
        [self.hider restore];
    }
}

- (void)refreshMultitaskState {
    if (self.mode != FHPluginModeHost) {
        return;
    }
    if (!FHPluginEnabled()) {
        self.hider.armed = NO;
        [self.hider restore];
        return;
    }
    self.hider.armed = self.dotController.dotView != nil && self.dotController.sceneAlive;
    [self.hider refresh];
}

#pragma mark Host timer

- (void)startHostTimer {
    if (self.hostTimer) {
        return;
    }
    self.hostTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                      target:self
                                                    selector:@selector(hostTimerFired:)
                                                    userInfo:nil
                                                     repeats:YES];
    self.hostTimer.tolerance = 0.1;
}

- (void)stopHostTimer {
    [self.hostTimer invalidate];
    self.hostTimer = nil;
}

- (void)hostTimerFired:(NSTimer *)timer {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        return;
    }
    if (self.dotController && (!self.dotController.attached || !self.dotController.sceneAlive)) {
        [self tryAttach];
        return;
    }
    [self refreshMultitaskState];
    [self.switcher refreshIfNeeded];
}

#pragma mark Actions

- (void)handleTap {
    if (!FHPluginEnabled()) {
        [self.dotController.dotView flashUnavailable];
        return;
    }

    FHExitOutcome outcome = FHExitToLiveContainer();
    switch (outcome) {
        case FHExitOutcomeClassicGuest:
            // LiveContainer restarts this process into its home UI.
            break;
        case FHExitOutcomeMultitaskHome: {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [weakSelf refreshMultitaskState];
            });
            break;
        }
        case FHExitOutcomeNoTask:
            [self.dotController.dotView flashUnavailable];
            break;
        case FHExitOutcomeUnavailable:
        default:
            [self.dotController.dotView flashUnavailable];
            break;
    }
}

- (void)handleDoubleTap {
    if (!FHPluginEnabled()) {
        [self.dotController.dotView flashUnavailable];
        return;
    }
    if (self.mode != FHPluginModeHost) {
        // A classic single-task guest has no other running container.
        [self.dotController.dotView flashUnavailable];
        return;
    }
    UIView *hostView = [self.dotController overlayHostView];
    if (!hostView || !self.dotController.dotView ||
        ![self.switcher presentInView:hostView dot:self.dotController.dotView]) {
        [self.dotController.dotView flashUnavailable];
    }
}

- (void)handleLongPress {
    [self.dotController.dotView noteInteraction];
    UIWindowScene *scene = self.dotController.currentScene ?: FHActiveWindowScene();
    [FHSettings presentFromScene:scene];
}

@end

__attribute__((constructor))
static void FloatHomeConstructor(void) {
    // The dylib is loaded very early. Only inspect the runtime here and move
    // all UIKit work to the main queue.
    if (NSClassFromString(@"LCSharedUtils") == Nil) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[FHPlugin shared] start];
    });
}

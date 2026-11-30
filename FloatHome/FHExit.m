#import "FHExit.h"
#import "FHRuntime.h"

#import <objc/runtime.h>
#import <objc/message.h>

static NSString *const FHLaunchHomeSelector = @"launchToGuestAppWithClassicMode:";
static NSString *const FHMinimizeWindowSelector = @"minimizeWindow";

static NSTimeInterval FHLastExitAttempt = 0;
static const NSTimeInterval FHExitDebounce = 0.8;

static BOOL FHExitIsDebounced(void) {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now - FHLastExitAttempt < FHExitDebounce) {
        return YES;
    }
    FHLastExitAttempt = now;
    return NO;
}

static FHExitOutcome FHExitClassicGuest(void) {
    Class sharedUtils = NSClassFromString(@"LCSharedUtils");
    SEL selector = NSSelectorFromString(FHLaunchHomeSelector);
    if (!sharedUtils || selector == NULL || ![sharedUtils respondsToSelector:selector]) {
        NSLog(@"[FloatHome] LCSharedUtils cannot launch the home screen.");
        return FHExitOutcomeUnavailable;
    }

    NSUserDefaults *defaults = FHPrimaryDefaults();
    if (defaults) {
        [defaults setObject:@"ui" forKey:@"selected"];
        [defaults removeObjectForKey:@"selectedContainer"];
        [defaults removeObjectForKey:@"launchAppUrlScheme"];
        [defaults setBool:NO forKey:@"LCOpenSideStore"];
        // LiveContainer kills and relaunches itself synchronously from the
        // launch call. Persist first so the new process boots into its UI.
        [defaults synchronize];
    }

    BOOL accepted = ((BOOL (*)(id, SEL, NSUInteger))objc_msgSend)(
        (id)sharedUtils, selector, (NSUInteger)0);
    if (!accepted) {
        NSLog(@"[FloatHome] LiveContainer rejected the classic return request.");
        return FHExitOutcomeUnavailable;
    }
    return FHExitOutcomeClassicGuest;
}

static FHExitOutcome FHExitMultitask(void) {
    NSArray<UIViewController *> *controllers = FHMultitaskWindowControllers();
    NSUInteger minimized = 0;
    for (UIViewController *controller in controllers) {
        if (!FHMultitaskWindowVisible(controller)) {
            continue;
        }
        if (!FHObjectResponds(controller, FHMinimizeWindowSelector)) {
            continue;
        }
        FHCallVoid(controller, FHMinimizeWindowSelector);
        minimized++;
    }
    return minimized > 0 ? FHExitOutcomeMultitaskHome : FHExitOutcomeNoTask;
}

FHExitOutcome FHExitToLiveContainer(void) {
    if (!NSThread.isMainThread) {
        __block FHExitOutcome outcome = FHExitOutcomeUnavailable;
        dispatch_sync(dispatch_get_main_queue(), ^{
            outcome = FHExitToLiveContainer();
        });
        return outcome;
    }

    if (FHIsLiveProcess()) {
        return FHExitOutcomeUnavailable;
    }
    if (!FHIsLiveContainerProcess()) {
        return FHExitOutcomeUnavailable;
    }
    if (FHExitIsDebounced()) {
        return FHExitOutcomeUnavailable;
    }
    if (FHHasGuestInfo()) {
        return FHExitClassicGuest();
    }
    if (FHIsHostUI()) {
        return FHExitMultitask();
    }
    return FHExitOutcomeUnavailable;
}

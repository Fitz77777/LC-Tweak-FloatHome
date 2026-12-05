#import "FHRuntime.h"

#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

#ifndef FH_BUILD_VERSION
#define FH_BUILD_VERSION @"1.0.1"
#endif
#ifndef FH_BUILD_COMMIT
#define FH_BUILD_COMMIT @"unknown"
#endif

NSString *const FHPluginVersion = FH_BUILD_VERSION;
NSString *const FHPluginBuildCommit = FH_BUILD_COMMIT;
NSString *const FHEnabledDefaultsKey = @"FloatHome.enabled";
NSString *const FHDotSideDefaultsKey = @"FloatHome.dotSide";
NSString *const FHDotVerticalDefaultsKey = @"FloatHome.dotVertical";
NSString *const FHSettingsWillOpenNotification = @"FloatHomeSettingsWillOpen";
NSString *const FHSettingsDidCloseNotification = @"FloatHomeSettingsDidClose";
NSString *const FHSettingsDidChangeNotification = @"FloatHomeSettingsDidChange";

static NSString *const FHLiveProcessSelector = @"isLiveProcess";
static NSString *const FHGuestInfoSelector = @"guestAppInfo";
static NSString *const FHMainBundleSelector = @"lcMainBundle";
static NSString *const FHPrimaryDefaultsSelector = @"lcUserDefaults";
static NSString *const FHSharedDefaultsSelector = @"lcSharedDefaults";

BOOL FHClassAvailable(NSString *className) {
    if (className.length == 0) {
        return NO;
    }
    return NSClassFromString(className) != Nil;
}

BOOL FHClassResponds(Class cls, NSString *selectorName) {
    if (!cls || selectorName.length == 0) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    return selector != NULL && [cls respondsToSelector:selector];
}

BOOL FHObjectResponds(id object, NSString *selectorName) {
    if (!object || selectorName.length == 0) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    return selector != NULL && [object respondsToSelector:selector];
}

id FHCallObject(id object, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!object || selectorName.length == 0 || selector == NULL ||
        ![object respondsToSelector:selector]) {
        return nil;
    }
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

BOOL FHCallBool(id object, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!object || selectorName.length == 0 || selector == NULL ||
        ![object respondsToSelector:selector]) {
        return NO;
    }
    return ((BOOL (*)(id, SEL))objc_msgSend)(object, selector);
}

void FHCallVoid(id object, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!object || selectorName.length == 0 || selector == NULL ||
        ![object respondsToSelector:selector]) {
        return;
    }
    ((void (*)(id, SEL))objc_msgSend)(object, selector);
}

void FHCallVoidWithBool(id object, NSString *selectorName, BOOL value) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!object || selectorName.length == 0 || selector == NULL ||
        ![object respondsToSelector:selector]) {
        return;
    }
    ((void (*)(id, SEL, BOOL))objc_msgSend)(object, selector, value);
}

Class FHClassWithSuffix(NSString *suffix) {
    if (suffix.length == 0) {
        return Nil;
    }

    static NSMutableDictionary<NSString *, id> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [NSMutableDictionary dictionary];
    });

    id cached = cache[suffix];
    if (cached) {
        return (Class)cached;
    }

    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    Class match = Nil;
    if (classes) {
        const char *needle = suffix.UTF8String;
        for (unsigned int index = 0; index < count; index++) {
            const char *name = class_getName(classes[index]);
            if (name && needle && strstr(name, needle) != NULL) {
                match = classes[index];
                break;
            }
        }
        free(classes);
    }
    if (match) {
        cache[suffix] = (id)match;
    }
    return match;
}

BOOL FHIsLiveProcess(void) {
    if (!FHClassResponds(NSUserDefaults.class, FHLiveProcessSelector)) {
        return NO;
    }
    return FHCallBool((id)NSUserDefaults.class, FHLiveProcessSelector);
}

BOOL FHHasGuestInfo(void) {
    id info = FHCallObject((id)NSUserDefaults.class, FHGuestInfoSelector);
    return [info isKindOfClass:NSDictionary.class];
}

BOOL FHIsLiveContainerProcess(void) {
    return FHClassAvailable(@"LCSharedUtils");
}

BOOL FHIsHostUI(void) {
    if (FHIsLiveProcess() || FHHasGuestInfo()) {
        return NO;
    }
    id hostBundle = FHCallObject((id)NSUserDefaults.class, FHMainBundleSelector);
    if (![hostBundle isKindOfClass:NSBundle.class]) {
        return NO;
    }
    NSString *hostPath = [(NSBundle *)hostBundle bundlePath];
    NSString *mainPath = [NSBundle.mainBundle bundlePath];
    return hostPath.length > 0 && [hostPath isEqualToString:mainPath];
}

NSUserDefaults *FHPrimaryDefaults(void) {
    id defaults = FHCallObject((id)NSUserDefaults.class, FHPrimaryDefaultsSelector);
    if ([defaults isKindOfClass:NSUserDefaults.class]) {
        return (NSUserDefaults *)defaults;
    }
    return NSUserDefaults.standardUserDefaults;
}

NSUserDefaults *FHSharedDefaults(void) {
    id defaults = FHCallObject((id)NSUserDefaults.class, FHSharedDefaultsSelector);
    if ([defaults isKindOfClass:NSUserDefaults.class]) {
        return (NSUserDefaults *)defaults;
    }
    return nil;
}

BOOL FHPluginEnabled(void) {
    NSUserDefaults *defaults = FHPrimaryDefaults();
    if (!defaults) {
        return YES;
    }
    id stored = [defaults objectForKey:FHEnabledDefaultsKey];
    return stored ? [stored boolValue] : YES;
}

void FHSetPluginEnabled(BOOL enabled) {
    NSUserDefaults *defaults = FHPrimaryDefaults();
    if (!defaults) {
        return;
    }
    [defaults setBool:enabled forKey:FHEnabledDefaultsKey];
    [defaults synchronize];
}

UIWindowScene *FHActiveWindowScene(void) {
    if (!NSThread.isMainThread) {
        return nil;
    }
    UIWindowScene *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.activationState == UISceneActivationStateForegroundActive) {
            return windowScene;
        }
        if (!fallback && windowScene.activationState == UISceneActivationStateForegroundInactive) {
            fallback = windowScene;
        }
    }
    return fallback;
}

BOOL FHWindowSceneIsConnected(UIWindowScene *scene) {
    if (!scene) {
        return NO;
    }
    for (UIScene *connected in UIApplication.sharedApplication.connectedScenes) {
        if (connected == scene) {
            return YES;
        }
    }
    return NO;
}

static void FHCollectTaskControllers(UIViewController *controller,
                                     Class decoratedClass,
                                     NSMutableArray<UIViewController *> *result) {
    if (!controller || !decoratedClass) {
        return;
    }
    if ([controller isKindOfClass:decoratedClass]) {
        [result addObject:controller];
    }
    for (UIViewController *child in controller.childViewControllers) {
        FHCollectTaskControllers(child, decoratedClass, result);
    }
    FHCollectTaskControllers(controller.presentedViewController, decoratedClass, result);
}

NSArray<UIViewController *> *FHMultitaskWindowControllers(void) {
    if (!NSThread.isMainThread) {
        return @[];
    }
    Class decoratedClass = FHClassWithSuffix(@"DecoratedAppSceneViewController");
    if (!decoratedClass) {
        return @[];
    }
    NSMutableArray<UIViewController *> *result = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            FHCollectTaskControllers(window.rootViewController, decoratedClass, result);
        }
    }
    return result;
}

BOOL FHMultitaskWindowVisible(UIViewController *controller) {
    UIView *view = FHCallObject(controller, @"view");
    if (![view isKindOfClass:UIView.class]) {
        return NO;
    }
    if (!view.window || view.hidden || !view.superview || view.alpha < 0.05) {
        return NO;
    }
    CGRect frame = view.frame;
    return isfinite(frame.origin.x) && isfinite(frame.origin.y) &&
           isfinite(frame.size.width) && isfinite(frame.size.height) &&
           frame.size.width > 1.0 && frame.size.height > 1.0;
}

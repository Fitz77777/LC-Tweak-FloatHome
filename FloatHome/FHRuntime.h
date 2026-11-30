#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - LiveContainer process facts

/// True only inside a LiveProcess guest container.
BOOL FHIsLiveProcess(void);

/// True when the current process was started for a guest app (classic mode
/// or LiveProcess). The LC host UI has no guest info.
BOOL FHHasGuestInfo(void);

/// True when the current process is the LiveContainer host UI and not a
/// guest, SideStore container or LiveProcess extension.
BOOL FHIsHostUI(void);

/// True when the LiveContainer executable is present in this process.
BOOL FHIsLiveContainerProcess(void);

#pragma mark - Defensive runtime access

BOOL FHClassAvailable(NSString *className);
BOOL FHClassResponds(Class cls, NSString *selectorName);
BOOL FHObjectResponds(id _Nullable object, NSString *selectorName);

/// All calls below validate the selector before messaging. They return safe
/// defaults instead of throwing when LiveContainer internals are missing.
id _Nullable FHCallObject(id _Nullable object, NSString *selectorName);
BOOL FHCallBool(id _Nullable object, NSString *selectorName);
void FHCallVoid(id _Nullable object, NSString *selectorName);
void FHCallVoidWithBool(id _Nullable object, NSString *selectorName, BOOL value);

/// Finds a class by substring. Handles Swift runtime names such as
/// "LiveContainerSwiftUI.MultitaskDockManager" without hard-coding a module.
Class _Nullable FHClassWithSuffix(NSString *suffix);

#pragma mark - Preferences and scenes

/// The LC preference domain shared by the host and classic guests.
NSUserDefaults * _Nullable FHPrimaryDefaults(void);

/// The App Group preference domain used by LiveContainerSwiftUI.
NSUserDefaults * _Nullable FHSharedDefaults(void);

BOOL FHPluginEnabled(void);
void FHSetPluginEnabled(BOOL enabled);

UIWindowScene * _Nullable FHActiveWindowScene(void);

/// True while the scene is still attached to this application.
BOOL FHWindowSceneIsConnected(UIWindowScene * _Nullable scene);

#pragma mark - LiveContainer multitask windows

/// DecoratedAppSceneViewController instances, without linking the class.
/// Main thread only; returns an empty array off-main or when unavailable.
NSArray<UIViewController *> *FHMultitaskWindowControllers(void);

/// A window counts as visible when its view is attached, not hidden and
/// actually on screen. Minimized tasks stay registered but are not visible.
BOOL FHMultitaskWindowVisible(UIViewController *controller);

NS_ASSUME_NONNULL_END

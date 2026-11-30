#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

/// Hides LiveContainer's multitask quick bar and window bar while a
/// multitask window is actually visible. Everything is restored when the
/// last window returns to LiveContainer's home screen.
@interface FHHider : NSObject

+ (instancetype)shared;

/// Set by the plugin once the dot is on screen. The hider refuses to hide
/// anything while disarmed, which keeps the user from losing every control.
@property (nonatomic, assign) BOOL armed;
@property (nonatomic, readonly) BOOL suppressed;

/// Temporarily shows LiveContainer's multitask quick bar so the user can
/// switch to an already-running App. Returns NO when no task exists.
@property (nonatomic, readonly) BOOL peeking;
- (BOOL)peekDock;
- (void)endPeek;

/// Installs the small dock hooks. Returns NO when the LiveContainer build
/// does not expose the required methods.
- (BOOL)start;
- (void)refresh;
- (void)restore;

@end

NS_ASSUME_NONNULL_END

#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

@class FHDotView;

/// A small side panel that morphs out of the floating dot and lists the
/// currently running LiveContainer tasks. Each row switches to its App and
/// carries its own close button.
@interface FHSwitcher : NSObject

@property (nonatomic, readonly, getter=isVisible) BOOL visible;

/// Presents the panel anchored to the dot. Returns NO when there is no task
/// to show (the caller should give feedback instead).
- (BOOL)presentInView:(UIView *)hostView dot:(FHDotView *)dot;
- (void)dismiss;
/// Tears the panel down without waiting for the collapse animation.
- (void)dismissImmediately;

/// Rebuilds the rows when tasks appear or disappear. Safe to call often.
- (void)refreshIfNeeded;

@end

NS_ASSUME_NONNULL_END

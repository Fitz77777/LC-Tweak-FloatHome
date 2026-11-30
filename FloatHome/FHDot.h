#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

@class FHDotView;

/// Owns the pass-through overlay window and the floating dot.
@interface FHDotController : NSObject

@property (nonatomic, strong, readonly, nullable) FHDotView *dotView;
@property (nonatomic, readonly) BOOL attached;
@property (nonatomic, readonly) BOOL sceneAlive;
@property (nonatomic, readonly, nullable) UIWindowScene *currentScene;
@property (nonatomic, copy, nullable) void (^onTap)(void);
@property (nonatomic, copy, nullable) void (^onDoubleTap)(void);
@property (nonatomic, copy, nullable) void (^onLongPress)(void);

/// Creates or reuses the overlay on the active scene. Main thread only.
- (BOOL)attach;
- (void)detach;
- (void)refreshLayout;
- (void)setDotHidden:(BOOL)hidden;

@end

/// The floating button: a dark translucent disc with one thin white ring.
/// It handles its own dragging, edge snapping and the single-tap /
/// double-tap / long-press gestures.
@interface FHDotView : UIView

/// YES renders the small, dimmed "settings entry point" used while the
/// plugin is disabled.
@property (nonatomic, assign, getter=isCompact) BOOL compact;
@property (nonatomic, copy, nullable) void (^onTap)(void);
@property (nonatomic, copy, nullable) void (^onDoubleTap)(void);
@property (nonatomic, copy, nullable) void (^onLongPress)(void);

- (void)layoutInCanvas:(CGRect)canvasBounds
            safeInsets:(UIEdgeInsets)safeInsets
              animated:(BOOL)animated;
- (void)noteInteraction;
- (void)flashUnavailable;

@end

NS_ASSUME_NONNULL_END

#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

/// Full-screen, opaque settings page. It lives in its own key window so taps
/// never leak into the guest or the LiveContainer host UI.
@interface FHSettings : NSObject

+ (void)presentFromScene:(nullable UIWindowScene *)scene;

@end

NS_ASSUME_NONNULL_END

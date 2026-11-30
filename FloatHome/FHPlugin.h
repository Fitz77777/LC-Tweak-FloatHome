#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

/// Process-wide coordinator. Starts once, owns the dot and the multitask
/// suppression state machine.
@interface FHPlugin : NSObject

+ (instancetype)shared;

- (void)start;
- (void)applyEnabledState;
- (void)refreshMultitaskState;

@end

NS_ASSUME_NONNULL_END

#import "FHInternal.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, FHExitOutcome) {
    FHExitOutcomeUnavailable = 0,
    /// Classic single-task guest: the LC process restarts into its home UI.
    FHExitOutcomeClassicGuest,
    /// One or more multitask windows were minimized and stay running.
    FHExitOutcomeMultitaskHome,
    /// We are already on the LiveContainer home screen.
    FHExitOutcomeNoTask,
};

/// Performs the single action of this plugin. Safe to call from any process;
/// returns Unavailable outside a running LiveContainer container.
FHExitOutcome FHExitToLiveContainer(void);

NS_ASSUME_NONNULL_END

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Public version of this tweak. Injected by Build/build.sh from VERSION.
extern NSString *const FHPluginVersion;
/// Source commit embedded by Build/build.sh, for diagnostics only.
extern NSString *const FHPluginBuildCommit;

/// The single preference that controls the whole plugin.
extern NSString *const FHEnabledDefaultsKey;

/// Persisted position of the dot: which edge (0 left, 1 right) and a
/// normalized vertical offset in the usable screen area.
extern NSString *const FHDotSideDefaultsKey;
extern NSString *const FHDotVerticalDefaultsKey;

/// Settings lifecycle, observed by the plugin so the dot can step aside.
extern NSString *const FHSettingsWillOpenNotification;
extern NSString *const FHSettingsDidCloseNotification;
extern NSString *const FHSettingsDidChangeNotification;

NS_ASSUME_NONNULL_END

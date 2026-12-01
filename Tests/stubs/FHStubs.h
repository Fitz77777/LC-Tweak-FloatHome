/*
 * Minimal Objective-C/UIKit stubs used only for `clang -fsyntax-only` on a
 * non-macOS machine. They are not shipped into the dylib and do not attempt
 * to reproduce UIKit behavior.
 */
#ifndef FH_STUBS_H
#define FH_STUBS_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((id)0)
#define Nil ((Class)0)
#define NSNotFound ((NSInteger)0x7fffffffffffffffLL)
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double NSTimeInterval;
typedef double CGFloat;

typedef struct {
    NSUInteger location;
    NSUInteger length;
} NSRange;

#define NS_ASSUME_NONNULL_BEGIN
#define NS_ASSUME_NONNULL_END
#define nullable
#define nonnull
#define NS_ENUM(_type, _name) enum _name : _type _name; enum _name : _type
#define NS_OPTIONS(_type, _name) enum _name : _type _name; enum _name : _type
#define MIN(a, b) (((a) < (b)) ? (a) : (b))
#define MAX(a, b) (((a) > (b)) ? (a) : (b))

typedef void (^dispatch_block_t)(void);
typedef void *dispatch_queue_t;
typedef unsigned long long dispatch_time_t;
typedef long dispatch_once_t;

dispatch_queue_t dispatch_get_main_queue(void);
void dispatch_async(dispatch_queue_t queue, dispatch_block_t block);
void dispatch_sync(dispatch_queue_t queue, dispatch_block_t block);
void dispatch_after(dispatch_time_t when, dispatch_queue_t queue, dispatch_block_t block);
dispatch_time_t dispatch_time(dispatch_time_t when, int64_t delta);
void dispatch_once(dispatch_once_t *predicate, dispatch_block_t block);
#define DISPATCH_TIME_NOW 0ull
#define NSEC_PER_SEC 1000000000ull

typedef struct objc_method *Method;
typedef id (*IMP)(id, SEL, ...);
typedef enum {
    OBJC_ASSOCIATION_ASSIGN = 0,
    OBJC_ASSOCIATION_RETAIN_NONATOMIC = 1,
} objc_AssociationPolicy;

Method class_getInstanceMethod(Class cls, SEL name);
const char *class_getName(Class cls);
BOOL class_addMethod(Class cls, SEL name, IMP imp, const char *types);
IMP method_getImplementation(Method method);
IMP method_setImplementation(Method method, IMP imp);
unsigned int method_getNumberOfArguments(Method method);
const char *method_getTypeEncoding(Method method);
Class *objc_copyClassList(unsigned int *outCount);
id objc_getAssociatedObject(id object, const void *key);
void objc_setAssociatedObject(id object, const void *key, id value, objc_AssociationPolicy policy);
id objc_msgSend(id self, SEL op, ...);

typedef struct {
    unsigned long state;
    id __unsafe_unretained *itemsPtr;
    unsigned long *mutationsPtr;
    unsigned long extra[5];
} NSFastEnumerationState;

@class NSString;
@class NSArray;
@class NSMutableArray;
@class NSDictionary;
@class NSMutableDictionary;
@class NSSet;
@class NSNumber;
@class NSUserDefaults;
@class NSBundle;
@class NSNotification;
@class NSNotificationCenter;
@class NSOperationQueue;
@class NSTimer;
@class NSProcessInfo;
@class NSThread;
@class NSError;

@class UIWindow;
@class UIViewController;
@class UITableViewCell;
@class UIBarButtonItem;
@class UIWindowScene;
@class UIEvent;
@class UIGestureRecognizer;

@protocol NSFastEnumeration
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id __unsafe_unretained [])buffer
                                    count:(NSUInteger)len;
@end

@protocol NSObject
- (BOOL)isEqual:(id)object;
- (NSUInteger)hash;
- (Class)class;
- (BOOL)isKindOfClass:(Class)aClass;
- (BOOL)respondsToSelector:(SEL)aSelector;
@end

@interface NSObject <NSObject>
+ (instancetype)alloc;
- (instancetype)init;
+ (Class)class;
+ (BOOL)respondsToSelector:(SEL)aSelector;
- (id)valueForKey:(NSString *)key;
- (void)setValue:(id)value forKey:(NSString *)key;
- (id)copy;
@end

@interface NSIndexPath : NSObject
@property (readonly) NSInteger section;
@property (readonly) NSInteger row;
@end

@interface NSSet<__covariant ObjectType> : NSObject <NSFastEnumeration>
@property (readonly) NSUInteger count;
- (BOOL)containsObject:(ObjectType)object;
@end

typedef struct CGImage *CGImageRef;

@interface NSString : NSObject <NSFastEnumeration>
@property (readonly) NSUInteger length;
+ (instancetype)stringWithFormat:(NSString *)format, ...;
- (BOOL)isEqualToString:(NSString *)other;
- (NSRange)rangeOfString:(NSString *)searchString;
- (const char *)UTF8String;
@end

@interface NSArray<__covariant ObjectType> : NSObject <NSFastEnumeration>
@property (readonly) NSUInteger count;
+ (instancetype)array;
+ (instancetype)arrayWithObjects:(const id [])objects count:(NSUInteger)count;
- (ObjectType)objectAtIndex:(NSUInteger)index;
- (ObjectType)objectAtIndexedSubscript:(NSUInteger)index;
@property (readonly) ObjectType firstObject;
@end

@interface NSMutableArray<ObjectType> : NSArray<ObjectType>
+ (instancetype)array;
- (void)addObject:(ObjectType)object;
@end

@interface NSDictionary<__covariant KeyType, __covariant ObjectType> : NSObject <NSFastEnumeration>
+ (instancetype)dictionary;
+ (instancetype)dictionaryWithContentsOfFile:(NSString *)path;
+ (instancetype)dictionaryWithObjects:(const id [])objects
                              forKeys:(const id [])keys
                                count:(NSUInteger)count;
- (ObjectType)objectForKey:(KeyType)key;
- (ObjectType)objectForKeyedSubscript:(KeyType)key;
@property (readonly) NSArray<KeyType> *allKeys;
@end

@interface NSMutableDictionary<KeyType, ObjectType> : NSDictionary<KeyType, ObjectType>
+ (instancetype)dictionary;
- (void)setObject:(ObjectType)object forKey:(KeyType)key;
- (void)setObject:(ObjectType)object forKeyedSubscript:(KeyType)key;
- (void)removeObjectForKey:(KeyType)key;
@end

@interface NSNumber : NSObject
+ (NSNumber *)numberWithBool:(BOOL)value;
+ (NSNumber *)numberWithDouble:(double)value;
+ (NSNumber *)numberWithInteger:(NSInteger)value;
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)value;
- (BOOL)boolValue;
- (double)doubleValue;
- (NSInteger)integerValue;
- (NSUInteger)unsignedIntegerValue;
@end

@interface NSUserDefaults : NSObject
+ (NSUserDefaults *)standardUserDefaults;
- (id)objectForKey:(NSString *)defaultName;
- (void)setObject:(id)value forKey:(NSString *)defaultName;
- (void)removeObjectForKey:(NSString *)defaultName;
- (BOOL)boolForKey:(NSString *)defaultName;
- (void)setBool:(BOOL)value forKey:(NSString *)defaultName;
- (NSInteger)integerForKey:(NSString *)defaultName;
- (void)setInteger:(NSInteger)value forKey:(NSString *)defaultName;
- (double)doubleForKey:(NSString *)defaultName;
- (void)setDouble:(double)value forKey:(NSString *)defaultName;
- (BOOL)synchronize;
@end

@interface NSBundle : NSObject
+ (NSBundle *)mainBundle;
@property (readonly, copy) NSString *bundlePath;
@property (readonly, copy) NSString *bundleIdentifier;
@end

@interface NSNotification : NSObject
@property (readonly, copy) NSString *name;
@end

@interface NSOperationQueue : NSObject
+ (NSOperationQueue *)mainQueue;
@end

@interface NSNotificationCenter : NSObject
+ (NSNotificationCenter *)defaultCenter;
- (id)addObserverForName:(NSString *)name
                  object:(id)object
                   queue:(NSOperationQueue *)queue
              usingBlock:(void (^)(NSNotification *note))block;
- (void)postNotificationName:(NSString *)name object:(id)object;
@end

@interface NSTimer : NSObject
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
                                     target:(id)target
                                   selector:(SEL)selector
                                   userInfo:(id)userInfo
                                    repeats:(BOOL)repeats;
@property NSTimeInterval tolerance;
- (void)invalidate;
@end

@interface NSProcessInfo : NSObject
+ (NSProcessInfo *)processInfo;
@property (readonly) NSTimeInterval systemUptime;
@end

@interface NSThread : NSObject
+ (BOOL)isMainThread;
@end

@interface NSError : NSObject
@property (readonly, copy) NSString *domain;
@property (readonly) NSInteger code;
@end

void NSLog(NSString *format, ...);
Class NSClassFromString(NSString *className);
SEL NSSelectorFromString(NSString *selectorName);
NSString *NSStringFromClass(Class cls);

/* CoreGraphics */
typedef struct { CGFloat x; CGFloat y; } CGPoint;
typedef struct { CGFloat width; CGFloat height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef struct { CGFloat top, left, bottom, right; } UIEdgeInsets;
typedef struct CGColor *CGColorRef;
typedef struct CGPath *CGPathRef;
typedef struct { CGFloat a, b, c, d, tx, ty; } CGAffineTransform;

CGPoint CGPointMake(CGFloat x, CGFloat y);
CGSize CGSizeMake(CGFloat width, CGFloat height);
CGRect CGRectMake(CGFloat x, CGFloat y, CGFloat width, CGFloat height);
CGRect CGRectInset(CGRect rect, CGFloat dx, CGFloat dy);
CGFloat CGRectGetMidX(CGRect rect);
CGFloat CGRectGetMidY(CGRect rect);
CGFloat CGRectGetMinX(CGRect rect);
CGFloat CGRectGetMinY(CGRect rect);
CGFloat CGRectGetMaxX(CGRect rect);
CGFloat CGRectGetMaxY(CGRect rect);
CGFloat CGRectGetWidth(CGRect rect);
CGFloat CGRectGetHeight(CGRect rect);
BOOL CGRectEqualToRect(CGRect a, CGRect b);
BOOL CGPointEqualToPoint(CGPoint a, CGPoint b);
size_t CGImageGetWidth(CGImageRef image);
size_t CGImageGetHeight(CGImageRef image);
UIEdgeInsets UIEdgeInsetsMake(CGFloat top, CGFloat left, CGFloat bottom, CGFloat right);
BOOL UIEdgeInsetsEqualToEdgeInsets(UIEdgeInsets a, UIEdgeInsets b);
CGAffineTransform CGAffineTransformMakeScale(CGFloat sx, CGFloat sy);
CGAffineTransform CGAffineTransformMakeTranslation(CGFloat tx, CGFloat ty);

extern const CGRect CGRectZero;
extern const UIEdgeInsets UIEdgeInsetsZero;
extern const CGAffineTransform CGAffineTransformIdentity;

/* QuartzCore */
@interface CALayer : NSObject
@property CGRect frame;
@property CGRect bounds;
@property CGFloat cornerRadius;
@property CGFloat borderWidth;
@property CGColorRef borderColor;
@property CGColorRef shadowColor;
@property float shadowOpacity;
@property CGFloat shadowRadius;
@property CGSize shadowOffset;
@property CGPathRef shadowPath;
@property BOOL masksToBounds;
@property (copy) NSString *cornerCurve;
- (void)addSublayer:(CALayer *)layer;
- (void)addAnimation:(id)animation forKey:(NSString *)key;
- (void)removeAllAnimations;
@end

@interface CAGradientLayer : CALayer
+ (instancetype)layer;
@property (copy) NSArray *colors;
@property CGPoint startPoint;
@property CGPoint endPoint;
@end

@interface CATransaction : NSObject
+ (void)begin;
+ (void)commit;
+ (void)setDisableActions:(BOOL)flag;
@end

/* UIKit */
typedef CGFloat UIWindowLevel;
#define UIWindowLevelNormal ((UIWindowLevel)0.0)

typedef NSUInteger UIViewAnimationOptions;
typedef NSUInteger UIViewKeyframeAnimationOptions;
#define UIViewAnimationOptionBeginFromCurrentState ((UIViewAnimationOptions)(1UL << 14))
#define UIViewAnimationOptionAllowUserInteraction ((UIViewAnimationOptions)(1UL << 1))

typedef NSUInteger UIAccessibilityTraits;
#define UIAccessibilityTraitButton ((UIAccessibilityTraits)(1ULL << 0))

typedef NS_OPTIONS(NSUInteger, UIControlEvents) {
    UIControlEventTouchUpInside = 1 << 6,
    UIControlEventValueChanged = 1 << 12,
};

typedef NS_ENUM(NSInteger, UISceneActivationState) {
    UISceneActivationStateUnattached = -1,
    UISceneActivationStateForegroundActive,
    UISceneActivationStateForegroundInactive,
    UISceneActivationStateBackground,
};

typedef NS_ENUM(NSInteger, UIApplicationState) {
    UIApplicationStateActive,
    UIApplicationStateInactive,
    UIApplicationStateBackground,
};

typedef NS_ENUM(NSInteger, UIGestureRecognizerState) {
    UIGestureRecognizerStatePossible,
    UIGestureRecognizerStateBegan,
    UIGestureRecognizerStateChanged,
    UIGestureRecognizerStateEnded,
    UIGestureRecognizerStateCancelled,
    UIGestureRecognizerStateFailed,
};

typedef NS_ENUM(NSInteger, UIImpactFeedbackStyle) {
    UIImpactFeedbackStyleLight,
    UIImpactFeedbackStyleMedium,
    UIImpactFeedbackStyleHeavy,
    UIImpactFeedbackStyleRigid,
    UIImpactFeedbackStyleSoft,
};

typedef NS_ENUM(NSInteger, UITableViewStyle) {
    UITableViewStylePlain,
    UITableViewStyleInsetGrouped,
};

typedef NS_ENUM(NSInteger, UITableViewCellStyle) {
    UITableViewCellStyleDefault,
};

typedef NS_ENUM(NSInteger, UITableViewCellSelectionStyle) {
    UITableViewCellSelectionStyleNone,
};

typedef NS_ENUM(NSInteger, UIBarButtonSystemItem) {
    UIBarButtonSystemItemDone,
};

typedef NSString *UIFontTextStyle;
#define UIFontTextStyleBody ((UIFontTextStyle)@"UIFontTextStyleBody")
#define UIFontTextStyleFootnote ((UIFontTextStyle)@"UIFontTextStyleFootnote")
#define UITableViewAutomaticDimension ((CGFloat)-1.0)

typedef NSUInteger UIViewAutoresizing;
#define UIViewAutoresizingFlexibleWidth ((UIViewAutoresizing)(1 << 1))
#define UIViewAutoresizingFlexibleHeight ((UIViewAutoresizing)(1 << 4))

typedef NS_ENUM(NSInteger, UIViewContentMode) {
    UIViewContentModeScaleAspectFill,
    UIViewContentModeScaleAspectFit,
    UIViewContentModeCenter,
};

typedef NS_ENUM(NSInteger, NSTextAlignment) {
    NSTextAlignmentCenter,
};

typedef NS_ENUM(NSInteger, NSLineBreakMode) {
    NSLineBreakByTruncatingTail,
};

typedef NS_OPTIONS(NSUInteger, UIControlState) {
    UIControlStateNormal = 0,
};

typedef NS_ENUM(NSInteger, UIButtonType) {
    UIButtonTypeCustom,
    UIButtonTypeSystem,
};

typedef NS_ENUM(NSInteger, UIImageSymbolWeight) {
    UIImageSymbolWeightBold,
};

typedef NS_ENUM(NSInteger, UIBlurEffectStyle) {
    UIBlurEffectStyleSystemChromeMaterialDark,
};

typedef CGFloat UIFontWeight;
#define UIFontWeightMedium ((UIFontWeight)0.23)
#define UIFontWeightBold ((UIFontWeight)0.40)

BOOL UIAccessibilityIsReduceMotionEnabled(void);

extern NSString *const UIApplicationDidBecomeActiveNotification;
extern NSString *const UISceneDidActivateNotification;

@interface UIColor : NSObject
+ (UIColor *)clearColor;
+ (UIColor *)blackColor;
+ (UIColor *)whiteColor;
+ (UIColor *)labelColor;
+ (UIColor *)secondaryLabelColor;
+ (UIColor *)systemGroupedBackgroundColor;
+ (UIColor *)systemBlueColor;
+ (UIColor *)systemGreenColor;
+ (UIColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
@property (readonly) CGColorRef CGColor;
@end

@interface UIFont : NSObject
+ (UIFont *)preferredFontForTextStyle:(UIFontTextStyle)style;
+ (UIFont *)systemFontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
@end

@interface UIBezierPath : NSObject
+ (instancetype)bezierPathWithRoundedRect:(CGRect)rect cornerRadius:(CGFloat)cornerRadius;
@property (readonly) CGPathRef CGPath;
@end

@interface UIEvent : NSObject
@end

@interface UIView : NSObject
@property CGRect frame;
@property CGRect bounds;
@property CGPoint center;
@property CGAffineTransform transform;
@property CGFloat alpha;
@property (getter=isHidden) BOOL hidden;
@property (strong) UIColor *backgroundColor;
@property (getter=isUserInteractionEnabled) BOOL userInteractionEnabled;
@property (getter=isOpaque) BOOL opaque;
@property UIViewAutoresizing autoresizingMask;
@property BOOL clipsToBounds;
@property (strong) UIColor *tintColor;
@property (readonly) CALayer *layer;
@property (readonly, weak) UIView *superview;
@property (readonly) UIWindow *window;
@property (readonly, copy) NSArray<UIView *> *subviews;
@property (readonly) UIEdgeInsets safeAreaInsets;
@property BOOL isAccessibilityElement;
@property (copy) NSString *accessibilityLabel;
@property (copy) NSString *accessibilityHint;
@property UIAccessibilityTraits accessibilityTraits;
- (instancetype)initWithFrame:(CGRect)frame;
- (void)addSubview:(UIView *)view;
- (void)addGestureRecognizer:(UIGestureRecognizer *)gestureRecognizer;
- (void)bringSubviewToFront:(UIView *)view;
- (void)removeFromSuperview;
- (void)setNeedsLayout;
- (void)layoutIfNeeded;
- (void)layoutSubviews;
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event;
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event;
- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view;
- (BOOL)accessibilityActivate;
+ (void)animateWithDuration:(NSTimeInterval)duration
                 animations:(void (^)(void))animations;
+ (void)animateWithDuration:(NSTimeInterval)duration
                      delay:(NSTimeInterval)delay
                    options:(UIViewAnimationOptions)options
                 animations:(void (^)(void))animations
                 completion:(void (^)(BOOL finished))completion;
+ (void)animateWithDuration:(NSTimeInterval)duration
                      delay:(NSTimeInterval)delay
     usingSpringWithDamping:(CGFloat)dampingRatio
      initialSpringVelocity:(CGFloat)velocity
                    options:(UIViewAnimationOptions)options
                 animations:(void (^)(void))animations
                 completion:(void (^)(BOOL finished))completion;
+ (void)animateKeyframesWithDuration:(NSTimeInterval)duration
                               delay:(NSTimeInterval)delay
                             options:(UIViewKeyframeAnimationOptions)options
                          animations:(void (^)(void))animations
                          completion:(void (^)(BOOL finished))completion;
+ (void)addKeyframeWithRelativeStartTime:(double)frameStartTime
                        relativeDuration:(double)frameDuration
                              animations:(void (^)(void))animations;
@end

@interface UILabel : UIView
@property (copy) NSString *text;
@property (strong) UIFont *font;
@property (strong) UIColor *textColor;
@property NSInteger numberOfLines;
@property NSTextAlignment textAlignment;
@property NSLineBreakMode lineBreakMode;
@end

@protocol UICoordinateSpace <NSObject>
@property (readonly) CGRect bounds;
@end

@interface UIScene : NSObject
@property (readonly) UISceneActivationState activationState;
@end

@interface UIWindow : UIView
- (instancetype)initWithWindowScene:(UIWindowScene *)windowScene;
@property (strong) UIViewController *rootViewController;
@property (readonly, weak) UIWindowScene *windowScene;
@property UIWindowLevel windowLevel;
- (void)makeKeyAndVisible;
- (void)makeKeyWindow;
@end

@interface UIWindowScene : UIScene <UICoordinateSpace>
@property (readonly, copy) NSArray<UIWindow *> *windows;
@property (readonly, weak) UIWindow *keyWindow;
@property (readonly) id<UICoordinateSpace> coordinateSpace;
@end

@interface UIApplication : NSObject
+ (UIApplication *)sharedApplication;
@property (readonly, copy) NSSet<UIScene *> *connectedScenes;
@property (readonly) UIApplicationState applicationState;
@property (readonly, weak) UIWindow *keyWindow;
@end

@protocol UIViewControllerTransitionCoordinatorContext <NSObject>
@end

@protocol UIViewControllerTransitionCoordinator <NSObject>
- (BOOL)animateAlongsideTransition:(void (^)(id<UIViewControllerTransitionCoordinatorContext> context))animation
                        completion:(void (^)(id<UIViewControllerTransitionCoordinatorContext> context))completion;
@end

@class UINavigationItem;

@interface UIViewController : NSObject
@property (strong) UIView *view;
@property (copy) NSString *title;
@property (readonly) UINavigationItem *navigationItem;
@property (readonly, copy) NSArray<UIViewController *> *childViewControllers;
@property (readonly) UIViewController *presentedViewController;
- (instancetype)init;
- (void)viewDidLoad;
- (void)viewDidLayoutSubviews;
- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator;
- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)flag
                   completion:(void (^)(void))completion;
@end

@interface UINavigationItem : NSObject
@property (strong) UIBarButtonItem *rightBarButtonItem;
@end

@interface UIBarButtonItem : NSObject
- (instancetype)initWithBarButtonSystemItem:(UIBarButtonSystemItem)systemItem
                                      target:(id)target
                                      action:(SEL)action;
@end

@interface UINavigationController : UIViewController
- (instancetype)initWithRootViewController:(UIViewController *)rootViewController;
@end

@interface UITableView : UIView
- (UITableViewCell *)dequeueReusableCellWithIdentifier:(NSString *)identifier;
@property CGFloat rowHeight;
@property CGFloat estimatedRowHeight;
@end

@interface UITableViewCell : UIView
- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier;
@property (readonly) UILabel *textLabel;
@property (strong) UIView *accessoryView;
@property UITableViewCellSelectionStyle selectionStyle;
@end

@interface UITableViewController : UIViewController
- (instancetype)initWithStyle:(UITableViewStyle)style;
@property (readonly) UITableView *tableView;
@end

@interface UIControl : UIView
- (void)addTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)controlEvents;
@end

@interface UISwitch : UIControl
- (instancetype)initWithFrame:(CGRect)frame;
@property (getter=isOn) BOOL on;
@property (strong) UIColor *onTintColor;
@end

@interface UIImpactFeedbackGenerator : NSObject
- (instancetype)initWithStyle:(UIImpactFeedbackStyle)style;
- (void)prepare;
- (void)impactOccurred;
@end

@interface UITouch : NSObject
@end

@interface UIGestureRecognizer : NSObject
- (instancetype)initWithTarget:(id)target action:(SEL)action;
@property (readonly) UIGestureRecognizerState state;
@property (getter=isEnabled) BOOL enabled;
@property BOOL cancelsTouchesInView;
@property (readonly, weak) UIView *view;
- (void)requireGestureRecognizerToFail:(UIGestureRecognizer *)otherGestureRecognizer;
@end

@interface UITapGestureRecognizer : UIGestureRecognizer
@property NSUInteger numberOfTapsRequired;
@end

@interface UILongPressGestureRecognizer : UIGestureRecognizer
@property NSTimeInterval minimumPressDuration;
@property CGFloat allowableMovement;
@property NSUInteger numberOfTouchesRequired;
@end

@interface UIPanGestureRecognizer : UIGestureRecognizer
@property NSUInteger maximumNumberOfTouches;
- (CGPoint)translationInView:(UIView *)view;
@end

/* Additional Foundation pieces used by the app switcher. */

@interface NSEnumerator<__covariant ObjectType> : NSObject <NSFastEnumeration>
@end

@interface NSArray (FHStubExtras)
- (NSEnumerator *)reverseObjectEnumerator;
@end

@interface NSMutableArray (FHStubExtras)
- (void)removeAllObjects;
- (void)addObjectsFromArray:(NSArray *)array;
@end

@interface NSString (FHStubExtras)
@property (readonly) NSString *lastPathComponent;
- (NSString *)stringByDeletingPathExtension;
- (NSString *)stringByAppendingPathComponent:(NSString *)component;
- (NSString *)stringByAppendingString:(NSString *)string;
@end

@interface NSBundle (FHStubExtras)
+ (NSBundle *)bundleWithPath:(NSString *)path;
@end

@interface NSMutableSet<ObjectType> : NSSet<ObjectType>
+ (instancetype)set;
- (void)addObject:(ObjectType)object;
- (void)removeObject:(ObjectType)object;
- (BOOL)containsObject:(ObjectType)object;
@end

@interface NSValue : NSObject
+ (NSValue *)valueWithPointer:(const void *)pointer;
- (void *)pointerValue;
@end

@interface NSNull : NSObject
+ (NSNull *)null;
@end

@interface NSCache<__covariant KeyType, __covariant ObjectType> : NSObject
- (ObjectType)objectForKey:(KeyType)key;
- (void)setObject:(ObjectType)obj forKey:(KeyType)key;
@property NSUInteger countLimit;
@property NSUInteger totalCostLimit;
@end

@interface NSFileManager : NSObject
+ (NSFileManager *)defaultManager;
- (BOOL)fileExistsAtPath:(NSString *)path;
@end

/* Additional UIKit pieces used by the app switcher. */

@interface UIScreen : NSObject
+ (UIScreen *)mainScreen;
@property (readonly) CGFloat scale;
@end

@interface UIImageSymbolConfiguration : NSObject
+ (instancetype)configurationWithPointSize:(CGFloat)pointSize
                                    weight:(UIImageSymbolWeight)weight;
@end

@interface UIImage : NSObject
+ (UIImage *)imageWithContentsOfFile:(NSString *)path;
+ (UIImage *)systemImageNamed:(NSString *)name;
+ (UIImage *)systemImageNamed:(NSString *)name
            withConfiguration:(UIImageSymbolConfiguration *)configuration;
+ (UIImage *)imageNamed:(NSString *)name
               inBundle:(NSBundle *)bundle
compatibleWithTraitCollection:(id)traitCollection;
@property (readonly) CGImageRef CGImage;
- (void)drawInRect:(CGRect)rect;
@end

@interface UIImageView : UIView
- (instancetype)initWithFrame:(CGRect)frame;
@property (strong) UIImage *image;
@property UIViewContentMode contentMode;
@property (strong) UIColor *tintColor;
@end

@interface UIButton : UIControl
+ (instancetype)buttonWithType:(UIButtonType)type;
- (void)setImage:(UIImage *)image forState:(UIControlState)state;
@property (readonly) UIImageView *imageView;
@end

@interface UIScrollView : UIView
@property CGSize contentSize;
@property UIEdgeInsets contentInset;
@property BOOL showsVerticalScrollIndicator;
@property BOOL alwaysBounceVertical;
@end

@interface UIBlurEffect : NSObject
+ (UIBlurEffect *)effectWithStyle:(UIBlurEffectStyle)style;
@end

@interface UIVisualEffectView : UIView
- (instancetype)initWithEffect:(UIBlurEffect *)effect;
@end

@interface UIGraphicsImageRendererFormat : NSObject
+ (instancetype)defaultFormat;
@property CGFloat scale;
@property (getter=isOpaque) BOOL opaque;
@end

@interface UIGraphicsImageRendererContext : NSObject
@end

@interface UIGraphicsImageRenderer : NSObject
- (instancetype)initWithSize:(CGSize)size format:(UIGraphicsImageRendererFormat *)format;
- (UIImage *)imageWithActions:(void (^)(UIGraphicsImageRendererContext *context))actions;
@end

extern NSString *const kCAMediaTimingFunctionEaseInEaseOut;
#define kCACornerCurveContinuous ((NSString *)@"continuous")

@interface CAMediaTimingFunction : NSObject
+ (instancetype)functionWithName:(NSString *)name;
@end

@interface CABasicAnimation : NSObject
+ (instancetype)animationWithKeyPath:(NSString *)path;
@property (strong) id fromValue;
@property (strong) id toValue;
@property NSTimeInterval duration;
@property (strong) CAMediaTimingFunction *timingFunction;
@end

#endif /* FH_STUBS_H */

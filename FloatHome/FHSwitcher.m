#import "FHSwitcher.h"
#import "FHDot.h"
#import "FHRuntime.h"

#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdbool.h>

static const CGFloat FHBarWidth = 86.0;
static const CGFloat FHBarRowHeight = 66.0;
static const CGFloat FHBarIconSize = 42.0;
static const CGFloat FHBarTopInset = 12.0;
static const CGFloat FHBarFooterHeight = 52.0;
static const CGFloat FHBarMaxHeightRatio = 0.72;
static const CGFloat FHBarMinHeight = 130.0;
static const NSTimeInterval FHBarMorphDuration = 0.36;
static const NSTimeInterval FHBarContentDuration = 0.18;

static char FHBarControllerKey;
static NSCache<NSString *, id> *FHBarIconCache;

static NSString *FHControllerBundleId(UIViewController *controller);
static NSBundle *FHBundleForController(UIViewController *controller);
static NSString *FHControllerTitle(UIViewController *controller, NSBundle *bundle, NSString *bundleId);
static UIImage *FHIconForBundle(NSBundle *bundle);

@interface FHSwitcherRow : NSObject
@property (nonatomic, strong) UIViewController *controller;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, strong) UIView *view;
@property (nonatomic, strong) UIView *activeDot;
@end

@implementation FHSwitcherRow
@end

@interface FHSwitcher ()

@property (nonatomic, weak, nullable) UIView *hostView;
@property (nonatomic, weak, nullable) FHDotView *dot;
@property (nonatomic, strong, nullable) UIControl *dimming;
@property (nonatomic, strong, nullable) UIView *bar;
@property (nonatomic, strong, nullable) UIVisualEffectView *blur;
@property (nonatomic, strong, nullable) UIScrollView *scroll;
@property (nonatomic, strong, nullable) UIView *footer;
@property (nonatomic, strong, nullable) UIButton *collapseButton;
@property (nonatomic, strong) NSMutableArray<FHSwitcherRow *> *rows;
@property (nonatomic, strong) NSMutableSet<NSValue *> *closing;
@property (nonatomic, assign) BOOL visible;
@property (nonatomic, assign) BOOL closingPanel;
@property (nonatomic, assign) BOOL leftSide;
@property (nonatomic, assign) CGRect dotStartFrame;
@property (nonatomic, assign) CGRect hostBoundsAtOpen;
@property (nonatomic, assign) NSUInteger generation;

@end

@implementation FHSwitcher

#pragma mark - Task inventory

- (BOOL)controllerIsRunning:(UIViewController *)controller {
    id scene = FHCallObject(controller, @"appSceneVC");
    if (scene && FHObjectResponds(scene, @"isAppRunning")) {
        return FHCallBool(scene, @"isAppRunning");
    }
    return YES;
}

- (NSArray<UIViewController *> *)runningControllers {
    NSMutableArray<UIViewController *> *result = [NSMutableArray array];
    for (UIViewController *controller in FHMultitaskWindowControllers()) {
        if (![self controllerIsRunning:controller]) {
            continue;
        }
        NSValue *pointer = [NSValue valueWithPointer:(__bridge const void *)controller];
        if ([self.closing containsObject:pointer]) {
            continue;
        }
        [result addObject:controller];
    }
    return result;
}

- (BOOL)controllersMatch:(NSArray<UIViewController *> *)controllers {
    if (controllers.count != self.rows.count) {
        return NO;
    }
    for (UIViewController *controller in controllers) {
        BOOL found = NO;
        for (FHSwitcherRow *row in self.rows) {
            if (row.controller == controller) {
                found = YES;
                break;
            }
        }
        if (!found) {
            return NO;
        }
    }
    return YES;
}

#pragma mark - Presentation

- (BOOL)presentInView:(UIView *)hostView dot:(FHDotView *)dot {
    if (!NSThread.isMainThread || !hostView || !dot) {
        return NO;
    }
    if (self.closingPanel) {
        return YES;
    }
    if (self.visible || self.bar) {
        [self dismiss];
        return YES;
    }

    self.rows = [NSMutableArray array];
    self.closing = [NSMutableSet set];
    NSArray<UIViewController *> *controllers = [self runningControllers];
    if (controllers.count == 0) {
        return NO;
    }

    self.hostView = hostView;
    self.dot = dot;
    self.leftSide = [dot isOnLeftEdge];
    self.dotStartFrame = [dot bodyFrameInView:hostView];
    self.hostBoundsAtOpen = hostView.bounds;
    self.generation++;

    [self buildDimming];
    [self buildBar];
    [self rebuildRowsForControllers:controllers];
    self.visible = YES;
    [dot setMenuExpanded:YES];
    [self startOpenAnimation];
    return YES;
}

- (void)dismiss {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self dismiss];
        });
        return;
    }
    if (!self.bar || self.closingPanel) {
        return;
    }
    self.visible = NO;
    self.closingPanel = YES;
    self.generation++;
    NSUInteger generation = self.generation;

    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:0.16
                          delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         weakSelf.scroll.alpha = 0;
                         weakSelf.footer.alpha = 0;
                     }
                     completion:^(BOOL finished) {
        FHSwitcher *strongSelf = weakSelf;
        if (!strongSelf || generation != strongSelf.generation) {
            return;
        }
        CGRect start = strongSelf.dotStartFrame;
        [UIView animateWithDuration:FHBarMorphDuration
                              delay:0
             usingSpringWithDamping:0.9
              initialSpringVelocity:0.1
                            options:(UIViewAnimationOptionBeginFromCurrentState |
                                     UIViewAnimationOptionAllowUserInteraction)
                         animations:^{
            strongSelf.dimming.alpha = 0;
            strongSelf.bar.frame = start;
            strongSelf.bar.alpha = 0;
        } completion:^(BOOL finished2) {
            if (generation != strongSelf.generation) {
                return;
            }
            [strongSelf teardown];
        }];
    }];
}

- (void)refreshIfNeeded {
    if (!NSThread.isMainThread || !self.visible || self.closingPanel) {
        return;
    }    UIView *host = self.hostView;
    if (!host || !self.bar) {
        [self dismiss];
        return;
    }
    if (!CGRectEqualToRect(host.bounds, self.hostBoundsAtOpen)) {
        [self dismiss];
        return;
    }

    NSArray<UIViewController *> *controllers = [self runningControllers];
    if (controllers.count == 0) {
        [self dismiss];
        return;
    }
    if ([self controllersMatch:controllers]) {
        [self updateActiveIndicators];
        return;
    }
    [self rebuildRowsForControllers:controllers];
    [self animateBarToFrame:[self targetBarFrame]];
}

- (void)teardown {
    [self.dimming removeFromSuperview];
    [self.bar removeFromSuperview];
    self.dimming = nil;
    self.bar = nil;
    self.blur = nil;
    self.scroll = nil;
    self.footer = nil;
    self.collapseButton = nil;
    self.rows = nil;
    self.visible = NO;
    self.closingPanel = NO;
    [self.dot setMenuExpanded:NO];
}

- (void)dismissImmediately {
    if (!self.bar && !self.dimming) {
        return;
    }
    self.generation++;
    [self.bar.layer removeAllAnimations];
    [self.blur.layer removeAllAnimations];
    [self teardown];
}

#pragma mark - Dimming

- (void)buildDimming {
    UIControl *dimming = [[UIControl alloc] initWithFrame:self.hostView.bounds];
    dimming.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dimming.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.12];
    dimming.alpha = 0.0;
    [dimming addTarget:self
                action:@selector(dimmingTapped)
      forControlEvents:UIControlEventTouchUpInside];
    [self.hostView addSubview:dimming];
    self.dimming = dimming;
}

#pragma mark - Bar

- (void)buildBar {
    UIView *bar = [[UIView alloc] initWithFrame:self.dotStartFrame];
    bar.backgroundColor = UIColor.clearColor;
    bar.layer.cornerRadius = self.dotStartFrame.size.width / 2.0;
    bar.layer.borderWidth = 1.5;
    bar.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    bar.layer.shadowColor = UIColor.blackColor.CGColor;
    bar.layer.shadowOpacity = 0.35;
    bar.layer.shadowRadius = 10.0;
    bar.layer.shadowOffset = CGSizeMake(0, 3.0);
    bar.layer.masksToBounds = NO;
    bar.alpha = 0.0;
    [self.hostView addSubview:bar];
    self.bar = bar;

    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:
        [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark]];
    blur.frame = bar.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    blur.layer.cornerRadius = bar.layer.cornerRadius;
    blur.layer.masksToBounds = YES;
    blur.userInteractionEnabled = NO;
    [bar addSubview:blur];
    self.blur = blur;

    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    scroll.backgroundColor = UIColor.clearColor;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.alwaysBounceVertical = NO;
    scroll.clipsToBounds = YES;
    scroll.alpha = 0.0;
    [bar addSubview:scroll];
    self.scroll = scroll;

    UIView *footer = [[UIView alloc] initWithFrame:CGRectZero];
    footer.backgroundColor = UIColor.clearColor;
    footer.alpha = 0.0;
    [bar addSubview:footer];
    self.footer = footer;

    UIButton *collapse = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImage *chevron = [UIImage systemImageNamed:self.leftSide ? @"chevron.left" : @"chevron.right"];
    [collapse setImage:chevron forState:UIControlStateNormal];
    collapse.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    collapse.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    collapse.layer.cornerRadius = 22.0;
    collapse.frame = CGRectMake(0, 0, 44, 44);
    [collapse addTarget:self action:@selector(collapseTapped) forControlEvents:UIControlEventTouchUpInside];
    [footer addSubview:collapse];
    self.collapseButton = collapse;
}

- (CGRect)targetBarFrame {
    CGFloat desired = FHBarTopInset + self.rows.count * FHBarRowHeight + FHBarFooterHeight;
    CGFloat available = self.hostView.bounds.size.height -
        self.hostView.safeAreaInsets.top - self.hostView.safeAreaInsets.bottom - 24.0;
    CGFloat maxHeight = MIN(available, self.hostView.bounds.size.height * FHBarMaxHeightRatio);
    CGFloat barHeight = MIN(MAX(FHBarMinHeight, desired), maxHeight);
    CGFloat safeTop = self.hostView.safeAreaInsets.top + 12.0;
    CGFloat safeBottom = self.hostView.bounds.size.height - self.hostView.safeAreaInsets.bottom - 12.0;
    CGFloat dotCenterY = CGRectGetMidY(self.dotStartFrame);
    CGFloat y = dotCenterY - barHeight / 2.0;
    if (y < safeTop) {
        y = safeTop;
    }
    if (y + barHeight > safeBottom) {
        y = safeBottom - barHeight;
    }
    CGFloat x = self.leftSide
        ? self.hostView.safeAreaInsets.left + 6.0
        : self.hostView.bounds.size.width - self.hostView.safeAreaInsets.right - 6.0 - FHBarWidth;
    return CGRectMake(x, y, FHBarWidth, barHeight);
}

- (void)layoutContentForBarFrame:(CGRect)frame {
    if (!self.bar) {
        return;
    }
    CGRect bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
    self.blur.frame = bounds;
    CGFloat radius = frame.size.width / 2.0;
    self.blur.layer.cornerRadius = radius;
    self.bar.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:bounds
                                                          cornerRadius:radius].CGPath;

    CGFloat contentHeight = bounds.size.height - FHBarTopInset - FHBarFooterHeight;
    self.scroll.frame = CGRectMake(0, FHBarTopInset, bounds.size.width, MAX(0, contentHeight));
    self.footer.frame = CGRectMake(0, bounds.size.height - FHBarFooterHeight,
                                   bounds.size.width, FHBarFooterHeight);
    self.collapseButton.center = CGPointMake(CGRectGetMidX(self.footer.bounds),
                                             CGRectGetMidY(self.footer.bounds));

    CGFloat rowsHeight = self.rows.count * FHBarRowHeight;
    CGFloat extra = MAX(0, (CGRectGetHeight(self.scroll.frame) - rowsHeight) / 2.0);
    for (NSUInteger index = 0; index < self.rows.count; index++) {
        self.rows[index].view.frame = CGRectMake(0,
                                                 extra + index * FHBarRowHeight,
                                                 bounds.size.width,
                                                 FHBarRowHeight);
    }
    self.scroll.contentSize = CGSizeMake(bounds.size.width, rowsHeight + extra * 2.0);
}

- (void)setBarCornerRadius:(CGFloat)radius animated:(BOOL)animated duration:(NSTimeInterval)duration {
    if (!self.bar) {
        return;
    }
    if (!animated) {
        self.bar.layer.cornerRadius = radius;
        self.blur.layer.cornerRadius = radius;
        return;
    }
    CABasicAnimation *barAnimation = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
    barAnimation.fromValue = @(self.bar.layer.cornerRadius);
    barAnimation.toValue = @(radius);
    barAnimation.duration = duration;
    barAnimation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.bar.layer addAnimation:barAnimation forKey:@"cornerRadius"];
    self.bar.layer.cornerRadius = radius;

    CABasicAnimation *blurAnimation = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
    blurAnimation.fromValue = @(self.blur.layer.cornerRadius);
    blurAnimation.toValue = @(radius);
    blurAnimation.duration = duration;
    blurAnimation.timingFunction = barAnimation.timingFunction;
    [self.blur.layer addAnimation:blurAnimation forKey:@"cornerRadius"];
    self.blur.layer.cornerRadius = radius;
}

- (void)startOpenAnimation {
    CGRect target = [self targetBarFrame];
    CGFloat targetRadius = target.size.width / 2.0;

    [UIView animateWithDuration:FHBarMorphDuration
                          delay:0
         usingSpringWithDamping:0.84
          initialSpringVelocity:0.2
                        options:(UIViewAnimationOptionBeginFromCurrentState |
                                 UIViewAnimationOptionAllowUserInteraction)
                     animations:^{
        self.dimming.alpha = 1.0;
        self.bar.frame = target;
        self.bar.alpha = 1.0;
        self.blur.frame = CGRectMake(0, 0, target.size.width, target.size.height);
    } completion:^(BOOL finished) {
        if (!self.bar || self.closingPanel) {
            return;
        }
        [self setBarCornerRadius:targetRadius animated:NO duration:0];
        [self layoutContentForBarFrame:target];
        [UIView animateWithDuration:FHBarContentDuration animations:^{
            self.scroll.alpha = 1.0;
            self.footer.alpha = 1.0;
        }];
    }];
    [self setBarCornerRadius:targetRadius animated:YES duration:FHBarMorphDuration];
}

- (void)animateBarToFrame:(CGRect)target {
    [UIView animateWithDuration:0.28
                          delay:0
         usingSpringWithDamping:0.86
          initialSpringVelocity:0.2
                        options:(UIViewAnimationOptionBeginFromCurrentState |
                                 UIViewAnimationOptionAllowUserInteraction)
                     animations:^{
        self.bar.frame = target;
        self.blur.frame = CGRectMake(0, 0, target.size.width, target.size.height);
        [self layoutContentForBarFrame:target];
    } completion:^(BOOL finished) {
        [self setBarCornerRadius:target.size.width / 2.0 animated:NO duration:0];
    }];
}

#pragma mark - Rows

- (void)rebuildRowsForControllers:(NSArray<UIViewController *> *)controllers {
    for (FHSwitcherRow *row in self.rows) {
        [row.view removeFromSuperview];
    }
    [self.rows removeAllObjects];

    for (UIViewController *controller in controllers) {
        FHSwitcherRow *row = [self buildRowForController:controller];
        [self.rows addObject:row];
        [self.scroll addSubview:row.view];
    }
    if (self.rows.count == 0) {
        [self dismiss];
        return;
    }
}

- (FHSwitcherRow *)buildRowForController:(UIViewController *)controller {
    NSBundle *bundle = FHBundleForController(controller);
    NSString *bundleId = FHControllerBundleId(controller);

    FHSwitcherRow *row = [[FHSwitcherRow alloc] init];
    row.controller = controller;
    row.title = FHControllerTitle(controller, bundle, bundleId);
    row.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, FHBarWidth, FHBarRowHeight)];
    row.view.backgroundColor = UIColor.clearColor;

    UIImage *iconImage = FHIconForBundle(bundle);
    UIImageView *iconView = [[UIImageView alloc] initWithFrame:
        CGRectMake((FHBarWidth - FHBarIconSize) / 2.0, 7.0, FHBarIconSize, FHBarIconSize)];
    iconView.userInteractionEnabled = NO;
    iconView.clipsToBounds = YES;
    iconView.layer.cornerRadius = 10.0;
    iconView.layer.cornerCurve = kCACornerCurveContinuous;
    if (iconImage) {
        iconView.image = iconImage;
        iconView.contentMode = UIViewContentModeScaleAspectFill;
        iconView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    } else {
        iconView.image = [UIImage systemImageNamed:@"app.fill"];
        iconView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.9];
        iconView.contentMode = UIViewContentModeCenter;
        iconView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    }
    [row.view addSubview:iconView];

    UIButton *iconButton = [UIButton buttonWithType:UIButtonTypeCustom];
    iconButton.frame = iconView.frame;
    iconButton.backgroundColor = UIColor.clearColor;
    iconButton.accessibilityLabel = row.title;
    iconButton.accessibilityHint = @"切换到此 App";
    objc_setAssociatedObject(iconButton, &FHBarControllerKey, controller,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [iconButton addTarget:self action:@selector(iconTapped:)
         forControlEvents:UIControlEventTouchUpInside];
    [row.view addSubview:iconButton];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    close.frame = CGRectMake(FHBarWidth - 36.0, 0.0, 24.0, 24.0);
    close.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.72];
    close.layer.cornerRadius = 12.0;
    close.layer.borderWidth = 1.0;
    close.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    close.tintColor = UIColor.whiteColor;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:10.0
                                                                                       weight:UIImageSymbolWeightBold];
    [close setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:config]
           forState:UIControlStateNormal];
    close.accessibilityLabel = [NSString stringWithFormat:@"关闭 %@", row.title];
    objc_setAssociatedObject(close, &FHBarControllerKey, controller,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [close addTarget:self action:@selector(closeTapped:)
    forControlEvents:UIControlEventTouchUpInside];
    [row.view addSubview:close];

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(5.0, 51.0, FHBarWidth - 10.0, 12.0)];
    label.text = row.title;
    label.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightMedium];
    label.textColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    label.textAlignment = NSTextAlignmentCenter;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.numberOfLines = 1;
    label.userInteractionEnabled = NO;
    [row.view addSubview:label];

    UIView *activeDot = [[UIView alloc] initWithFrame:CGRectMake(FHBarWidth - 30.0, 40.0, 8.0, 8.0)];
    activeDot.backgroundColor = UIColor.systemGreenColor;
    activeDot.layer.cornerRadius = 4.0;
    activeDot.layer.borderWidth = 1.5;
    activeDot.layer.borderColor = [UIColor colorWithWhite:0.0 alpha:0.45].CGColor;
    activeDot.userInteractionEnabled = NO;
    [row.view addSubview:activeDot];
    row.activeDot = activeDot;

    UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(10.0, FHBarRowHeight - 0.5,
                                                                 FHBarWidth - 20.0, 0.5)];
    separator.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    separator.userInteractionEnabled = NO;
    [row.view addSubview:separator];

    row.active = FHMultitaskWindowVisible(controller);
    activeDot.hidden = !row.active;
    return row;
}

- (void)updateActiveIndicators {
    for (FHSwitcherRow *row in self.rows) {
        BOOL active = FHMultitaskWindowVisible(row.controller);
        row.active = active;
        row.activeDot.hidden = !active;
    }
}

#pragma mark - Actions

- (void)dimmingTapped {
    [self dismiss];
}

- (void)collapseTapped {
    [self dismiss];
}

- (void)iconTapped:(UIButton *)sender {
    UIViewController *controller = objc_getAssociatedObject(sender, &FHBarControllerKey);
    if (!controller) {
        return;
    }
    [self activateController:controller];
    [self dismiss];
}

- (void)closeTapped:(UIButton *)sender {
    UIViewController *controller = objc_getAssociatedObject(sender, &FHBarControllerKey);
    if (!controller) {
        return;
    }
    NSValue *token = [NSValue valueWithPointer:(__bridge const void *)controller];
    [self.closing addObject:token];
    FHCallVoid(controller, @"closeWindow");

    [self rebuildRowsForControllers:[self runningControllers]];
    if (self.rows.count == 0) {
        [self dismiss];
        return;
    }
    [self animateBarToFrame:[self targetBarFrame]];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        FHSwitcher *strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf.closing removeObject:token];
        [strongSelf refreshIfNeeded];
    });
}

- (void)activateController:(UIViewController *)controller {
    UIView *view = FHCallObject(controller, @"view");
    if (![view isKindOfClass:UIView.class]) {
        return;
    }
    view.hidden = NO;
    view.alpha = 1.0;
    view.transform = CGAffineTransformIdentity;
    [view.superview bringSubviewToFront:view];

    id scene = FHCallObject(controller, @"appSceneVC");
    if (FHObjectResponds(scene, @"setForeground:")) {
        FHCallVoidWithBool(scene, @"setForeground:", YES);
    }
    if (!FHCallBool(controller, @"isMaximized")) {
        FHCallVoid(controller, @"maximizeWindow");
    }
    FHCallVoid(controller, @"updateVerticalConstraints");
}

@end

#pragma mark - App identity and icons

static NSString *FHControllerBundleId(UIViewController *controller) {
    id scene = FHCallObject(controller, @"appSceneVC");
    id bundleId = FHCallObject(scene, @"bundleId");
    return [bundleId isKindOfClass:NSString.class] ? bundleId : nil;
}

static NSBundle *FHBundleForController(UIViewController *controller) {
    NSString *bundleId = FHControllerBundleId(controller);
    Class utils = NSClassFromString(@"LCSharedUtils");
    SEL selector = NSSelectorFromString(@"findBundleWithBundleId:isSharedAppOut:");
    if (!bundleId || !utils || selector == NULL || ![utils respondsToSelector:selector]) {
        return nil;
    }
    bool shared = false;
    id bundle = ((id (*)(id, SEL, id, bool *))objc_msgSend)((id)utils, selector, bundleId, &shared);
    return [bundle isKindOfClass:NSBundle.class] ? bundle : nil;
}

static NSString *FHControllerTitle(UIViewController *controller,
                                   NSBundle *bundle,
                                   NSString *bundleId) {
    id title = FHCallObject(controller, @"title");
    if ([title isKindOfClass:NSString.class] && [title length]) {
        return title;
    }
    if (bundle) {
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
            [bundle.bundlePath stringByAppendingPathComponent:@"Info.plist"]];
        NSString *name = info[@"CFBundleDisplayName"] ?: info[@"CFBundleName"];
        if ([name isKindOfClass:NSString.class] && name.length) {
            return name;
        }
    }
    if (bundle.bundlePath.lastPathComponent.length) {
        return bundle.bundlePath.lastPathComponent.stringByDeletingPathExtension;
    }
    return bundleId.length ? bundleId : @"App";
}

static UIImage *FHResizeIcon(UIImage *image, CGFloat pixels) {
    if (!image) {
        return nil;
    }
    CGImageRef cgImage = image.CGImage;
    if (!cgImage) {
        return image;
    }
    CGFloat width = CGImageGetWidth(cgImage);
    CGFloat height = CGImageGetHeight(cgImage);
    if (width <= pixels && height <= pixels) {
        return image;
    }
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1.0;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(pixels, pixels) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0, 0, pixels, pixels)];
    }];
}

static UIImage *FHInfoPlistIcon(NSString *folder, NSBundle *bundle) {
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
        [folder stringByAppendingPathComponent:@"Info.plist"]];
    if (![info isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSDictionary *icons = info[@"CFBundleIcons"];
    if (![icons isKindOfClass:NSDictionary.class]) {
        icons = info[@"CFBundleIcons~ipad"];
    }
    NSDictionary *primary = [icons isKindOfClass:NSDictionary.class] ? icons[@"CFBundlePrimaryIcon"] : nil;
    if ([primary isKindOfClass:NSDictionary.class]) {
        id iconName = primary[@"CFBundleIconName"];
        if ([iconName isKindOfClass:NSString.class] && [iconName length]) {
            [names addObject:iconName];
        }
        id files = primary[@"CFBundleIconFiles"];
        if ([files isKindOfClass:NSArray.class]) {
            for (id name in [files reverseObjectEnumerator]) {
                if ([name isKindOfClass:NSString.class] && [name length]) {
                    [names addObject:name];
                }
            }
        }
    }
    id iconFile = info[@"CFBundleIconFile"];
    if ([iconFile isKindOfClass:NSString.class] && [iconFile length]) {
        [names addObject:iconFile];
    }
    [names addObjectsFromArray:@[@"AppIcon60x60", @"AppIcon", @"Icon"]];

    NSFileManager *manager = NSFileManager.defaultManager;
    for (NSString *name in names) {
        UIImage *image = [UIImage imageNamed:name inBundle:bundle compatibleWithTraitCollection:nil];
        if (image) {
            return image;
        }
        NSString *base = name.stringByDeletingPathExtension;
        for (NSString *variant in @[name,
                                    [base stringByAppendingString:@"@3x.png"],
                                    [base stringByAppendingString:@"@2x.png"],
                                    [base stringByAppendingString:@".png"],
                                    [base stringByAppendingString:@".jpg"]]) {
            NSString *path = [folder stringByAppendingPathComponent:variant];
            if ([manager fileExistsAtPath:path]) {
                image = [UIImage imageWithContentsOfFile:path];
                if (image) {
                    return image;
                }
            }
        }
    }
    return nil;
}

static UIImage *FHIconForBundle(NSBundle *bundle) {
    NSString *folder = bundle.bundlePath;
    if (!folder.length) {
        return nil;
    }
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        FHBarIconCache = [[NSCache alloc] init];
        FHBarIconCache.countLimit = 200;
        FHBarIconCache.totalCostLimit = 16 * 1024 * 1024;
    });

    CGFloat pixels = FHBarIconSize * UIScreen.mainScreen.scale;
    NSInteger bucket = (NSInteger)((pixels + 3.0) / 4.0) * 4;
    NSString *key = [NSString stringWithFormat:@"%@#%ld", folder, (long)bucket];
    id cached = [FHBarIconCache objectForKey:key];
    if (cached) {
        return cached == NSNull.null ? nil : cached;
    }

    UIImage *image = [UIImage imageWithContentsOfFile:
        [folder stringByAppendingPathComponent:@"LCAppIconLight.png"]];
    if (!image) {
        image = [UIImage imageWithContentsOfFile:
            [folder stringByAppendingPathComponent:@"LCAppIconDark.png"]];
    }
    if (!image) {
        image = FHInfoPlistIcon(folder, bundle);
    }
    image = FHResizeIcon(image, bucket);
    [FHBarIconCache setObject:image ?: NSNull.null forKey:key];
    return image;
}

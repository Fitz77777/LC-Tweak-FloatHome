#import "FHDot.h"
#import "FHRuntime.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

static const CGFloat FHDotHitSize = 68.0;
static const CGFloat FHDotVisualSize = 54.0;
static const CGFloat FHDotCompactScale = 0.26;
static const CGFloat FHDotEdgePadding = 6.0;
static const NSTimeInterval FHDotIdleDelay = 4.0;
static const CGFloat FHDotIdleAlpha = 0.9;
static const CGFloat FHDotCompactIdleAlpha = 0.6;

static CGFloat FHClamp(CGFloat value, CGFloat lower, CGFloat upper) {
    if (value < lower) {
        return lower;
    }
    if (value > upper) {
        return upper;
    }
    return value;
}

#pragma mark - Pass-through window

@interface FHOverlayWindow : UIWindow
@end

@implementation FHOverlayWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *target = [super hitTest:point withEvent:event];
    if (target == self || target == self.rootViewController.view) {
        return nil;
    }
    return target;
}

@end

#pragma mark - Dot view

@interface FHDotView ()

@property (nonatomic, strong) UIView *body;
@property (nonatomic, strong) UIView *ring;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, strong) UILongPressGestureRecognizer *longPress;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@property (nonatomic, strong) UITapGestureRecognizer *doubleTap;

@property (nonatomic, assign) CGFloat baseScale;
@property (nonatomic, assign) BOOL pressed;
@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) BOOL longPressFired;
@property (nonatomic, assign) CGPoint dragOrigin;
@property (nonatomic, assign) CGFloat visualRadius;
@property (nonatomic, assign) CGRect canvasBounds;
@property (nonatomic, assign) UIEdgeInsets safeInsets;
@property (nonatomic, assign) NSInteger storedSide;
@property (nonatomic, assign) BOOL hasStoredSide;
@property (nonatomic, assign) CGFloat storedVertical;
@property (nonatomic, assign) NSUInteger idleGeneration;
@property (nonatomic, assign) BOOL menuExpanded;

@end

@implementation FHDotView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.baseScale = 1.0;
        self.visualRadius = FHDotVisualSize / 2.0;
        [self loadStoredPosition];
        [self buildBody];
        [self installGestures];
        [self applyStyleAnimated:NO];
        [self updateAccessibilityHint];
        [self scheduleIdleFade];
    }
    return self;
}

#pragma mark Appearance

- (void)buildBody {
    _body = [[UIView alloc] initWithFrame:CGRectMake(0, 0, FHDotVisualSize, FHDotVisualSize)];
    _body.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.55];
    _body.userInteractionEnabled = NO;
    _body.layer.cornerRadius = FHDotVisualSize / 2.0;
    _body.layer.borderWidth = 1.5;
    _body.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    _body.layer.shadowColor = UIColor.blackColor.CGColor;
    _body.layer.shadowOpacity = 0.35;
    _body.layer.shadowRadius = 6.0;
    _body.layer.shadowOffset = CGSizeMake(0, 2.0);
    [self addSubview:_body];

    // The reference look is a dark translucent disc with one thin white ring.
    _ring = [[UIView alloc] initWithFrame:CGRectMake(15, 15, 24, 24)];
    _ring.backgroundColor = UIColor.clearColor;
    _ring.userInteractionEnabled = NO;
    _ring.layer.cornerRadius = 12.0;
    _ring.layer.borderWidth = 2.0;
    _ring.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.9].CGColor;
    [_body addSubview:_ring];
}

- (void)applyStyleAnimated:(BOOL)animated {
    _baseScale = self.isCompact ? FHDotCompactScale : 1.0;
    self.visualRadius = (FHDotVisualSize / 2.0) * _baseScale;

    _ring.alpha = self.isCompact ? 0.65 : 1.0;
    _body.layer.borderColor = [UIColor colorWithWhite:1.0
                                                alpha:self.isCompact ? 0.28 : 0.35].CGColor;
    _body.layer.shadowOpacity = self.isCompact ? 0.20 : 0.35;

    CGFloat alpha = self.isCompact ? FHDotCompactIdleAlpha : FHDotIdleAlpha;
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.25
                              delay:0
                            options:(UIViewAnimationOptionBeginFromCurrentState |
                                     UIViewAnimationOptionAllowUserInteraction)
                         animations:^{
                             self.alpha = alpha;
                         }
                         completion:nil];
    } else {
        self.alpha = alpha;
    }

    [self updateBodyTransformAnimated:animated];
}

- (void)updateBodyTransformAnimated:(BOOL)animated {
    CGFloat pressScale = 1.0;
    if (_pressed && !UIAccessibilityIsReduceMotionEnabled()) {
        pressScale = 0.90;
    }
    CGFloat scale = _baseScale * pressScale;
    CGAffineTransform transform = CGAffineTransformMakeScale(scale, scale);

    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        _body.transform = transform;
        return;
    }
    if (_pressed) {
        [UIView animateWithDuration:0.12
                              delay:0
                            options:(UIViewAnimationOptionBeginFromCurrentState |
                                     UIViewAnimationOptionAllowUserInteraction)
                         animations:^{
                             self.body.transform = transform;
                         }
                         completion:nil];
    } else {
        [UIView animateWithDuration:0.34
                              delay:0
             usingSpringWithDamping:0.66
              initialSpringVelocity:0.2
                            options:(UIViewAnimationOptionBeginFromCurrentState |
                                     UIViewAnimationOptionAllowUserInteraction)
                         animations:^{
                             self.body.transform = transform;
                         }
                         completion:nil];
    }
}

- (void)setPressed:(BOOL)pressed {
    if (_pressed == pressed) {
        return;
    }
    _pressed = pressed;
    [self updateBodyTransformAnimated:YES];
}

- (void)setCompact:(BOOL)compact {
    if (_compact == compact) {
        return;
    }
    _compact = compact;
    [self applyStyleAnimated:YES];
    [self updateAccessibilityHint];
    [self relayoutAnimated:YES];
    [self noteInteraction];
}

- (void)updateAccessibilityHint {
    self.accessibilityHint = self.isCompact
        ? @"长按打开 FloatHome 设置（插件已停用）"
        : @"长按打开 FloatHome 设置";
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _body.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    _body.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_body.bounds
                                                        cornerRadius:FHDotVisualSize / 2.0].CGPath;
}

#pragma mark Gestures

- (void)installGestures {
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    _pan.maximumNumberOfTouches = 1;
    [self addGestureRecognizer:_pan];

    _longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                               action:@selector(handleLongPress:)];
    _longPress.minimumPressDuration = 0.55;
    _longPress.allowableMovement = 12.0;
    _longPress.cancelsTouchesInView = YES;
    [self addGestureRecognizer:_longPress];

    _doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
    _doubleTap.numberOfTapsRequired = 2;
    [self addGestureRecognizer:_doubleTap];

    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    _tap.numberOfTapsRequired = 1;
    [_tap requireGestureRecognizerToFail:_doubleTap];
    [_tap requireGestureRecognizerToFail:_longPress];
    [self addGestureRecognizer:_tap];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGFloat radius = self.isCompact ? 24.0 : 32.0;
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat dx = point.x - center.x;
    CGFloat dy = point.y - center.y;
    return (dx * dx + dy * dy) <= radius * radius;
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) {
        return;
    }
    if (_dragging || _longPressFired) {
        return;
    }
    [self noteInteraction];
    [self feedbackWithStyle:UIImpactFeedbackStyleLight];
    if (self.onTap) {
        self.onTap();
    }
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) {
        return;
    }
    if (_dragging || _longPressFired) {
        return;
    }
    [self noteInteraction];
    [self feedbackWithStyle:UIImpactFeedbackStyleRigid];
    if (self.onDoubleTap) {
        self.onDoubleTap();
    }
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _longPressFired = YES;
        [self noteInteraction];
        [self setPressed:YES];
        [self feedbackWithStyle:UIImpactFeedbackStyleRigid];
        if (self.onLongPress) {
            self.onLongPress();
        }
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled ||
               gesture.state == UIGestureRecognizerStateFailed) {
        _longPressFired = NO;
        [self setPressed:NO];
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    if (_longPressFired) {
        return;
    }
    CGPoint translation = [gesture translationInView:self.superview];

    switch (gesture.state) {
        case UIGestureRecognizerStateBegan: {
            _dragging = YES;
            _dragOrigin = self.center;
            [self noteInteraction];
            [self setPressed:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            CGFloat radius = self.visualRadius;
            CGFloat minX = _safeInsets.left + radius;
            CGFloat maxX = CGRectGetWidth(_canvasBounds) - _safeInsets.right - radius;
            CGFloat minY = _safeInsets.top + radius;
            CGFloat maxY = CGRectGetHeight(_canvasBounds) - _safeInsets.bottom - radius;
            if (maxX < minX) {
                maxX = minX;
            }
            if (maxY < minY) {
                maxY = minY;
            }
            CGPoint center = CGPointMake(_dragOrigin.x + translation.x,
                                         _dragOrigin.y + translation.y);
            self.center = CGPointMake(FHClamp(center.x, minX, maxX),
                                      FHClamp(center.y, minY, maxY));
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            _dragging = NO;
            [self setPressed:NO];
            [self snapToNearestEdgeAnimated:YES];
            [self scheduleIdleFade];
            break;
        }
        default:
            break;
    }
}

- (void)feedbackWithStyle:(UIImpactFeedbackStyle)style {
    UIImpactFeedbackGenerator *generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:style];
    [generator prepare];
    [generator impactOccurred];
}

- (BOOL)accessibilityActivate {
    if (self.onTap) {
        self.onTap();
    }
    return YES;
}

#pragma mark Position

- (void)loadStoredPosition {
    NSUserDefaults *defaults = FHPrimaryDefaults();
    id side = [defaults objectForKey:FHDotSideDefaultsKey];
    id vertical = [defaults objectForKey:FHDotVerticalDefaultsKey];
    _hasStoredSide = side != nil;
    _storedSide = _hasStoredSide ? [side integerValue] : 1;
    _storedSide = _storedSide == 0 ? 0 : 1;
    _storedVertical = vertical ? [vertical doubleValue] : 0.62;
    if (!isfinite(_storedVertical) || _storedVertical < 0.05 || _storedVertical > 0.95) {
        _storedVertical = 0.62;
    }
}

- (void)saveStoredPosition {
    NSUserDefaults *defaults = FHPrimaryDefaults();
    [defaults setInteger:_storedSide forKey:FHDotSideDefaultsKey];
    [defaults setDouble:_storedVertical forKey:FHDotVerticalDefaultsKey];
}

- (void)layoutInCanvas:(CGRect)canvasBounds
            safeInsets:(UIEdgeInsets)safeInsets
              animated:(BOOL)animated {
    if (CGRectGetWidth(canvasBounds) < 1.0 || CGRectGetHeight(canvasBounds) < 1.0) {
        return;
    }
    _canvasBounds = canvasBounds;
    _safeInsets = safeInsets;
    [self relayoutAnimated:animated];
}

- (void)relayoutAnimated:(BOOL)animated {
    if (CGRectGetWidth(_canvasBounds) < 1.0 || CGRectGetHeight(_canvasBounds) < 1.0) {
        return;
    }
    if (!_hasStoredSide) {
        _storedSide = 1;
    }
    CGFloat radius = self.visualRadius;
    CGFloat minX = _safeInsets.left + FHDotEdgePadding + radius;
    CGFloat maxX = CGRectGetWidth(_canvasBounds) - _safeInsets.right - FHDotEdgePadding - radius;
    CGFloat minY = _safeInsets.top + FHDotEdgePadding + radius;
    CGFloat maxY = CGRectGetHeight(_canvasBounds) - _safeInsets.bottom - FHDotEdgePadding - radius;
    if (maxX < minX) {
        maxX = minX;
    }
    if (maxY < minY) {
        maxY = minY;
    }
    CGFloat x = _storedSide == 0 ? minX : maxX;
    CGFloat vertical = FHClamp(_storedVertical, 0.0, 1.0);
    CGFloat y = minY + (maxY - minY) * vertical;
    CGPoint target = CGPointMake(x, y);
    if (CGPointEqualToPoint(self.center, target)) {
        return;
    }
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        self.center = target;
        return;
    }
    [UIView animateWithDuration:0.34
                          delay:0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.2
                        options:(UIViewAnimationOptionBeginFromCurrentState |
                                 UIViewAnimationOptionAllowUserInteraction)
                     animations:^{
                         self.center = target;
                     }
                     completion:nil];
}

- (void)snapToNearestEdgeAnimated:(BOOL)animated {
    if (CGRectGetWidth(_canvasBounds) < 1.0) {
        return;
    }
    CGFloat midX = CGRectGetMidX(_canvasBounds);
    _storedSide = self.center.x < midX ? 0 : 1;
    CGFloat radius = self.visualRadius;
    CGFloat minX = _safeInsets.left + FHDotEdgePadding + radius;
    CGFloat maxX = CGRectGetWidth(_canvasBounds) - _safeInsets.right - FHDotEdgePadding - radius;
    if (maxX < minX) {
        maxX = minX;
    }
    CGFloat minY = _safeInsets.top + FHDotEdgePadding + radius;
    CGFloat maxY = CGRectGetHeight(_canvasBounds) - _safeInsets.bottom - FHDotEdgePadding - radius;
    if (maxY < minY) {
        maxY = minY;
    }
    CGFloat usableHeight = maxY - minY;
    _storedVertical = usableHeight > 0.5
        ? FHClamp((self.center.y - minY) / usableHeight, 0.0, 1.0)
        : 0.5;
    CGPoint target = CGPointMake(_storedSide == 0 ? minX : maxX,
                                 minY + usableHeight * _storedVertical);
    [self saveStoredPosition];

    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        self.center = target;
        return;
    }
    [UIView animateWithDuration:0.32
                          delay:0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.4
                        options:(UIViewAnimationOptionBeginFromCurrentState |
                                 UIViewAnimationOptionAllowUserInteraction)
                     animations:^{
                         self.center = target;
                     }
                     completion:nil];
}

#pragma mark Idle fade

- (void)noteInteraction {
    _idleGeneration++;
    CGFloat base = self.isCompact ? FHDotCompactIdleAlpha : FHDotIdleAlpha;
    [self setViewAlpha:base animated:YES];
    [self scheduleIdleFade];
}

- (void)scheduleIdleFade {
    _idleGeneration++;
    NSUInteger generation = _idleGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(FHDotIdleDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (strongSelf->_dragging || strongSelf->_pressed) {
            return;
        }
        if (generation != strongSelf->_idleGeneration) {
            return;
        }
        CGFloat alpha = strongSelf.isCompact ? FHDotCompactIdleAlpha : FHDotIdleAlpha;
        [strongSelf setViewAlpha:alpha animated:YES];
    });
}

- (void)setViewAlpha:(CGFloat)alpha animated:(BOOL)animated {
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        self.alpha = alpha;
        return;
    }
    [UIView animateWithDuration:0.35
                          delay:0
                        options:(UIViewAnimationOptionBeginFromCurrentState |
                                 UIViewAnimationOptionAllowUserInteraction)
                     animations:^{
                         self.alpha = alpha;
                     }
                     completion:nil];
}

#pragma mark Feedback

- (void)flashUnavailable {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }
    [UIView animateKeyframesWithDuration:0.30
                                   delay:0
                                 options:0
                              animations:^{
        [UIView addKeyframeWithRelativeStartTime:0.00 relativeDuration:0.25 animations:^{
            self.transform = CGAffineTransformMakeTranslation(3, 0);
        }];
        [UIView addKeyframeWithRelativeStartTime:0.25 relativeDuration:0.25 animations:^{
            self.transform = CGAffineTransformMakeTranslation(-3, 0);
        }];
        [UIView addKeyframeWithRelativeStartTime:0.50 relativeDuration:0.25 animations:^{
            self.transform = CGAffineTransformMakeTranslation(2, 0);
        }];
        [UIView addKeyframeWithRelativeStartTime:0.75 relativeDuration:0.25 animations:^{
            self.transform = CGAffineTransformIdentity;
        }];
    } completion:nil];
}

#pragma mark App switcher geometry

- (CGRect)bodyFrameInView:(UIView *)view {
    if (!view || !_body) {
        return CGRectZero;
    }
    return [_body convertRect:_body.bounds toView:view];
}

- (BOOL)isOnLeftEdge {
    UIView *canvas = self.superview;
    if (!canvas) {
        return YES;
    }
    return self.center.x < CGRectGetMidX(canvas.bounds);
}

- (void)setMenuExpanded:(BOOL)expanded {
    if (_menuExpanded == expanded) {
        return;
    }
    _menuExpanded = expanded;
    self.userInteractionEnabled = !expanded;
    CGFloat alpha = expanded ? 0.0 : 1.0;
    [UIView animateWithDuration:expanded ? 0.16 : 0.18
                     animations:^{
                         self.body.alpha = alpha;
                     }];
}

@end

#pragma mark - Overlay controller

@interface FHDotController (Private)
- (void)layoutDotAnimated:(BOOL)animated;
- (void)notifyTap;
- (void)notifyDoubleTap;
- (void)notifyLongPress;
@end

@interface FHDotRootController : UIViewController
@property (nonatomic, weak) FHDotController *owner;
@end

@implementation FHDotRootController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self.owner layoutDotAnimated:NO];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    __weak typeof(self) weakSelf = self;
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [weakSelf.owner layoutDotAnimated:NO];
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [weakSelf.owner layoutDotAnimated:NO];
    }];
}

@end

@interface FHDotController ()
@property (nonatomic, strong) FHOverlayWindow *window;
@property (nonatomic, strong) FHDotView *dotView;
@property (nonatomic, assign) BOOL attaching;
@end

@implementation FHDotController

- (BOOL)attached {
    return self.window != nil && self.dotView != nil;
}

- (BOOL)sceneAlive {
    return self.window != nil && FHWindowSceneIsConnected(self.window.windowScene);
}

- (UIWindowScene *)currentScene {
    return self.window.windowScene ?: FHActiveWindowScene();
}

- (BOOL)attach {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self attach];
        });
        return NO;
    }
    if (_attaching) {
        return self.attached;
    }
    UIWindowScene *scene = FHActiveWindowScene();
    if (!scene) {
        if (self.window && FHWindowSceneIsConnected(self.window.windowScene)) {
            self.window.hidden = NO;
            [self layoutDotAnimated:NO];
            return self.attached;
        }
        return NO;
    }
    if (self.window && self.window.windowScene == scene) {
        self.window.hidden = NO;
        [self layoutDotAnimated:NO];
        return self.attached;
    }
    // Keep the dot on the scene it was created for as long as that scene is
    // alive. Native iPad task windows are separate scenes and must not pull
    // the dot into a window where it cannot act.
    if (self.window && FHWindowSceneIsConnected(self.window.windowScene)) {
        self.window.hidden = NO;
        [self layoutDotAnimated:NO];
        return self.attached;
    }

    _attaching = YES;
    [self detach];

    FHDotRootController *root = [[FHDotRootController alloc] init];
    root.owner = self;

    FHOverlayWindow *window = [[FHOverlayWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.backgroundColor = UIColor.clearColor;
    window.opaque = NO;
    window.windowLevel = UIWindowLevelNormal + 50.0;
    window.rootViewController = root;
    window.hidden = NO;
    self.window = window;

    FHDotView *dot = [[FHDotView alloc] initWithFrame:CGRectMake(0, 0,
                                                                 FHDotHitSize,
                                                                 FHDotHitSize)];
    __weak typeof(self) weakSelf = self;
    dot.onTap = ^{
        [weakSelf notifyTap];
    };
    dot.onDoubleTap = ^{
        [weakSelf notifyDoubleTap];
    };
    dot.onLongPress = ^{
        [weakSelf notifyLongPress];
    };
    [root.view addSubview:dot];
    self.dotView = dot;

    [root.view setNeedsLayout];
    [root.view layoutIfNeeded];
    [self layoutDotAnimated:NO];
    _attaching = NO;
    return YES;
}

- (void)detach {
    self.dotView = nil;
    self.window.hidden = YES;
    self.window.rootViewController = nil;
    self.window = nil;
}

- (void)refreshLayout {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshLayout];
        });
        return;
    }
    if (!self.attached) {
        [self attach];
        return;
    }
    if (self.window.isHidden) {
        return;
    }
    [self layoutDotAnimated:NO];
}

- (void)setDotHidden:(BOOL)hidden {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setDotHidden:hidden];
        });
        return;
    }
    if (!self.window) {
        return;
    }
    self.window.hidden = hidden;
    if (!hidden) {
        [self layoutDotAnimated:NO];
    }
}

- (UIView *)overlayHostView {
    return self.window.rootViewController.view;
}

- (void)layoutDotAnimated:(BOOL)animated {
    if (!self.window || !self.dotView) {
        return;
    }
    UIWindowScene *scene = self.window.windowScene;
    if (scene) {
        CGRect sceneBounds = scene.coordinateSpace.bounds;
        if (sceneBounds.size.width > 1.0 && sceneBounds.size.height > 1.0 &&
            !CGRectEqualToRect(self.window.frame, sceneBounds)) {
            self.window.frame = sceneBounds;
        }
    }
    UIEdgeInsets insets = UIEdgeInsetsZero;
    UIWindow *keyWindow = scene.keyWindow;
    if (keyWindow) {
        insets = keyWindow.safeAreaInsets;
    }
    if (UIEdgeInsetsEqualToEdgeInsets(insets, UIEdgeInsetsZero)) {
        insets = self.window.safeAreaInsets;
    }
    [self.dotView layoutInCanvas:self.window.bounds
                      safeInsets:insets
                        animated:animated];
}

- (void)notifyTap {
    if (self.onTap) {
        self.onTap();
    }
}

- (void)notifyDoubleTap {
    if (self.onDoubleTap) {
        self.onDoubleTap();
    }
}

- (void)notifyLongPress {
    if (self.onLongPress) {
        self.onLongPress();
    }
}

@end

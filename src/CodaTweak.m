//
//  CodaTweak.m
//  Safari-style bottom bar dylib for official Coda 0.1.6-beta1 (build 15).
//
//  Pure Objective-C + C. No Swift. No hook of SwiftUI structs.
//  Strategy (see ../ANALYSIS.md):
//   - Hide the native UITabBarController tab bar (iOS 26 public API).
//   - Hide the mini-player bottom accessory by moving it off-screen
//     (transform, not hidden=YES, so the accessibility fallback can still
//     reach it); if it cannot be located, cover it with a frosted mask.
//   - Overlay our own UIKit frosted-glass capsule on the app window.
//   - Playback control: call PlayerService Swift methods by hard-coded
//     Mach-O address (build 15 ONLY, version-gated), main thread only.
//     Fallback: accessibilityActivate() on the mini-player buttons.
//   - Three styles from UserDefaults key "settings.bottomBarStyle":
//     original / scrollCollapse / safari (default safari).
//     v1 implements safari + original; scrollCollapse behaves like
//     original for now (second batch).
//
//  SAFETY: this dylib must ONLY activate inside official Coda build 15.
//  The constructor checks CFBundleIdentifier == wow.caicai.coda AND
//  CFBundleVersion == "15" before doing anything. On any other app or
//  build it stays inert.
//

#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <mach-o/dyld.h>
#import <objc/message.h>

// NOTE: setTabBarHidden:animated: / isTabBarHidden are iOS 26 APIs, so they
// must NOT be referenced at compile time (this dylib is built against an
// older SDK on purpose). They are invoked at runtime via objc_msgSend
// after a respondsToSelector: check. On iOS < 26 the selectors do not
// exist and the calls are skipped.

#pragma mark - Constants

static NSString * const kCodaBundleID = @"wow.caicai.coda";
static NSString * const kCodaBundleVersion = @"15"; // CFBundleVersion (build number)
static NSString * const kStyleDefaultsKey = @"settings.bottomBarStyle";
static NSString * const kStyleOriginal = @"original";
static NSString * const kStyleScrollCollapse = @"scrollCollapse";
static NSString * const kStyleSafari = @"safari";

// VM addresses in the official Coda 0.1.6-beta1 (build 15) binary,
// image base 0x100000000. Verified from the Mach-O symtab (see ANALYSIS.md).
// ONLY valid for build 15 — hence the version gate above.
//
// IMPORTANT (correction to ANALYSIS.md §2.3): the symbol
//   _$s8CodaCore13PlayerServiceC6shared_Wz  (0x100e1e558)
// is the swift_once TOKEN in __DATA — it is DATA, not a function, and must
// NEVER be called. The singleton instance pointer lives in the global
// storage  _$s8CodaCore13PlayerServiceC6sharedACvpZ  (0x100ea6850, __DATA).
// We READ the pointer from there (nil if not initialised yet). The app
// initialises PlayerService at launch, so by the time we run it is set.
static const uintptr_t kPlayerServiceStorageVMAddr = 0x100ea6850ULL; // ACvpZ
static const uintptr_t kPlayerTogglePlayPauseVMAddr = 0x1004b156cULL;
static const uintptr_t kPlayerPreviousVMAddr       = 0x1004b1fa0ULL;
static const uintptr_t kPlayerAdvanceNextVMAddr    = 0x1004c271cULL; // advanceToNext(userInitiated:)

static const CGFloat kCapsuleHeight = 52.0;
static const CGFloat kCapsuleSideMargin = 12.0;
static const CGFloat kCapsuleBottomMargin = 6.0;

#pragma mark - PlayerService bridge (direct-address Swift calls)

typedef void (*CodaPlayerVoidFn)(id);
typedef void (*CodaPlayerBoolFn)(id, BOOL);

static uintptr_t CodaImageSlide(void) {
    return (uintptr_t)_dyld_get_image_vmaddr_slide(0);
}

/// Read the PlayerService.shared instance from its global storage.
/// Returns nil if the singleton has not been initialised yet.
static id CodaPlayerServiceInstance(void) {
    uintptr_t addr = kPlayerServiceStorageVMAddr + CodaImageSlide();
    // Read the stored pointer as a plain void* and bridge it to id:
    // casting an integer straight to `id *` is disallowed under ARC
    // (it would imply a __strong reference the compiler cannot manage).
    void *raw = *(void **)addr;
    if (!raw) return nil;
    return (__bridge id)raw;
}

static void CodaPlayerCallVoid(uintptr_t vmaddr, id svc) {
    if (!svc) return;
    CodaPlayerVoidFn fn = (CodaPlayerVoidFn)(vmaddr + CodaImageSlide());
    if (!fn) return;
    fn(svc);
}

static void CodaPlayerCallBool(uintptr_t vmaddr, id svc, BOOL arg) {
    if (!svc) return;
    CodaPlayerBoolFn fn = (CodaPlayerBoolFn)(vmaddr + CodaImageSlide());
    if (!fn) return;
    fn(svc, arg);
}

#pragma mark - iOS 26 tab-bar hiding (runtime, no compile-time reference)

typedef void (*SetTabBarHiddenFn)(id, SEL, BOOL, BOOL);
typedef BOOL (*IsTabBarHiddenFn)(id, SEL);

/// Hide or show the native tab bar via the iOS 26 API, if present.
/// No-op on iOS < 26 (selector absent).
static void CodaSetTabBarHidden(UITabBarController *tabs, BOOL hidden) {
    SEL sel = NSSelectorFromString(@"setTabBarHidden:animated:");
    if (sel && [tabs respondsToSelector:sel]) {
        ((SetTabBarHiddenFn)objc_msgSend)(tabs, sel, hidden, NO);
    }
}

static BOOL CodaIsTabBarHidden(UITabBarController *tabs) {
    SEL sel = NSSelectorFromString(@"isTabBarHidden");
    if (sel && [tabs respondsToSelector:sel]) {
        return ((IsTabBarHiddenFn)objc_msgSend)(tabs, sel);
    }
    return NO;
}

#pragma mark - CodaTweakManager

@interface CodaTweakManager : NSObject

@property (nonatomic, assign) BOOL enabled; // version gate passed
@property (nonatomic, weak) UITabBarController *tabBarController;
@property (nonatomic, strong) UIView *capsule;            // Safari capsule (UIVisualEffectView)
@property (nonatomic, strong) UIVisualEffectView *maskView; // frosted fallback mask
@property (nonatomic, weak) UIView *accessoryView;        // located mini-player accessory (if found)
@property (nonatomic, copy) NSString *currentStyle;
@property (nonatomic, strong) NSTimer *nowPlayingTimer;

@property (nonatomic, weak) UILabel *capsuleTitleLabel;
@property (nonatomic, weak) UIImageView *capsuleCoverView;
@property (nonatomic, weak) UIButton *capsulePlayPauseButton;
@property (nonatomic, weak) UIButton *capsuleHomeButton;
@property (nonatomic, weak) UIButton *capsuleLibraryButton;

+ (instancetype)sharedManager;
- (void)installIfNeeded;
- (void)applyCurrentStyle;

@end

@implementation CodaTweakManager

+ (instancetype)sharedManager {
    static CodaTweakManager *manager = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[CodaTweakManager alloc] init];
        manager.currentStyle = kStyleSafari;
    });
    return manager;
}

#pragma mark - Version gate

- (BOOL)checkTargetApp {
    NSBundle *main = [NSBundle mainBundle];
    NSString *bundleID = [main bundleIdentifier];
    NSString *version = [main objectForInfoDictionaryKey:@"CFBundleVersion"];
    if (![bundleID isEqualToString:kCodaBundleID]) return NO;
    if (![version isEqualToString:kCodaBundleVersion]) return NO;
    return YES;
}

#pragma mark - Finding the tab bar controller

/// Recursive traversal copied from the fork's
/// NativeTabBarVisibility.tabBarController(in:).
+ (UITabBarController *)tabBarControllerIn:(UIViewController *)controller {
    if (!controller) return nil;
    if ([controller isKindOfClass:[UITabBarController class]]) {
        return (UITabBarController *)controller;
    }
    for (UIViewController *child in controller.childViewControllers) {
        UITabBarController *tabs = [self tabBarControllerIn:child];
        if (tabs) return tabs;
    }
    return nil;
}

- (UIWindow *)keyWindow {
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        if (window.isKeyWindow) return window;
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

- (UIWindow *)hostWindow {
    UIWindow *w = self.tabBarController.view.window;
    if (w) return w;
    return [self keyWindow];
}

#pragma mark - Install

- (void)installIfNeeded {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self installIfNeeded]; });
        return;
    }
    if (!self.enabled) return;

    // (Re-)find the tab bar controller; it may appear after launch.
    UITabBarController *tabs = nil;
    UIWindow *key = [self keyWindow];
    if (key.rootViewController) {
        tabs = [[self class] tabBarControllerIn:key.rootViewController];
    }
    if (!tabs) return; // not ready yet; a later activation will retry
    self.tabBarController = tabs;

    [self applyCurrentStyle];
}

- (NSString *)readStyle {
    NSString *style = [[NSUserDefaults standardUserDefaults] stringForKey:kStyleDefaultsKey];
    if ([style isEqualToString:kStyleOriginal] ||
        [style isEqualToString:kStyleScrollCollapse] ||
        [style isEqualToString:kStyleSafari]) {
        return style;
    }
    return kStyleSafari; // default
}

- (void)applyCurrentStyle {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self applyCurrentStyle]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;

    NSString *style = [self readStyle];
    self.currentStyle = style;

    if ([style isEqualToString:kStyleSafari]) {
        [self applySafariStyle];
    } else {
        // original + scrollCollapse (v1): restore the stock bottom bar.
        // scrollCollapse is implemented in a second batch; until then it
        // behaves like original (do nothing) rather than crashing.
        [self restoreStockBar];
    }
}

#pragma mark - Stock bar restore (original / scrollCollapse v1)

- (void)restoreStockBar {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;

    // Show the native tab bar again (no-op where the API is absent).
    CodaSetTabBarHidden(tabs, NO);
    // Move the accessory back on-screen.
    if (self.accessoryView) {
        self.accessoryView.transform = CGAffineTransformIdentity;
        self.accessoryView = nil;
    }
    // Remove our overlays.
    [self.maskView removeFromSuperview];
    self.maskView = nil;
    [self.capsule removeFromSuperview];
    self.capsule = nil;
    [self stopNowPlayingTimer];
}

#pragma mark - Safari style

- (void)applySafariStyle {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;

    // 1. Hide the native tab bar (iOS 26 public API, runtime lookup).
    if (!CodaIsTabBarHidden(tabs)) CodaSetTabBarHidden(tabs, YES);

    // 2. Hide the mini-player bottom accessory.
    [self hideAccessory];

    // 3. Show our capsule.
    [self showCapsule];

    // 4. Keep its Now Playing display fresh.
    [self startNowPlayingTimer];
    [self refreshNowPlaying];
}

/// Locate the mini-player bottom accessory inside tabBarController.view
/// and move it off-screen with a transform (never hidden=YES, so the
/// accessibility fallback can still reach it). Falls back to a frosted
/// mask if the view cannot be located.
- (void)hideAccessory {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;
    UIView *container = tabs.view;
    if (!container) return;

    UIView *found = [self locateAccessoryInView:container];
    if (found) {
        self.accessoryView = found;
        // Move far below the screen; layout keeps the frame, the transform
        // only affects presentation, so it survives re-layout.
        found.transform = CGAffineTransformMakeTranslation(0, 2000);
        // Remove any stale mask.
        [self.maskView removeFromSuperview];
        self.maskView = nil;
    } else {
        // Fallback: frosted mask over the bottom chrome area.
        [self showMask];
    }
}

/// Multi-strategy locate: prefer a SwiftUI hosting view at the bottom,
/// else any bottom-anchored view of mini-player height that is neither
/// the tab bar nor the full-size content view.
- (UIView *)locateAccessoryInView:(UIView *)container {
    CGFloat containerHeight = container.bounds.size.height;
    if (containerHeight <= 0) return nil;

    // Direct subviews first.
    for (UIView *view in container.subviews) {
        if (view.hidden) continue;
        if (view == container) continue;
        if ([view isKindOfClass:[UITabBar class]]) continue;
        // Skip the full-size content container.
        if (fabs(view.bounds.size.width - container.bounds.size.width) < 1.0 &&
            fabs(view.bounds.size.height - container.bounds.size.height) < 1.0) continue;
        if ([self viewLooksLikeAccessory:view inContainer:container]) return view;
    }
    // One level deeper (the accessory may sit inside a wrapper).
    for (UIView *view in container.subviews) {
        if ([view isKindOfClass:[UITabBar class]]) continue;
        for (UIView *sub in view.subviews) {
            if (sub.hidden) continue;
            if ([self viewLooksLikeAccessory:sub inContainer:container]) return sub;
        }
    }
    return nil;
}

- (BOOL)viewLooksLikeAccessory:(UIView *)view inContainer:(UIView *)container {
    CGRect frame = view.frame;
    CGFloat containerHeight = container.bounds.size.height;
    // Bottom-anchored: its bottom edge is near the container bottom
    // (within the tab bar + accessory zone, ~130pt).
    CGFloat bottomGap = containerHeight - CGRectGetMaxY(frame);
    if (bottomGap < -1.0 || bottomGap > 130.0) return NO;
    // Mini-player height is roughly 40–70pt.
    if (frame.size.height < 40.0 || frame.size.height > 70.0) return NO;
    if (frame.size.width < container.bounds.size.width * 0.5) return NO;
    // Prefer SwiftUI hosting views, but accept any view matching geometry.
    NSString *cls = NSStringFromClass([view class]);
    if ([cls containsString:@"Hosting"]) return YES;
    return YES;
}

- (void)showMask {
    UIWindow *window = [self hostWindow];
    if (!window) return;
    if (!self.maskView) {
        UIVisualEffectView *mask =
            [[UIVisualEffectView alloc] initWithEffect:
                [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        mask.translatesAutoresizingMaskIntoConstraints = NO;
        self.maskView = mask;
    }
    UIVisualEffectView *mask = self.maskView;
    if (mask.superview != window) {
        [window addSubview:mask];
        [NSLayoutConstraint activateConstraints:@[
            [mask.leadingAnchor constraintEqualToAnchor:window.leadingAnchor],
            [mask.trailingAnchor constraintEqualToAnchor:window.trailingAnchor],
            [mask.bottomAnchor constraintEqualToAnchor:window.bottomAnchor],
            [mask.heightAnchor constraintEqualToConstant:120.0],
        ]];
    }
    // Keep the mask below the capsule.
    if (self.capsule) [window bringSubviewToFront:self.capsule];
}

#pragma mark - Capsule

- (void)showCapsule {
    UIWindow *window = [self hostWindow];
    if (!window) return;
    if (!self.capsule) {
        self.capsule = [self buildCapsule];
    }
    UIView *capsule = self.capsule;
    if (capsule.superview != window) {
        [window addSubview:capsule];
        [NSLayoutConstraint activateConstraints:@[
            [capsule.leadingAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.leadingAnchor
                                                 constant:kCapsuleSideMargin],
            [capsule.trailingAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.trailingAnchor
                                                  constant:-kCapsuleSideMargin],
            [capsule.bottomAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.bottomAnchor
                                                constant:-kCapsuleBottomMargin],
            [capsule.heightAnchor constraintEqualToConstant:kCapsuleHeight],
        ]];
    }
    [self refreshTabButtons];
    [self refreshCapsuleVisibility];
}

/// Build the frosted-glass capsule: left 推荐, middle mini player
/// (cover + title + play/pause), right 音乐库.
- (UIView *)buildCapsule {
    UIVisualEffectView *capsule =
        [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    capsule.translatesAutoresizingMaskIntoConstraints = NO;
    capsule.layer.cornerRadius = kCapsuleHeight / 2.0;
    capsule.layer.masksToBounds = YES;
    capsule.layer.borderWidth = 0.5;
    capsule.layer.borderColor = [UIColor separatorColor].CGColor;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 2;
    stack.distribution = UIStackViewDistributionFill;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [capsule.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:capsule.contentView.leadingAnchor constant:4],
        [stack.trailingAnchor constraintEqualToAnchor:capsule.contentView.trailingAnchor constant:-4],
        [stack.topAnchor constraintEqualToAnchor:capsule.contentView.topAnchor constant:4],
        [stack.bottomAnchor constraintEqualToAnchor:capsule.contentView.bottomAnchor constant:-4],
    ]];

    // Left: 推荐
    UIButton *home = [self tabButtonWithSystemImage:@"house" title:@"推荐"];
    [home addTarget:self action:@selector(homeButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    self.capsuleHomeButton = home;
    [stack addArrangedSubview:home];

    // Middle: mini player (cover + title + play/pause).
    UIView *mini = [self buildMiniPlayer];
    [stack addArrangedSubview:mini];

    // Right: 音乐库
    UIButton *library = [self tabButtonWithSystemImage:@"square.stack" title:@"音乐库"];
    [library addTarget:self action:@selector(libraryButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    self.capsuleLibraryButton = library;
    [stack addArrangedSubview:library];

    return capsule;
}

- (UIButton *)tabButtonWithSystemImage:(NSString *)imageName title:(NSString *)title {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.image = [UIImage systemImageNamed:imageName];
    config.attributedTitle = [[NSAttributedString alloc]
        initWithString:title
        attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:10 weight:UIFontWeightMedium] }];
    // UIButtonConfiguration.imagePlacement is NSDirectionalRectEdge.
    config.imagePlacement = NSDirectionalRectEdgeTop;
    config.imagePadding = 2;
    config.contentInsets = NSDirectionalEdgeInsetsMake(2, 8, 2, 8);
    button.configuration = config;
    button.tintColor = [UIColor secondaryLabelColor];
    return button;
}

- (UIView *)buildMiniPlayer {
    UIView *mini = [[UIView alloc] init];
    mini.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 6;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [mini addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:mini.leadingAnchor constant:4],
        [row.trailingAnchor constraintEqualToAnchor:mini.trailingAnchor constant:-4],
        [row.topAnchor constraintEqualToAnchor:mini.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:mini.bottomAnchor],
    ]];

    UIImageView *cover = [[UIImageView alloc] init];
    cover.translatesAutoresizingMaskIntoConstraints = NO;
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;
    cover.layer.cornerRadius = 6;
    cover.backgroundColor = [UIColor tertiarySystemFillColor];
    [NSLayoutConstraint activateConstraints:@[
        [cover.widthAnchor constraintEqualToConstant:30],
        [cover.heightAnchor constraintEqualToConstant:30],
    ]];
    self.capsuleCoverView = cover;
    [row addArrangedSubview:cover];

    UILabel *title = [[UILabel alloc] init];
    title.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    title.textColor = [UIColor labelColor];
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    title.numberOfLines = 1;
    title.text = @"未在播放";
    [title setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [title setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    self.capsuleTitleLabel = title;
    [row addArrangedSubview:title];

    UIButton *playPause = [UIButton buttonWithType:UIButtonTypeSystem];
    [playPause setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    playPause.tintColor = [UIColor labelColor];
    [playPause addTarget:self action:@selector(playPauseTapped:) forControlEvents:UIControlEventTouchUpInside];
    [playPause setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    self.capsulePlayPauseButton = playPause;
    [row addArrangedSubview:playPause];

    // Gestures on the middle mini player.
    UISwipeGestureRecognizer *swipeUp =
        [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeUp:)];
    swipeUp.direction = UISwipeGestureRecognizerDirectionUp;
    [mini addGestureRecognizer:swipeUp];

    UISwipeGestureRecognizer *swipeLeft =
        [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeLeft:)];
    swipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
    [mini addGestureRecognizer:swipeLeft];

    UISwipeGestureRecognizer *swipeRight =
        [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeRight:)];
    swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    [mini addGestureRecognizer:swipeRight];

    return mini;
}

#pragma mark - Capsule actions

- (void)homeButtonTapped:(id)sender {
    [self selectTab:0];
}

- (void)libraryButtonTapped:(id)sender {
    [self selectTab:2];
}

- (void)selectTab:(NSInteger)index {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;
    if (tabs.selectedIndex == index) {
        // Reselect: pop to root, like the fork's popToRoot.
        UIViewController *vc = tabs.selectedViewController;
        if ([vc isKindOfClass:[UINavigationController class]]) {
            [(UINavigationController *)vc popToRootViewControllerAnimated:YES];
        }
    } else {
        tabs.selectedIndex = index;
    }
    [self refreshTabButtons];
}

- (void)handleSwipeUp:(UISwipeGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateRecognized) return;
    // Haptic first, then enter 探索 (tab index 1).
    UIImpactFeedbackGenerator *gen =
        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [gen prepare];
    [gen impactOccurred];
    UITabBarController *tabs = self.tabBarController;
    if (tabs) {
        tabs.selectedIndex = 1;
        [self refreshTabButtons];
    }
}

- (void)handleSwipeLeft:(UISwipeGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateRecognized) return;
    [self impactLight];
    [self performPlayerAction:2]; // next
}

- (void)handleSwipeRight:(UISwipeGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateRecognized) return;
    [self impactLight];
    [self performPlayerAction:1]; // previous
}

- (void)impactLight {
    UIImpactFeedbackGenerator *gen =
        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [gen prepare];
    [gen impactOccurred];
}

- (void)playPauseTapped:(id)sender {
    [self performPlayerAction:0]; // toggle play/pause
}

/// action: 0 = toggle play/pause, 1 = previous, 2 = next.
/// Main thread only (PlayerService is @MainActor).
- (void)performPlayerAction:(NSInteger)action {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self performPlayerAction:action]; });
        return;
    }
    id svc = CodaPlayerServiceInstance();
    if (svc) {
        if (action == 0) {
            CodaPlayerCallVoid(kPlayerTogglePlayPauseVMAddr, svc);
        } else if (action == 1) {
            CodaPlayerCallVoid(kPlayerPreviousVMAddr, svc);
        } else {
            CodaPlayerCallBool(kPlayerAdvanceNextVMAddr, svc, YES);
        }
    } else {
        // Fallback: activate the matching mini-player button.
        NSInteger buttonIndex = (action == 1) ? 0 : (action == 0) ? 1 : 2;
        [self activateAccessoryButtonAtIndex:buttonIndex];
    }
    // Let Now Playing info catch up, then refresh the capsule display.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [self refreshNowPlaying]; });
}

#pragma mark - Accessibility fallback

/// Best-effort fallback: find the mini-player buttons as accessibility
/// elements inside the accessory view (sorted left→right:
/// previous / play-pause / next) and activate one. Never crashes: if the
/// elements cannot be found, it simply does nothing.
- (void)activateAccessoryButtonAtIndex:(NSInteger)index {
    UIView *root = self.accessoryView ?: self.tabBarController.view;
    if (!root) return;
    NSMutableArray<id> *buttons = [NSMutableArray array];
    [self collectAccessibilityButtonsInView:root into:buttons];
    if (buttons.count == 0) return;
    // Sort by horizontal centre.
    [buttons sortUsingComparator:^NSComparisonResult(id a, id b) {
        CGRect fa = [self accessibilityFrameOf:a];
        CGRect fb = [self accessibilityFrameOf:b];
        CGFloat ca = CGRectGetMidX(fa);
        CGFloat cb = CGRectGetMidX(fb);
        if (ca < cb) return NSOrderedAscending;
        if (ca > cb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    if (index < 0 || index >= (NSInteger)buttons.count) return;
    id target = buttons[(NSUInteger)index];
    if ([target respondsToSelector:@selector(accessibilityActivate)]) {
        [target accessibilityActivate];
    }
}

- (void)collectAccessibilityButtonsInView:(UIView *)view into:(NSMutableArray *)out {
    if (!view) return;
    if (view.isAccessibilityElement &&
        (view.accessibilityTraits & UIAccessibilityTraitButton)) {
        if (![out containsObject:view]) [out addObject:view];
    }
    // SwiftUI hosting views may expose elements via accessibilityElements.
    NSArray *elements = view.accessibilityElements;
    if (elements) {
        for (id el in elements) {
            if ([el isKindOfClass:[UIView class]]) {
                [self collectAccessibilityButtonsInView:(UIView *)el into:out];
            } else if ([el respondsToSelector:@selector(accessibilityTraits)] &&
                       ([el accessibilityTraits] & UIAccessibilityTraitButton)) {
                if (![out containsObject:el]) [out addObject:el];
            }
        }
    }
    for (UIView *sub in view.subviews) {
        [self collectAccessibilityButtonsInView:sub into:out];
    }
}

- (CGRect)accessibilityFrameOf:(id)element {
    if ([element isKindOfClass:[UIView class]]) {
        UIView *view = (UIView *)element;
        UIWindow *window = view.window ?: [self keyWindow];
        if (window) return [view convertRect:view.bounds toView:window];
        return view.frame;
    }
    if ([element respondsToSelector:@selector(accessibilityFrame)]) {
        return [element accessibilityFrame];
    }
    return CGRectZero;
}

#pragma mark - Tab button highlight

- (void)refreshTabButtons {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;
    NSInteger selected = tabs.selectedIndex;
    UIColor *accent = [self accentColor];
    self.capsuleHomeButton.tintColor =
        (selected == 0) ? accent : [UIColor secondaryLabelColor];
    self.capsuleLibraryButton.tintColor =
        (selected == 2) ? accent : [UIColor secondaryLabelColor];
}

- (UIColor *)accentColor {
    UIWindow *window = [self hostWindow];
    UIColor *tint = window.tintColor;
    if (tint) return tint;
    return [UIColor systemBlueColor];
}

#pragma mark - Now Playing display

- (void)startNowPlayingTimer {
    [self stopNowPlayingTimer];
    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                      target:self
                                                    selector:@selector(refreshNowPlaying)
                                                    userInfo:nil
                                                     repeats:YES];
    self.nowPlayingTimer = timer;
}

- (void)stopNowPlayingTimer {
    [self.nowPlayingTimer invalidate];
    self.nowPlayingTimer = nil;
}

- (void)refreshNowPlaying {
    if (!self.capsule) return;
    NSDictionary *info = [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo;
    NSString *title = info[MPMediaItemPropertyTitle];
    if (title.length > 0) {
        self.capsuleTitleLabel.text = title;
    }
    MPMediaItemArtwork *artwork = info[MPMediaItemPropertyArtwork];
    if (artwork) {
        UIImage *image = [artwork imageWithSize:CGSizeMake(60, 60)];
        if (image) self.capsuleCoverView.image = image;
    }
    NSNumber *rate = info[MPNowPlayingInfoPropertyPlaybackRate];
    BOOL playing = rate && [rate doubleValue] > 0.0;
    NSString *symbol = playing ? @"pause.fill" : @"play.fill";
    [self.capsulePlayPauseButton setImage:[UIImage systemImageNamed:symbol]
                                 forState:UIControlStateNormal];
    [self refreshCapsuleVisibility];
}

/// Hide the capsule while a modal (e.g. Now Playing) is presented over
/// the tabs, so it does not float above the sheet.
- (void)refreshCapsuleVisibility {
    if (!self.capsule) return;
    BOOL modalUp = NO;
    UIWindow *window = [self hostWindow];
    if (window.rootViewController.presentedViewController) modalUp = YES;
    if (self.tabBarController.presentedViewController) modalUp = YES;
    if (self.tabBarController.selectedViewController.presentedViewController) modalUp = YES;
    self.capsule.hidden = modalUp;
    if (self.maskView) self.maskView.hidden = modalUp;
}

#pragma mark - Notifications

- (void)defaultsDidChange:(NSNotification *)note {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self defaultsDidChange:note]; });
        return;
    }
    [self applyCurrentStyle];
}

@end

#pragma mark - Constructor (entry point)

__attribute__((constructor)) static void CodaTweakInit(void) {
    @autoreleasepool {
        CodaTweakManager *manager = [CodaTweakManager sharedManager];
        // Version gate first: stay completely inert in any other app/build.
        if (![manager checkTargetApp]) return;
        manager.enabled = YES;

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        // Install (or re-install) once the app is up and the window exists.
        [center addObserver:manager
                   selector:@selector(installIfNeeded)
                       name:UIApplicationDidBecomeActiveNotification
                     object:nil];
        [center addObserver:manager
                   selector:@selector(installIfNeeded)
                       name:UIWindowDidBecomeVisibleNotification
                     object:nil];
        // Live style switching from Settings.bundle / the fork's settings.
        [center addObserver:manager
                   selector:@selector(defaultsDidChange:)
                       name:NSUserDefaultsDidChangeNotification
                     object:nil];

        // Also try shortly after load, in case the app is already active
        // when the dylib is linked in.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [manager installIfNeeded];
        });
    }
}

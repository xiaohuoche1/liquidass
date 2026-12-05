#import "LGPRootListController.h"
#import "LGPSurfaceController.h"
#import "LGPrefsSurfaceCatalog.h"
#import "LGPrefsDataSupport.h"
#import "LGPrefsUIHelpers.h"
#import "../Shared/LGSharedSupport.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>

#ifndef LG_PACKAGE_VERSION
#define LG_PACKAGE_VERSION @""
#endif

@interface LGPRootListController () <UIScrollViewDelegate>
@property (nonatomic, strong) UIScrollView *lg_scrollView;
@property (nonatomic, strong) UIStackView *lg_stackView;
@property (nonatomic, strong) NSArray<UIButton *> *lg_menuButtons;
@property (nonatomic, weak) UIViewController *lg_sponsorPanel;
@property (nonatomic, strong) UIView *lg_respringBar;
@property (nonatomic, strong) UISwitch *lg_globalToggle;
@property (nonatomic, strong) UIButton *lg_safeModeButton;
@property (nonatomic, assign) CFTimeInterval lg_lastFloatingGlassScrollRefreshTime;
@end

/// 顶部卡片的液态渐变底（用 CAGradientLayer 作 layerClass，尺寸随卡片自动跟随）
@implementation LGPRootListController

- (void)reloadRootLocalizedContent {
    for (UIView *subview in [self.lg_stackView.arrangedSubviews copy]) {
        [self.lg_stackView removeArrangedSubview:subview];
        [subview removeFromSuperview];
    }

    self.title = LGPrefsAppName();
    UIView *profile = [self profileCard];
    UIButton *surfacesButton = (UIButton *)[self navCardWithTitle:LGPrefsSurfaceTitle(LGPrefsSurfaceSurfaces) subtitle:LGPrefsSurfaceSubtitle(LGPrefsSurfaceSurfaces) color:LGPrefsSurfaceTintColor(LGPrefsSurfaceSurfaces) symbolName:LGPrefsSurfaceSymbolName(LGPrefsSurfaceSurfaces) action:@selector(openSurfaces)];
    UIButton *moreOptionsButton = (UIButton *)[self navCardWithTitle:LGPrefsSurfaceTitle(LGPrefsSurfaceMoreOptions) subtitle:LGPrefsSurfaceSubtitle(LGPrefsSurfaceMoreOptions) color:LGPrefsSurfaceTintColor(LGPrefsSurfaceMoreOptions) symbolName:LGPrefsSurfaceSymbolName(LGPrefsSurfaceMoreOptions) action:@selector(handleAboutPressed)];
    UIButton *respringButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.respring.title") subtitle:LGLocalized(@"prefs.misc.respring.subtitle") color:[UIColor systemOrangeColor] symbolName:@"arrow.counterclockwise.circle.fill" action:@selector(handleRespringPressed)];
    UIButton *safeModeButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.exit_safe_mode.title") subtitle:LGLocalized(@"prefs.misc.exit_safe_mode.subtitle") color:[UIColor systemRedColor] symbolName:@"exclamationmark.circle.fill" action:@selector(handleExitSafeModePressed)];
    self.lg_safeModeButton = safeModeButton;
    UIButton *aboutButton = (UIButton *)[self navCardWithTitle:LGPrefsSurfaceTitle(LGPrefsSurfaceSettings) subtitle:LGPrefsSurfaceSubtitle(LGPrefsSurfaceSettings) color:LGPrefsSurfaceTintColor(LGPrefsSurfaceSettings) symbolName:LGPrefsSurfaceSymbolName(LGPrefsSurfaceSettings) action:@selector(openPrefsSettings)];
    UIButton *sponsorButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.sponsor.title") subtitle:LGLocalized(@"prefs.misc.sponsor.subtitle") color:[UIColor systemPinkColor] symbolName:@"cup.and.saucer.fill" action:@selector(showSponsor)];
    UIButton *qqGroupButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.qq.title") subtitle:LGLocalized(@"prefs.misc.qq.subtitle") color:[UIColor systemBlueColor] symbolName:@"person.3.fill" action:@selector(joinQQGroup)];
    self.lg_menuButtons = @[surfacesButton];

    UIView *primaryBlock = [self weChatBlockWithRows:@[[self globalToggleRow], surfacesButton]];
    UIView *miscBlock = [self weChatBlockWithRows:@[moreOptionsButton, respringButton, safeModeButton, aboutButton, sponsorButton, qqGroupButton]];
    UIView *footer = [self versionFooterRow];

    [self.lg_stackView addArrangedSubview:profile];
    [self.lg_stackView addArrangedSubview:primaryBlock];
    [self.lg_stackView addArrangedSubview:miscBlock];
    [self.lg_stackView addArrangedSubview:footer];
    [self.lg_stackView setCustomSpacing:20.0 afterView:miscBlock];
    [self updateMenuAvailability];
    [self updateSafeModeAvailability];
}

- (NSArray *)specifiers {
    return @[];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LGPrefsAppName();
    self.view.backgroundColor = LGPWeChatPageBackgroundColor();
    if ([self respondsToSelector:@selector(table)] && self.table) self.table.hidden = YES;
    self.navigationItem.rightBarButtonItem = LGMakeCircularMenuItem(self, @selector(handleApplyPressed),
                                                                      @selector(handleResetPressed),
                                                                      LGLocalized(@"prefs.button.reset"));
    LGRefreshCircularBackItem(self.navigationItem.rightBarButtonItem);
    [self applyNavigationBarStyle];
    LGInstallFullBleedScrollableStack(self, 0.0, 9.0, &_lg_scrollView, &_lg_stackView, 0.0);
    self.lg_scrollView.delegate = self;
    LGInstallBottomRespringBar(self, &_lg_respringBar);
    [self reloadRootLocalizedContent];
    LGObservePrefsNotifications(self);
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleLanguageChanged:)
                                                 name:kLGPrefsLanguageChangedNotification
                                               object:nil];
    [self updateRespringBarAnimated:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self applyNavigationBarStyle];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.lg_globalToggle setOn:[self isGlobalEnabled] animated:NO];
    [self updateMenuAvailability];
    [self updateSafeModeAvailability];
    [self updateRespringBarAnimated:NO];
    LGRefreshCircularBackItem(self.navigationItem.rightBarButtonItem);
    LGScheduleRespringBarGlassRefresh(self.lg_respringBar);
    NSString *surface = LGLastSurfaceIdentifier();
    if (self.navigationController.topViewController != self) return;
    if (!surface.length) return;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.navigationController.topViewController != self) return;
        if ([surface isEqualToString:@"Surfaces"]) [self openSurfaces];
        else if ([surface isEqualToString:@"Homescreen"]) [self openHomescreen];
        else if ([surface isEqualToString:@"Lockscreen"]) [self openLockscreen];
        else if ([surface isEqualToString:@"AppLibrary"]) [self openAppLibrary];
        else if ([surface isEqualToString:@"MoreOptions"]) [self openMoreOptions];
        else if ([surface isEqualToString:@"PrefsSettings"]) [self openPrefsSettings];
    });
}

- (void)handleBackPressed {
    if (self.navigationController && self.navigationController.topViewController != self) return;
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)performAnimatedPreferenceReset {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.67 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        LGResetAllPreferences();
    });
}

- (BOOL)isGlobalEnabled {
    return [LGReadPreference(@"Global.Enabled", @NO) boolValue];
}

- (void)handleSliderValueLabelTapped:(UITapGestureRecognizer *)gesture {
    LGPresentSliderValuePrompt(self, (UILabel *)gesture.view, nil);
}

- (void)handleSliderInfoPressed:(UIButton *)sender {
    NSString *controlTitle = objc_getAssociatedObject(sender, kLGControlTitleKey);
    NSString *subtitle = objc_getAssociatedObject(sender, kLGControlSubtitleKey);

    LGPresentInfoSheet(self, (controlTitle.length ? controlTitle : LGLocalized(@"prefs.info.title")), subtitle);
}

- (void)updateMenuAvailability {
    BOOL enabled = [self isGlobalEnabled];
    for (UIButton *button in self.lg_menuButtons) {
        button.alpha = enabled ? 1.0 : 0.42;
        button.userInteractionEnabled = enabled;
    }
}

- (void)updateSafeModeAvailability {
    BOOL active = LGBackboardSafeModeActive();
    self.lg_safeModeButton.enabled = active;
    self.lg_safeModeButton.userInteractionEnabled = active;
    self.lg_safeModeButton.alpha = active ? 1.0 : 0.42;
}

- (void)handlePrefsUIRefresh:(NSNotification *)notification {
    (void)notification;
    if (!self.isViewLoaded) return;
    BOOL enabled = [self isGlobalEnabled];
    [self.lg_globalToggle setOn:enabled animated:YES];
    [self updateMenuAvailability];
    [self updateRespringBarAnimated:YES];
}

- (void)handleRespringStateChanged:(NSNotification *)notification {
    (void)notification;
    [self updateRespringBarAnimated:YES];
}

- (void)handleLanguageChanged:(NSNotification *)notification {
    (void)notification;
    if (!self.isViewLoaded) return;
    [self reloadRootLocalizedContent];
    [self updateRespringBarAnimated:NO];
}

- (void)updateRespringBarAnimated:(BOOL)animated {
    BOOL shouldShow = LGNeedsRespring() && !LGRespringBarDismissed();
    if (!self.lg_respringBar) return;
    LGRefreshRespringBarGlass(self.lg_respringBar);
    if (shouldShow == !self.lg_respringBar.hidden) {
        [self.view layoutIfNeeded];
        if (shouldShow) {
            LGScheduleRespringBarGlassRefresh(self.lg_respringBar);
        }
        return;
    }
    if (shouldShow) {
        self.lg_respringBar.hidden = NO;
        LGRefreshRespringBarGlass(self.lg_respringBar);
        if (animated) {
            [UIView animateWithDuration:0.22 animations:^{
                self.lg_respringBar.alpha = 1.0;
                self.lg_respringBar.transform = CGAffineTransformIdentity;
            } completion:^(__unused BOOL finished) {
                LGRefreshRespringBarGlass(self.lg_respringBar);
            }];
        } else {
            self.lg_respringBar.alpha = 1.0;
            self.lg_respringBar.transform = CGAffineTransformIdentity;
            LGRefreshRespringBarGlass(self.lg_respringBar);
        }
        LGScheduleRespringBarGlassRefresh(self.lg_respringBar);
    } else {
        void (^hideBlock)(void) = ^{
            self.lg_respringBar.alpha = 0.0;
            self.lg_respringBar.transform = CGAffineTransformMakeTranslation(0.0, 10.0);
        };
        void (^completion)(BOOL) = ^(BOOL finished) {
            (void)finished;
            self.lg_respringBar.hidden = YES;
        };
        if (animated) {
            [UIView animateWithDuration:0.18 animations:hideBlock completion:completion];
        } else {
            hideBlock();
            completion(YES);
        }
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.lg_scrollView) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - self.lg_lastFloatingGlassScrollRefreshTime < (1.0 / 30.0)) return;
    self.lg_lastFloatingGlassScrollRefreshTime = now;
    LGRefreshCircularBackItem(self.navigationItem.rightBarButtonItem);
    LGRefreshRespringBarGlass(self.lg_respringBar);
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView == self.lg_scrollView && !decelerate) {
        LGRefreshCircularBackItem(self.navigationItem.rightBarButtonItem);
        LGRefreshRespringBarGlass(self.lg_respringBar);
    }
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView == self.lg_scrollView) {
        LGRefreshCircularBackItem(self.navigationItem.rightBarButtonItem);
        LGRefreshRespringBarGlass(self.lg_respringBar);
    }
}

- (UIView *)globalToggleRow {
    UIView *row = [[UIView alloc] initWithFrame:CGRectZero];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = LGLocalized(@"prefs.control.enabled");
    titleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightRegular];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UISwitch *toggle = [[LGPrefsSwitchClass() alloc] initWithFrame:CGRectZero];
    toggle.onTintColor = [UIColor colorWithRed:0.027 green:0.757 blue:0.376 alpha:1.0]; // 微信绿 #07C160
    toggle.on = [self isGlobalEnabled];
    self.lg_globalToggle = toggle;
    toggle.translatesAutoresizingMaskIntoConstraints = NO;
    [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
        UISwitch *sender = (UISwitch *)action.sender;
        LGWritePreferenceAndMaybeRequireRespring(@"Global.Enabled", @(sender.isOn));
        [self updateMenuAvailability];
        [self updateRespringBarAnimated:YES];
    }] forControlEvents:UIControlEventValueChanged];

    [row addSubview:titleLabel];
    [row addSubview:toggle];
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:55.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:16.0],
        [titleLabel.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:toggle.leadingAnchor constant:-12.0],
        [toggle.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-16.0],
        [toggle.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}

- (void)applyNavigationBarStyle {
    LGApplyNavigationBarAppearance(self.navigationItem);
}

/// 微信风页面底色：#EDEDED / 深色 #111111
static UIColor *LGPWeChatPageBackgroundColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull trait) {
        if (trait.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.067 green:0.067 blue:0.067 alpha:1.0];
        }
        return [UIColor colorWithRed:0.929 green:0.929 blue:0.929 alpha:1.0];
    }];
}

/// 微信风列表块底色：#FFFFFF / 深色 #1C1C1E
static UIColor *LGPWeChatCardColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull trait) {
        if (trait.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.110 green:0.110 blue:0.118 alpha:1.0];
        }
        return UIColor.whiteColor;
    }];
}

/// 微信风整块分隔线：0.5pt 细线
static UIView *LGPWeChatSeparatorLine(void) {
    UIView *line = [[UIView alloc] initWithFrame:CGRectZero];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull trait) {
        if (trait.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithWhite:1.0 alpha:0.08];
        }
        return [UIColor colorWithWhite:0.0 alpha:0.055];
    }];
    [line.heightAnchor constraintEqualToConstant:0.5].active = YES;
    return line;
}

/// 打包方式（无根 / 隐根 / 有根），由 Makefile 的 THEOS_PACKAGE_SCHEME 决定
static NSString *LGPPackageSchemeText(void) {
#if defined(LG_SCHEME_ROOTHIDE)
    return LGLocalized(@"prefs.dof.roothide");
#elif defined(LG_SCHEME_ROOTLESS)
    return LGLocalized(@"prefs.dof.rootless");
#else
    return LGLocalized(@"prefs.dof.rootful");
#endif
}

/// 微信「我」页形态的顶部卡：头像 + 名称 + 一句话简介 + 箭头（点开「关于」）
- (UIView *)profileCard {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = LGPWeChatCardColor();
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
    [button addTarget:self action:@selector(openPrefsSettings) forControlEvents:UIControlEventTouchUpInside];

    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    NSString *iconPath = [bundle pathForResource:@"icon@3x" ofType:@"png"];
    if (!iconPath.length) iconPath = [bundle pathForResource:@"icon" ofType:@"png"];
    UIImage *iconImage = iconPath.length ? [UIImage imageWithContentsOfFile:iconPath] : nil;

    UIImageView *avatar = [[UIImageView alloc] initWithImage:iconImage];
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    avatar.layer.cornerRadius = 9.0;
    avatar.layer.cornerCurve = kCACornerCurveContinuous;
    avatar.layer.masksToBounds = YES;
    avatar.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    nameLabel.text = LGPrefsAppName();
    nameLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightSemibold];
    nameLabel.adjustsFontSizeToFitWidth = YES;
    nameLabel.minimumScaleFactor = 0.7;
    nameLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *metaLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    metaLabel.text = LGLocalized(@"prefs.hero.eyebrow");
    metaLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
    metaLabel.textColor = [UIColor secondaryLabelColor];
    metaLabel.numberOfLines = 0;
    metaLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chevron.tintColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    [chevron setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [chevron setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    [button addSubview:avatar];
    [button addSubview:nameLabel];
    [button addSubview:metaLabel];
    [button addSubview:chevron];

    [NSLayoutConstraint activateConstraints:@[
        [avatar.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:16.0],
        [avatar.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [avatar.widthAnchor constraintEqualToConstant:58.0],
        [avatar.heightAnchor constraintEqualToConstant:58.0],
        [button.topAnchor constraintLessThanOrEqualToAnchor:avatar.topAnchor constant:-18.0],
        [button.bottomAnchor constraintGreaterThanOrEqualToAnchor:avatar.bottomAnchor constant:18.0],

        [nameLabel.topAnchor constraintEqualToAnchor:avatar.topAnchor constant:6.0],
        [nameLabel.leadingAnchor constraintEqualToAnchor:avatar.trailingAnchor constant:14.0],
        [nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:chevron.leadingAnchor constant:-8.0],

        [metaLabel.topAnchor constraintEqualToAnchor:nameLabel.bottomAnchor constant:5.0],
        [metaLabel.leadingAnchor constraintEqualToAnchor:nameLabel.leadingAnchor],
        [metaLabel.trailingAnchor constraintLessThanOrEqualToAnchor:chevron.leadingAnchor constant:-8.0],
        [metaLabel.bottomAnchor constraintLessThanOrEqualToAnchor:avatar.bottomAnchor constant:-4.0],

        [chevron.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-14.0],
        [chevron.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [chevron.widthAnchor constraintEqualToConstant:10.0],
        [chevron.heightAnchor constraintEqualToConstant:18.0],
    ]];
    return button;
}

/// 微信风整块列表：白底、无圆角、行间 0.5pt 细线（左缩进 16）
- (UIView *)weChatBlockWithRows:(NSArray<UIView *> *)rows {
    UIView *block = [[UIView alloc] initWithFrame:CGRectZero];
    block.translatesAutoresizingMaskIntoConstraints = NO;
    block.backgroundColor = LGPWeChatCardColor();

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 0.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [block addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:block.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:block.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:block.trailingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:block.bottomAnchor],
    ]];

    for (NSUInteger i = 0; i < rows.count; i++) {
        if (i > 0) {
            UIView *separatorRow = [[UIView alloc] initWithFrame:CGRectZero];
            separatorRow.translatesAutoresizingMaskIntoConstraints = NO;
            UIView *line = LGPWeChatSeparatorLine();
            [separatorRow addSubview:line];
            [NSLayoutConstraint activateConstraints:@[
                [line.leadingAnchor constraintEqualToAnchor:separatorRow.leadingAnchor constant:16.0],
                [line.trailingAnchor constraintEqualToAnchor:separatorRow.trailingAnchor],
                [line.topAnchor constraintEqualToAnchor:separatorRow.topAnchor],
                [line.bottomAnchor constraintEqualToAnchor:separatorRow.bottomAnchor],
            ]];
            [stack addArrangedSubview:separatorRow];
        }
        [stack addArrangedSubview:rows[i]];
    }
    return block;
}

/// 底部版本信息（微信「设置」页底部灰字）
- (UIView *)versionFooterRow {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    NSString *version = LG_PACKAGE_VERSION.length ? LG_PACKAGE_VERSION : @"";
    label.text = [NSString stringWithFormat:@"%@ %@ · %@ · %@",
                  LGLocalized(@"prefs.footer.version"), version,
                  LGLocalized(@"prefs.hero.pill.firmware"), LGPPackageSchemeText()];
    label.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    label.textColor = [UIColor tertiaryLabelColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    return label;
}

- (UIView *)navCardWithTitle:(NSString *)title subtitle:(NSString *)subtitle color:(UIColor *)color symbolName:(NSString *)symbolName action:(SEL)action {
    return [self navCardWithTitle:title subtitle:subtitle color:color
                            image:nil symbolName:symbolName action:action];
}

- (UIView *)navCardWithTitle:(NSString *)title subtitle:(NSString *)subtitle color:(UIColor *)color image:(UIImage *)image action:(SEL)action {
    return [self navCardWithTitle:title subtitle:subtitle color:color
                            image:image symbolName:nil action:action];
}

- (UIView *)navCardWithTitle:(NSString *)title subtitle:(NSString *)subtitle color:(UIColor *)color image:(UIImage *)image symbolName:(NSString *)symbolName action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = UIColor.clearColor;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
    if (action) {
        [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    }

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = title;
    titleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightRegular];
    titleLabel.textColor = UIColor.labelColor;
    titleLabel.numberOfLines = 1;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chevron.tintColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    [chevron setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [chevron setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    [button addSubview:titleLabel];
    [button addSubview:chevron];
    [NSLayoutConstraint activateConstraints:@[
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:55.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:16.0],
        [titleLabel.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:chevron.leadingAnchor constant:-8.0],
        [chevron.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-14.0],
        [chevron.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [chevron.widthAnchor constraintEqualToConstant:10.0],
        [chevron.heightAnchor constraintEqualToConstant:18.0],
    ]];
    return button;
}

- (void)pushSurfaceWithIdentifier:(NSString *)identifier {
    LGPSurfaceController *controller = [[LGPSurfaceController alloc] initWithTitle:LGPrefsSurfaceTitle(identifier)
                                                                          subtitle:LGPrefsSurfaceSubtitle(identifier)
                                                                         tintColor:LGPrefsSurfaceTintColor(identifier)
                                                                        identifier:identifier
                                                                             items:LGPrefsSurfaceItems(identifier)];
    [self.navigationController pushViewController:controller animated:YES];
}

- (void)openHomescreen { [self pushSurfaceWithIdentifier:LGPrefsSurfaceHomescreen]; }
- (void)openLockscreen { [self pushSurfaceWithIdentifier:LGPrefsSurfaceLockscreen]; }
- (void)openAppLibrary { [self pushSurfaceWithIdentifier:LGPrefsSurfaceAppLibrary]; }
- (void)openSurfaces { [self pushSurfaceWithIdentifier:LGPrefsSurfaceSurfaces]; }
- (void)openPrefsSettings { [self pushSurfaceWithIdentifier:LGPrefsSurfaceSettings]; }
- (void)openMoreOptions { [self pushSurfaceWithIdentifier:LGPrefsSurfaceMoreOptions]; }
- (void)handleAboutPressed { [self openMoreOptions]; }

- (void)handleResetPressed {
    LGPresentResetConfirmation(self);
}

- (void)handleApplyPressed {
    LGForceSynchronizePreferences();
}

- (void)handleRespringPressed {
    LGSetRespringBarDismissed(YES);
    [self updateRespringBarAnimated:YES];
    LGPresentRespringConfirmation(self);
}

- (void)handleExitSafeModePressed {
    if (!LGBackboardSafeModeActive()) {
        [self updateSafeModeAvailability];
        return;
    }
    LGClearBackboardSafeMode();
    notify_post(LGPrefsRespringNotificationCString);
}

- (void)showSponsor {
    UIViewController *panel = [[UIViewController alloc] init];
    panel.modalPresentationStyle = UIModalPresentationOverFullScreen;
    panel.view.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];

    UIControl *backdrop = [[UIControl alloc] initWithFrame:CGRectZero];
    backdrop.backgroundColor = UIColor.clearColor;
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [backdrop addTarget:self action:@selector(closeSponsorPanel) forControlEvents:UIControlEventTouchUpInside];
    [panel.view addSubview:backdrop];

    UIView *card = [[UIView alloc] initWithFrame:CGRectZero];
    card.backgroundColor = UIColor.secondarySystemBackgroundColor;
    card.layer.cornerRadius = 16.0;
    card.layer.masksToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [panel.view addSubview:card];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectZero];
    title.text = LGLocalized(@"prefs.sponsor.panel.title");
    title.font = [UIFont boldSystemFontOfSize:17.0];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:title];

    NSBundle *bundle = [NSBundle bundleForClass:self.class];
    UIImage *qrImage = [UIImage imageNamed:@"SponsorQR" inBundle:bundle compatibleWithTraitCollection:nil];
    UIImageView *qr = [[UIImageView alloc] initWithImage:qrImage];
    qr.contentMode = UIViewContentModeScaleAspectFit;
    qr.layer.cornerRadius = 8.0;
    qr.layer.masksToBounds = YES;
    qr.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:qr];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectZero];
    hint.text = LGLocalized(@"prefs.sponsor.panel.hint");
    hint.font = [UIFont systemFontOfSize:13.0];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:hint];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:LGLocalized(@"prefs.sponsor.panel.close") forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:15.0];
    [close addTarget:self action:@selector(closeSponsorPanel) forControlEvents:UIControlEventTouchUpInside];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:close];

    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:panel.view.topAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:panel.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:panel.view.trailingAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:panel.view.bottomAnchor],

        [card.centerXAnchor constraintEqualToAnchor:panel.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:panel.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:300.0],

        [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [title.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],

        [qr.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12.0],
        [qr.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [qr.widthAnchor constraintEqualToConstant:200.0],
        [qr.heightAnchor constraintEqualToAnchor:qr.widthAnchor multiplier:1.07],

        [hint.topAnchor constraintEqualToAnchor:qr.bottomAnchor constant:10.0],
        [hint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [hint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],

        [close.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:6.0],
        [close.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [close.heightAnchor constraintEqualToConstant:40.0],
        [close.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10.0],
    ]];

    self.lg_sponsorPanel = panel;
    [self presentViewController:panel animated:YES completion:nil];
}

- (void)closeSponsorPanel {
    UIViewController *panel = self.lg_sponsorPanel ?: self.presentedViewController;
    self.lg_sponsorPanel = nil;
    if (!panel) return;
    [panel dismissViewControllerAnimated:YES completion:nil];
}

- (void)joinQQGroup {
    NSURL *group = [NSURL URLWithString:@"mqqapi://card/show_pslcard?src_type=internal&version=1&uin=934601686&card_type=group&source=qrcode"];
    if (group) {
        [UIApplication.sharedApplication openURL:group options:@{} completionHandler:^(BOOL success) {
            if (success) return;
            NSURL *web = [NSURL URLWithString:@"https://qun.qq.com/"];
            if (web) [UIApplication.sharedApplication openURL:web options:@{} completionHandler:nil];
        }];
    }
}

- (void)handleLaterPressed {
    LGSetRespringBarDismissed(YES);
    [self updateRespringBarAnimated:YES];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end

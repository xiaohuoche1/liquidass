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
@interface LGPHeroGradientView : UIView
@end

@implementation LGPHeroGradientView
+ (Class)layerClass {
    return [CAGradientLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
        gradient.colors = @[
            (id)[LGColorFromRGBAHex(@"#4C7DF8") CGColor],
            (id)[LGColorFromRGBAHex(@"#6E63F6") CGColor],
            (id)[LGColorFromRGBAHex(@"#A45AEF") CGColor],
        ];
        gradient.locations = @[@0.0, @0.46, @1.0];
        gradient.startPoint = CGPointMake(0.0, 0.0);
        gradient.endPoint = CGPointMake(1.0, 1.0);
    }
    return self;
}
@end

@implementation LGPRootListController

- (void)reloadRootLocalizedContent {
    for (UIView *subview in [self.lg_stackView.arrangedSubviews copy]) {
        [self.lg_stackView removeArrangedSubview:subview];
        [subview removeFromSuperview];
    }

    self.title = LGPrefsAppName();
    [self.lg_stackView addArrangedSubview:[self heroCard]];
    [self.lg_stackView addArrangedSubview:LGMakeSectionDivider()];
    UIView *mainSection = [self rootSectionViewWithTitle:LGLocalized(@"prefs.section.main.title")
                                                subtitle:nil];
    UIButton *surfacesButton = (UIButton *)[self navCardWithTitle:LGPrefsSurfaceTitle(LGPrefsSurfaceSurfaces) subtitle:LGPrefsSurfaceSubtitle(LGPrefsSurfaceSurfaces) color:LGPrefsSurfaceTintColor(LGPrefsSurfaceSurfaces) symbolName:LGPrefsSurfaceSymbolName(LGPrefsSurfaceSurfaces) action:@selector(openSurfaces)];
    UIButton *moreOptionsButton = (UIButton *)[self navCardWithTitle:LGPrefsSurfaceTitle(LGPrefsSurfaceMoreOptions) subtitle:LGPrefsSurfaceSubtitle(LGPrefsSurfaceMoreOptions) color:LGPrefsSurfaceTintColor(LGPrefsSurfaceMoreOptions) symbolName:LGPrefsSurfaceSymbolName(LGPrefsSurfaceMoreOptions) action:@selector(handleAboutPressed)];
    UIView *miscSection = [self rootSectionViewWithTitle:LGLocalized(@"prefs.section.misc.title")
                                                subtitle:nil];
    UIButton *respringButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.respring.title") subtitle:LGLocalized(@"prefs.misc.respring.subtitle") color:[UIColor systemOrangeColor] symbolName:@"arrow.counterclockwise.circle.fill" action:@selector(handleRespringPressed)];
    UIButton *safeModeButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.exit_safe_mode.title") subtitle:LGLocalized(@"prefs.misc.exit_safe_mode.subtitle") color:[UIColor systemRedColor] symbolName:@"exclamationmark.circle.fill" action:@selector(handleExitSafeModePressed)];
    self.lg_safeModeButton = safeModeButton;
    UIButton *aboutButton = (UIButton *)[self navCardWithTitle:LGPrefsSurfaceTitle(LGPrefsSurfaceSettings) subtitle:LGPrefsSurfaceSubtitle(LGPrefsSurfaceSettings) color:LGPrefsSurfaceTintColor(LGPrefsSurfaceSettings) symbolName:LGPrefsSurfaceSymbolName(LGPrefsSurfaceSettings) action:@selector(openPrefsSettings)];
    UIButton *sponsorButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.sponsor.title") subtitle:LGLocalized(@"prefs.misc.sponsor.subtitle") color:[UIColor systemPinkColor] symbolName:@"cup.and.saucer.fill" action:@selector(showSponsor)];
    UIButton *qqGroupButton = (UIButton *)[self navCardWithTitle:LGLocalized(@"prefs.misc.qq.title") subtitle:LGLocalized(@"prefs.misc.qq.subtitle") color:[UIColor systemBlueColor] symbolName:@"person.3.fill" action:@selector(joinQQGroup)];
    self.lg_menuButtons = @[surfacesButton];
    [self.lg_stackView addArrangedSubview:mainSection];
    [self.lg_stackView addArrangedSubview:[self globalToggleCard]];
    [self.lg_stackView addArrangedSubview:[self groupedRootNavPanelForButtons:@[surfacesButton]]];
    [self.lg_stackView addArrangedSubview:miscSection];
    [self.lg_stackView addArrangedSubview:[self groupedRootNavPanelForButtons:@[moreOptionsButton, respringButton, safeModeButton, aboutButton, sponsorButton, qqGroupButton]]];
    [self updateMenuAvailability];
    [self updateSafeModeAvailability];
}

- (NSArray *)specifiers {
    return @[];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LGPrefsAppName();
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    if ([self respondsToSelector:@selector(table)] && self.table) self.table.hidden = YES;
    self.navigationItem.rightBarButtonItem = LGMakeCircularMenuItem(self, @selector(handleApplyPressed),
                                                                      @selector(handleResetPressed),
                                                                      LGLocalized(@"prefs.button.reset"));
    LGRefreshCircularBackItem(self.navigationItem.rightBarButtonItem);
    [self applyNavigationBarStyle];
    LGInstallScrollableStack(self, 32.0, 14.0, &_lg_scrollView, &_lg_stackView);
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

- (UIView *)globalToggleCard {
    UIView *card = [[UIView alloc] initWithFrame:CGRectZero];
    card.backgroundColor = LGSubpageCardBackgroundColor();
    card.layer.cornerRadius = 23.25;
    card.layer.cornerCurve = kCACornerCurveContinuous;

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 9.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = LGLocalized(@"prefs.control.enabled");
    titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];

    UILabel *subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    subtitleLabel.text = LGLocalized(@"prefs.subtitle.global_enabled");
    subtitleLabel.numberOfLines = 0;
    subtitleLabel.textColor = [UIColor secondaryLabelColor];
    subtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];

    UISwitch *toggle = [[LGPrefsSwitchClass() alloc] initWithFrame:CGRectZero];
    toggle.onTintColor = [UIColor systemBlueColor];
    toggle.on = [self isGlobalEnabled];
    self.lg_globalToggle = toggle;
    [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
        UISwitch *sender = (UISwitch *)action.sender;
        LGWritePreferenceAndMaybeRequireRespring(@"Global.Enabled", @(sender.isOn));
        [self updateMenuAvailability];
        [self updateRespringBarAnimated:YES];
    }] forControlEvents:UIControlEventValueChanged];

    UIView *headerRow = [[UIView alloc] initWithFrame:CGRectZero];
    headerRow.translatesAutoresizingMaskIntoConstraints = NO;
    [headerRow addSubview:titleLabel];
    [headerRow addSubview:toggle];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    toggle.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:headerRow.leadingAnchor],
        [titleLabel.topAnchor constraintEqualToAnchor:headerRow.topAnchor],
        [titleLabel.bottomAnchor constraintEqualToAnchor:headerRow.bottomAnchor],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:toggle.leadingAnchor constant:-12.0],
        [toggle.trailingAnchor constraintEqualToAnchor:headerRow.trailingAnchor],
        [toggle.centerYAnchor constraintEqualToAnchor:titleLabel.centerYAnchor],
        [toggle.leadingAnchor constraintGreaterThanOrEqualToAnchor:titleLabel.trailingAnchor constant:12.0]
    ]];
    [stack addArrangedSubview:headerRow];
    [stack addArrangedSubview:subtitleLabel];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:13.0],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-13.0],
    ]];
    return card;
}

- (void)applyNavigationBarStyle {
    LGApplyNavigationBarAppearance(self.navigationItem);
}

/// 顶部液态玻璃渐变卡的小胶囊（版本 / 固件 / 打包方式）
static UIView *LGPHeroPillView(NSString *text) {
    UIView *pill = [[UIView alloc] initWithFrame:CGRectZero];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.20];
    pill.layer.cornerRadius = 11.0;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.layer.borderWidth = 0.5;
    pill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.30].CGColor;

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [pill addSubview:label];

    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:pill.topAnchor constant:4.5],
        [label.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor constant:-4.5],
        [label.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:9.0],
        [label.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-9.0],
    ]];
    [pill setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [pill setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return pill;
}

/// 打包方式（无根 / 隐根 / 有根），由 Makefile 的 THEOS_PACKAGE_SCHEME 决定
static NSString *LGPHeroSchemeText(void) {
#if defined(LG_SCHEME_ROOTHIDE)
    return LGLocalized(@"prefs.hero.pill.dof.roothide");
#elif defined(LG_SCHEME_ROOTLESS)
    return LGLocalized(@"prefs.hero.pill.dof.rootless");
#else
    return LGLocalized(@"prefs.hero.pill.dof.rootful");
#endif
}

- (UIView *)heroCard {
    UIView *card = [[LGPHeroGradientView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.layer.cornerRadius = 26.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.masksToBounds = YES;
    card.layer.borderWidth = 0.8;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.26].CGColor;

    // 左上角玻璃质感的插件图标
    UIView *iconBox = [[UIView alloc] initWithFrame:CGRectZero];
    iconBox.translatesAutoresizingMaskIntoConstraints = NO;
    iconBox.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
    iconBox.layer.cornerRadius = 13.0;
    iconBox.layer.cornerCurve = kCACornerCurveContinuous;
    iconBox.layer.borderWidth = 0.5;
    iconBox.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.45].CGColor;

    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    NSString *iconPath = [bundle pathForResource:@"icon@3x" ofType:@"png"];
    if (!iconPath.length) iconPath = [bundle pathForResource:@"icon" ofType:@"png"];
    UIImage *iconImage = iconPath.length ? [UIImage imageWithContentsOfFile:iconPath] : nil;
    UIImageView *iconView = [[UIImageView alloc] initWithImage:iconImage];
    iconView.contentMode = UIViewContentModeScaleAspectFill;
    iconView.layer.cornerRadius = 10.0;
    iconView.layer.cornerCurve = kCACornerCurveContinuous;
    iconView.layer.masksToBounds = YES;
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    [iconBox addSubview:iconView];

    UILabel *eyebrow = [[UILabel alloc] initWithFrame:CGRectZero];
    eyebrow.text = LGLocalized(@"prefs.hero.eyebrow");
    eyebrow.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    eyebrow.textColor = [UIColor colorWithWhite:1.0 alpha:0.82];
    eyebrow.numberOfLines = 0;
    eyebrow.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *topRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBox, eyebrow]];
    topRow.axis = UILayoutConstraintAxisHorizontal;
    topRow.alignment = UIStackViewAlignmentCenter;
    topRow.spacing = 11.0;
    topRow.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = LGPrefsAppName();
    titleLabel.font = [UIFont systemFontOfSize:31.0 weight:UIFontWeightBlack];
    titleLabel.textColor = UIColor.whiteColor;
    titleLabel.adjustsFontSizeToFitWidth = YES;
    titleLabel.minimumScaleFactor = 0.75;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    subtitleLabel.text = LGLocalized(@"prefs.hero.subtitle");
    subtitleLabel.numberOfLines = 0;
    subtitleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.86];
    subtitleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    NSString *compiledVersion = LG_PACKAGE_VERSION.length ? LG_PACKAGE_VERSION : @"";
    NSString *versionString = compiledVersion.length ? [@"v" stringByAppendingString:compiledVersion] : nil;
    NSMutableArray *pillItems = [NSMutableArray array];
    if (versionString.length) [pillItems addObject:LGPHeroPillView(versionString)];
    [pillItems addObject:LGPHeroPillView(LGLocalized(@"prefs.hero.pill.firmware"))];
    [pillItems addObject:LGPHeroPillView(LGPHeroSchemeText())];

    UIStackView *pillRow = [[UIStackView alloc] initWithArrangedSubviews:pillItems];
    pillRow.axis = UILayoutConstraintAxisHorizontal;
    pillRow.alignment = UIStackViewAlignmentCenter;
    pillRow.spacing = 7.0;
    pillRow.translatesAutoresizingMaskIntoConstraints = NO;

    for (UIView *subview in @[topRow, titleLabel, subtitleLabel, pillRow]) [card addSubview:subview];

    [NSLayoutConstraint activateConstraints:@[
        [iconBox.widthAnchor constraintEqualToConstant:44.0],
        [iconBox.heightAnchor constraintEqualToConstant:44.0],
        [iconView.centerXAnchor constraintEqualToAnchor:iconBox.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBox.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:36.0],
        [iconView.heightAnchor constraintEqualToConstant:36.0],

        [topRow.topAnchor constraintEqualToAnchor:card.topAnchor constant:18.0],
        [topRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [topRow.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],

        [titleLabel.topAnchor constraintEqualToAnchor:topRow.bottomAnchor constant:14.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],

        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:7.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],

        [pillRow.topAnchor constraintEqualToAnchor:subtitleLabel.bottomAnchor constant:15.0],
        [pillRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [pillRow.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-20.0],
        [pillRow.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0],
    ]];
    return card;
}

- (UIView *)rootSectionViewWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    UIView *sectionView = [[UIView alloc] initWithFrame:CGRectZero];
    sectionView.backgroundColor = UIColor.clearColor;

    UIStackView *sectionStack = [[UIStackView alloc] initWithFrame:CGRectZero];
    sectionStack.axis = UILayoutConstraintAxisVertical;
    sectionStack.spacing = 3.0;
    sectionStack.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = title;
    titleLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightBold];

    [sectionStack addArrangedSubview:titleLabel];
    if (subtitle.length) {
        UILabel *subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        subtitleLabel.text = subtitle;
        subtitleLabel.numberOfLines = 0;
        subtitleLabel.textColor = [UIColor secondaryLabelColor];
        subtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        [sectionStack addArrangedSubview:subtitleLabel];
    }
    [sectionView addSubview:sectionStack];
    [NSLayoutConstraint activateConstraints:@[
        [sectionStack.topAnchor constraintEqualToAnchor:sectionView.topAnchor constant:4.0],
        [sectionStack.leadingAnchor constraintEqualToAnchor:sectionView.leadingAnchor constant:2.0],
        [sectionStack.trailingAnchor constraintEqualToAnchor:sectionView.trailingAnchor constant:-2.0],
        [sectionStack.bottomAnchor constraintEqualToAnchor:sectionView.bottomAnchor constant:-1.0],
    ]];
    return sectionView;
}

- (UIView *)groupedRootNavPanelForButtons:(NSArray<UIButton *> *)buttons {
    UIView *card = [[UIView alloc] initWithFrame:CGRectZero];
    card.backgroundColor = LGSubpageCardBackgroundColor();
    card.layer.cornerRadius = 23.25;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.masksToBounds = YES;

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 0.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
    ]];

    for (NSUInteger i = 0; i < buttons.count; i++) {
        UIButton *button = buttons[i];
        button.backgroundColor = UIColor.clearColor;
        button.layer.cornerRadius = 0.0;
        [stack addArrangedSubview:button];
        if (i + 1 < buttons.count) {
            UIView *dividerRow = [[UIView alloc] initWithFrame:CGRectZero];
            dividerRow.translatesAutoresizingMaskIntoConstraints = NO;
            UIView *divider = LGMakeSectionDivider();
            [dividerRow addSubview:divider];
            [NSLayoutConstraint activateConstraints:@[
                [divider.leadingAnchor constraintEqualToAnchor:dividerRow.leadingAnchor constant:14.0],
                [divider.trailingAnchor constraintEqualToAnchor:dividerRow.trailingAnchor constant:-14.0],
                [divider.centerYAnchor constraintEqualToAnchor:dividerRow.centerYAnchor],
            ]];
            [stack addArrangedSubview:dividerRow];
        }
    }

    return card;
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
    button.backgroundColor = LGSubpageCardBackgroundColor();
    button.layer.cornerRadius = 23.25;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    if (action) {
        [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    }

    UIView *chip = [[UIView alloc] initWithFrame:CGRectZero];
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    chip.backgroundColor = [color colorWithAlphaComponent:0.14];
    chip.layer.cornerRadius = 18.0;
    chip.layer.cornerCurve = kCACornerCurveContinuous;

    UIView *glyph = image ? [[UIImageView alloc] initWithImage:image]
                          : LGMakeNavCardGlyphView(symbolName, color);
    if (image) {
        glyph.translatesAutoresizingMaskIntoConstraints = NO;
        ((UIImageView *)glyph).contentMode = UIViewContentModeScaleAspectFit;
        glyph.layer.cornerRadius = 4.0;
        glyph.layer.masksToBounds = YES;
        [NSLayoutConstraint activateConstraints:@[
            [glyph.widthAnchor constraintEqualToConstant:20.0],
            [glyph.heightAnchor constraintEqualToConstant:20.0],
        ]];
    }
    [chip addSubview:glyph];

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = title;
    titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightSemibold];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    subtitleLabel.text = subtitle;
    subtitleLabel.numberOfLines = 0;
    subtitleLabel.textColor = [UIColor secondaryLabelColor];
    subtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.tintColor = [UIColor tertiaryLabelColor];
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    [chevron setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [chevron setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    [button addSubview:chip];
    [button addSubview:titleLabel];
    [button addSubview:subtitleLabel];
    [button addSubview:chevron];

    [NSLayoutConstraint activateConstraints:@[
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:82.0],
        [chip.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:14.0],
        [chip.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [chip.widthAnchor constraintEqualToConstant:34.0],
        [chip.heightAnchor constraintEqualToConstant:34.0],
        [glyph.centerXAnchor constraintEqualToAnchor:chip.centerXAnchor],
        [glyph.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
        [titleLabel.topAnchor constraintEqualToAnchor:button.topAnchor constant:14.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:12.0],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:chevron.leadingAnchor constant:-10.0],
        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:3.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:chevron.leadingAnchor constant:-10.0],
        [subtitleLabel.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-14.0],
        [chevron.widthAnchor constraintEqualToConstant:12.0],
        [chevron.heightAnchor constraintEqualToConstant:20.0],
        [chevron.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-14.0],
        [chevron.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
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

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>
#import "WTLGConfig.h"
#import "WTLGStyler.h"
#import "WTLGInspector.h"
#import "WTLGAppGroupFix.h"

__weak static UIView *gWTLGActiveKeyboardRootView = nil;

#pragma mark - Original IMP Storage

static UIColor *(*gOrigKeyBgColor)(id, SEL) = NULL;
static UIColor *(*gOrigKeyShadowColor)(id, SEL) = NULL;
static UIColor *(*gOrigKeyTintColor)(id, SEL) = NULL;
static UIColor *(*gOrigKeySubTintColor)(id, SEL) = NULL;
static UIImage *(*gOrigKeyForegroundImg)(id, SEL) = NULL;
static void (*gOrigKeyLayoutSubviews)(id, SEL) = NULL;

static CGFloat (*gOrigItemCornerRadius)(id, SEL) = NULL;
static void (*gOrigReturnUpdateStyle)(id, SEL) = NULL;

static void (*gOrigCandidateApplyText)(id, SEL) = NULL;
static void (*gOrigCandidateUpdateBg)(id, SEL) = NULL;

static UIButton *(*gOrigFactoryLogoButton)(id, SEL) = NULL;
static void (*gOrigMainInputLayout)(id, SEL) = NULL;
static void (*gOrigToolbarAppearance)(id, SEL) = NULL;
static void (*gOrigT26SetShiftState)(id, SEL, NSInteger) = NULL;

#pragma mark - Helpers

static IMP WTLGReplaceMethod(Class cls, SEL sel, IMP newImp) {
    if (!cls || !sel || !newImp) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    return method_setImplementation(m, newImp);
}

static IMP WTLGReplaceClassMethod(Class cls, SEL sel, IMP newImp) {
    if (!cls || !sel || !newImp) return NULL;
    Method m = class_getClassMethod(cls, sel);
    if (!m) return NULL;
    return method_setImplementation(m, newImp);
}

static void WTLGSwizzleMethod(Class cls, SEL originalSel, SEL swizzledSel) {
    if (!cls) return;
    Method originalMethod = class_getInstanceMethod(cls, originalSel);
    Method swizzledMethod = class_getInstanceMethod(cls, swizzledSel);
    if (!originalMethod || !swizzledMethod) return;

    BOOL didAdd = class_addMethod(cls,
                                  originalSel,
                                  method_getImplementation(swizzledMethod),
                                  method_getTypeEncoding(swizzledMethod));
    if (didAdd) {
        class_replaceMethod(cls,
                            swizzledSel,
                            method_getImplementation(originalMethod),
                            method_getTypeEncoding(originalMethod));
    } else {
        method_exchangeImplementations(originalMethod, swizzledMethod);
    }
}

static BOOL WTLGKeyIsHighlighted(id key) {
    if ([key isKindOfClass:[UIControl class]]) {
        return ((UIControl *)key).isHighlighted;
    }
    SEL sel = NSSelectorFromString(@"isHighlighted");
    Method m = class_getInstanceMethod(object_getClass(key), sel);
    if (m && method_getNumberOfArguments(m) == 2) {
        char rt[4] = {0};
        method_getReturnType(m, rt, sizeof(rt));
        if (rt[0] == 'B' || rt[0] == 'c') {
            return ((BOOL (*)(id, SEL))method_getImplementation(m))(key, sel);
        }
    }
    return NO;
}

static BOOL WTLGColorIsAccentActive(UIColor *color) {
    if (!color) return NO;
    if (WTLGIsWeChatGreen(color)) return YES;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        // 原生蓝色激活态
        if (a > 0.3 && b > 0.60 && b > r + 0.22) {
            return YES;
        }
    }
    return NO;
}

#pragma mark - Native WBKeyView / WBKeyViewItem Hooks

static UIColor *WTLG_KeyBackgroundColor(UIView *self, SEL _cmd) {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    BOOL isDark = WTLGIsDarkAppearance(self);
    UIColor *orig = gOrigKeyBgColor ? gOrigKeyBgColor(self, _cmd) : nil;

    WTLGKeyRole role = WTLGKeyRoleIgnore;
    if (cfg.enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        BOOL pressed = WTLGKeyIsHighlighted(self);

        // 回车键：根据微信输入法原版是否激活（绿/蓝 = 有内容，灰 = 无内容）智能决定玻璃键还是苹果蓝
        if ([NSStringFromClass([self class]) isEqualToString:@"WBReturnKeyView"]) {
            BOOL activeBlue = WTLGColorIsAccentActive(orig);
            [[WTLGStyler sharedStyler] updateReturnIconForKeyView:self isActiveBlue:activeBlue];
            [[WTLGStyler sharedStyler] syncNativeGlassForKeyView:self isAccentBlue:activeBlue isHighlighted:pressed];
            if (activeBlue) {
                return [cfg accentKeyFillColorForDark:isDark highlighted:pressed];
            }
            if (!isDark && WTLGHasNativeGlassEffect()) {
                return [UIColor clearColor];
            }
            return [cfg secondaryKeyFillColorForDark:isDark highlighted:pressed];
        }

        // 原版为微信绿底的强调键（例如符号页左下角 ← 返回键）统一转为苹果蓝底，保证白色箭头清晰可见
        if (WTLGIsWeChatGreen(orig)) {
            [[WTLGStyler sharedStyler] syncNativeGlassForKeyView:self isAccentBlue:YES isHighlighted:pressed];
            return [cfg accentKeyFillColorForDark:isDark highlighted:pressed];
        }

        // 浅色模式启用 plusL 提亮混合层（底色返回 clearColor）；深色模式继续沿用 0.16 玻璃灰
        [[WTLGStyler sharedStyler] syncNativeGlassForKeyView:self isAccentBlue:NO isHighlighted:pressed];
        if (!isDark && WTLGHasNativeGlassEffect()) {
            return [UIColor clearColor];
        }

        switch (role) {
            case WTLGKeyRoleAccent:
                return [cfg accentKeyFillColorForDark:isDark highlighted:pressed];
            case WTLGKeyRoleSecondary:
                return [cfg secondaryKeyFillColorForDark:isDark highlighted:pressed];
            case WTLGKeyRolePrimary:
            default:
                return [cfg primaryKeyFillColorForDark:isDark highlighted:pressed];
        }
    }

    if (cfg.enabled && WTLGIsWeChatGreen(orig)) {
        return [cfg appleBlueColorForDark:isDark];
    }
    return orig;
}

static UIColor *WTLG_KeyShadowColor(UIView *self, SEL _cmd) {
    WTLGKeyRole role = WTLGKeyRoleIgnore;
    if ([WTLGConfig sharedConfig].enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        BOOL isDark = WTLGIsDarkAppearance(self);
        return [[WTLGConfig sharedConfig] keyShadowColorForDark:isDark];
    }
    return gOrigKeyShadowColor ? gOrigKeyShadowColor(self, _cmd) : nil;
}

static UIImage *WTLG_KeyForegroundImage(UIView *self, SEL _cmd) {
    WTLGKeyRole role = WTLGKeyRoleIgnore;
    if ([WTLGConfig sharedConfig].enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        // 所有九宫格/数字键盘按键均去除微信原版偏暖前景贴图，彻底消除白色偏黄和色差
        return nil;
    }
    return gOrigKeyForegroundImg ? gOrigKeyForegroundImg(self, _cmd) : nil;
}

static UIColor *WTLG_KeyTintColor(UIView *self, SEL _cmd) {
    UIColor *orig = gOrigKeyTintColor ? gOrigKeyTintColor(self, _cmd) : nil;
    if ([WTLGConfig sharedConfig].enabled && WTLGIsWeChatGreen(orig)) {
        BOOL isDark = WTLGIsDarkAppearance(self);
        return [[WTLGConfig sharedConfig] appleBlueColorForDark:isDark];
    }
    return orig;
}

static UIColor *WTLG_KeySubTintColor(UIView *self, SEL _cmd) {
    UIColor *orig = gOrigKeySubTintColor ? gOrigKeySubTintColor(self, _cmd) : nil;
    if ([WTLGConfig sharedConfig].enabled && WTLGIsWeChatGreen(orig)) {
        BOOL isDark = WTLGIsDarkAppearance(self);
        return [[WTLGConfig sharedConfig] appleBlueColorForDark:isDark];
    }
    return orig;
}

static CGFloat WTLG_ItemCornerRadius(id self, SEL _cmd) {
    if ([WTLGConfig sharedConfig].enabled) {
        return [WTLGConfig sharedConfig].keyCornerRadius;
    }
    return gOrigItemCornerRadius ? gOrigItemCornerRadius(self, _cmd) : 8.5;
}

static void WTLG_KeyLayoutSubviews(UIView *self, SEL _cmd) {
    if (gOrigKeyLayoutSubviews) {
        gOrigKeyLayoutSubviews(self, _cmd);
    }
    WTLGKeyRole role = WTLGKeyRoleIgnore;
    if ([WTLGConfig sharedConfig].enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        BOOL activeBlue = NO;
        if (gOrigKeyBgColor) {
            UIColor *orig = gOrigKeyBgColor(self, NSSelectorFromString(@"backgroundColorForCurrentState"));
            if ([NSStringFromClass([self class]) isEqualToString:@"WBReturnKeyView"]) {
                activeBlue = WTLGColorIsAccentActive(orig);
                [[WTLGStyler sharedStyler] updateReturnIconForKeyView:self isActiveBlue:activeBlue];
            } else if (WTLGIsWeChatGreen(orig)) {
                activeBlue = YES;
            }
        }
        [[WTLGStyler sharedStyler] syncNativeGlassForKeyView:self
                                                isAccentBlue:activeBlue
                                               isHighlighted:WTLGKeyIsHighlighted(self)];
    }
    if (gWTLGActiveKeyboardRootView) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:gWTLGActiveKeyboardRootView];
    }
}

#pragma mark - Native WBReturnKeyView Hook

static void WTLG_ReturnUpdateStyle(UIView *self, SEL _cmd) {
    if (gOrigReturnUpdateStyle) {
        gOrigReturnUpdateStyle(self, _cmd);
    }
    BOOL activeBlue = NO;
    if (gOrigKeyBgColor) {
        UIColor *orig = gOrigKeyBgColor(self, NSSelectorFromString(@"backgroundColorForCurrentState"));
        activeBlue = WTLGColorIsAccentActive(orig);
    }
    [[WTLGStyler sharedStyler] updateReturnIconForKeyView:self isActiveBlue:activeBlue];
}

#pragma mark - Native WBCandidateCell Hooks

static void WTLG_CandidateApplyText(UIView *self, SEL _cmd) {
    if (gOrigCandidateApplyText) {
        gOrigCandidateApplyText(self, _cmd);
    }
    [[WTLGStyler sharedStyler] applyOfficialCandidateStyleToCell:self];
}

static void WTLG_CandidateUpdateBg(UIView *self, SEL _cmd) {
    if (gOrigCandidateUpdateBg) {
        gOrigCandidateUpdateBg(self, _cmd);
    }
    [[WTLGStyler sharedStyler] applyOfficialCandidateStyleToCell:self];
}

#pragma mark - Native Logo & Toolbar Hooks

static UIButton *WTLG_FactoryLogoButton(id self, SEL _cmd) {
    UIButton *btn = gOrigFactoryLogoButton ? gOrigFactoryLogoButton(self, _cmd) : nil;
    [[WTLGStyler sharedStyler] applyAppleBlueToLogoButton:btn];
    return btn;
}

static void WTLG_MainInputLayout(UIView *self, SEL _cmd) {
    if (gOrigMainInputLayout) {
        gOrigMainInputLayout(self, _cmd);
    }
    SEL logoSel = NSSelectorFromString(@"logoButton");
    if ([self respondsToSelector:logoSel]) {
        id btn = ((id (*)(id, SEL))objc_msgSend)(self, logoSel);
        if ([btn isKindOfClass:[UIButton class]]) {
            [[WTLGStyler sharedStyler] applyAppleBlueToLogoButton:(UIButton *)btn];
        }
    }
    if (gWTLGActiveKeyboardRootView) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:gWTLGActiveKeyboardRootView];
    }
}

static void WTLG_ToolbarAppearance(UIView *self, SEL _cmd) {
    if (gOrigToolbarAppearance) {
        gOrigToolbarAppearance(self, _cmd);
    }
    [[WTLGStyler sharedStyler] recolorWeChatGreenToAppleBlueInView:self];
}

static void WTLG_T26SetShiftState(id self, SEL _cmd, NSInteger state) {
    if (gOrigT26SetShiftState) {
        gOrigT26SetShiftState(self, _cmd, state);
    }
    if (gWTLGActiveKeyboardRootView) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:gWTLGActiveKeyboardRootView];
    }
}

#pragma mark - UIInputViewController Lifecycle Hooks

@implementation UIInputViewController (WTLGHooks)

- (void)wtlg_viewDidLoad {
    [self wtlg_viewDidLoad];
    WTLGSetActiveInputViewController(self);
    if (self.view) {
        gWTLGActiveKeyboardRootView = self.view;
        [[WTLGInspector sharedInspector] attachToRootView:self.view];
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

- (void)wtlg_viewWillAppear:(BOOL)animated {
    [self wtlg_viewWillAppear:animated];
    WTLGSetActiveInputViewController(self);
    if (self.view) {
        gWTLGActiveKeyboardRootView = self.view;
        [[WTLGInspector sharedInspector] attachToRootView:self.view];
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

- (void)wtlg_viewDidLayoutSubviews {
    [self wtlg_viewDidLayoutSubviews];
    WTLGSetActiveInputViewController(self);
    if (self.view) {
        gWTLGActiveKeyboardRootView = self.view;
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

- (void)wtlg_traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [self wtlg_traitCollectionDidChange:previousTraitCollection];
    WTLGSetActiveInputViewController(self);
    if (self.view) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

@end

#pragma mark - Constructor Entry Point

static void WTLGInstallWeTypeNativeHooks(void) {
    Class keyCls = NSClassFromString(@"WBKeyView");
    if (keyCls) {
        gOrigKeyBgColor        = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"backgroundColorForCurrentState"), (IMP)WTLG_KeyBackgroundColor);
        gOrigKeyShadowColor    = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"shadowColorForCurrentState"), (IMP)WTLG_KeyShadowColor);
        gOrigKeyTintColor      = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"tintColorForCurrentState"), (IMP)WTLG_KeyTintColor);
        gOrigKeySubTintColor   = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"subTintColorForCurrentState"), (IMP)WTLG_KeySubTintColor);
        gOrigKeyForegroundImg  = (UIImage *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"foregroundImageForCurrentState"), (IMP)WTLG_KeyForegroundImage);
        gOrigKeyLayoutSubviews = (void (*)(id, SEL))WTLGReplaceMethod(keyCls, @selector(layoutSubviews), (IMP)WTLG_KeyLayoutSubviews);
    }

    Class keyItemCls = NSClassFromString(@"WBKeyViewItem");
    if (keyItemCls) {
        gOrigItemCornerRadius = (CGFloat (*)(id, SEL))WTLGReplaceMethod(keyItemCls, @selector(cornerRadius), (IMP)WTLG_ItemCornerRadius);
    }

    Class returnCls = NSClassFromString(@"WBReturnKeyView");
    if (returnCls) {
        gOrigReturnUpdateStyle = (void (*)(id, SEL))WTLGReplaceMethod(returnCls, NSSelectorFromString(@"updateReturnStyle"), (IMP)WTLG_ReturnUpdateStyle);
    }

    Class candCellCls = NSClassFromString(@"WBCandidateCell");
    if (candCellCls) {
        gOrigCandidateApplyText = (void (*)(id, SEL))WTLGReplaceMethod(candCellCls, NSSelectorFromString(@"applyLabelAttributedText"), (IMP)WTLG_CandidateApplyText);
        gOrigCandidateUpdateBg  = (void (*)(id, SEL))WTLGReplaceMethod(candCellCls, NSSelectorFromString(@"updateHighlightedBg"), (IMP)WTLG_CandidateUpdateBg);
    }

    Class factoryCls = NSClassFromString(@"WBUIFactory");
    if (factoryCls) {
        gOrigFactoryLogoButton = (UIButton *(*)(id, SEL))WTLGReplaceClassMethod(factoryCls, NSSelectorFromString(@"logoButton"), (IMP)WTLG_FactoryLogoButton);
    }

    Class mainInputCls = NSClassFromString(@"WBMainInputView");
    if (mainInputCls) {
        gOrigMainInputLayout = (void (*)(id, SEL))WTLGReplaceMethod(mainInputCls, @selector(layoutSubviews), (IMP)WTLG_MainInputLayout);
    }

    Class toolbarCls = NSClassFromString(@"WBFunctionToolBar");
    if (toolbarCls) {
        gOrigToolbarAppearance = (void (*)(id, SEL))WTLGReplaceMethod(toolbarCls, NSSelectorFromString(@"updateButtonsAppearance"), (IMP)WTLG_ToolbarAppearance);
    }

    Class t26Cls = NSClassFromString(@"WBT26Panel");
    if (t26Cls) {
        gOrigT26SetShiftState = (void (*)(id, SEL, NSInteger))WTLGReplaceMethod(t26Cls, NSSelectorFromString(@"setShiftState:"), (IMP)WTLG_T26SetShiftState);
    }
}

__attribute__((constructor))
static void WTLGInitialize(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // 进程级防重入锁：确保即使同名/改名副本被同一进程加载两次，也只初始化一次
        if (getenv("WTLG_INITIALIZED_IN_PROCESS") != NULL) {
            return;
        }
        setenv("WTLG_INITIALIZED_IN_PROCESS", "1", 1);

        NSString *bundlePath = NSBundle.mainBundle.bundlePath ?: @"";
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        BOOL isAppExtension = [bundlePath hasSuffix:@".appex"] ||
                              [bundleID rangeOfString:@"keyboard" options:NSCaseInsensitiveSearch].location != NSNotFound;

        WTLGInstallAppGroupFix();

        if (!isAppExtension) {
            return;
        }

        WTLGSwizzleMethod([UIInputViewController class], @selector(viewDidLoad), @selector(wtlg_viewDidLoad));
        WTLGSwizzleMethod([UIInputViewController class], @selector(viewWillAppear:), @selector(wtlg_viewWillAppear:));
        WTLGSwizzleMethod([UIInputViewController class], @selector(viewDidLayoutSubviews), @selector(wtlg_viewDidLayoutSubviews));
        WTLGSwizzleMethod([UIInputViewController class], @selector(traitCollectionDidChange:), @selector(wtlg_traitCollectionDidChange:));

        WTLGInstallWeTypeNativeHooks();
    });
}

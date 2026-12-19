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

#pragma mark - Original IMP Storage (WeType 4.0.2 build 755 Native Hooks)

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

#pragma mark - Native WBKeyView / WBKeyViewItem Hooks

static UIColor *WTLG_KeyBackgroundColor(UIView *self, SEL _cmd) {
    WTLGKeyRole role = WTLGKeyRoleIgnore;
    BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    WTLGConfig *cfg = [WTLGConfig sharedConfig];

    if (cfg.enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        BOOL pressed = WTLGKeyIsHighlighted(self);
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

    UIColor *orig = gOrigKeyBgColor ? gOrigKeyBgColor(self, _cmd) : nil;
    if (cfg.enabled && WTLGIsWeChatGreen(orig)) {
        return [cfg appleBlueColorForDark:isDark];
    }
    return orig;
}

static UIColor *WTLG_KeyShadowColor(UIView *self, SEL _cmd) {
    WTLGKeyRole role = WTLGKeyRoleIgnore;
    if ([WTLGConfig sharedConfig].enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        return [[WTLGConfig sharedConfig] keyShadowColorForDark:isDark];
    }
    return gOrigKeyShadowColor ? gOrigKeyShadowColor(self, _cmd) : nil;
}

static UIImage *WTLG_KeyForegroundImage(UIView *self, SEL _cmd) {
    WTLGKeyRole role = WTLGKeyRoleIgnore;
    if ([WTLGConfig sharedConfig].enabled && [[WTLGStyler sharedStyler] isKeyViewInTargetPanel:self outRole:&role]) {
        // 半透明液态玻璃按键不需要不透明前景贴图，避免发灰/色差
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        if (isDark || role == WTLGKeyRoleSecondary) {
            return nil;
        }
    }
    return gOrigKeyForegroundImg ? gOrigKeyForegroundImg(self, _cmd) : nil;
}

static UIColor *WTLG_KeyTintColor(UIView *self, SEL _cmd) {
    UIColor *orig = gOrigKeyTintColor ? gOrigKeyTintColor(self, _cmd) : nil;
    if ([WTLGConfig sharedConfig].enabled && WTLGIsWeChatGreen(orig)) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        return [[WTLGConfig sharedConfig] appleBlueColorForDark:isDark];
    }
    return orig;
}

static UIColor *WTLG_KeySubTintColor(UIView *self, SEL _cmd) {
    UIColor *orig = gOrigKeySubTintColor ? gOrigKeySubTintColor(self, _cmd) : nil;
    if ([WTLGConfig sharedConfig].enabled && WTLGIsWeChatGreen(orig)) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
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
    if ([NSStringFromClass([self class]) isEqualToString:@"WBReturnKeyView"]) {
        [[WTLGStyler sharedStyler] updateReturnIconForKeyView:self titleOverride:nil];
    }
    if (gWTLGActiveKeyboardRootView) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:gWTLGActiveKeyboardRootView];
    }
}

#pragma mark - Native WBReturnKeyView Hooks (Return PNG Icons)

static void WTLG_ReturnUpdateStyle(UIView *self, SEL _cmd) {
    if (gOrigReturnUpdateStyle) {
        gOrigReturnUpdateStyle(self, _cmd);
    }
    [[WTLGStyler sharedStyler] updateReturnIconForKeyView:self titleOverride:nil];
}

#pragma mark - Native WBCandidateCell Hooks (Green -> Apple Black/White)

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

#pragma mark - Native Logo & Toolbar Hooks (Green -> Apple Blue)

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

#pragma mark - UIInputViewController Lifecycle Hooks

@implementation UIInputViewController (WTLGHooks)

- (void)wtlg_viewDidLoad {
    [self wtlg_viewDidLoad];
    if (self.view) {
        gWTLGActiveKeyboardRootView = self.view;
        [[WTLGInspector sharedInspector] attachToRootView:self.view];
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

- (void)wtlg_viewWillAppear:(BOOL)animated {
    [self wtlg_viewWillAppear:animated];
    if (self.view) {
        gWTLGActiveKeyboardRootView = self.view;
        [[WTLGInspector sharedInspector] attachToRootView:self.view];
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

- (void)wtlg_viewDidLayoutSubviews {
    [self wtlg_viewDidLayoutSubviews];
    if (self.view) {
        gWTLGActiveKeyboardRootView = self.view;
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

- (void)wtlg_traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [self wtlg_traitCollectionDidChange:previousTraitCollection];
    if (self.view) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:self.view];
    }
}

@end

#pragma mark - Constructor Entry Point

static void WTLGInstallWeTypeNativeHooks(void) {
    Class keyCls = NSClassFromString(@"WBKeyView");
    if (keyCls) {
        gOrigKeyBgColor       = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"backgroundColorForCurrentState"), (IMP)WTLG_KeyBackgroundColor);
        gOrigKeyShadowColor   = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"shadowColorForCurrentState"), (IMP)WTLG_KeyShadowColor);
        gOrigKeyTintColor     = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"tintColorForCurrentState"), (IMP)WTLG_KeyTintColor);
        gOrigKeySubTintColor  = (UIColor *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"subTintColorForCurrentState"), (IMP)WTLG_KeySubTintColor);
        gOrigKeyForegroundImg = (UIImage *(*)(id, SEL))WTLGReplaceMethod(keyCls, NSSelectorFromString(@"foregroundImageForCurrentState"), (IMP)WTLG_KeyForegroundImage);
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

    os_log(OS_LOG_DEFAULT, "[WeTypeLiquidGlass] Native hooks installed: key=%d shadow=%d radius=%d return=%d cand=%d logo=%d",
           gOrigKeyBgColor != NULL, gOrigKeyShadowColor != NULL, gOrigItemCornerRadius != NULL,
           gOrigReturnUpdateStyle != NULL, gOrigCandidateApplyText != NULL, gOrigFactoryLogoButton != NULL);
}

__attribute__((constructor))
static void WTLGInitialize(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *bundlePath = NSBundle.mainBundle.bundlePath ?: @"";
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        BOOL isAppExtension = [bundlePath hasSuffix:@".appex"] ||
                              [bundleID rangeOfString:@"keyboard" options:NSCaseInsensitiveSearch].location != NSNotFound;

        // 主 App 与 Keyboard Extension 均安装 App Group 自签防闪退修复
        WTLGInstallAppGroupFix();

        os_log(OS_LOG_DEFAULT, "[WeTypeLiquidGlass] Loaded in %{public}@ (isExtension=%d)",
               bundleID, isAppExtension);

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

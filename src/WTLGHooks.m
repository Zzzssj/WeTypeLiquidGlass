#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "WTLGConfig.h"
#import "WTLGStyler.h"
#import "WTLGInspector.h"
#import "WTLGAppGroupFix.h"

__weak static UIView *gWTLGActiveKeyboardRootView = nil;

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

#pragma mark - UIInputViewController Hooks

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

#pragma mark - UIView Layout Hook (捕获九宫格 / 数字 / 26键 切换)

@implementation UIView (WTLGHooks)

- (void)wtlg_layoutSubviews {
    [self wtlg_layoutSubviews];

    UIView *root = gWTLGActiveKeyboardRootView;
    if (!root || WTLGIsInsideInternalStylePass()) return;
    if (self.tag == kWTLGBackdropViewTag || self.tag == kWTLGKeyCapViewTag) return;

    if (self == root || [self isDescendantOfView:root]) {
        [[WTLGStyler sharedStyler] scheduleStylePassForRootView:root];
    }
}

@end

#pragma mark - UIControl Highlight Hook (同步按键按下反馈)

@implementation UIControl (WTLGHooks)

- (void)wtlg_setHighlighted:(BOOL)highlighted {
    [self wtlg_setHighlighted:highlighted];
    if ([self viewWithTag:kWTLGKeyCapViewTag]) {
        [[WTLGStyler sharedStyler] updateHighlightState:highlighted forKeyView:self];
    }
}

@end

#pragma mark - CALayer Shadow Blocker Hook (彻底拦截白色阴影覆写)

@implementation CALayer (WTLGHooks)

- (void)wtlg_setShadowColor:(CGColorRef)shadowColor {
    if (!WTLGIsInsideInternalStylePass() && WTLGLayerShouldBlockExternalShadow(self)) {
        [self wtlg_setShadowColor:NULL];
        return;
    }
    [self wtlg_setShadowColor:shadowColor];
}

- (void)wtlg_setShadowOpacity:(float)shadowOpacity {
    if (!WTLGIsInsideInternalStylePass() && WTLGLayerShouldBlockExternalShadow(self)) {
        [self wtlg_setShadowOpacity:0.0f];
        return;
    }
    [self wtlg_setShadowOpacity:shadowOpacity];
}

@end

#pragma mark - Constructor Entry Point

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

        WTLGSwizzleMethod([UIView class], @selector(layoutSubviews), @selector(wtlg_layoutSubviews));
        WTLGSwizzleMethod([UIControl class], @selector(setHighlighted:), @selector(wtlg_setHighlighted:));
        WTLGSwizzleMethod([CALayer class], @selector(setShadowColor:), @selector(wtlg_setShadowColor:));
        WTLGSwizzleMethod([CALayer class], @selector(setShadowOpacity:), @selector(wtlg_setShadowOpacity:));
    });
}

#import "WTLGStyler.h"
#import "WTLGKeyboardClassifier.h"
#import <objc/runtime.h>
#import <objc/message.h>

const NSInteger kWTLGBackdropViewTag = 0x57544C01;
const NSInteger kWTLGKeyCapViewTag   = 0x57544C02;

static const void *kWTLGBlockShadowAssocKey       = &kWTLGBlockShadowAssocKey;
static const void *kWTLGOrigBgColorAssocKey       = &kWTLGOrigBgColorAssocKey;
static const void *kWTLGOrigAlphaAssocKey         = &kWTLGOrigAlphaAssocKey;
static const void *kWTLGKeyRoleAssocKey           = &kWTLGKeyRoleAssocKey;
static const void *kWTLGPendingScheduleAssocKey   = &kWTLGPendingScheduleAssocKey;

static NSInteger gWTLGInternalPassDepth = 0;

BOOL WTLGLayerShouldBlockExternalShadow(CALayer *layer) {
    if (!layer) return NO;
    return [objc_getAssociatedObject(layer, kWTLGBlockShadowAssocKey) boolValue];
}

BOOL WTLGIsInsideInternalStylePass(void) {
    return gWTLGInternalPassDepth > 0;
}

static void WTLGSetLayerBlockShadow(CALayer *layer, BOOL block) {
    if (!layer) return;
    objc_setAssociatedObject(layer, kWTLGBlockShadowAssocKey, @(block), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@implementation WTLGStyler

+ (instancetype)sharedStyler {
    static WTLGStyler *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[WTLGStyler alloc] init];
    });
    return instance;
}

#pragma mark - Debounced Scheduling

- (void)scheduleStylePassForRootView:(UIView *)rootView {
    if (!rootView || ![WTLGConfig sharedConfig].enabled) return;

    if ([objc_getAssociatedObject(rootView, kWTLGPendingScheduleAssocKey) boolValue]) {
        return;
    }
    objc_setAssociatedObject(rootView, kWTLGPendingScheduleAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    __weak UIView *weakRoot = rootView;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *strongRoot = weakRoot;
        if (!strongRoot) return;
        objc_setAssociatedObject(strongRoot, kWTLGPendingScheduleAssocKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self applyStyleToRootView:strongRoot];
    });
}

#pragma mark - Main Style Pass

- (void)applyStyleToRootView:(UIView *)rootView {
    if (!rootView || CGRectIsEmpty(rootView.bounds) || ![WTLGConfig sharedConfig].enabled) {
        return;
    }

    WTLGKeyboardMode mode = [WTLGKeyboardClassifier detectModeForRootView:rootView];

    gWTLGInternalPassDepth++;
    @try {
        if (mode == WTLGKeyboardModeOther && [WTLGConfig sharedConfig].onlyT9AndNumberPad) {
            [self restoreRootViewIfNeeded:rootView];
            return;
        }

        BOOL isDark = (rootView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);

        // 1. 安装并更新 Liquid Glass 背板，清除冲突的纯色背板
        [self installOrUpdateBackdropInRootView:rootView isDark:isDark];
        [self clearOpaqueContainerBackgroundsIn:rootView rootBounds:rootView.bounds depth:0];

        // 2. 收集九宫格 / 数字键盘按键并应用苹果系统级样式
        NSArray<WTLGKeyCandidate *> *keys = [WTLGKeyboardClassifier collectKeysInRootView:rootView mode:mode];
        for (WTLGKeyCandidate *item in keys) {
            UIView *keyView = item.view;
            if (!keyView) continue;
            [self styleKeyView:keyView role:item.role mode:mode isDark:isDark];
        }
    } @finally {
        gWTLGInternalPassDepth--;
    }
}

#pragma mark - Liquid Glass Backdrop

- (UIVisualEffect *)preferredGlassEffectForDark:(BOOL)isDark {
    if ([WTLGConfig sharedConfig].preferNativeLiquidGlass) {
        @try {
            // 运行时动态检测 iOS 26/27 原生 UIGlassEffect，低版本 Xcode 编译零报错，高版本真机自动启用液态玻璃
            Class glassCls = NSClassFromString(@"UIGlassEffect");
            if (glassCls) {
                SEL styleSel = NSSelectorFromString(@"effectWithStyle:");
                if ([glassCls respondsToSelector:styleSel]) {
                    id effect = ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassCls, styleSel, 0);
                    if ([effect isKindOfClass:[UIVisualEffect class]]) {
                        return (UIVisualEffect *)effect;
                    }
                }
                id effect = [[glassCls alloc] init];
                if ([effect isKindOfClass:[UIVisualEffect class]]) {
                    return (UIVisualEffect *)effect;
                }
            }
        } @catch (__unused NSException *ex) {
            // 若系统版本 API 签名变化，安全回退到系统超薄毛玻璃
        }
    }
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
}

- (void)installOrUpdateBackdropInRootView:(UIView *)rootView isDark:(BOOL)isDark {
    UIVisualEffectView *backdrop = (UIVisualEffectView *)[rootView viewWithTag:kWTLGBackdropViewTag];
    UIVisualEffect *effect = [self preferredGlassEffectForDark:isDark];

    if (![backdrop isKindOfClass:[UIVisualEffectView class]]) {
        backdrop = [[UIVisualEffectView alloc] initWithEffect:effect];
        backdrop.tag = kWTLGBackdropViewTag;
        backdrop.userInteractionEnabled = NO;
        backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        backdrop.frame = rootView.bounds;
        [rootView insertSubview:backdrop atIndex:0];
    } else {
        backdrop.hidden = NO;
        backdrop.frame = rootView.bounds;
        // 仅在必要时同步 effect
        if (![backdrop.effect isMemberOfClass:[effect class]]) {
            backdrop.effect = effect;
        }
        if (rootView.subviews.firstObject != backdrop) {
            [rootView sendSubviewToBack:backdrop];
        }
    }

    backdrop.contentView.backgroundColor = [[WTLGConfig sharedConfig] backdropTintColorForDark:isDark];

    // 保存并清空根视图自身的纯色背景，防止盖住液态玻璃层
    if (!objc_getAssociatedObject(rootView, kWTLGOrigBgColorAssocKey) && rootView.backgroundColor) {
        objc_setAssociatedObject(rootView, kWTLGOrigBgColorAssocKey, rootView.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    rootView.backgroundColor = [UIColor clearColor];
}

- (void)clearOpaqueContainerBackgroundsIn:(UIView *)view rootBounds:(CGRect)rootBounds depth:(NSInteger)depth {
    if (!view || depth > 5) return;
    if (view.tag == kWTLGBackdropViewTag || view.tag == kWTLGKeyCapViewTag) return;

    for (UIView *sub in view.subviews) {
        if (sub.hidden || sub.tag == kWTLGBackdropViewTag || sub.tag == kWTLGKeyCapViewTag) continue;
        if ([sub isKindOfClass:[UILabel class]] || [sub isKindOfClass:[UIControl class]]) continue;

        // 仅清理占满宽度的面板容器纯色背景（避免误清候选栏或独立按键）
        BOOL isWidePanel = (sub.bounds.size.width >= rootBounds.size.width * 0.85 &&
                            sub.bounds.size.height >= rootBounds.size.height * 0.45);
        if (isWidePanel) {
            if (sub.backgroundColor && CGColorGetAlpha(sub.backgroundColor.CGColor) > 0.01) {
                if (!objc_getAssociatedObject(sub, kWTLGOrigBgColorAssocKey)) {
                    objc_setAssociatedObject(sub, kWTLGOrigBgColorAssocKey, sub.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                sub.backgroundColor = [UIColor clearColor];
            }
            // 某些皮肤插件会在底层放一张全屏背板 UIImageView，导致调色发灰
            if ([sub isKindOfClass:[UIImageView class]]) {
                if (!objc_getAssociatedObject(sub, kWTLGOrigAlphaAssocKey)) {
                    objc_setAssociatedObject(sub, kWTLGOrigAlphaAssocKey, @(sub.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                sub.alpha = 0.0;
            }
        }
        [self clearOpaqueContainerBackgroundsIn:sub rootBounds:rootBounds depth:depth + 1];
    }
}

#pragma mark - Key Styling & White Shadow Elimination

- (UIEdgeInsets)insetsForRole:(WTLGKeyRole)role mode:(WTLGKeyboardMode)mode {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    if (mode == WTLGKeyboardModeNumberPad) {
        return (role == WTLGKeyRolePrimary) ? cfg.numpadPrimaryKeyInsets : cfg.numpadSecondaryKeyInsets;
    }
    return (role == WTLGKeyRolePrimary) ? cfg.t9PrimaryKeyInsets : cfg.t9SecondaryKeyInsets;
}

- (void)styleKeyView:(UIView *)keyView role:(WTLGKeyRole)role mode:(WTLGKeyboardMode)mode isDark:(BOOL)isDark {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    objc_setAssociatedObject(keyView, kWTLGKeyRoleAssocKey, @(role), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // 1. 彻底清除原按键及其子图层上的白色阴影与旧背景
    if (!objc_getAssociatedObject(keyView, kWTLGOrigBgColorAssocKey) && keyView.backgroundColor) {
        objc_setAssociatedObject(keyView, kWTLGOrigBgColorAssocKey, keyView.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    keyView.backgroundColor = [UIColor clearColor];
    keyView.clipsToBounds = NO;

    [self neutralizeShadowOnLayer:keyView.layer];
    for (CALayer *sublayer in keyView.layer.sublayers) {
        if (sublayer.delegate && [sublayer.delegate isKindOfClass:[UIView class]]) {
            UIView *sv = (UIView *)sublayer.delegate;
            if (sv.tag == kWTLGKeyCapViewTag) continue;
        }
        [self neutralizeShadowOnLayer:sublayer];
    }

    // 隐藏微信输入法自带的 9-patch 按键底图（仅隐藏尺寸接近整个按键的底图，保留小图标如删除/地球）
    for (UIView *sub in keyView.subviews) {
        if (sub.tag == kWTLGKeyCapViewTag) continue;
        if ([sub isKindOfClass:[UIImageView class]]) {
            BOOL coversKey = (sub.bounds.size.width >= keyView.bounds.size.width * 0.72 &&
                              sub.bounds.size.height >= keyView.bounds.size.height * 0.72);
            if (coversKey) {
                if (!objc_getAssociatedObject(sub, kWTLGOrigAlphaAssocKey)) {
                    objc_setAssociatedObject(sub, kWTLGOrigAlphaAssocKey, @(sub.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                sub.alpha = 0.0;
            }
        } else if (![sub isKindOfClass:[UILabel class]]) {
            // 清除中间装饰子视图的纯色/阴影（很多美化插件把白色阴影加在按键内的装饰子视图上）
            [self neutralizeShadowOnLayer:sub.layer];
            if (sub.bounds.size.width >= keyView.bounds.size.width * 0.72 &&
                sub.bounds.size.height >= keyView.bounds.size.height * 0.72) {
                if (!objc_getAssociatedObject(sub, kWTLGOrigBgColorAssocKey) && sub.backgroundColor) {
                    objc_setAssociatedObject(sub, kWTLGOrigBgColorAssocKey, sub.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                sub.backgroundColor = [UIColor clearColor];
            }
        }
    }

    // 2. 创建或更新 Liquid Glass 按键帽视图（不改变 keyView 原始 frame，保留微信输入法布局与点击热区）
    UIView *keyCap = [keyView viewWithTag:kWTLGKeyCapViewTag];
    if (!keyCap) {
        keyCap = [[UIView alloc] initWithFrame:keyView.bounds];
        keyCap.tag = kWTLGKeyCapViewTag;
        keyCap.userInteractionEnabled = NO;
        keyCap.layer.cornerCurve = kCACornerCurveContinuous;
        [keyView insertSubview:keyCap atIndex:0];
    } else {
        keyCap.hidden = NO;
        if (keyView.subviews.firstObject != keyCap) {
            [keyView sendSubviewToBack:keyCap];
        }
    }

    UIEdgeInsets insets = [self insetsForRole:role mode:mode];
    CGRect targetFrame = UIEdgeInsetsInsetRect(keyView.bounds, insets);
    // 防止极小按键被 inset 压扁
    if (targetFrame.size.width < 18.0 || targetFrame.size.height < 18.0) {
        targetFrame = keyView.bounds;
    }
    keyCap.frame = targetFrame;

    CGFloat radius = (role == WTLGKeyRolePrimary) ? cfg.primaryKeyCornerRadius : cfg.secondaryKeyCornerRadius;
    radius = MIN(radius, MIN(targetFrame.size.width, targetFrame.size.height) * 0.45);
    keyCap.layer.cornerRadius = radius;

    BOOL highlighted = ([keyView isKindOfClass:[UIControl class]] && ((UIControl *)keyView).highlighted);
    [self applyKeyCapAppearance:keyCap role:role isDark:isDark highlighted:highlighted];

    // 3. 同步按键文字颜色，保证深浅模式下高对比度清晰可读
    UIColor *textColor = (role == WTLGKeyRoleAccent)
        ? [UIColor whiteColor]
        : (role == WTLGKeyRolePrimary ? [cfg primaryTextColorForDark:isDark] : [cfg secondaryTextColorForDark:isDark]);
    [self syncTextColorsInKeyView:keyView color:textColor];
}

- (void)applyKeyCapAppearance:(UIView *)keyCap role:(WTLGKeyRole)role isDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];

    UIColor *fill = nil;
    switch (role) {
        case WTLGKeyRoleAccent:
            fill = [cfg accentKeyFillColorForDark:isDark highlighted:highlighted];
            break;
        case WTLGKeyRoleSecondary:
            fill = [cfg secondaryKeyFillColorForDark:isDark highlighted:highlighted];
            break;
        case WTLGKeyRolePrimary:
        default:
            fill = [cfg primaryKeyFillColorForDark:isDark highlighted:highlighted];
            break;
    }

    keyCap.backgroundColor = fill;
    keyCap.layer.borderWidth = 0.5;
    keyCap.layer.borderColor = [cfg keySpecularBorderColorForDark:isDark role:role].CGColor;

    // 苹果原生底部极细深色投影（彻底杜绝白色阴影）
    keyCap.layer.shadowColor = [cfg keyDropShadowColorForDark:isDark].CGColor;
    keyCap.layer.shadowOpacity = (float)[cfg keyDropShadowOpacityForDark:isDark];
    keyCap.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    keyCap.layer.shadowRadius = 0.6;
    keyCap.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:keyCap.bounds cornerRadius:keyCap.layer.cornerRadius].CGPath;
}

- (void)neutralizeShadowOnLayer:(CALayer *)layer {
    if (!layer) return;
    WTLGSetLayerBlockShadow(layer, YES);
    layer.shadowOpacity = 0.0;
    layer.shadowColor = nil;
    layer.shadowRadius = 0.0;
    layer.shadowOffset = CGSizeZero;
    layer.borderWidth = 0.0;
}

- (void)syncTextColorsInKeyView:(UIView *)keyView color:(UIColor *)color {
    for (UIView *sub in keyView.subviews) {
        if (sub.tag == kWTLGKeyCapViewTag) continue;
        if ([sub isKindOfClass:[UILabel class]]) {
            UILabel *lbl = (UILabel *)sub;
            // 保留副标题（如小号数字提示）稍低透明度，主文字清晰
            if (lbl.font.pointSize <= 11.5) {
                lbl.textColor = [color colorWithAlphaComponent:0.65];
            } else {
                lbl.textColor = color;
            }
            // 清除文字自身可能残留的白色文字阴影
            lbl.shadowColor = nil;
            lbl.shadowOffset = CGSizeZero;
        }
    }
}

- (void)updateHighlightState:(BOOL)highlighted forKeyView:(UIView *)keyView {
    UIView *keyCap = [keyView viewWithTag:kWTLGKeyCapViewTag];
    if (!keyCap || keyCap.hidden) return;

    NSNumber *roleNum = objc_getAssociatedObject(keyView, kWTLGKeyRoleAssocKey);
    if (!roleNum) return;

    BOOL isDark = (keyView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    gWTLGInternalPassDepth++;
    @try {
        [self applyKeyCapAppearance:keyCap role:(WTLGKeyRole)roleNum.integerValue isDark:isDark highlighted:highlighted];
    } @finally {
        gWTLGInternalPassDepth--;
    }
}

#pragma mark - Clean Restore for 26-Key / Emoji Panels

- (void)restoreRootViewIfNeeded:(UIView *)rootView {
    UIView *backdrop = [rootView viewWithTag:kWTLGBackdropViewTag];
    if (backdrop) {
        backdrop.hidden = YES;
    }
    [self restoreViewTree:rootView depth:0];
}

- (void)restoreViewTree:(UIView *)view depth:(NSInteger)depth {
    if (!view || depth > 9) return;

    if (view.tag == kWTLGKeyCapViewTag) {
        view.hidden = YES;
        return;
    }

    WTLGSetLayerBlockShadow(view.layer, NO);

    UIColor *origBg = objc_getAssociatedObject(view, kWTLGOrigBgColorAssocKey);
    if (origBg) {
        view.backgroundColor = origBg;
        objc_setAssociatedObject(view, kWTLGOrigBgColorAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSNumber *origAlpha = objc_getAssociatedObject(view, kWTLGOrigAlphaAssocKey);
    if (origAlpha) {
        view.alpha = origAlpha.doubleValue;
        objc_setAssociatedObject(view, kWTLGOrigAlphaAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    for (UIView *sub in view.subviews) {
        [self restoreViewTree:sub depth:depth + 1];
    }
}

@end

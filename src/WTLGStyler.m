#import "WTLGStyler.h"
#import "WTLGKeyboardClassifier.h"
#import <objc/runtime.h>

const NSInteger kWTLGBackdropViewTag = 0x57544C01;
const NSInteger kWTLGKeyCapViewTag   = 0x57544C02;

static const void *kWTLGBlockShadowAssocKey     = &kWTLGBlockShadowAssocKey;
static const void *kWTLGKeyRoleAssocKey         = &kWTLGKeyRoleAssocKey;
static const void *kWTLGPendingScheduleAssocKey = &kWTLGPendingScheduleAssocKey;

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

    WTLGKeyboardMode mode = WTLGKeyboardModeOther;
    UIView *panel = [WTLGKeyboardClassifier findActiveKeyPanelInRootView:rootView outMode:&mode];
    if (!panel || mode == WTLGKeyboardModeOther) {
        return;
    }

    gWTLGInternalPassDepth++;
    @try {
        BOOL isDark = (rootView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);

        // 1. 保持根容器透明，直接透出 iOS 26/27 系统原生键盘背景（跟苹果官方背景 100% 一致，不叠多余色块）
        [self clearAncestorsBackgroundFromPanel:panel upToRoot:rootView];

        // 2. 收集该面板内的全部按键（绝不碰顶部 WBTopBar 和底部栏）
        NSArray<WTLGKeyCandidate *> *keys = [WTLGKeyboardClassifier collectKeysInPanel:panel mode:mode];
        CGFloat panelW = panel.bounds.size.width;

        for (WTLGKeyCandidate *item in keys) {
            UIView *keyView = item.view;
            if (!keyView) continue;

            // 3. 将 5 列精确均分（保留原有行高与垂直间距，不动其他布局）
            [self applyEqualFiveColumnFrameToKeyView:keyView panelWidth:panelW];

            // 4. 应用苹果官方按键颜色、连续圆角并彻底清除白色阴影（无双层框、绝不隐藏任何图标）
            [self styleKeyView:keyView role:item.role isDark:isDark];
        }
    } @finally {
        gWTLGInternalPassDepth--;
    }
}

#pragma mark - Transparent Native Backdrop

- (void)clearAncestorsBackgroundFromPanel:(UIView *)panel upToRoot:(UIView *)rootView {
    // 若残留旧版托管背板视图则移除
    UIView *oldBackdrop = [rootView viewWithTag:kWTLGBackdropViewTag];
    if (oldBackdrop) {
        [oldBackdrop removeFromSuperview];
    }

    // 仅清空键盘主容器链路上的纯色背景，让系统原生的官方键盘玻璃底板自然透出
    UIView *cur = panel;
    while (cur) {
        cur.backgroundColor = [UIColor clearColor];
        if (cur == rootView) break;
        cur = cur.superview;
    }
}

#pragma mark - 5-Column Equal Width Layout

/// 将任意 x 坐标（已内缩 8pt）映射到 0..4 列索引（对原始布局与均分后布局完全幂等）
- (NSInteger)columnIndexForNormalizedX:(CGFloat)normX {
    if (normX < 0.188) return 0;
    if (normX < 0.395) return 1;
    if (normX < 0.605) return 2;
    if (normX < 0.812) return 3;
    return 4;
}

- (void)applyEqualFiveColumnFrameToKeyView:(UIView *)keyView panelWidth:(CGFloat)panelW {
    if (panelW < 200.0) return;

    CGRect f = keyView.frame;
    if (f.size.width < 20.0) return;

    CGFloat insetX = MIN(8.0, f.size.width * 0.2);
    NSInteger startCol = [self columnIndexForNormalizedX:(CGRectGetMinX(f) + insetX) / panelW];
    NSInteger endCol   = [self columnIndexForNormalizedX:(CGRectGetMaxX(f) - insetX) / panelW];
    if (endCol < startCol) endCol = startCol;

    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    CGFloat margin = cfg.horizontalOuterMargin;
    CGFloat gap    = cfg.horizontalKeyGap;
    CGFloat colW   = (panelW - margin * 2.0 - gap * 4.0) / 5.0;

    CGFloat newX = margin + startCol * (colW + gap);
    NSInteger span = (endCol - startCol) + 1;
    CGFloat newW = span * colW + (span - 1) * gap;

    // 像素对齐到屏幕 scale，避免发虚
    CGFloat scale = UIScreen.mainScreen.scale;
    newX = round(newX * scale) / scale;
    newW = round(newW * scale) / scale;

    if (fabs(f.origin.x - newX) > 0.25 || fabs(f.size.width - newW) > 0.25) {
        f.origin.x = newX;
        f.size.width = newW;
        keyView.frame = f;
    }

    // 同步按键内部文字、图标、符号滚动列表的宽度，确保完全居中对齐
    [self syncInternalSubviewsLayoutForKeyView:keyView];
}

- (void)syncInternalSubviewsLayoutForKeyView:(UIView *)keyView {
    CGFloat w = keyView.bounds.size.width;
    CGFloat h = keyView.bounds.size.height;

    for (UIView *sub in keyView.subviews) {
        if (sub.tag == kWTLGKeyCapViewTag) continue;

        NSString *cls = NSStringFromClass([sub class]);
        if ([sub isKindOfClass:[UILabel class]]) {
            CGRect lf = sub.frame;
            lf.origin.x = 0.0;
            lf.size.width = w;
            sub.frame = lf;
        } else if ([sub isKindOfClass:[UIImageView class]]) {
            // 保留图标本身（绝不修改 alpha），仅居中对齐到新按键宽度
            if (sub.frame.size.width >= w * 0.65 || fabs(sub.frame.size.height - h) < 2.0) {
                sub.frame = CGRectMake(0.0, 0.0, w, h);
            } else {
                sub.center = CGPointMake(w * 0.5, h * 0.5);
            }
        } else if ([cls isEqualToString:@"WBSymbolListView"]) {
            sub.frame = keyView.bounds;
            sub.layer.cornerRadius = [WTLGConfig sharedConfig].keyCornerRadius;
            sub.layer.cornerCurve = kCACornerCurveContinuous;
            sub.layer.masksToBounds = YES;
            sub.backgroundColor = [UIColor clearColor];
            for (UIView *arrange in sub.subviews) {
                CGRect af = arrange.frame;
                af.origin.x = 0.0;
                af.size.width = w;
                arrange.frame = af;
                for (UIView *cell in arrange.subviews) {
                    CGRect cf = cell.frame;
                    cf.origin.x = 0.0;
                    cf.size.width = w;
                    cell.frame = cf;
                }
            }
        }
    }
}

#pragma mark - Clean Official Key Appearance (No Double Border, No White Shadow)

- (void)styleKeyView:(UIView *)keyView role:(WTLGKeyRole)role isDark:(BOOL)isDark {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    objc_setAssociatedObject(keyView, kWTLGKeyRoleAssocKey, @(role), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // 1. 清除原按键自身的边框、纯色底和白色阴影
    keyView.backgroundColor = [UIColor clearColor];
    keyView.clipsToBounds = NO;
    [self neutralizeOriginalLayer:keyView.layer];

    // 隐藏微信输入法自带的纯绘制背景子图层（无 delegate 的 CALayer / CAShapeLayer），杜绝双层边框
    for (CALayer *sublayer in keyView.layer.sublayers) {
        if (sublayer.delegate == nil) {
            sublayer.hidden = YES;
            [self neutralizeOriginalLayer:sublayer];
        } else if ([sublayer.delegate isKindOfClass:[UIView class]]) {
            UIView *sv = (UIView *)sublayer.delegate;
            if (sv.tag != kWTLGKeyCapViewTag) {
                [self neutralizeOriginalLayer:sublayer];
            }
        }
    }

    // 2. 用 1:1 贴合按键尺寸的单层 keyCap 绘制苹果官方底色 + 连续圆角 + 极细黑影（无内缩、无边框）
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

    keyCap.frame = keyView.bounds;
    keyCap.layer.cornerRadius = cfg.keyCornerRadius;

    BOOL highlighted = ([keyView isKindOfClass:[UIControl class]] && ((UIControl *)keyView).highlighted);
    [self applyKeyCapAppearance:keyCap role:role isDark:isDark highlighted:highlighted];

    // 3. 清除文字残留白色阴影，保证蓝色强调键文字纯白清晰
    for (UIView *sub in keyView.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) {
            UILabel *lbl = (UILabel *)sub;
            lbl.shadowColor = nil;
            lbl.shadowOffset = CGSizeZero;
            if (role == WTLGKeyRoleAccent) {
                lbl.alpha = 1.0;
                lbl.textColor = [UIColor whiteColor];
            } else {
                lbl.textColor = isDark ? [UIColor colorWithWhite:1.0 alpha:0.96] : [UIColor colorWithWhite:0.0 alpha:0.92];
            }
        }
    }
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
    keyCap.layer.borderWidth = 0.0;
    keyCap.layer.borderColor = NULL;

    // 苹果官方底部 1pt 清晰深色投影（保留官方质感，绝无白色阴影）
    keyCap.layer.shadowColor = [cfg keyDropShadowColorForDark:isDark].CGColor;
    keyCap.layer.shadowOpacity = (float)[cfg keyDropShadowOpacityForDark:isDark];
    keyCap.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    keyCap.layer.shadowRadius = isDark ? 0.4 : 0.35;
    keyCap.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:keyCap.bounds cornerRadius:keyCap.layer.cornerRadius].CGPath;
}

- (void)neutralizeOriginalLayer:(CALayer *)layer {
    if (!layer) return;
    WTLGSetLayerBlockShadow(layer, YES);
    layer.shadowOpacity = 0.0f;
    layer.shadowColor = NULL;
    layer.shadowRadius = 0.0;
    layer.shadowOffset = CGSizeZero;
    layer.borderWidth = 0.0;
    layer.borderColor = NULL;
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

@end

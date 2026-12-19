#import "WTLGStyler.h"
#import "WTLGKeyboardClassifier.h"
#import "WTLGReturnIcons.h"
#import <objc/runtime.h>
#import <objc/message.h>

const NSInteger kWTLGBackdropViewTag = 0x57544C01;
const NSInteger kWTLGKeyCapViewTag   = 0x57544C02;
const NSInteger kWTLGReturnIconTag   = 0x57544C04;

static const void *kWTLGPendingScheduleAssocKey = &kWTLGPendingScheduleAssocKey;
static const void *kWTLGOrigFontSizeAssocKey    = &kWTLGOrigFontSizeAssocKey;
static const void *kWTLGReturnTitleAssocKey     = &kWTLGReturnTitleAssocKey;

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

#pragma mark - Panel & Role Queries (for native WBKeyView hooks)

- (BOOL)isKeyViewInTargetPanel:(UIView *)keyView outRole:(WTLGKeyRole *)outRole {
    if (!keyView || !keyView.superview) return NO;
    UIView *panel = keyView.superview;
    NSString *panelCls = NSStringFromClass([panel class]);

    // 快速判断：是否在 T9 面板内
    BOOL isT9 = ([panelCls rangeOfString:@"T9" options:NSCaseInsensitiveSearch].location != NSNotFound);
    BOOL isTarget = isT9;

    if (!isTarget && [panelCls hasPrefix:@"WB"] && [panelCls rangeOfString:@"Panel" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        // 检查是否为数字面板（含 0-9 且不含 QWERTY）
        NSMutableSet<NSString *> *digits = [NSMutableSet set];
        NSMutableSet<NSString *> *letters = [NSMutableSet set];
        for (UIView *sub in panel.subviews) {
            if (sub.hidden || sub.alpha < 0.05) continue;
            for (UIView *child in sub.subviews) {
                if ([child isKindOfClass:[UILabel class]]) {
                    NSString *t = [((UILabel *)child).text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (t.length == 1) {
                        unichar c = [t characterAtIndex:0];
                        if (c >= '0' && c <= '9') [digits addObject:t];
                        else if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) [letters addObject:[t uppercaseString]];
                    }
                }
            }
        }
        if (digits.count >= 8 && letters.count < 6) {
            isTarget = YES;
        }
    }

    if (!isTarget) return NO;
    if (outRole) {
        *outRole = [self roleForKeyView:keyView];
    }
    return YES;
}

- (WTLGKeyRole)roleForKeyView:(UIView *)keyView {
    if (!keyView) return WTLGKeyRoleIgnore;
    NSString *clsName = NSStringFromClass([keyView class]);

    if ([clsName isEqualToString:@"WBReturnKeyView"]) {
        NSString *title = [self currentReturnTitleForKeyView:keyView];
        if ([title isEqualToString:@"换行"]) {
            return WTLGKeyRoleSecondary;
        }
        return WTLGKeyRoleAccent;
    }
    if ([clsName isEqualToString:@"WBNewlineKeyView"]) {
        return WTLGKeyRoleSecondary;
    }
    for (UIView *sub in keyView.subviews) {
        if ([NSStringFromClass([sub class]) isEqualToString:@"WBSymbolListView"]) {
            return WTLGKeyRoleSecondary;
        }
    }

    NSString *text = @"";
    for (UIView *sub in keyView.subviews) {
        if ([sub isKindOfClass:[UILabel class]] && ((UILabel *)sub).text.length > 0) {
            text = ((UILabel *)sub).text;
            break;
        }
    }
    NSString *upper = [[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
    NSSet<NSString *> *secondaryTitles = [NSSet setWithObjects:@"符号", @"123", @"重输", @"换行", @"返回", @"中/英", @"中", @"英", @"EN", nil];
    if ([secondaryTitles containsObject:upper]) {
        return WTLGKeyRoleSecondary;
    }

    CGFloat panelW = keyView.superview ? keyView.superview.bounds.size.width : 0;
    if (panelW > 100.0) {
        // 宽空格键（跨 2 列）-> 主按键
        if (keyView.frame.size.width > panelW * 0.30) {
            return WTLGKeyRolePrimary;
        }
        CGFloat midX = CGRectGetMidX(keyView.frame);
        if (midX < panelW * 0.19 || midX > panelW * 0.81) {
            return WTLGKeyRoleSecondary;
        }
    }
    return WTLGKeyRolePrimary;
}

#pragma mark - Main Style Pass

- (void)applyStyleToRootView:(UIView *)rootView {
    if (!rootView || CGRectIsEmpty(rootView.bounds) || ![WTLGConfig sharedConfig].enabled) {
        return;
    }

    // 1. 全局把微信绿转为苹果蓝（含 Logo、工具栏红/绿点、状态图标等）
    [self recolorWeChatGreenToAppleBlueInView:rootView];

    // 2. 定位九宫格拼音 / 数字面板
    WTLGKeyboardMode mode = WTLGKeyboardModeOther;
    UIView *panel = [WTLGKeyboardClassifier findActiveKeyPanelInRootView:rootView outMode:&mode];
    if (!panel || mode == WTLGKeyboardModeOther) {
        return;
    }

    BOOL isDark = (rootView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);

    // 3. 保持键盘主容器透明，透出 iOS 27 原生液态玻璃底板
    [self clearAncestorsBackgroundFromPanel:panel upToRoot:rootView];

    // 4. 遍历面板内按键：5 列均分 + 键帽字号微缩 + 回车键图标 + 左侧符号栏底色同步
    NSArray<WTLGKeyCandidate *> *keys = [WTLGKeyboardClassifier collectKeysInPanel:panel mode:mode];
    CGFloat panelW = panel.bounds.size.width;

    for (WTLGKeyCandidate *item in keys) {
        UIView *keyView = item.view;
        if (!keyView) continue;

        // 清理可能残留的旧版伪造 keyCap
        UIView *oldCap = [keyView viewWithTag:kWTLGKeyCapViewTag];
        if (oldCap) [oldCap removeFromSuperview];

        // 5 列精确均分（仅调整 X 轴，Y 轴高度完全保留）
        [self applyEqualFiveColumnFrameToKeyView:keyView panelWidth:panelW isDark:isDark];

        // 键帽字号微缩（不影响回车键图标）
        if ([NSStringFromClass([keyView class]) isEqualToString:@"WBReturnKeyView"]) {
            [self updateReturnIconForKeyView:keyView titleOverride:nil];
        } else {
            [self applyCompactKeycapFontToKeyView:keyView];
        }
    }
}

- (void)clearAncestorsBackgroundFromPanel:(UIView *)panel upToRoot:(UIView *)rootView {
    UIView *oldBackdrop = [rootView viewWithTag:kWTLGBackdropViewTag];
    if (oldBackdrop) [oldBackdrop removeFromSuperview];

    UIView *cur = panel;
    while (cur) {
        cur.backgroundColor = [UIColor clearColor];
        if (cur == rootView) break;
        cur = cur.superview;
    }
}

#pragma mark - 5-Column Equal Width Layout (X-axis only)

- (NSInteger)columnIndexForNormalizedX:(CGFloat)normX {
    if (normX < 0.188) return 0;
    if (normX < 0.395) return 1;
    if (normX < 0.605) return 2;
    if (normX < 0.812) return 3;
    return 4;
}

- (void)applyEqualFiveColumnFrameToKeyView:(UIView *)keyView panelWidth:(CGFloat)panelW isDark:(BOOL)isDark {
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

    CGFloat scale = UIScreen.mainScreen.scale;
    newX = round(newX * scale) / scale;
    newW = round(newW * scale) / scale;

    if (fabs(f.origin.x - newX) > 0.25 || fabs(f.size.width - newW) > 0.25) {
        f.origin.x = newX;
        f.size.width = newW;
        keyView.frame = f;
    }

    // 同步按键内部文字、图标、符号滚动列表的宽度（保持居中）
    CGFloat w = keyView.bounds.size.width;
    CGFloat h = keyView.bounds.size.height;

    for (UIView *sub in keyView.subviews) {
        if (sub.tag == kWTLGReturnIconTag) continue;
        NSString *cls = NSStringFromClass([sub class]);

        if ([sub isKindOfClass:[UILabel class]]) {
            CGRect lf = sub.frame;
            lf.origin.x = 0.0;
            lf.size.width = w;
            sub.frame = lf;
        } else if ([sub isKindOfClass:[UIImageView class]]) {
            if (sub.frame.size.width >= w * 0.65 || fabs(sub.frame.size.height - h) < 2.0) {
                sub.frame = CGRectMake(0.0, 0.0, w, h);
            } else {
                sub.center = CGPointMake(w * 0.5, h * 0.5);
            }
        } else if ([cls isEqualToString:@"WBSymbolListView"]) {
            sub.frame = keyView.bounds;
            sub.layer.cornerRadius = cfg.keyCornerRadius;
            sub.layer.cornerCurve = kCACornerCurveContinuous;
            sub.layer.masksToBounds = YES;
            sub.backgroundColor = [cfg secondaryKeyFillColorForDark:isDark highlighted:NO];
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

#pragma mark - Compact Keycap Font Size (Requirement #8)

- (void)applyCompactKeycapFontToKeyView:(UIView *)keyView {
    CGFloat delta = [WTLGConfig sharedConfig].keycapFontSizeDelta;
    if (fabs(delta) < 0.1) return;

    for (UIView *sub in keyView.subviews) {
        if (![sub isKindOfClass:[UILabel class]]) continue;
        UILabel *lbl = (UILabel *)sub;
        if (!lbl.font) continue;

        NSNumber *origSizeNum = objc_getAssociatedObject(lbl, kWTLGOrigFontSizeAssocKey);
        if (!origSizeNum) {
            origSizeNum = @(lbl.font.pointSize);
            objc_setAssociatedObject(lbl, kWTLGOrigFontSizeAssocKey, origSizeNum, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGFloat targetSize = MAX(11.0, origSizeNum.doubleValue + delta);
        if (fabs(lbl.font.pointSize - targetSize) > 0.2) {
            lbl.font = [lbl.font fontWithSize:targetSize];
        }
    }
}

#pragma mark - Return Key PNG Icons (Requirement #6)

- (NSString *)currentReturnTitleForKeyView:(UIView *)returnKeyView {
    NSString *cached = objc_getAssociatedObject(returnKeyView, kWTLGReturnTitleAssocKey);
    SEL mainTextSel = NSSelectorFromString(@"mainTextForCurrentState");
    if ([returnKeyView respondsToSelector:mainTextSel]) {
        id result = ((id (*)(id, SEL))objc_msgSend)(returnKeyView, mainTextSel);
        if ([result isKindOfClass:[NSString class]] && ((NSString *)result).length > 0) {
            objc_setAssociatedObject(returnKeyView, kWTLGReturnTitleAssocKey, result, OBJC_ASSOCIATION_COPY_NONATOMIC);
            return (NSString *)result;
        }
    }
    for (UIView *sub in returnKeyView.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)sub).text;
            if (t.length > 0) {
                objc_setAssociatedObject(returnKeyView, kWTLGReturnTitleAssocKey, t, OBJC_ASSOCIATION_COPY_NONATOMIC);
                return t;
            }
        }
    }
    return cached ?: @"";
}

- (void)updateReturnIconForKeyView:(UIView *)returnKeyView titleOverride:(NSString *)titleOverride {
    if (!returnKeyView) return;
    if (titleOverride.length > 0) {
        objc_setAssociatedObject(returnKeyView, kWTLGReturnTitleAssocKey, titleOverride, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    NSString *title = titleOverride.length > 0 ? titleOverride : [self currentReturnTitleForKeyView:returnKeyView];
    UIImage *icon = WTLGReturnIconForTitle(title);

    UIImageView *iconView = (UIImageView *)[returnKeyView viewWithTag:kWTLGReturnIconTag];
    if (!icon) {
        if (iconView) iconView.hidden = YES;
        for (UIView *sub in returnKeyView.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) sub.hidden = NO;
        }
        return;
    }

    // 隐藏原文字标签，显示对应名称的 PNG 图标
    for (UIView *sub in returnKeyView.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) {
            sub.hidden = YES;
        }
    }

    if (![iconView isKindOfClass:[UIImageView class]]) {
        iconView = [[UIImageView alloc] initWithImage:icon];
        iconView.tag = kWTLGReturnIconTag;
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        iconView.userInteractionEnabled = NO;
        [returnKeyView addSubview:iconView];
    } else {
        iconView.hidden = NO;
        iconView.image = icon;
    }

    CGFloat iconSide = MIN(26.0, MIN(returnKeyView.bounds.size.width, returnKeyView.bounds.size.height) * 0.46);
    iconView.frame = CGRectMake((returnKeyView.bounds.size.width - iconSide) * 0.5,
                                (returnKeyView.bounds.size.height - iconSide) * 0.5,
                                iconSide, iconSide);

    BOOL isDark = (returnKeyView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    WTLGKeyRole role = [self roleForKeyView:returnKeyView];
    if (role == WTLGKeyRoleAccent) {
        iconView.tintColor = [UIColor whiteColor];
    } else {
        iconView.tintColor = isDark ? [UIColor whiteColor] : [UIColor colorWithWhite:0.0 alpha:0.88];
    }
    [returnKeyView bringSubviewToFront:iconView];
}

#pragma mark - Candidate Official Black/White Color (Requirement #4)

- (void)applyOfficialCandidateStyleToCell:(UIView *)cell {
    if (!cell) return;
    BOOL isDark = (cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *targetColor = [[WTLGConfig sharedConfig] candidateTextColorForDark:isDark];

    // 处理聚焦背景层（若为微信绿则替换为苹果淡灰）
    SEL bgLayerSel = NSSelectorFromString(@"backgroundLayer");
    if ([cell respondsToSelector:bgLayerSel]) {
        id layerObj = ((id (*)(id, SEL))objc_msgSend)(cell, bgLayerSel);
        if ([layerObj isKindOfClass:[CALayer class]]) {
            CALayer *bgLayer = (CALayer *)layerObj;
            if (bgLayer.backgroundColor) {
                UIColor *bgCol = [UIColor colorWithCGColor:bgLayer.backgroundColor];
                if (WTLGIsWeChatGreen(bgCol)) {
                    bgLayer.backgroundColor = [[WTLGConfig sharedConfig] candidateHighlightBgForDark:isDark].CGColor;
                }
            }
        }
    }

    // 处理候选字文本颜色（将微信绿首候选字改为苹果官方纯黑/纯白）
    UILabel *label = nil;
    if ([cell respondsToSelector:@selector(textLabel)]) {
        id l = ((id (*)(id, SEL))objc_msgSend)(cell, @selector(textLabel));
        if ([l isKindOfClass:[UILabel class]]) label = (UILabel *)l;
    }
    if (!label) {
        for (UIView *sub in cell.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) {
                label = (UILabel *)sub;
                break;
            }
        }
    }
    if (!label) return;

    if (label.attributedText.length > 0) {
        NSMutableAttributedString *mut = [label.attributedText mutableCopy];
        __block BOOL changed = NO;
        [mut enumerateAttribute:NSForegroundColorAttributeName
                        inRange:NSMakeRange(0, mut.length)
                        options:0
                     usingBlock:^(id value, NSRange range, __unused BOOL *stop) {
            if ([value isKindOfClass:[UIColor class]] && WTLGIsWeChatGreen((UIColor *)value)) {
                [mut addAttribute:NSForegroundColorAttributeName value:targetColor range:range];
                changed = YES;
            }
        }];
        if (changed) {
            label.attributedText = mut;
        }
    }
    if (WTLGIsWeChatGreen(label.textColor)) {
        label.textColor = targetColor;
    }
}

#pragma mark - Logo & Global WeChat Green -> Apple Blue (Requirements #5 & #7)

- (void)applyAppleBlueToLogoButton:(UIButton *)logoButton {
    if (![logoButton isKindOfClass:[UIButton class]]) return;
    BOOL isDark = (logoButton.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *appleBlue = [[WTLGConfig sharedConfig] appleBlueColorForDark:isDark];

    logoButton.tintColor = appleBlue;
    UIControlState states[] = { UIControlStateNormal, UIControlStateHighlighted, UIControlStateSelected };
    for (int i = 0; i < 3; i++) {
        UIImage *img = [logoButton imageForState:states[i]];
        if (img && img.renderingMode != UIImageRenderingModeAlwaysTemplate) {
            [logoButton setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:states[i]];
        }
    }
    if (logoButton.imageView) {
        logoButton.imageView.tintColor = appleBlue;
        if (logoButton.imageView.image && logoButton.imageView.image.renderingMode != UIImageRenderingModeAlwaysTemplate) {
            logoButton.imageView.image = [logoButton.imageView.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
}

- (void)recolorWeChatGreenToAppleBlueInView:(UIView *)rootView {
    if (!rootView) return;
    BOOL isDark = (rootView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *appleBlue = [[WTLGConfig sharedConfig] appleBlueColorForDark:isDark];
    [self recolorGreenRecursive:rootView appleBlue:appleBlue depth:0];
}

- (void)recolorGreenRecursive:(UIView *)view appleBlue:(UIColor *)appleBlue depth:(NSInteger)depth {
    if (!view || depth > 8) return;
    if (view.tag == kWTLGReturnIconTag) return;

    if (WTLGIsWeChatGreen(view.backgroundColor)) {
        view.backgroundColor = appleBlue;
    }
    if (WTLGIsWeChatGreen(view.tintColor)) {
        view.tintColor = appleBlue;
    }
    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *lbl = (UILabel *)view;
        // 候选词条内的绿字交给 applyOfficialCandidateStyleToCell 转为黑/白，其余绿字转苹果蓝
        BOOL insideCandidate = ([NSStringFromClass([view.superview class]) isEqualToString:@"WBCandidateCell"]);
        if (!insideCandidate && WTLGIsWeChatGreen(lbl.textColor)) {
            lbl.textColor = appleBlue;
        }
    } else if ([view isKindOfClass:[UIButton class]]) {
        UIButton *btn = (UIButton *)view;
        NSString *cls = NSStringFromClass([btn class]);
        // 识别左上角微信输入法 Logo 按钮（34x34 WBButton，位于 WBMainInputView 顶层）
        if ([cls isEqualToString:@"WBButton"] &&
            fabs(btn.frame.size.width - 34.0) < 6.0 &&
            fabs(btn.frame.size.height - 34.0) < 6.0 &&
            btn.frame.origin.x < 30.0) {
            [self applyAppleBlueToLogoButton:btn];
        }
    }

    for (UIView *sub in view.subviews) {
        [self recolorGreenRecursive:sub appleBlue:appleBlue depth:depth + 1];
    }
}

@end

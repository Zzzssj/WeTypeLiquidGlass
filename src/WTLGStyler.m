#import "WTLGStyler.h"
#import "WTLGKeyboardClassifier.h"
#import "WTLGReturnIcons.h"
#import <objc/runtime.h>
#import <objc/message.h>

const NSInteger kWTLGBackdropViewTag = 0x57544C01;
const NSInteger kWTLGKeyCapViewTag   = 0x57544C02;
const NSInteger kWTLGReturnIconTag   = 0x57544C04;
const NSInteger kWTLGKeyGlassTag     = 0x57544C05;

static const void *kWTLGPendingScheduleAssocKey = &kWTLGPendingScheduleAssocKey;
static const void *kWTLGOrigFontSizeAssocKey    = &kWTLGOrigFontSizeAssocKey;
static const void *kWTLGReturnTitleAssocKey     = &kWTLGReturnTitleAssocKey;
static const void *kWTLGReturnActiveAssocKey    = &kWTLGReturnActiveAssocKey;
static const void *kWTLGLogoOrigImageAssocKey   = &kWTLGLogoOrigImageAssocKey;
static const void *kWTLGGlassDarkStateAssocKey  = &kWTLGGlassDarkStateAssocKey;

BOOL WTLGHasNativeGlassEffect(void) {
    static BOOL supported = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        supported = (NSClassFromString(@"UIGlassEffect") != nil);
    });
    return supported;
}

static UIVisualEffect * _Nullable WTLGCreateNativeKeyGlassEffect(BOOL isDark) {
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    if (!glassCls) return nil;
    @try {
        id effect = nil;
        SEL styleSel = NSSelectorFromString(@"effectWithStyle:");
        if ([glassCls respondsToSelector:styleSel]) {
            // 0 = UIGlassEffectStyleRegular（真·液态玻璃光学折射与边缘高光）
            effect = ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassCls, styleSel, 0);
        } else {
            effect = [[glassCls alloc] init];
        }
        if ([effect isKindOfClass:[UIVisualEffect class]]) {
            SEL setTintSel = NSSelectorFromString(@"setTintColor:");
            if ([effect respondsToSelector:setTintSel]) {
                // 浅色：极纯净冷雪白光学 tint（微信里高亮纯白不偏黄，App Store 里 GPU 实时折射透出彩光）
                // 深色：轻透玻璃白阶 tint（自然融入深色液态玻璃底板）
                UIColor *tint = isDark
                    ? [UIColor colorWithWhite:1.0 alpha:0.10]
                    : [UIColor colorWithRed:0.992 green:0.996 blue:1.0 alpha:0.72];
                ((void (*)(id, SEL, UIColor *))objc_msgSend)(effect, setTintSel, tint);
            }
            return (UIVisualEffect *)effect;
        }
    } @catch (__unused NSException *ex) {
    }
    return nil;
}

__weak static UIInputViewController *gWTLGActiveInputVC = nil;

void WTLGSetActiveInputViewController(UIInputViewController * _Nullable vc) {
    if (vc) gWTLGActiveInputVC = vc;
}

BOOL WTLGIsDarkAppearance(UIView * _Nullable view) {
    if (view && view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        return YES;
    }
    UIInputViewController *vc = gWTLGActiveInputVC;
    if (vc) {
        if (vc.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return YES;
        }
        if (vc.view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return YES;
        }
        if (vc.textDocumentProxy.keyboardAppearance == UIKeyboardAppearanceDark) {
            return YES;
        }
    }
    return NO;
}

static id WTLGCallObjGetter(id obj, SEL sel) {
    if (!obj || !sel || ![obj respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel);
}

/// 读取 WeType 原生键名（key.item.config.name），例如 "SYMB", "123", "T9_123", "DEL", "SPACE", "RETURN"
static NSString *WTLGNativeKeyName(UIView *keyView) {
    id item = WTLGCallObjGetter(keyView, NSSelectorFromString(@"item"));
    id config = WTLGCallObjGetter(item, NSSelectorFromString(@"config"));
    id name = WTLGCallObjGetter(config, NSSelectorFromString(@"name"));
    if (![name isKindOfClass:[NSString class]]) return nil;
    NSString *v = [[((NSString *)name) stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"[]"]] uppercaseString];
    if ([v hasPrefix:@"KEY_"]) {
        v = [v substringFromIndex:4];
    }
    return v;
}

/// 像素级绿转苹果蓝：保留白底与抗锯齿边缘，仅将绿色笔画替换为苹果蓝
static UIImage *WTLGRecolorGreenPixelsToAppleBlue(UIImage *source, BOOL isDark) {
    if (!source || !source.CGImage) return source;

    CGImageRef cgImg = source.CGImage;
    size_t width = CGImageGetWidth(cgImg);
    size_t height = CGImageGetHeight(cgImg);
    if (width == 0 || height == 0 || width > 512 || height > 512) return source;

    size_t bytesPerRow = width * 4;
    unsigned char *pixels = calloc(height * bytesPerRow, sizeof(unsigned char));
    if (!pixels) return source;

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixels, width, height, 8, bytesPerRow, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    if (!ctx) {
        CGColorSpaceRelease(cs);
        free(pixels);
        return source;
    }

    CGContextDrawImage(ctx, CGRectMake(0, 0, width, height), cgImg);

    // 基于 WeType 4.0.4 WBColor.json 实测品牌绿 #23C891 (35, 200, 145)
    // 通过反解每个像素的连续抗锯齿覆盖率 m ∈ [0, 1]，使用 Porter-Duff 亚像素合成，彻底消除蓝色边缘锯齿！
    double fgR = isDark ? 10.0  : 0.0;
    double fgG = isDark ? 132.0 : 122.0;
    double fgB = 255.0;

    for (size_t i = 0; i < width * height; i++) {
        unsigned char *p = pixels + i * 4;
        unsigned char a = p[3];
        if (a < 2) continue;

        double circleA = a / 255.0;
        double r = MIN(255.0, p[0] / circleA);
        double g = MIN(255.0, p[1] / circleA);
        double b = MIN(255.0, p[2] / circleA);

        // 反解绿色 P 笔画的连续覆盖率 m（白底 r=255 -> m=0；纯品牌绿 r=35 -> m=1）
        double m = 0.0;
        if (g >= r) {
            m = (255.0 - r) / (255.0 - 35.0);
            if (m < 0.0) m = 0.0;
            if (m > 1.0) m = 1.0;
        }

        // 深色模式背景为与右侧按钮完全一致的 rgba(255,255,255,0.20)，浅色模式保留纯白圆底
        double bgA = isDark ? (0.20 * circleA) : circleA;
        double bgR = 255.0, bgG = 255.0, bgB = 255.0;

        double fgA = m * circleA;
        double outA = fgA + bgA * (1.0 - fgA);
        if (outA < 0.001) {
            p[0] = p[1] = p[2] = p[3] = 0;
            continue;
        }

        double outR = (fgR * fgA + bgR * bgA * (1.0 - fgA)) / outA;
        double outG = (fgG * fgA + bgG * bgA * (1.0 - fgA)) / outA;
        double outB = (fgB * fgA + bgB * bgA * (1.0 - fgA)) / outA;

        // 写回预乘 RGBA
        p[0] = (unsigned char)MIN(255.0, round(outR * outA));
        p[1] = (unsigned char)MIN(255.0, round(outG * outA));
        p[2] = (unsigned char)MIN(255.0, round(outB * outA));
        p[3] = (unsigned char)MIN(255.0, round(outA * 255.0));
    }

    CGImageRef outCG = CGBitmapContextCreateImage(ctx);
    UIImage *result = outCG ? [UIImage imageWithCGImage:outCG scale:source.scale orientation:source.imageOrientation] : source;
    if (outCG) CGImageRelease(outCG);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    free(pixels);

    return [result imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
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

#pragma mark - Panel & Role Queries (Native Key Name Based)

- (BOOL)isKeyViewInTargetPanel:(UIView *)keyView outRole:(WTLGKeyRole *)outRole {
    if (!keyView || !keyView.superview) return NO;
    UIView *panel = keyView.superview;
    NSString *panelCls = NSStringFromClass([panel class]);

    BOOL isT9 = ([panelCls rangeOfString:@"T9" options:NSCaseInsensitiveSearch].location != NSNotFound);
    BOOL isSymbolPanel = NO;
    UIView *anc = panel;
    for (int i = 0; i < 4 && anc; i++) {
        NSString *ancCls = NSStringFromClass([anc class]);
        if ([ancCls rangeOfString:@"SymbolPanel" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [ancCls isEqualToString:@"WBSymbolTab"]) {
            isSymbolPanel = YES;
            break;
        }
        anc = anc.superview;
    }

    BOOL isTarget = (isT9 || isSymbolPanel);

    if (!isTarget && [panelCls hasPrefix:@"WB"] && [panelCls rangeOfString:@"Panel" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        NSMutableSet<NSString *> *digits = [NSMutableSet set];
        NSMutableSet<NSString *> *letters = [NSMutableSet set];
        NSMutableSet<NSString *> *symbols = [NSMutableSet set];
        NSSet<NSString *> *symbolProbe = [NSSet setWithObjects:@";", @"#", @"%", @"&", @"^", @"*", @"+", @"=", @"~", @"(", @")", nil];
        for (UIView *sub in panel.subviews) {
            if (sub.hidden || sub.alpha < 0.05) continue;
            for (UIView *child in sub.subviews) {
                if ([child isKindOfClass:[UILabel class]]) {
                    NSString *t = [((UILabel *)child).text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (t.length == 1) {
                        unichar c = [t characterAtIndex:0];
                        if (c >= '0' && c <= '9') [digits addObject:t];
                        else if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) [letters addObject:[t uppercaseString]];
                        else if ([symbolProbe containsObject:t]) [symbols addObject:t];
                    }
                }
            }
        }
        // 数字面板 或 符号面板（均排除 26 键 QWERTY 字母面板）
        if ((digits.count >= 8 || symbols.count >= 4) && letters.count < 6) {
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
        NSNumber *activeNum = objc_getAssociatedObject(keyView, kWTLGReturnActiveAssocKey);
        if (activeNum) {
            return activeNum.boolValue ? WTLGKeyRoleAccent : WTLGKeyRoleSecondary;
        }
        return WTLGKeyRoleSecondary;
    }
    if ([clsName isEqualToString:@"WBNewlineKeyView"]) {
        return WTLGKeyRoleSecondary;
    }
    for (UIView *sub in keyView.subviews) {
        if ([NSStringFromClass([sub class]) isEqualToString:@"WBSymbolListView"]) {
            return WTLGKeyRoleSecondary;
        }
    }

    // 优先使用 WeType 原生键名（首帧即可 100% 精准命中，杜绝初始化变白、点击变灰）
    NSString *nativeName = WTLGNativeKeyName(keyView);
    CGFloat panelW = keyView.superview ? keyView.superview.bounds.size.width : 0;
    if (nativeName.length > 0) {
        if ([nativeName isEqualToString:@"SPACE"] || [nativeName containsString:@"SPACE"]) {
            // 九宫格底部宽空格为主键；数字键盘右侧窄空格（t9_number.ini STYLE_GRAY）为功能键
            if (panelW > 100.0 && keyView.frame.size.width > 10.0 && CGRectGetMidX(keyView.frame) > panelW * 0.80) {
                return WTLGKeyRoleSecondary;
            }
            return WTLGKeyRolePrimary;
        }
        static NSSet<NSString *> *secondaryNames = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            secondaryNames = [NSSet setWithObjects:
                @"SYMB", @"SYMBOL", @"SYMBOLS", @"123", @"T9_123", @"NUM", @"NUMBER",
                @"DEL", @"DELETE", @"BACKSPACE", @"NEWLINE", @"REINPUT", @"CLEAR",
                @"RETURN", @"ENTER", @"SWITCH", @"CHANGE", @"BACK", @"SHIFT", @"EMOTION", @"EMOJI",
                nil];
        });
        if ([secondaryNames containsObject:nativeName]) {
            return WTLGKeyRoleSecondary;
        }
        if ([nativeName containsString:@"DEL"] || [nativeName containsString:@"SYMB"] ||
            [nativeName containsString:@"123"] || [nativeName containsString:@"BACK"] ||
            [nativeName containsString:@"SWITCH"] || [nativeName containsString:@"CHANGE"]) {
            return WTLGKeyRoleSecondary;
        }
    }

    // 兜底：文案与列位置判定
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

    if (panelW > 100.0 && keyView.frame.size.width > 10.0) {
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

    [self recolorWeChatGreenToAppleBlueInView:rootView];

    WTLGKeyboardMode mode = WTLGKeyboardModeOther;
    UIView *panel = [WTLGKeyboardClassifier findActiveKeyPanelInRootView:rootView outMode:&mode];
    if (!panel || mode == WTLGKeyboardModeOther) {
        return;
    }

    BOOL isDark = WTLGIsDarkAppearance(rootView);
    [self clearAncestorsBackgroundFromPanel:panel upToRoot:rootView];

    NSArray<WTLGKeyCandidate *> *keys = [WTLGKeyboardClassifier collectKeysInPanel:panel mode:mode];
    CGFloat panelW = panel.bounds.size.width;

    for (WTLGKeyCandidate *item in keys) {
        UIView *keyView = item.view;
        if (!keyView) continue;

        // 清理可能残留的旧版伪造 keyCap
        UIView *oldCap = [keyView viewWithTag:kWTLGKeyCapViewTag];
        if (oldCap) [oldCap removeFromSuperview];

        // 强制应用苹果 iOS 27 连续圆角曲线（避免普通圆角在 12pt 下不够圆润）
        keyView.layer.cornerCurve = kCACornerCurveContinuous;
        for (CALayer *sublayer in keyView.layer.sublayers) {
            if (sublayer.cornerRadius > 1.0) {
                sublayer.cornerRadius = [WTLGConfig sharedConfig].keyCornerRadius;
                sublayer.cornerCurve = kCACornerCurveContinuous;
            }
        }

        [self applyEqualFiveColumnFrameToKeyView:keyView panelWidth:panelW isDark:isDark];

        if ([NSStringFromClass([keyView class]) isEqualToString:@"WBReturnKeyView"]) {
            NSNumber *activeNum = objc_getAssociatedObject(keyView, kWTLGReturnActiveAssocKey);
            [self updateReturnIconForKeyView:keyView isActiveBlue:activeNum.boolValue];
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

#pragma mark - Native iOS 27 UIGlassEffect Keycap (Scheme A)

- (void)syncNativeGlassForKeyView:(UIView *)keyView isAccentBlue:(BOOL)isAccentBlue isHighlighted:(BOOL)isHighlighted {
    if (!keyView || !WTLGHasNativeGlassEffect() || CGRectIsEmpty(keyView.bounds)) return;

    UIVisualEffectView *glassView = (UIVisualEffectView *)[keyView viewWithTag:kWTLGKeyGlassTag];
    if (isAccentBlue) {
        if (glassView) glassView.hidden = YES;
        return;
    }

    BOOL isDark = WTLGIsDarkAppearance(keyView);
    if (![glassView isKindOfClass:[UIVisualEffectView class]]) {
        UIVisualEffect *effect = WTLGCreateNativeKeyGlassEffect(isDark);
        if (!effect) return;
        glassView = [[UIVisualEffectView alloc] initWithEffect:effect];
        glassView.tag = kWTLGKeyGlassTag;
        glassView.userInteractionEnabled = NO;
        glassView.clipsToBounds = YES;
        glassView.layer.cornerCurve = kCACornerCurveContinuous;
        glassView.layer.cornerRadius = [WTLGConfig sharedConfig].keyCornerRadius;
        glassView.frame = keyView.bounds;
        objc_setAssociatedObject(glassView, kWTLGGlassDarkStateAssocKey, @(isDark), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [keyView insertSubview:glassView atIndex:0];
    } else {
        glassView.hidden = NO;
        NSNumber *prevDark = objc_getAssociatedObject(glassView, kWTLGGlassDarkStateAssocKey);
        if (!prevDark || prevDark.boolValue != isDark) {
            UIVisualEffect *effect = WTLGCreateNativeKeyGlassEffect(isDark);
            if (effect) {
                glassView.effect = effect;
                objc_setAssociatedObject(glassView, kWTLGGlassDarkStateAssocKey, @(isDark), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        if (!CGRectEqualToRect(glassView.frame, keyView.bounds)) {
            glassView.frame = keyView.bounds;
        }
        CGFloat r = [WTLGConfig sharedConfig].keyCornerRadius;
        if (fabs(glassView.layer.cornerRadius - r) > 0.1) {
            glassView.layer.cornerRadius = r;
        }
        if (keyView.subviews.firstObject != glassView) {
            [keyView sendSubviewToBack:glassView];
        }
    }

    // 按下态叠加一层柔和按压反馈，松开即恢复纯净液态玻璃
    if (isHighlighted) {
        glassView.contentView.backgroundColor = isDark
            ? [UIColor colorWithWhite:1.0 alpha:0.20]
            : [UIColor colorWithRed:0.78 green:0.81 blue:0.86 alpha:0.35];
    } else {
        glassView.contentView.backgroundColor = [UIColor clearColor];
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

    UIView *glassView = [keyView viewWithTag:kWTLGKeyGlassTag];
    if (glassView && !CGRectEqualToRect(glassView.frame, keyView.bounds)) {
        glassView.frame = keyView.bounds;
    }

    CGFloat w = keyView.bounds.size.width;
    CGFloat h = keyView.bounds.size.height;

    for (UIView *sub in keyView.subviews) {
        if (sub.tag == kWTLGReturnIconTag || sub.tag == kWTLGKeyGlassTag) continue;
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
            // 保持透明，只由外层 WBKeyView 绘制单层功能键底色，避免叠色比其他功能键深
            sub.backgroundColor = [UIColor clearColor];
            for (UIView *arrange in sub.subviews) {
                arrange.backgroundColor = [UIColor clearColor];
                CGRect af = arrange.frame;
                af.origin.x = 0.0;
                af.size.width = w;
                arrange.frame = af;
                for (UIView *cell in arrange.subviews) {
                    cell.backgroundColor = [UIColor clearColor];
                    CGRect cf = cell.frame;
                    cf.origin.x = 0.0;
                    cf.size.width = w;
                    cell.frame = cf;
                }
            }
        }
    }
}

#pragma mark - Unified Keycap Font Size

- (void)applyCompactKeycapFontToKeyView:(UIView *)keyView {
    CGFloat unifiedSize = [WTLGConfig sharedConfig].unifiedKeycapFontSize;
    if (unifiedSize < 10.0) return;

    for (UIView *sub in keyView.subviews) {
        if (![sub isKindOfClass:[UILabel class]]) continue;
        UILabel *lbl = (UILabel *)sub;
        if (!lbl.font) continue;

        NSNumber *origSizeNum = objc_getAssociatedObject(lbl, kWTLGOrigFontSizeAssocKey);
        if (!origSizeNum) {
            origSizeNum = @(lbl.font.pointSize);
            objc_setAssociatedObject(lbl, kWTLGOrigFontSizeAssocKey, origSizeNum, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // 忽略极小的角标/副标题文字（<=12.5pt）
        if (origSizeNum.doubleValue <= 12.5) continue;

        // 数字键盘的单个 0-9 大数字保持 19pt；其余仅缩小大于 15.0pt 的九宫格大字母，绝不放大功能区原有字号
        NSString *t = [lbl.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        BOOL isSingleDigit = (t.length == 1 && [t characterAtIndex:0] >= '0' && [t characterAtIndex:0] <= '9');
        CGFloat maxAllowed = isSingleDigit ? 19.0 : unifiedSize;
        CGFloat targetSize = MIN(origSizeNum.doubleValue, maxAllowed);

        if (fabs(lbl.font.pointSize - targetSize) > 0.2) {
            lbl.font = [lbl.font fontWithSize:targetSize];
        }
    }
}

#pragma mark - Return Key PNG Icons (Respects Active Blue vs Inactive Grey)

- (NSString *)currentReturnTitleForKeyView:(UIView *)returnKeyView {
    NSString *cached = objc_getAssociatedObject(returnKeyView, kWTLGReturnTitleAssocKey);
    id result = WTLGCallObjGetter(returnKeyView, NSSelectorFromString(@"mainTextForCurrentState"));
    if ([result isKindOfClass:[NSString class]] && ((NSString *)result).length > 0) {
        objc_setAssociatedObject(returnKeyView, kWTLGReturnTitleAssocKey, result, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return (NSString *)result;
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

- (void)updateReturnIconForKeyView:(UIView *)returnKeyView isActiveBlue:(BOOL)isActiveBlue {
    if (!returnKeyView) return;
    objc_setAssociatedObject(returnKeyView, kWTLGReturnActiveAssocKey, @(isActiveBlue), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSString *title = [self currentReturnTitleForKeyView:returnKeyView];
    UIImage *icon = WTLGReturnIconForTitle(title);

    UIImageView *iconView = (UIImageView *)[returnKeyView viewWithTag:kWTLGReturnIconTag];
    if (!icon) {
        if (iconView) iconView.hidden = YES;
        for (UIView *sub in returnKeyView.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) sub.hidden = NO;
        }
        return;
    }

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

    BOOL isDark = WTLGIsDarkAppearance(returnKeyView);
    if (isActiveBlue) {
        iconView.tintColor = [UIColor whiteColor];
    } else {
        // 无输入内容时为浅灰功能键，图标用深灰/白与官方一致
        iconView.tintColor = isDark ? [UIColor colorWithWhite:1.0 alpha:0.65] : [UIColor colorWithWhite:0.0 alpha:0.45];
    }
    [returnKeyView bringSubviewToFront:iconView];
}

#pragma mark - Candidate Official Black/White Color

- (void)applyOfficialCandidateStyleToCell:(UIView *)cell {
    if (!cell) return;
    BOOL isDark = WTLGIsDarkAppearance(cell);
    UIColor *targetColor = [[WTLGConfig sharedConfig] candidateTextColorForDark:isDark];

    id layerObj = WTLGCallObjGetter(cell, NSSelectorFromString(@"backgroundLayer"));
    if ([layerObj isKindOfClass:[CALayer class]]) {
        CALayer *bgLayer = (CALayer *)layerObj;
        if (bgLayer.backgroundColor) {
            UIColor *bgCol = [UIColor colorWithCGColor:bgLayer.backgroundColor];
            if (WTLGIsWeChatGreen(bgCol)) {
                bgLayer.backgroundColor = [[WTLGConfig sharedConfig] candidateHighlightBgForDark:isDark].CGColor;
            }
        }
    }

    UILabel *label = nil;
    id l = WTLGCallObjGetter(cell, @selector(textLabel));
    if ([l isKindOfClass:[UILabel class]]) label = (UILabel *)l;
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

#pragma mark - Pixel-Level Logo Green -> Apple Blue (Preserves White Circle)

- (void)applyAppleBlueToLogoButton:(UIButton *)logoButton {
    if (![logoButton isKindOfClass:[UIButton class]]) return;
    BOOL isDark = WTLGIsDarkAppearance(logoButton);

    UIImage *origImg = objc_getAssociatedObject(logoButton, kWTLGLogoOrigImageAssocKey);
    if (!origImg) {
        UIImage *cur = [logoButton imageForState:UIControlStateNormal] ?: logoButton.imageView.image;
        if (!cur) return;
        origImg = cur;
        objc_setAssociatedObject(logoButton, kWTLGLogoOrigImageAssocKey, origImg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    static UIImage *cachedLightLogo = nil;
    static UIImage *cachedDarkLogo = nil;
    UIImage *recolored = isDark ? cachedDarkLogo : cachedLightLogo;
    if (!recolored) {
        recolored = WTLGRecolorGreenPixelsToAppleBlue(origImg, isDark);
        if (isDark) cachedDarkLogo = recolored;
        else cachedLightLogo = recolored;
    }

    if ([logoButton imageForState:UIControlStateNormal] != recolored) {
        [logoButton setImage:recolored forState:UIControlStateNormal];
        [logoButton setImage:recolored forState:UIControlStateHighlighted];
    }
}

- (void)recolorWeChatGreenToAppleBlueInView:(UIView *)rootView {
    if (!rootView) return;
    BOOL isDark = WTLGIsDarkAppearance(rootView);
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
        BOOL insideCandidate = ([NSStringFromClass([view.superview class]) isEqualToString:@"WBCandidateCell"]);
        if (!insideCandidate && WTLGIsWeChatGreen(lbl.textColor)) {
            lbl.textColor = appleBlue;
        }
    }

    for (UIView *sub in view.subviews) {
        [self recolorGreenRecursive:sub appleBlue:appleBlue depth:depth + 1];
    }
}

@end

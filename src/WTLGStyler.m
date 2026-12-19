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
static const void *kWTLGReturnActiveAssocKey    = &kWTLGReturnActiveAssocKey;
static const void *kWTLGLogoOrigImageAssocKey   = &kWTLGLogoOrigImageAssocKey;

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

    // 目标苹果蓝 RGB
    double targetR = isDark ? 10.0  : 0.0;
    double targetG = isDark ? 132.0 : 122.0;
    double targetB = 255.0;

    for (size_t i = 0; i < width * height; i++) {
        unsigned char *p = pixels + i * 4;
        unsigned char a = p[3];
        if (a < 10) continue;

        // 反预乘得到真实 RGB
        double af = a / 255.0;
        double r = MIN(255.0, p[0] / af);
        double g = MIN(255.0, p[1] / af);
        double b = MIN(255.0, p[2] / af);

        // 仅命中绿色笔画像素（将绿色 P 精准替换为苹果蓝）
        double greenExcess = g - MAX(r, b);
        if (greenExcess > 16.0 && g > 70.0) {
            double t = MIN(1.0, (greenExcess - 16.0) / 40.0);
            double nr = r * (1.0 - t) + targetR * t;
            double ng = g * (1.0 - t) + targetG * t;
            double nb = b * (1.0 - t) + targetB * t;

            p[0] = (unsigned char)MIN(255.0, round(nr * af));
            p[1] = (unsigned char)MIN(255.0, round(ng * af));
            p[2] = (unsigned char)MIN(255.0, round(nb * af));
        } else if (isDark) {
            // 深色模式下，把 Logo 突兀的白色圆底转为与右侧工具栏按钮一致的半透明深灰圆底
            double spread = MAX(r, MAX(g, b)) - MIN(r, MIN(g, b));
            if (r > 175.0 && g > 175.0 && b > 175.0 && spread < 26.0) {
                double newAlpha = af * 0.62;
                double darkBgR = 72.0;
                double darkBgG = 72.0;
                double darkBgB = 76.0;
                p[0] = (unsigned char)round(darkBgR * newAlpha);
                p[1] = (unsigned char)round(darkBgG * newAlpha);
                p[2] = (unsigned char)round(darkBgB * newAlpha);
                p[3] = (unsigned char)round(newAlpha * 255.0);
            }
        }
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
    BOOL isTarget = isT9;

    if (!isTarget && [panelCls hasPrefix:@"WB"] && [panelCls rangeOfString:@"Panel" options:NSCaseInsensitiveSearch].location != NSNotFound) {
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
    if (nativeName.length > 0) {
        if ([nativeName isEqualToString:@"SPACE"] || [nativeName containsString:@"SPACE"]) {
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

    CGFloat panelW = keyView.superview ? keyView.superview.bounds.size.width : 0;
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

        UIView *oldCap = [keyView viewWithTag:kWTLGKeyCapViewTag];
        if (oldCap) [oldCap removeFromSuperview];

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

#pragma mark - Compact Keycap Font Size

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
    } else if ([view isKindOfClass:[UIButton class]]) {
        UIButton *btn = (UIButton *)view;
        NSString *cls = NSStringFromClass([btn class]);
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

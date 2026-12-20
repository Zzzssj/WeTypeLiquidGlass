#import "WTLGStyler.h"
#import "WTLGKeyboardClassifier.h"
#import "WTLGReturnIcons.h"
#import "WTLGSettingsPanel.h"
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
static const void *kWTLGLogoLongPressAssocKey   = &kWTLGLogoLongPressAssocKey;

BOOL WTLGHasNativeGlassEffect(void) {
    // 独立进程 Keyboard Extension 无法跨进程 plusL 采样宿主像素，直接由原生 WBKeyView 绘制纯净亮雪白
    return NO;
}

__weak static UIInputViewController *gWTLGActiveInputVC = nil;

void WTLGSetActiveInputViewController(UIInputViewController * _Nullable vc) {
    if (vc) gWTLGActiveInputVC = vc;
}

BOOL WTLGIsDarkAppearance(UIView * _Nullable view) {
    UIInputViewController *vc = gWTLGActiveInputVC;
    if (vc) {
        // 最高优先级：遵循宿主 App 明确请求的键盘外观（解决「系统深色 + 软件仅浅色」误判成深色灰键的问题）
        UIKeyboardAppearance kbApp = vc.textDocumentProxy.keyboardAppearance;
        if (kbApp == UIKeyboardAppearanceLight) {
            return NO;
        }
        if (kbApp == UIKeyboardAppearanceDark) {
            return YES;
        }
    }
    if (view && view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        return YES;
    }
    if (vc) {
        if (vc.view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return YES;
        }
        if (vc.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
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

    // 涵盖九宫格 (WBT9Panel)、26 键 (WBT26Panel) 以及符号面板 (WBFullSymbolPanel2 / WBSymbolTab)
    BOOL isT9  = ([panelCls rangeOfString:@"T9" options:NSCaseInsensitiveSearch].location != NSNotFound);
    BOOL isT26 = ([panelCls rangeOfString:@"T26" options:NSCaseInsensitiveSearch].location != NSNotFound);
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

    BOOL isTarget = (isT9 || isT26 || isSymbolPanel);

    if (!isTarget && [panelCls hasPrefix:@"WB"] && [panelCls rangeOfString:@"Panel" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        isTarget = YES;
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

    // 2. 先检查是否为 26 键面板（WBT26Panel）：去掉底行逗号键并拉宽空格 + 同步官方配色与纯黑白锐利字色
    UIView *t26Panel = [self findVisibleT26PanelInRootView:rootView];
    if (t26Panel) {
        [self clearAncestorsBackgroundFromPanel:t26Panel upToRoot:rootView];
        [self styleAndRemoveCommaInT26Panel:t26Panel];
        return;
    }

    // 3. 定位九宫格拼音 / 数字面板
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

        // 5 列精确均分（可由调参面板开关控制，仅调整 X 轴，Y 轴高度完全保留）
        if ([WTLGConfig sharedConfig].enableT9EqualFiveColumns) {
            [self applyEqualFiveColumnFrameToKeyView:keyView panelWidth:panelW isDark:isDark];
        }

        // 键帽字号微缩（不影响回车键图标）
        if ([NSStringFromClass([keyView class]) isEqualToString:@"WBReturnKeyView"]) {
            NSNumber *activeNum = objc_getAssociatedObject(keyView, kWTLGReturnActiveAssocKey);
            [self updateReturnIconForKeyView:keyView isActiveBlue:activeNum.boolValue];
        } else {
            [self applyCompactKeycapFontToKeyView:keyView];
        }
    }
}

- (void)forceRefreshAllKeysInRootView:(UIView *)rootView {
    if (!rootView) return;
    [self refreshKeyViewsRecursive:rootView depth:0];
    [self applyStyleToRootView:rootView];
}

- (void)refreshKeyViewsRecursive:(UIView *)view depth:(NSInteger)depth {
    if (!view || depth > 8 || view.tag == kWTLGSettingsPanelTag) return;
    NSString *cls = NSStringFromClass([view class]);
    if ([cls hasPrefix:@"WB"] && [cls hasSuffix:@"KeyView"]) {
        [view setNeedsLayout];
        [view layoutIfNeeded];
        [view setNeedsDisplay];
    }
    for (UIView *sub in view.subviews) {
        [self refreshKeyViewsRecursive:sub depth:depth + 1];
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

#pragma mark - 26-Key Official Styling & Remove Comma Key

- (nullable UIView *)findVisibleT26PanelInRootView:(UIView *)rootView {
    return [self findVisiblePanelWithClassName:@"WBT26Panel" inView:rootView depth:0];
}

- (nullable UIView *)findVisiblePanelWithClassName:(NSString *)className inView:(UIView *)view depth:(NSInteger)depth {
    if (!view || view.hidden || view.alpha < 0.05 || depth > 7) return nil;
    if ([NSStringFromClass([view class]) isEqualToString:className] && !CGRectIsEmpty(view.bounds)) {
        return view;
    }
    for (UIView *sub in view.subviews) {
        UIView *found = [self findVisiblePanelWithClassName:className inView:sub depth:depth + 1];
        if (found) return found;
    }
    return nil;
}

- (void)styleAndRemoveCommaInT26Panel:(UIView *)t26Panel {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    BOOL isDark = WTLGIsDarkAppearance(t26Panel);
    UIColor *crispTextColor = isDark ? [UIColor whiteColor] : [UIColor blackColor];
    CGFloat t26Radius = cfg.t26KeyCornerRadius;
    CGFloat panelW = t26Panel.bounds.size.width;
    CGFloat scale = UIScreen.mainScreen.scale;

    UIView *shiftKey = nil;
    UIView *leftMainKey = nil;   // KEY_123 (字母页) 或 KEY_BACK (数字/符号页)
    UIView *spaceKey = nil;      // KEY_SPACE
    UIView *returnKey = nil;     // WBReturnKeyView / KEY_RETURN / KEY_ENTER
    UIView *changeKey = nil;     // KEY_CHANGE (中/英)
    UIView *newlineKey = nil;    // KEY_NEWLINE (换行)
    NSMutableArray<UIView *> *keysToHide = [NSMutableArray array];
    NSMutableArray<UIView *> *letterKeys = [NSMutableArray array];

    CGFloat maxRowY = 0.0;
    for (UIView *sub in t26Panel.subviews) {
        NSString *cls = NSStringFromClass([sub class]);
        if (!([cls hasPrefix:@"WB"] && [cls hasSuffix:@"KeyView"])) continue;
        if (sub.frame.origin.y > maxRowY) {
            maxRowY = sub.frame.origin.y;
        }
    }

    for (UIView *sub in t26Panel.subviews) {
        NSString *cls = NSStringFromClass([sub class]);
        if (!([cls hasPrefix:@"WB"] && [cls hasSuffix:@"KeyView"])) continue;

        // 26 键统一采用 9.0pt 连续圆角
        sub.layer.cornerRadius = t26Radius;
        sub.layer.cornerCurve = kCACornerCurveContinuous;
        for (CALayer *sl in sub.layer.sublayers) {
            if (sl.cornerRadius > 1.0) {
                sl.cornerRadius = t26Radius;
                sl.cornerCurve = kCACornerCurveContinuous;
            }
        }

        NSString *name = WTLGNativeKeyName(sub) ?: @"";
        BOOL onBottomRow = (maxRowY > 100.0 && fabs(sub.frame.origin.y - maxRowY) < 12.0);

        if ([name isEqualToString:@"SHIFT"]) {
            shiftKey = sub;
        }

        // 同步回车键图标与清晰文字色
        if ([cls isEqualToString:@"WBReturnKeyView"] || [name isEqualToString:@"RETURN"] || [name isEqualToString:@"ENTER"]) {
            if (onBottomRow) returnKey = sub;
            NSNumber *activeNum = objc_getAssociatedObject(sub, kWTLGReturnActiveAssocKey);
            [self updateReturnIconForKeyView:sub isActiveBlue:activeNum.boolValue];
        } else {
            for (UIView *child in sub.subviews) {
                if ([child isKindOfClass:[UILabel class]]) {
                    UILabel *lbl = (UILabel *)child;
                    if (lbl.font.pointSize > 12.5) {
                        lbl.textColor = crispTextColor;
                        lbl.shadowColor = nil;
                        lbl.shadowOffset = CGSizeZero;
                    }
                }
            }
        }

        // 收集 26 个字母键（单字母 A-Z）以便统一转小写
        if (name.length == 1) {
            unichar c = [name characterAtIndex:0];
            if (c >= 'A' && c <= 'Z') {
                [letterKeys addObject:sub];
            }
        }

        if (onBottomRow) {
            if ([name isEqualToString:@"123"] || [name isEqualToString:@"BACK"]) {
                leftMainKey = sub;
            } else if ([name isEqualToString:@"SPACE"]) {
                spaceKey = sub;
            } else if ([name isEqualToString:@"CHANGE"]) {
                changeKey = sub;
            } else if ([name isEqualToString:@","] || [name isEqualToString:@"，"] || [name isEqualToString:@"COMMA"] ||
                       [name isEqualToString:@"EMOTION"] || [name isEqualToString:@"EMOJI"] ||
                       [name isEqualToString:@"T9_123"] || [name isEqualToString:@"AT"] ||
                       [name isEqualToString:@"SWITCH"] || [name isEqualToString:@"NEWLINE"]) {
                [keysToHide addObject:sub];
            }
        }
    }

    // 1. 26 键字母默认改为小写 a-z，精准读取微信原生 shiftState（0=小写, 1=单次大写, 2=大写锁定）实时切换大小写
    BOOL shiftActive = NO;
    NSArray *shiftHolders = @[t26Panel ?: [NSNull null], shiftKey ?: [NSNull null], t26Panel.superview ?: [NSNull null]];
    SEL shiftStateSel = NSSelectorFromString(@"shiftState");
    for (id holder in shiftHolders) {
        if (holder == [NSNull null]) continue;
        Method m = class_getInstanceMethod(object_getClass(holder), shiftStateSel);
        if (m && method_getNumberOfArguments(m) == 2) {
            char rt[4] = {0};
            method_getReturnType(m, rt, sizeof(rt));
            if (rt[0] == 'q' || rt[0] == 'Q' || rt[0] == 'i' || rt[0] == 'I' || rt[0] == 'c' || rt[0] == 'B') {
                NSInteger st = ((NSInteger (*)(id, SEL))method_getImplementation(m))(holder, shiftStateSel);
                if (st > 0) {
                    shiftActive = YES;
                    break;
                }
            }
        }
    }
    if (!shiftActive && shiftKey) {
        if ([shiftKey isKindOfClass:[UIControl class]] && ((UIControl *)shiftKey).isSelected) {
            shiftActive = YES;
        }
    }

    // 26 键字母字号、粗细、垂直居中均由 WTLGConfig 实时驱动，并关闭 clipsToBounds 彻底消除 y/g 下伸部裁切
    BOOL useLower = (cfg.enableT26Lowercase && !shiftActive);
    UIFontWeight weight = [cfg uiFontWeightForT26];
    CGFloat fontSize = useLower ? cfg.t26LetterFontSize : MAX(17.0, cfg.t26LetterFontSize - 1.5);
    UIFont *t26LetterFont = [UIFont systemFontOfSize:fontSize weight:weight];
    CGFloat offsetY = useLower ? cfg.t26LowercaseOffsetY : 0.0;

    for (UIView *lKey in letterKeys) {
        lKey.clipsToBounds = NO;
        for (UIView *child in lKey.subviews) {
            if ([child isKindOfClass:[UILabel class]]) {
                UILabel *lbl = (UILabel *)child;
                if (lbl.text.length == 1) {
                    unichar c = [lbl.text characterAtIndex:0];
                    if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) {
                        NSString *target = useLower ? [lbl.text lowercaseString] : [lbl.text uppercaseString];
                        if (![lbl.text isEqualToString:target]) {
                            lbl.text = target;
                        }
                        if (![lbl.font isEqual:t26LetterFont]) {
                            lbl.font = t26LetterFont;
                        }
                        lbl.textAlignment = NSTextAlignmentCenter;
                        lbl.baselineAdjustment = UIBaselineAdjustmentAlignCenters;
                        // 关闭裁切，彻底避免 y / g / p / q / j 底部被切掉
                        lbl.clipsToBounds = NO;
                        lbl.layer.masksToBounds = NO;

                        lbl.transform = CGAffineTransformIdentity;
                        if (lbl.translatesAutoresizingMaskIntoConstraints) {
                            lbl.frame = lKey.bounds;
                            lbl.transform = CGAffineTransformMakeTranslation(0.0, offsetY);
                        } else {
                            CGFloat keyMidY = CGRectGetMidY(lKey.bounds);
                            CGFloat lblMidY = CGRectGetMidY(lbl.frame);
                            CGFloat deltaY = (keyMidY - lblMidY) + offsetY;
                            lbl.transform = CGAffineTransformMakeTranslation(0.0, deltaY);
                        }
                    }
                }
            }
        }
    }

    // 2. 重排 26 键与数字/符号页底行（受开关控制，左右键宽度比例由 cfg.t26SideKeyRatio 实时驱动）
    if (panelW > 200.0 && leftMainKey && spaceKey && returnKey) {
        if (!cfg.enableT26CleanBottomRow) {
            for (UIView *hk in keysToHide) {
                hk.hidden = NO;
                hk.userInteractionEnabled = YES;
            }
            return;
        }
        for (UIView *hk in keysToHide) {
            hk.hidden = YES;
            hk.userInteractionEnabled = NO;
        }

        CGFloat margin = 5.0;
        CGFloat gap = 6.0;
        CGFloat sideW = round(((panelW - margin * 2.0 - gap * 2.0) * cfg.t26SideKeyRatio) * scale) / scale;

        CGRect lf = leftMainKey.frame;
        lf.origin.x = margin;
        lf.size.width = sideW;
        leftMainKey.frame = lf;
        [self recenterKeySubviews:leftMainKey];

        CGRect rf = returnKey.frame;
        rf.origin.x = round((panelW - margin - sideW) * scale) / scale;
        rf.size.width = sideW;
        returnKey.frame = rf;
        [self recenterKeySubviews:returnKey];
        if ([NSStringFromClass([returnKey class]) isEqualToString:@"WBReturnKeyView"]) {
            NSNumber *activeNum = objc_getAssociatedObject(returnKey, kWTLGReturnActiveAssocKey);
            [self updateReturnIconForKeyView:returnKey isActiveBlue:activeNum.boolValue];
        }

        CGFloat spaceLeft = CGRectGetMaxX(lf) + gap;
        CGFloat spaceRight = rf.origin.x - gap;

        // 若有可见的「换行」或「中/英」键，整齐紧贴在回车键左侧，剩余全部宽度给空格键
        UIView *rightAuxKey = (newlineKey && !newlineKey.hidden && newlineKey.alpha > 0.05)
            ? newlineKey
            : ((changeKey && !changeKey.hidden && changeKey.alpha > 0.05) ? changeKey : nil);

        if (rightAuxKey) {
            CGFloat auxW = round(MIN(56.0, MAX(44.0, rightAuxKey.frame.size.width)) * scale) / scale;
            CGRect af = rightAuxKey.frame;
            af.origin.x = round((spaceRight - auxW) * scale) / scale;
            af.size.width = auxW;
            rightAuxKey.frame = af;
            [self recenterKeySubviews:rightAuxKey];
            spaceRight = af.origin.x - gap;
        }

        CGRect sf = spaceKey.frame;
        sf.origin.x = round(spaceLeft * scale) / scale;
        sf.size.width = round(MAX(60.0, spaceRight - spaceLeft) * scale) / scale;
        spaceKey.frame = sf;
        [self recenterKeySubviews:spaceKey];
    }
}

- (void)recenterKeySubviews:(UIView *)keyView {
    CGFloat w = keyView.bounds.size.width;
    CGFloat h = keyView.bounds.size.height;
    for (UIView *child in keyView.subviews) {
        if (child.tag == kWTLGReturnIconTag || child.tag == kWTLGKeyGlassTag) continue;
        if ([child isKindOfClass:[UILabel class]]) {
            CGRect lf = child.frame;
            lf.origin.x = 0.0;
            lf.size.width = w;
            child.frame = lf;
        } else if ([child isKindOfClass:[UIImageView class]]) {
            child.frame = CGRectMake(0.0, 0.0, w, h);
        }
    }
}

#pragma mark - CoreAnimation Native plusL Light-Mode Keycap Layer (UIKitCore Mechanism)

- (void)syncNativeGlassForKeyView:(UIView *)keyView isAccentBlue:(BOOL)isAccentBlue isHighlighted:(BOOL)isHighlighted {
    if (!keyView) return;
    UIView *oldLayer = [keyView viewWithTag:kWTLGKeyGlassTag];
    if (oldLayer) {
        [oldLayer removeFromSuperview];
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

#pragma mark - Unified Apple System Font Sharpness (SF Pro / PingFang Medium)

- (void)applyCompactKeycapFontToKeyView:(UIView *)keyView {
    CGFloat unifiedSize = [WTLGConfig sharedConfig].unifiedKeycapFontSize;
    if (unifiedSize < 10.0) return;

    BOOL isDark = WTLGIsDarkAppearance(keyView);
    UIColor *crispTextColor = isDark ? [UIColor whiteColor] : [UIColor blackColor];
    CGFloat scale = UIScreen.mainScreen.scale;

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

        NSString *t = [lbl.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        BOOL isSingleDigit = (t.length == 1 && [t characterAtIndex:0] >= '0' && [t characterAtIndex:0] <= '9');

        // 切换为苹果系统原生字体（SF Pro / PingFang SC）+ 利落字重 + 100% 纯黑/纯白，还原官方字体锐度
        UIFont *appleFont = isSingleDigit
            ? [UIFont systemFontOfSize:20.0 weight:UIFontWeightRegular]
            : [UIFont systemFontOfSize:MIN(origSizeNum.doubleValue, unifiedSize) weight:UIFontWeightMedium];

        if (![lbl.font isEqual:appleFont]) {
            lbl.font = appleFont;
        }
        lbl.textColor = crispTextColor;
        lbl.shadowColor = nil;
        lbl.shadowOffset = CGSizeZero;

        // 像素网格对齐，消除半像素模糊
        CGRect lf = lbl.frame;
        lf.origin.x = round(lf.origin.x * scale) / scale;
        lf.origin.y = round(lf.origin.y * scale) / scale;
        lf.size.width = round(lf.size.width * scale) / scale;
        lf.size.height = round(lf.size.height * scale) / scale;
        lbl.frame = lf;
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
    UIImage *icon = [WTLGConfig sharedConfig].enableReturnIcons ? WTLGReturnIconForTitle(title) : nil;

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

    // 给左上角蓝色 Logo 挂载 0.6s 长按手势，一键呼出键盘内实时调参面板
    if (![objc_getAssociatedObject(logoButton, kWTLGLogoLongPressAssocKey) boolValue]) {
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLogoLongPress:)];
        lp.minimumPressDuration = 0.6;
        [logoButton addGestureRecognizer:lp];
        objc_setAssociatedObject(logoButton, kWTLGLogoLongPressAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

- (void)handleLogoLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    UIView *root = gWTLGActiveInputVC.view;
    if (!root) {
        UIView *cur = gesture.view;
        while (cur.superview && ![NSStringFromClass([cur class]) isEqualToString:@"UIInputView"]) {
            cur = cur.superview;
        }
        root = cur;
    }
    if (!root) return;
    __weak UIView *weakRoot = root;
    [WTLGSettingsPanel toggleInRootView:root onChanged:^{
        UIView *strongRoot = weakRoot;
        if (strongRoot) {
            [[WTLGStyler sharedStyler] forceRefreshAllKeysInRootView:strongRoot];
        }
    }];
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

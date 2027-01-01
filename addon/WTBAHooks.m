#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdlib.h>
#import "WTBAIconsData.h"

#pragma mark - Constants

static const NSInteger kWTBAReturnOverlayTag = 0x57424101;
static const NSInteger kWTBASpaceOverlayTag  = 0x57424102;
static const CGFloat   kWTBAReturnIconSize   = 27.0;
static const CGFloat   kWTBASpaceIconSize    = 36.0;
static const CGFloat   kWTBAT9CornerRadius   = 15.0; // GistFlow / iOS 27 大圆角
static const CGFloat   kWTBAT26CornerRadius  = 10.0; // 26 键窄键自适应圆角
static const CGFloat   kWTBAOuterMargin      = 5.0;
static const CGFloat   kWTBAKeyGap           = 6.0;

#pragma mark - Helpers

static UIImage *WTBALoadIcon(const unsigned char *bytes, size_t len, NSString *cacheKey, BOOL asTemplate) {
    static NSMutableDictionary<NSString *, UIImage *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [NSMutableDictionary dictionary];
    });
    UIImage *img = cache[cacheKey];
    if (img) return img;

    NSData *data = [NSData dataWithBytesNoCopy:(void *)bytes length:len freeWhenDone:NO];
    UIImage *raw = [UIImage imageWithData:data scale:3.0];
    if (!raw) return nil;
    UIImageRenderingMode mode = asTemplate ? UIImageRenderingModeAlwaysTemplate : UIImageRenderingModeAlwaysOriginal;
    img = [raw imageWithRenderingMode:mode];
    cache[cacheKey] = img;
    return img;
}

static UIImage *WTBAReturnIconForTitle(NSString *title) {
    if (![title isKindOfClass:[NSString class]] || title.length == 0) return nil;
    NSString *t = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return nil;

    if ([t isEqualToString:@"换行"] || [t isEqualToString:@"換行"] ||
        [t caseInsensitiveCompare:@"Return"] == NSOrderedSame || [t isEqualToString:@"↵"]) {
        return WTBALoadIcon(kWTBAIconNewlineBytes, kWTBAIconNewlineLength, @"newline", YES);
    }
    if ([t isEqualToString:@"完成"] || [t isEqualToString:@"已完成"] ||
        [t caseInsensitiveCompare:@"Done"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconDoneBytes, kWTBAIconDoneLength, @"done", YES);
    }
    if ([t isEqualToString:@"确定"] || [t isEqualToString:@"確定"] ||
        [t isEqualToString:@"确认"] || [t isEqualToString:@"確認"] ||
        [t caseInsensitiveCompare:@"OK"] == NSOrderedSame ||
        [t caseInsensitiveCompare:@"Confirm"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconConfirmBytes, kWTBAIconConfirmLength, @"confirm", YES);
    }
    if ([t isEqualToString:@"发送"] || [t isEqualToString:@"發送"] ||
        [t caseInsensitiveCompare:@"Send"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconSendBytes, kWTBAIconSendLength, @"send", YES);
    }
    if ([t isEqualToString:@"搜索"] || [t isEqualToString:@"搜尋"] ||
        [t caseInsensitiveCompare:@"Search"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconSearchBytes, kWTBAIconSearchLength, @"search", YES);
    }
    if ([t isEqualToString:@"前往"] || [t caseInsensitiveCompare:@"Go"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconGoBytes, kWTBAIconGoLength, @"go", YES);
    }
    if ([t isEqualToString:@"下一项"] || [t isEqualToString:@"下一項"] ||
        [t caseInsensitiveCompare:@"Next"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconNextBytes, kWTBAIconNextLength, @"next", YES);
    }
    if ([t isEqualToString:@"加入"] || [t caseInsensitiveCompare:@"Join"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconJoinBytes, kWTBAIconJoinLength, @"join", YES);
    }
    if ([t isEqualToString:@"继续"] || [t isEqualToString:@"繼續"] ||
        [t caseInsensitiveCompare:@"Continue"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconContinueBytes, kWTBAIconContinueLength, @"continue", YES);
    }
    if ([t isEqualToString:@"路线"] || [t isEqualToString:@"路線"] ||
        [t caseInsensitiveCompare:@"Route"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconRouteBytes, kWTBAIconRouteLength, @"route", YES);
    }
    if ([t isEqualToString:@"紧急电话"] || [t isEqualToString:@"緊急電話"] ||
        [t caseInsensitiveCompare:@"Emergency Call"] == NSOrderedSame) {
        return WTBALoadIcon(kWTBAIconEmergencyBytes, kWTBAIconEmergencyLength, @"emergency", YES);
    }
    return nil;
}

static BOOL gWTBAHasText = NO;

static BOOL WTBAIsAccentColor(UIColor *bg, UITraitCollection *traits) {
    if (!bg) return NO;
    UIColor *resolved = [bg resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return (a > 0.45) && ((b - r > 0.25) || (g - r > 0.25));
    }
    return NO;
}

static NSString *WTBAReturnTitleForKey(UIView *returnKey) {
    if (!returnKey) return nil;
    SEL textSel = NSSelectorFromString(@"mainTextForCurrentState");
    if ([returnKey respondsToSelector:textSel]) {
        id val = ((id (*)(id, SEL))objc_msgSend)(returnKey, textSel);
        if ([val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0) {
            return (NSString *)val;
        }
    }
    for (UIView *sub in returnKey.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) {
            NSString *txt = ((UILabel *)sub).text;
            if (txt.length > 0) return txt;
        }
    }
    return nil;
}

static BOOL WTBAIsActionReturnTitle(NSString *title) {
    if (title.length == 0) return NO;
    NSString *t = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    // Plain newline/return is always enabled; action keys (Search/Go/Send/Join/Route/Next/Continue/Confirm/Done) show disabled grey when empty
    if ([t isEqualToString:@"换行"] || [t isEqualToString:@"換行"] ||
        [t caseInsensitiveCompare:@"Return"] == NSOrderedSame || [t isEqualToString:@"↵"]) {
        return NO;
    }
    return YES;
}

static BOOL WTBAIsReturnEmptyDisabled(UIView *returnKey, UIColor *origBg) {
    if (!returnKey) return NO;
    if (WTBAIsAccentColor(origBg, returnKey.traitCollection)) return NO;
    if (gWTBAHasText) return NO;
    NSString *title = WTBAReturnTitleForKey(returnKey);
    return WTBAIsActionReturnTitle(title);
}

static UIColor *WTBAReturnIconTintForKey(UIView *returnKey) {
    BOOL isDark = (returnKey.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *bg = nil;

    // 1. Read live backgroundColorForCurrentState (includes BetterWetype's active blue override!)
    SEL bgSel = NSSelectorFromString(@"backgroundColorForCurrentState");
    if ([returnKey respondsToSelector:bgSel]) {
        id val = ((id (*)(id, SEL))objc_msgSend)(returnKey, bgSel);
        if ([val isKindOfClass:[UIColor class]]) bg = (UIColor *)val;
    }
    if (!bg) bg = returnKey.backgroundColor;
    if ((!bg || CGColorGetAlpha(bg.CGColor) < 0.02) && returnKey.layer.backgroundColor) {
        bg = [UIColor colorWithCGColor:returnKey.layer.backgroundColor];
    }

    // 2. If action return key is empty/disabled -> Apple official muted grey glyph!
    if (WTBAIsReturnEmptyDisabled(returnKey, bg)) {
        return isDark ? [UIColor colorWithWhite:1.0 alpha:0.38] : [UIColor colorWithWhite:0.0 alpha:0.36];
    }

    if (bg) {
        UIColor *resolved = [bg resolvedColorWithTraitCollection:returnKey.traitCollection];
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
            BOOL isAccent = (a > 0.45) && ((b - r > 0.25) || (g - r > 0.25));
            CGFloat lum = a * (0.299 * r + 0.587 * g + 0.114 * b) + (1.0 - a) * (isDark ? 0.12 : 0.90);
            if (isAccent || lum < 0.58) {
                return [UIColor whiteColor];
            }
            return [UIColor blackColor];
        }
        CGFloat w = 0;
        if ([resolved getWhite:&w alpha:&a]) {
            CGFloat lum = a * w + (1.0 - a) * (isDark ? 0.12 : 0.90);
            return lum < 0.58 ? [UIColor whiteColor] : [UIColor blackColor];
        }
    }
    return isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

static NSString *WTBAKeyName(UIView *keyView) {
    if (!keyView) return nil;
    SEL itemSel = NSSelectorFromString(@"item");
    if (![keyView respondsToSelector:itemSel]) return nil;
    id item = ((id (*)(id, SEL))objc_msgSend)(keyView, itemSel);
    if (!item) return nil;
    SEL cfgSel = NSSelectorFromString(@"config");
    if (![item respondsToSelector:cfgSel]) return nil;
    id cfg = ((id (*)(id, SEL))objc_msgSend)(item, cfgSel);
    if (!cfg) return nil;
    SEL nameSel = NSSelectorFromString(@"name");
    if (![cfg respondsToSelector:nameSel]) return nil;
    id name = ((id (*)(id, SEL))objc_msgSend)(cfg, nameSel);
    return [name isKindOfClass:[NSString class]] ? (NSString *)name : nil;
}

static BOOL WTBAIsInClassNamed(UIView *view, NSString *clsName) {
    Class cls = NSClassFromString(clsName);
    if (!cls) return NO;
    for (UIView *cur = view; cur; cur = cur.superview) {
        if ([cur isKindOfClass:cls]) return YES;
    }
    return NO;
}

static BOOL WTBAIsT9OrNumberPanel(UIView *panel) {
    if (!panel || CGRectGetWidth(panel.bounds) < 200.0) return NO;
    NSString *clsName = NSStringFromClass([panel class]);
    if ([clsName containsString:@"T26"] || [clsName containsString:@"FullSymbol"]) return NO;
    if ([clsName containsString:@"T9"] || [clsName containsString:@"Num"]) return YES;

    // Fallback: detect 5-column T9 / NumberPad by checking WBKeyView subviews
    Class wbKeyCls = NSClassFromString(@"WBKeyView");
    if (!wbKeyCls) return NO;
    NSInteger keyCount = 0;
    BOOL hasT9OrNumKey = NO;
    for (UIView *sub in panel.subviews) {
        if ([sub isKindOfClass:wbKeyCls] && !sub.hidden && CGRectGetWidth(sub.frame) > 20.0) {
            keyCount++;
            NSString *name = WTBAKeyName(sub);
            if ([name isEqualToString:@"KEY_2"] || [name isEqualToString:@"KEY_5"] ||
                [name isEqualToString:@"KEY_NUM_5"] || [name isEqualToString:@"KEY_SYMB"]) {
                hasT9OrNumKey = YES;
            }
        }
    }
    return (keyCount >= 12 && keyCount <= 22 && hasT9OrNumKey);
}

#pragma mark - 1. Return Key 11 Apple-Blue Icons (WBReturnKeyView only, never touches 重输)

static void WTBAApplyReturnIcon(UIView *returnKey) {
    if (!returnKey || CGRectIsEmpty(returnKey.bounds)) return;
    SEL textSel = NSSelectorFromString(@"mainTextForCurrentState");
    NSString *title = nil;
    if ([returnKey respondsToSelector:textSel]) {
        id val = ((id (*)(id, SEL))objc_msgSend)(returnKey, textSel);
        if ([val isKindOfClass:[NSString class]]) title = (NSString *)val;
    }
    if (title.length == 0) {
        for (UIView *sub in returnKey.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) {
                NSString *txt = ((UILabel *)sub).text;
                if (txt.length > 0) { title = txt; break; }
            }
        }
    }

    UIImage *icon = WTBAReturnIconForTitle(title);
    UIImageView *overlay = (UIImageView *)[returnKey viewWithTag:kWTBAReturnOverlayTag];
    if (!icon) {
        if (overlay) overlay.hidden = YES;
        for (UIView *sub in returnKey.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) sub.alpha = 1.0;
        }
        return;
    }

    if (!overlay) {
        overlay = [[UIImageView alloc] initWithFrame:CGRectZero];
        overlay.tag = kWTBAReturnOverlayTag;
        overlay.contentMode = UIViewContentModeScaleAspectFit;
        overlay.userInteractionEnabled = NO;
        overlay.accessibilityElementsHidden = YES;
        [returnKey addSubview:overlay];
    }
    CGFloat maxH = MAX(12.0, CGRectGetHeight(returnKey.bounds) - 8.0);
    CGFloat maxW = MAX(12.0, CGRectGetWidth(returnKey.bounds) - 10.0);
    CGFloat sz = MIN(kWTBAReturnIconSize, MIN(maxW, maxH));
    overlay.frame = CGRectMake(
        floor((CGRectGetWidth(returnKey.bounds) - sz) * 0.5),
        floor((CGRectGetHeight(returnKey.bounds) - sz) * 0.5),
        sz, sz
    );
    if (overlay.image != icon) overlay.image = icon;
    overlay.tintColor = WTBAReturnIconTintForKey(returnKey);
    overlay.hidden = NO;
    [returnKey bringSubviewToFront:overlay];

    for (UIView *sub in returnKey.subviews) {
        if (sub.tag == kWTBAReturnOverlayTag) continue;
        if ([sub isKindOfClass:[UILabel class]] || [sub isKindOfClass:[UIImageView class]]) {
            sub.alpha = 0.0;
        }
    }
}

#pragma mark - 2. Spacebar Crisp Rainbow Wave Icon (36pt)

static void WTBAApplySpaceIcon(UIView *keyView) {
    if (!keyView || CGRectIsEmpty(keyView.bounds)) return;
    NSString *name = WTBAKeyName(keyView);
    BOOL isSpace = [name isEqualToString:@"KEY_SPACE"];
    UIImageView *overlay = (UIImageView *)[keyView viewWithTag:kWTBASpaceOverlayTag];

    if (!isSpace) {
        if (overlay) [overlay removeFromSuperview];
        return;
    }

    UIImage *wave = WTBALoadIcon(kWTBAIconSpaceBytes, kWTBAIconSpaceLength, @"space", NO);
    if (!wave) return;

    if (!overlay) {
        overlay = [[UIImageView alloc] initWithFrame:CGRectZero];
        overlay.tag = kWTBASpaceOverlayTag;
        overlay.contentMode = UIViewContentModeScaleAspectFit;
        overlay.userInteractionEnabled = NO;
        overlay.accessibilityElementsHidden = YES;
        [keyView addSubview:overlay];
    }
    CGFloat maxH = MAX(16.0, CGRectGetHeight(keyView.bounds) - 4.0);
    CGFloat sz = MIN(kWTBASpaceIconSize, maxH);
    overlay.frame = CGRectMake(
        floor((CGRectGetWidth(keyView.bounds) - sz) * 0.5),
        floor((CGRectGetHeight(keyView.bounds) - sz) * 0.5),
        sz, sz
    );
    if (overlay.image != wave) overlay.image = wave;
    overlay.hidden = NO;
    [keyView bringSubviewToFront:overlay];

    // Hide WeType's native mic / space label cleanly without touching BetterWetype's background
    for (UIView *sub in keyView.subviews) {
        if (sub.tag == kWTBASpaceOverlayTag) continue;
        if ([sub isKindOfClass:[UILabel class]] || [sub isKindOfClass:[UIImageView class]]) {
            sub.alpha = 0.0;
        }
    }
}

#pragma mark - 3. T9 & NumberPad 5-Column Equal Width

static void WTBAApplyFiveEqualColumns(UIView *panel) {
    if (!WTBAIsT9OrNumberPanel(panel)) return;
    CGFloat panelW = CGRectGetWidth(panel.bounds);
    if (panelW < 240.0) return;

    Class wbKeyCls = NSClassFromString(@"WBKeyView");
    if (!wbKeyCls) return;

    NSMutableArray<UIView *> *keys = [NSMutableArray array];
    for (UIView *sub in panel.subviews) {
        if ([sub isKindOfClass:wbKeyCls] && !sub.hidden && CGRectGetWidth(sub.frame) > 15.0) {
            [keys addObject:sub];
        }
    }
    if (keys.count < 10) return;

    const NSInteger cols = 5;
    CGFloat usableW = panelW - 2.0 * kWTBAOuterMargin - (cols - 1) * kWTBAKeyGap;
    CGFloat colW = floor((usableW / (CGFloat)cols) * 2.0) / 2.0;
    CGFloat totalUsed = cols * colW + (cols - 1) * kWTBAKeyGap;
    CGFloat startX = floor(((panelW - totalUsed) * 0.5) * 2.0) / 2.0;

    // Collect distinct original left edges (clustered within 12pt) to map columns reliably
    NSMutableArray<NSNumber *> *xClusters = [NSMutableArray array];
    for (UIView *k in keys) {
        CGFloat x = CGRectGetMinX(k.frame);
        BOOL matched = NO;
        for (NSNumber *cx in xClusters) {
            if (fabs(cx.doubleValue - x) < 14.0) { matched = YES; break; }
        }
        if (!matched) [xClusters addObject:@(x)];
    }
    [xClusters sortUsingSelector:@selector(compare:)];
    if (xClusters.count != 5) return;

    for (UIView *k in keys) {
        CGRect f = k.frame;
        CGFloat origMinX = CGRectGetMinX(f);
        CGFloat origMaxX = CGRectGetMaxX(f);

        // Find starting column index (0..4)
        NSInteger c0 = 0;
        CGFloat bestDist = CGFLOAT_MAX;
        for (NSInteger i = 0; i < 5; i++) {
            CGFloat d = fabs(origMinX - xClusters[i].doubleValue);
            if (d < bestDist) { bestDist = d; c0 = i; }
        }

        // Determine how many columns this key spans (e.g., spacebar spans 2 columns)
        NSInteger span = 1;
        for (NSInteger i = c0 + 1; i < 5; i++) {
            if (origMaxX > xClusters[i].doubleValue + 16.0) {
                span = i - c0 + 1;
            }
        }
        if (c0 + span > 5) span = 5 - c0;

        CGFloat newX = startX + c0 * (colW + kWTBAKeyGap);
        CGFloat newW = span * colW + (span - 1) * kWTBAKeyGap;
        if (fabs(f.origin.x - newX) > 0.5 || fabs(f.size.width - newW) > 0.5) {
            f.origin.x = newX;
            f.size.width = newW;
            k.frame = f;
        }
    }
}

#pragma mark - Method Swizzles

static void (*orig_WBKeyView_layoutSubviews)(id, SEL) = NULL;
static void (*orig_WBKeyView_setHighlighted)(id, SEL, BOOL) = NULL;
static void (*orig_WBReturnKeyView_updateReturnStyle)(id, SEL) = NULL;
static UIColor *(*orig_WBReturnKeyView_backgroundColor)(id, SEL) = NULL;
static CGFloat (*orig_WBKeyViewItem_cornerRadius)(id, SEL) = NULL;
static void (*orig_WBT9Panel_layoutSubviews)(id, SEL) = NULL;
static void (*orig_WBKeyboardView_layoutSubviews)(id, SEL) = NULL;
static void (*orig_UIInputVC_textDidChange)(id, SEL, id) = NULL;
static void (*orig_UIInputVC_viewWillAppear)(id, SEL, BOOL) = NULL;

static void WTBARefreshReturnKeysInView(UIView *root) {
    if (!root) return;
    Class returnCls = NSClassFromString(@"WBReturnKeyView");
    if (!returnCls) return;
    if ([root isKindOfClass:returnCls]) {
        SEL updateSel = NSSelectorFromString(@"updateReturnStyle");
        if ([root respondsToSelector:updateSel]) {
            ((void (*)(id, SEL))objc_msgSend)(root, updateSel);
        }
        [root setNeedsLayout];
        return;
    }
    for (UIView *sub in root.subviews) {
        WTBARefreshReturnKeysInView(sub);
    }
}

static void WTBAUpdateHasTextFromVC(UIInputViewController *vc) {
    if (!vc || ![vc respondsToSelector:@selector(textDocumentProxy)]) return;
    id<UITextDocumentProxy> proxy = vc.textDocumentProxy;
    BOOL hasText = NO;
    if (proxy) {
        if ([proxy respondsToSelector:@selector(hasText)]) {
            hasText = proxy.hasText;
        }
        if (!hasText) {
            NSString *before = proxy.documentContextBeforeInput;
            NSString *after = proxy.documentContextAfterInput;
            hasText = (before.length > 0 || after.length > 0);
        }
    }
    if (gWTBAHasText != hasText) {
        gWTBAHasText = hasText;
        WTBARefreshReturnKeysInView(vc.view);
    }
}

static void wtba_UIInputVC_textDidChange(UIInputViewController *self, SEL _cmd, id textInput) {
    if (orig_UIInputVC_textDidChange) {
        orig_UIInputVC_textDidChange(self, _cmd, textInput);
    }
    WTBAUpdateHasTextFromVC(self);
}

static void wtba_UIInputVC_viewWillAppear(UIInputViewController *self, SEL _cmd, BOOL animated) {
    if (orig_UIInputVC_viewWillAppear) {
        orig_UIInputVC_viewWillAppear(self, _cmd, animated);
    }
    WTBAUpdateHasTextFromVC(self);
}

static UIColor *wtba_WBReturnKeyView_backgroundColor(UIView *self, SEL _cmd) {
    UIColor *orig = orig_WBReturnKeyView_backgroundColor ? orig_WBReturnKeyView_backgroundColor(self, _cmd) : nil;
    Class returnCls = NSClassFromString(@"WBReturnKeyView");
    if (returnCls && [self isKindOfClass:returnCls] && WTBAIsReturnEmptyDisabled(self, orig)) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        if (isDark) {
            // Official iOS 27 Dark Mode disabled/empty Return key frosted light-grey fill
            return [UIColor colorWithWhite:1.0 alpha:0.42];
        }
        // Official iOS 27 Light Mode disabled/empty Return key soft grey fill
        return [UIColor colorWithRed:0.78 green:0.80 blue:0.84 alpha:0.78];
    }
    return orig;
}

static void wtba_WBKeyView_layoutSubviews(UIView *self, SEL _cmd) {
    if (orig_WBKeyView_layoutSubviews) {
        orig_WBKeyView_layoutSubviews(self, _cmd);
    }

    // Continuous squircle corner curve (15pt on T9/Num, 10pt on T26)
    BOOL isT26 = WTBAIsInClassNamed(self, @"WBT26Panel");
    CGFloat targetR = isT26 ? kWTBAT26CornerRadius : kWTBAT9CornerRadius;
    CGFloat maxR = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.5;
    CGFloat r = MIN(targetR, maxR);
    if (r > 0.0) {
        self.layer.cornerCurve = kCACornerCurveContinuous;
        if (fabs(self.layer.cornerRadius - r) > 0.25) {
            self.layer.cornerRadius = r;
        }
    }

    Class returnCls = NSClassFromString(@"WBReturnKeyView");
    if (returnCls && [self isKindOfClass:returnCls]) {
        WTBAApplyReturnIcon(self);
    } else {
        WTBAApplySpaceIcon(self);
    }
}

static void wtba_WBKeyView_setHighlighted(UIView *self, SEL _cmd, BOOL highlighted) {
    if (orig_WBKeyView_setHighlighted) {
        orig_WBKeyView_setHighlighted(self, _cmd, highlighted);
    }
    // Spring press motion (240ms) matching wetype-theme-755 tactile feel
    if (highlighted) {
        [UIView animateWithDuration:0.075
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                         animations:^{
                             self.transform = CGAffineTransformMakeScale(0.94, 0.94);
                         }
                         completion:nil];
    } else {
        [UIView animateWithDuration:0.24
                              delay:0.0
             usingSpringWithDamping:0.58
              initialSpringVelocity:0.90
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
                             self.transform = CGAffineTransformIdentity;
                         }
                         completion:nil];
    }
}

static void wtba_WBReturnKeyView_updateReturnStyle(UIView *self, SEL _cmd) {
    if (orig_WBReturnKeyView_updateReturnStyle) {
        orig_WBReturnKeyView_updateReturnStyle(self, _cmd);
    }
    WTBAApplyReturnIcon(self);
}

static CGFloat wtba_WBKeyViewItem_cornerRadius(id self, SEL _cmd) {
    CGFloat orig = orig_WBKeyViewItem_cornerRadius ? orig_WBKeyViewItem_cornerRadius(self, _cmd) : 9.0;
    // Detect narrow 26-key items if width is small; otherwise apply 15pt GistFlow-style radius
    SEL sizeSel = NSSelectorFromString(@"size");
    if ([self respondsToSelector:sizeSel]) {
        CGSize sz = ((CGSize (*)(id, SEL))objc_msgSend)(self, sizeSel);
        if (sz.width > 0.0 && sz.width < 46.0) {
            return kWTBAT26CornerRadius;
        }
    }
    return orig > 0.0 ? kWTBAT9CornerRadius : kWTBAT9CornerRadius;
}

static void wtba_WBT9Panel_layoutSubviews(UIView *self, SEL _cmd) {
    if (orig_WBT9Panel_layoutSubviews) {
        orig_WBT9Panel_layoutSubviews(self, _cmd);
    }
    WTBAApplyFiveEqualColumns(self);
}

static void wtba_WBKeyboardView_layoutSubviews(UIView *self, SEL _cmd) {
    if (orig_WBKeyboardView_layoutSubviews) {
        orig_WBKeyboardView_layoutSubviews(self, _cmd);
    }
    for (UIView *sub in self.subviews) {
        if (!sub.hidden) {
            WTBAApplyFiveEqualColumns(sub);
        }
    }
}

static void WTBASwizzle(Class cls, SEL sel, IMP newImp, IMP *origOut) {
    if (!cls || !sel || !newImp) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    IMP oldImp = method_setImplementation(m, newImp);
    if (origOut) *origOut = oldImp;
}

__attribute__((constructor))
static void WTBAInitialize(void) {
    // Only activate inside WeType keyboard extension — NEVER touch main app or App Groups!
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (![bundleID containsString:@"keyboard"] && ![bundleID containsString:@"plugin"]) {
        return;
    }

    // Process-wide double-load guard
    if (getenv("WTBA_HOOKS_INSTALLED") != NULL) {
        return;
    }
    setenv("WTBA_HOOKS_INSTALLED", "1", 1);

    dispatch_async(dispatch_get_main_queue(), ^{
        Class wbKeyCls = NSClassFromString(@"WBKeyView");
        WTBASwizzle(wbKeyCls, @selector(layoutSubviews), (IMP)wtba_WBKeyView_layoutSubviews, (IMP *)&orig_WBKeyView_layoutSubviews);
        WTBASwizzle(wbKeyCls, @selector(setHighlighted:), (IMP)wtba_WBKeyView_setHighlighted, (IMP *)&orig_WBKeyView_setHighlighted);

        Class wbReturnCls = NSClassFromString(@"WBReturnKeyView");
        WTBASwizzle(wbReturnCls, NSSelectorFromString(@"updateReturnStyle"), (IMP)wtba_WBReturnKeyView_updateReturnStyle, (IMP *)&orig_WBReturnKeyView_updateReturnStyle);
        WTBASwizzle(wbReturnCls, NSSelectorFromString(@"backgroundColorForCurrentState"), (IMP)wtba_WBReturnKeyView_backgroundColor, (IMP *)&orig_WBReturnKeyView_backgroundColor);

        Class inputVCCls = [UIInputViewController class];
        WTBASwizzle(inputVCCls, @selector(textDidChange:), (IMP)wtba_UIInputVC_textDidChange, (IMP *)&orig_UIInputVC_textDidChange);
        WTBASwizzle(inputVCCls, @selector(viewWillAppear:), (IMP)wtba_UIInputVC_viewWillAppear, (IMP *)&orig_UIInputVC_viewWillAppear);

        Class wbItemCls = NSClassFromString(@"WBKeyViewItem");
        WTBASwizzle(wbItemCls, NSSelectorFromString(@"cornerRadius"), (IMP)wtba_WBKeyViewItem_cornerRadius, (IMP *)&orig_WBKeyViewItem_cornerRadius);

        Class wbT9Cls = NSClassFromString(@"WBT9Panel");
        WTBASwizzle(wbT9Cls, @selector(layoutSubviews), (IMP)wtba_WBT9Panel_layoutSubviews, (IMP *)&orig_WBT9Panel_layoutSubviews);

        Class wbKbCls = NSClassFromString(@"WBKeyboardView");
        WTBASwizzle(wbKbCls, @selector(layoutSubviews), (IMP)wtba_WBKeyboardView_layoutSubviews, (IMP *)&orig_WBKeyboardView_layoutSubviews);
    });
}

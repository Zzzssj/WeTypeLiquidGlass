#import "WTLGKeyboardClassifier.h"

static const NSInteger kWTLGManagedBackdropTag = 0x57544C01;
static const NSInteger kWTLGManagedKeyCapTag   = 0x57544C02;
static const NSInteger kWTLGManagedToastTag    = 0x57544C03;

@implementation WTLGKeyCandidate
@end

@implementation WTLGKeyboardClassifier

#pragma mark - Text Helpers

+ (NSString *)normalizedTextForView:(UIView *)view {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    [self collectTextFromView:view into:parts depth:0];
    if (parts.count == 0) {
        if (view.accessibilityLabel.length > 0) {
            return [view.accessibilityLabel stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
        return @"";
    }
    return [[parts componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (void)collectTextFromView:(UIView *)view into:(NSMutableArray<NSString *> *)parts depth:(NSInteger)depth {
    if (!view || view.hidden || view.alpha < 0.05 || depth > 4) return;
    if (view.tag == kWTLGManagedBackdropTag || view.tag == kWTLGManagedKeyCapTag || view.tag == kWTLGManagedToastTag) return;

    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)view).text;
        if (t.length > 0) {
            [parts addObject:t];
        }
        return;
    }
    if ([view isKindOfClass:[UIButton class]]) {
        NSString *t = [(UIButton *)view titleForState:UIControlStateNormal];
        if (t.length > 0) {
            [parts addObject:t];
        }
    }
    for (UIView *sub in view.subviews) {
        [self collectTextFromView:sub into:parts depth:depth + 1];
    }
}

+ (BOOL)isKeyLikeDimensions:(CGRect)frame inRootBounds:(CGRect)rootBounds {
    if (CGRectIsEmpty(frame) || CGRectIsEmpty(rootBounds)) return NO;
    CGFloat w = frame.size.width;
    CGFloat h = frame.size.height;
    // 排除顶部的工具栏 / 候选词条（通常位于根视图最上方 ~44pt 内）
    CGFloat topToolbarLimit = MIN(42.0, rootBounds.size.height * 0.14);
    if (CGRectGetMaxY(frame) <= topToolbarLimit + 4.0) {
        return NO;
    }
    // 合理按键尺寸范围（兼容 iPhone SE 到 Pro Max，包含九宫格大键、数字键、空格、左侧符号列）
    if (w < 26.0 || h < 28.0) return NO;
    if (w > rootBounds.size.width * 0.72) return NO;
    if (h > rootBounds.size.height * 0.45) return NO;
    return YES;
}

#pragma mark - Mode Detection

+ (WTLGKeyboardMode)detectModeForRootView:(UIView *)rootView {
    if (!rootView || CGRectIsEmpty(rootView.bounds)) {
        return WTLGKeyboardModeOther;
    }

    NSMutableSet<NSString *> *upperTokens = [NSMutableSet set];
    NSMutableSet<NSString *> *singleDigits = [NSMutableSet set];
    NSMutableSet<NSString *> *qwertyLetters = [NSMutableSet set];

    [self scanTokensInView:rootView
                  rootView:rootView
               upperTokens:upperTokens
              singleDigits:singleDigits
             qwertyLetters:qwertyLetters
                     depth:0];

    // 1. 先检查是否为 26 键 QWERTY（若同时出现多个独立字母键，直接排除）
    NSSet<NSString *> *qwertyProbe = [NSSet setWithObjects:@"Q", @"W", @"E", @"R", @"T", @"Y", @"A", @"S", @"D", @"F", nil];
    NSInteger qwertyHits = 0;
    for (NSString *ch in qwertyProbe) {
        if ([qwertyLetters containsObject:ch]) {
            qwertyHits++;
        }
    }
    if (qwertyHits >= 6) {
        return WTLGKeyboardModeOther;
    }

    // 2. 检查九宫格拼音特征（ABC / DEF / GHI / JKL / MNO / PQRS / TUV / WXYZ）
    NSArray<NSString *> *t9Clusters = @[@"ABC", @"DEF", @"GHI", @"JKL", @"MNO", @"PQRS", @"TUV", @"WXYZ"];
    NSInteger t9Hits = 0;
    for (NSString *cluster in t9Clusters) {
        if ([upperTokens containsObject:cluster]) {
            t9Hits++;
        }
    }
    if (t9Hits >= 4) {
        return WTLGKeyboardModeT9Pinyin;
    }

    // 3. 检查数字键盘特征（0-9 至少出现 8 个独立数字键，且非 26 键）
    if (singleDigits.count >= 8) {
        return WTLGKeyboardModeNumberPad;
    }

    return WTLGKeyboardModeOther;
}

+ (void)scanTokensInView:(UIView *)view
                rootView:(UIView *)rootView
             upperTokens:(NSMutableSet<NSString *> *)upperTokens
            singleDigits:(NSMutableSet<NSString *> *)singleDigits
           qwertyLetters:(NSMutableSet<NSString *> *)qwertyLetters
                   depth:(NSInteger)depth {
    if (!view || view.hidden || view.alpha < 0.05 || depth > 10) return;
    if (view.tag == kWTLGManagedBackdropTag || view.tag == kWTLGManagedKeyCapTag || view.tag == kWTLGManagedToastTag) return;

    CGRect frameInRoot = [view convertRect:view.bounds toView:rootView];
    // 跳过顶部候选栏/工具栏文本
    CGFloat topGuard = MIN(40.0, rootView.bounds.size.height * 0.13);
    if (CGRectGetMaxY(frameInRoot) > topGuard) {
        NSString *text = nil;
        if ([view isKindOfClass:[UILabel class]]) {
            text = ((UILabel *)view).text;
        } else if ([view isKindOfClass:[UIButton class]]) {
            text = [(UIButton *)view titleForState:UIControlStateNormal];
        } else if (view.accessibilityLabel.length > 0 && view.subviews.count <= 2) {
            text = view.accessibilityLabel;
        }

        if (text.length > 0) {
            NSString *trimmed = [[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
            NSString *compact = [[trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""];
            if (compact.length > 0) {
                [upperTokens addObject:compact];
                // 拆分空格（处理类似 "2 ABC" 合并在一个 label 的情况）
                NSArray<NSString *> *segs = [trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                for (NSString *s in segs) {
                    if (s.length > 0) {
                        [upperTokens addObject:s];
                    }
                }
                if (compact.length == 1) {
                    unichar c = [compact characterAtIndex:0];
                    if (c >= '0' && c <= '9') {
                        [singleDigits addObject:compact];
                    } else if (c >= 'A' && c <= 'Z') {
                        [qwertyLetters addObject:compact];
                    }
                }
            }
        }
    }

    for (UIView *sub in view.subviews) {
        [self scanTokensInView:sub
                      rootView:rootView
                   upperTokens:upperTokens
                  singleDigits:singleDigits
                 qwertyLetters:qwertyLetters
                         depth:depth + 1];
    }
}

#pragma mark - Key Collection & Role Classification

+ (NSArray<WTLGKeyCandidate *> *)collectKeysInRootView:(UIView *)rootView mode:(WTLGKeyboardMode)mode {
    if (!rootView || mode == WTLGKeyboardModeOther) {
        return @[];
    }

    NSMutableArray<UIView *> *rawViews = [NSMutableArray array];
    NSArray<NSString *> *explicitNames = [WTLGConfig sharedConfig].explicitKeyClassNames;

    [self findKeyViewsIn:rootView
                rootView:rootView
           explicitNames:explicitNames
                 results:rawViews
                   depth:0];

    // 去重：如果父视图和子视图都被命中，优先保留最合适的按键容器层（通常外层代表整个按键）
    NSMutableArray<UIView *> *filtered = [NSMutableArray array];
    for (UIView *candidate in rawViews) {
        BOOL hasSelectedAncestor = NO;
        UIView *p = candidate.superview;
        while (p && p != rootView) {
            if ([rawViews containsObject:p]) {
                hasSelectedAncestor = YES;
                break;
            }
            p = p.superview;
        }
        if (!hasSelectedAncestor) {
            [filtered addObject:candidate];
        }
    }

    NSMutableArray<WTLGKeyCandidate *> *candidates = [NSMutableArray arrayWithCapacity:filtered.count];
    for (UIView *v in filtered) {
        CGRect f = [v convertRect:v.bounds toView:rootView];
        NSString *text = [self normalizedTextForView:v];
        WTLGKeyRole role = [self classifyKeyView:v text:text frameInRoot:f rootBounds:rootView.bounds mode:mode];
        if (role == WTLGKeyRoleIgnore) continue;

        WTLGKeyCandidate *item = [[WTLGKeyCandidate alloc] init];
        item.view = v;
        item.role = role;
        item.detectedText = text;
        item.frameInRoot = f;
        [candidates addObject:item];
    }

    return candidates;
}

+ (void)findKeyViewsIn:(UIView *)view
              rootView:(UIView *)rootView
         explicitNames:(NSArray<NSString *> *)explicitNames
               results:(NSMutableArray<UIView *> *)results
                 depth:(NSInteger)depth {
    if (!view || view.hidden || view.alpha < 0.05 || depth > 9) return;
    if (view.tag == kWTLGManagedBackdropTag || view.tag == kWTLGManagedKeyCapTag || view.tag == kWTLGManagedToastTag) return;

    NSString *clsName = NSStringFromClass([view class]);

    // 1. 优先匹配显式配置的类名
    if (explicitNames.count > 0) {
        if ([explicitNames containsObject:clsName]) {
            CGRect f = [view convertRect:view.bounds toView:rootView];
            if ([self isKeyLikeDimensions:f inRootBounds:rootView.bounds]) {
                [results addObject:view];
                return;
            }
        }
    }

    // 2. 通用启发式：寻找看起来像独立按键的控件
    if (view != rootView) {
        BOOL ignored = NO;
        for (NSString *prefix in [WTLGConfig sharedConfig].ignoredClassNamePrefixes) {
            if ([clsName hasPrefix:prefix]) {
                ignored = YES;
                break;
            }
        }

        if (!ignored) {
            CGRect frameInRoot = [view convertRect:view.bounds toView:rootView];
            if ([self isKeyLikeDimensions:frameInRoot inRootBounds:rootView.bounds]) {
                BOOL isControl = [view isKindOfClass:[UIControl class]];
                BOOL hasKeyNameHint = ([clsName rangeOfString:@"Key" options:NSCaseInsensitiveSearch].location != NSNotFound &&
                                       [clsName rangeOfString:@"Keyboard" options:NSCaseInsensitiveSearch].location == NSNotFound);
                BOOL hasVisualKeyShape = (view.layer.cornerRadius >= 2.0 ||
                                          view.layer.shadowOpacity > 0.01 ||
                                          (view.backgroundColor != nil && CGColorGetAlpha(view.backgroundColor.CGColor) > 0.05));
                BOOL isLeafContainer = (view.subviews.count <= 6);

                // 排除纯 Label / 纯 ImageView（它们通常是按键内部的子元素，而不是按键容器）
                BOOL isInnerLeaf = [view isKindOfClass:[UILabel class]] || [view isKindOfClass:[UIImageView class]];

                if (!isInnerLeaf && isLeafContainer && (isControl || hasKeyNameHint || hasVisualKeyShape)) {
                    // 确认不是包含多个子按键的大面板
                    if (![self looksLikeMultiKeyContainer:view rootView:rootView]) {
                        [results addObject:view];
                        return;
                    }
                }
            }
        }
    }

    for (UIView *sub in view.subviews) {
        [self findKeyViewsIn:sub
                    rootView:rootView
               explicitNames:explicitNames
                     results:results
                       depth:depth + 1];
    }
}

+ (BOOL)looksLikeMultiKeyContainer:(UIView *)view rootView:(UIView *)rootView {
    NSInteger keySizedChildren = 0;
    for (UIView *sub in view.subviews) {
        if (sub.hidden || sub.alpha < 0.05) continue;
        if ([sub isKindOfClass:[UILabel class]] || [sub isKindOfClass:[UIImageView class]]) continue;
        if (sub.tag == kWTLGManagedKeyCapTag) continue;
        CGRect sf = [sub convertRect:sub.bounds toView:rootView];
        if (sf.size.width >= 26.0 && sf.size.height >= 28.0 &&
            sf.size.width < view.bounds.size.width * 0.85) {
            keySizedChildren++;
            if (keySizedChildren >= 2) return YES;
        }
    }
    return NO;
}

+ (WTLGKeyRole)classifyKeyView:(UIView *)view
                          text:(NSString *)text
                   frameInRoot:(CGRect)frameInRoot
                    rootBounds:(CGRect)rootBounds
                          mode:(WTLGKeyboardMode)mode {
    NSString *upper = [[text uppercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // 检查强调色（发送 / 搜索 / 前往 / 完成 / 蓝底确认键）
    if (view.backgroundColor) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([view.backgroundColor getRed:&r green:&g blue:&b alpha:&a]) {
            if (a > 0.5 && b > 0.65 && b > r + 0.25) {
                return WTLGKeyRoleAccent;
            }
        }
    }
    NSSet<NSString *> *accentKeywords = [NSSet setWithObjects:@"发送", @"搜索", @"前往", @"完成", @"确定", @"确认", @"DONE", @"GO", @"SEARCH", @"SEND", nil];
    if ([accentKeywords containsObject:upper]) {
        return WTLGKeyRoleAccent;
    }

    // 明确的次要功能键关键词
    NSSet<NSString *> *secondaryKeywords = [NSSet setWithObjects:
        @"123", @"符", @"符号", @"重输", @"分词", @"换行", @"返回", @"中", @"英", @"EN", @"中/英",
        @"DEL", @"DELETE", @"RETURN", @"BACK", @"表情", @"😀", @"，", @"。", @"？", @"！", @"、", @"@", nil];
    if ([secondaryKeywords containsObject:upper]) {
        return WTLGKeyRoleSecondary;
    }

    // 主按键判断
    if (mode == WTLGKeyboardModeT9Pinyin) {
        // 九宫格主体区域（通常在水平 18% ~ 82% 之间，且包含 ABC/DEF/... 或 空格 / 分词）
        NSArray<NSString *> *t9Keys = @[@"ABC", @"DEF", @"GHI", @"JKL", @"MNO", @"PQRS", @"TUV", @"WXYZ", @"空格", @"SPACE", @"@", @"分词"];
        for (NSString *k in t9Keys) {
            if ([upper rangeOfString:k].location != NSNotFound) {
                return WTLGKeyRolePrimary;
            }
        }
        // 位于左右两侧窄列（左侧符号栏、右侧删除/重输/换行栏）默认为次要功能键
        CGFloat centerX = CGRectGetMidX(frameInRoot);
        if (centerX < rootBounds.size.width * 0.18 || centerX > rootBounds.size.width * 0.82) {
            return WTLGKeyRoleSecondary;
        }
        // 底部宽空格键
        if (frameInRoot.size.width > rootBounds.size.width * 0.28 &&
            CGRectGetMidY(frameInRoot) > rootBounds.size.height * 0.72) {
            return WTLGKeyRolePrimary;
        }
        return WTLGKeyRolePrimary;
    }

    if (mode == WTLGKeyboardModeNumberPad) {
        // 0-9 数字键和小数点为主键
        if (upper.length == 1) {
            unichar c = [upper characterAtIndex:0];
            if ((c >= '0' && c <= '9') || c == '.') {
                return WTLGKeyRolePrimary;
            }
        }
        // 左右两侧功能列
        CGFloat centerX = CGRectGetMidX(frameInRoot);
        if (centerX < rootBounds.size.width * 0.18 || centerX > rootBounds.size.width * 0.82) {
            return WTLGKeyRoleSecondary;
        }
        return WTLGKeyRoleSecondary;
    }

    return WTLGKeyRoleIgnore;
}

@end

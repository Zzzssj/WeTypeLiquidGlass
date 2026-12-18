#import "WTLGKeyboardClassifier.h"

@implementation WTLGKeyCandidate
@end

@implementation WTLGKeyboardClassifier

#pragma mark - Helpers

+ (BOOL)isKeyViewClass:(UIView *)view {
    if (!view) return NO;
    NSString *cls = NSStringFromClass([view class]);
    return ([cls isEqualToString:@"WBKeyView"] ||
            [cls isEqualToString:@"WBRuleKeyView"] ||
            [cls isEqualToString:@"WBReturnKeyView"] ||
            [cls isEqualToString:@"WBNewlineKeyView"] ||
            ([cls hasPrefix:@"WB"] && [cls hasSuffix:@"KeyView"]));
}

+ (NSString *)directTextInKeyView:(UIView *)keyView {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (UIView *sub in keyView.subviews) {
        if (sub.hidden || sub.alpha < 0.05) continue;
        if ([sub isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)sub).text;
            if (t.length > 0) [parts addObject:t];
        }
    }
    return [[parts componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (UIView *)findViewWithClassName:(NSString *)className inView:(UIView *)root depth:(NSInteger)depth {
    if (!root || depth > 8) return nil;
    if ([NSStringFromClass([root class]) isEqualToString:className]) {
        return root;
    }
    for (UIView *sub in root.subviews) {
        UIView *found = [self findViewWithClassName:className inView:sub depth:depth + 1];
        if (found) return found;
    }
    return nil;
}

#pragma mark - Active Panel & Mode Detection

+ (nullable UIView *)findActiveKeyPanelInRootView:(UIView *)rootView outMode:(WTLGKeyboardMode *)outMode {
    if (outMode) *outMode = WTLGKeyboardModeOther;
    if (!rootView) return nil;

    // 精准定位 WBKeyboardView，彻底隔离 WBTopBar / 候选栏 / 工具栏
    UIView *kbView = [self findViewWithClassName:@"WBKeyboardView" inView:rootView depth:0];
    if (!kbView) return nil;

    for (UIView *panel in kbView.subviews) {
        if (panel.hidden || panel.alpha < 0.05 || CGRectIsEmpty(panel.bounds)) continue;

        WTLGKeyboardMode mode = [self detectModeForPanel:panel];
        if (mode != WTLGKeyboardModeOther) {
            if (outMode) *outMode = mode;
            return panel;
        }
    }
    return nil;
}

+ (WTLGKeyboardMode)detectModeForPanel:(UIView *)panel {
    NSString *clsName = NSStringFromClass([panel class]);

    // 1. 直接通过微信输入法九宫格面板类名快速命中
    if ([clsName rangeOfString:@"T9" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return WTLGKeyboardModeT9Pinyin;
    }

    // 2. 扫描面板直接子按键的文本，精准区分九宫格 / 数字 / 26键
    NSMutableSet<NSString *> *upperTokens = [NSMutableSet set];
    NSMutableSet<NSString *> *singleDigits = [NSMutableSet set];
    NSMutableSet<NSString *> *qwertyLetters = [NSMutableSet set];

    for (UIView *sub in panel.subviews) {
        if (sub.hidden || sub.alpha < 0.05) continue;
        if (![self isKeyViewClass:sub]) continue;

        NSString *t = [[self directTextInKeyView:sub] uppercaseString];
        if (t.length == 0) continue;

        [upperTokens addObject:t];
        if (t.length == 1) {
            unichar c = [t characterAtIndex:0];
            if (c >= '0' && c <= '9') {
                [singleDigits addObject:t];
            } else if (c >= 'A' && c <= 'Z') {
                [qwertyLetters addObject:t];
            }
        }
    }

    // 排除 26 键 QWERTY
    NSSet<NSString *> *qwertyProbe = [NSSet setWithObjects:@"Q", @"W", @"E", @"R", @"T", @"Y", @"A", @"S", @"D", @"F", nil];
    NSInteger qwertyHits = 0;
    for (NSString *ch in qwertyProbe) {
        if ([qwertyLetters containsObject:ch]) qwertyHits++;
    }
    if (qwertyHits >= 6) {
        return WTLGKeyboardModeOther;
    }

    // 九宫格特征
    NSArray<NSString *> *t9Clusters = @[@"ABC", @"DEF", @"GHI", @"JKL", @"MNO", @"PQRS", @"TUV", @"WXYZ"];
    NSInteger t9Hits = 0;
    for (NSString *cluster in t9Clusters) {
        if ([upperTokens containsObject:cluster]) t9Hits++;
    }
    if (t9Hits >= 4) {
        return WTLGKeyboardModeT9Pinyin;
    }

    // 数字键盘特征（0-9 至少出现 8 个）
    if (singleDigits.count >= 8) {
        return WTLGKeyboardModeNumberPad;
    }

    return WTLGKeyboardModeOther;
}

#pragma mark - Collect Keys

+ (NSArray<WTLGKeyCandidate *> *)collectKeysInPanel:(UIView *)panel mode:(WTLGKeyboardMode)mode {
    if (!panel || mode == WTLGKeyboardModeOther) return @[];

    NSMutableArray<WTLGKeyCandidate *> *result = [NSMutableArray array];
    CGFloat panelW = panel.bounds.size.width;

    for (UIView *sub in panel.subviews) {
        if (sub.hidden || sub.alpha < 0.05 || CGRectIsEmpty(sub.bounds)) continue;
        if (![self isKeyViewClass:sub]) continue;

        NSString *text = [self directTextInKeyView:sub];
        WTLGKeyRole role = [self classifyKeyView:sub text:text panelWidth:panelW mode:mode];
        if (role == WTLGKeyRoleIgnore) continue;

        WTLGKeyCandidate *item = [[WTLGKeyCandidate alloc] init];
        item.view = sub;
        item.role = role;
        item.detectedText = text;
        [result addObject:item];
    }
    return result;
}

+ (WTLGKeyRole)classifyKeyView:(UIView *)keyView
                          text:(NSString *)text
                    panelWidth:(CGFloat)panelW
                          mode:(WTLGKeyboardMode)mode {
    NSString *clsName = NSStringFromClass([keyView class]);
    NSString *upper = [text uppercaseString];

    // 1. 回车 / 发送 / 搜索 / 确定键（WBReturnKeyView）
    if ([clsName isEqualToString:@"WBReturnKeyView"]) {
        // 如果包含发送/搜索/确定/前往/完成，按蓝色强调键显示（与苹果官方一致）
        NSSet<NSString *> *blueTitles = [NSSet setWithObjects:@"发送", @"搜索", @"前往", @"完成", @"确定", @"确认", @"DONE", @"GO", @"SEARCH", @"SEND", nil];
        if ([blueTitles containsObject:upper]) {
            return WTLGKeyRoleAccent;
        }
        return WTLGKeyRoleSecondary;
    }

    // 2. 换行 / 重输键（WBNewlineKeyView）
    if ([clsName isEqualToString:@"WBNewlineKeyView"]) {
        return WTLGKeyRoleSecondary;
    }

    // 3. 左侧符号滚动栏（包含 WBSymbolListView）
    for (UIView *sub in keyView.subviews) {
        if ([NSStringFromClass([sub class]) isEqualToString:@"WBSymbolListView"]) {
            return WTLGKeyRoleSecondary;
        }
    }

    // 4. 明确的功能键文案
    NSSet<NSString *> *secondaryTitles = [NSSet setWithObjects:@"符号", @"123", @"重输", @"换行", @"返回", @"中/英", @"中", @"英", @"EN", nil];
    if ([secondaryTitles containsObject:upper]) {
        return WTLGKeyRoleSecondary;
    }

    // 5. 宽空格键（跨 2 列）-> 主按键
    if (keyView.frame.size.width > panelW * 0.30) {
        return WTLGKeyRolePrimary;
    }

    // 6. 位于最左列（col 0）或最右列（col 4）的按键默认归为次要功能键（如删除键、左侧符号、右列功能键）
    CGFloat midX = CGRectGetMidX(keyView.frame);
    if (midX < panelW * 0.19 || midX > panelW * 0.81) {
        return WTLGKeyRoleSecondary;
    }

    // 7. 中间 3 列在九宫格/数字键盘里均为白色/浅灰主按键（@# / '词 / ABC..WXYZ / 0..9 / .）
    return WTLGKeyRolePrimary;
}

@end

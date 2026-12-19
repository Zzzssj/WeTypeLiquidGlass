#import "WTLGConfig.h"

BOOL WTLGIsWeChatGreen(UIColor * _Nullable color) {
    if (!color) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        return NO;
    }
    if (a < 0.05) return NO;
    return (r < 0.38 && g > 0.48 && g > r + 0.16 && g > b + 0.06);
}

@implementation WTLGConfig

+ (instancetype)sharedConfig {
    static WTLGConfig *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[WTLGConfig alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _enabled = YES;
        _onlyT9AndNumberPad = YES;
        _enableHierarchyInspector = YES;

        _horizontalOuterMargin = 5.0;
        _horizontalKeyGap = 6.0;
        // 对齐苹果 iOS 27 Liquid Glass 官方更圆润的连续圆角
        _keyCornerRadius = 12.0;
        // 对齐苹果官方九宫格与功能键精致字号（15.5pt Medium）
        _unifiedKeycapFontSize = 15.5;
    }
    return self;
}

- (UIColor *)appleBlueColorForDark:(BOOL)isDark {
    if (isDark) {
        return [UIColor colorWithRed:0.039 green:0.518 blue:1.0 alpha:1.0]; // #0A84FF
    }
    return [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0]; // #007AFF
}

#pragma mark - iOS 27 Official Key Colors (Light & Dark)

- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.32];
        }
        // 对齐苹果 iOS 27 深色官方键盘：字母键与功能区完全统一为 0.16 玻璃灰
        return [UIColor colorWithWhite:1.0 alpha:0.16];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.86 green:0.88 blue:0.91 alpha:0.88];
    }
    // Display P3 冷冰雪白（alpha=0.96）：彻底消除微信界面的暖黄观感，保持高对比清爽亮白
    return [UIColor colorWithDisplayP3Red:0.978 green:0.990 blue:1.0 alpha:0.96];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.32];
        }
        // 与字母键完全统一的深色玻璃色
        return [UIColor colorWithWhite:1.0 alpha:0.16];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.86 green:0.88 blue:0.91 alpha:0.92];
    }
    // 功能区与字母键完全统一的 Display P3 冷冰雪白
    return [UIColor colorWithDisplayP3Red:0.978 green:0.990 blue:1.0 alpha:0.96];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.39 blue:0.86 alpha:1.0];
    }
    return [self appleBlueColorForDark:isDark];
}

- (UIColor *)keyShadowColorForDark:(BOOL)isDark {
    // 极克制的冷调微影（浅色 0.10 刚好托出白键边缘立体清爽感，不会出现之前 0.24 那种脏灰条）
    if (isDark) {
        return [UIColor colorWithWhite:0.0 alpha:0.18];
    }
    return [UIColor colorWithRed:0.05 green:0.08 blue:0.16 alpha:0.10];
}

- (UIColor *)candidateTextColorForDark:(BOOL)isDark {
    return isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)candidateHighlightBgForDark:(BOOL)isDark {
    return isDark ? [UIColor colorWithWhite:1.0 alpha:0.12] : [UIColor colorWithWhite:0.0 alpha:0.06];
}

@end

#import "WTLGConfig.h"

BOOL WTLGIsWeChatGreen(UIColor * _Nullable color) {
    if (!color) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        return NO;
    }
    if (a < 0.05) return NO;
    // 微信绿典型范围：#07C160 / #2AAE67 / #1AAD19 / #22C55E 等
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
        _keyCornerRadius = 8.5;

        // 键帽字号缩小 1.8pt，视觉更精致接近苹果原生
        _keycapFontSizeDelta = -1.8;
    }
    return self;
}

- (UIColor *)appleBlueColorForDark:(BOOL)isDark {
    if (isDark) {
        return [UIColor colorWithRed:0.039 green:0.518 blue:1.0 alpha:1.0]; // #0A84FF
    }
    return [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0]; // #007AFF
}

#pragma mark - iOS 27 Official Liquid Glass Key Colors

- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.46];
        }
        return [UIColor colorWithWhite:1.0 alpha:0.30];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.86 green:0.88 blue:0.90 alpha:1.0];
    }
    // 浅色模式纯净纯白，与苹果原生键盘一致
    return [UIColor whiteColor];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.28];
        }
        return [UIColor colorWithWhite:1.0 alpha:0.13];
    }
    if (highlighted) {
        return [UIColor whiteColor];
    }
    // iOS 27 浅色液态玻璃功能键：清透极浅银白灰（不再沉闷发暗）
    return [UIColor colorWithRed:0.84 green:0.86 blue:0.89 alpha:0.65];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.39 blue:0.86 alpha:1.0];
    }
    return [self appleBlueColorForDark:isDark];
}

- (UIColor *)keyShadowColorForDark:(BOOL)isDark {
    // 走 WeType 原生 shadowColorForCurrentState，彻底消除白色阴影同时完整保留原生按下阴影
    if (isDark) {
        return [UIColor colorWithWhite:0.0 alpha:0.42];
    }
    return [UIColor colorWithWhite:0.0 alpha:0.24];
}

- (UIColor *)candidateTextColorForDark:(BOOL)isDark {
    // 候选字采用苹果官方纯黑（浅色）/ 纯白（深色）
    return isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)candidateHighlightBgForDark:(BOOL)isDark {
    return isDark ? [UIColor colorWithWhite:1.0 alpha:0.12] : [UIColor colorWithWhite:0.0 alpha:0.06];
}

@end

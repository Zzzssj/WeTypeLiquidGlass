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
        _keyCornerRadius = 8.5;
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

#pragma mark - iOS 27 Official Key Colors (Light & Dark)

- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithRed:0.46 green:0.46 blue:0.49 alpha:0.94];
        }
        // 使用真实深灰 RGB（即使底层忽略 alpha 也不会发白），贴近苹果深色键盘 #545458
        return [UIColor colorWithRed:0.33 green:0.33 blue:0.35 alpha:0.90];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.86 green:0.88 blue:0.91 alpha:1.0];
    }
    // 纯净冷雪白（消除任何偏黄感）
    return [UIColor colorWithRed:0.992 green:0.996 blue:1.0 alpha:1.0];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithRed:0.33 green:0.33 blue:0.35 alpha:0.92];
        }
        // 苹果官方深色功能键 #323236
        return [UIColor colorWithRed:0.20 green:0.20 blue:0.22 alpha:0.90];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.96 green:0.97 blue:0.99 alpha:1.0];
    }
    // iOS 27 浅色功能键：清透冷银灰（既明显区分主白键，又不沉闷发暗）
    return [UIColor colorWithRed:0.845 green:0.862 blue:0.890 alpha:0.94];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.39 blue:0.86 alpha:1.0];
    }
    return [self appleBlueColorForDark:isDark];
}

- (UIColor *)keyShadowColorForDark:(BOOL)isDark {
    // 彻底去掉静态按键底部的灰色阴影线
    return [UIColor clearColor];
}

- (UIColor *)candidateTextColorForDark:(BOOL)isDark {
    return isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)candidateHighlightBgForDark:(BOOL)isDark {
    return isDark ? [UIColor colorWithWhite:1.0 alpha:0.12] : [UIColor colorWithWhite:0.0 alpha:0.06];
}

@end

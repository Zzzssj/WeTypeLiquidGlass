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
            return [UIColor colorWithRed:0.55 green:0.55 blue:0.58 alpha:0.78];
        }
        // 深色液态玻璃主键：半透明通透深灰（透出底层壁纸光感，且即使去 alpha 也是深灰不会变白）
        return [UIColor colorWithRed:0.42 green:0.42 blue:0.45 alpha:0.62];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.84 green:0.86 blue:0.90 alpha:0.85];
    }
    // 浅色液态玻璃主键：高透纯净纯白（alpha=0.90 让 iOS 27 底层玻璃亮度透出，呈现通透水晶质感）
    return [UIColor colorWithWhite:1.0 alpha:0.90];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithRed:0.42 green:0.42 blue:0.45 alpha:0.72];
        }
        // 深色液态玻璃功能键：更轻透的深灰玻璃
        return [UIColor colorWithRed:0.24 green:0.24 blue:0.27 alpha:0.55];
    }
    if (highlighted) {
        return [UIColor colorWithWhite:1.0 alpha:0.92];
    }
    // 浅色液态玻璃功能键：清透低不透明度冷银灰（与原生顶栏玻璃融为一体）
    return [UIColor colorWithRed:0.72 green:0.75 blue:0.80 alpha:0.32];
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

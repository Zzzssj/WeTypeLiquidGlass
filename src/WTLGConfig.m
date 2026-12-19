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
            return [UIColor colorWithWhite:1.0 alpha:0.46];
        }
        // iOS 27 深色 Liquid Glass 官方主按键通透白阶
        return [UIColor colorWithWhite:1.0 alpha:0.30];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.55 green:0.58 blue:0.63 alpha:0.20];
    }
    // iOS 27 浅色 Liquid Glass 官方高透亮白主按键（通透不发闷）
    return [UIColor colorWithWhite:1.0 alpha:0.97];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.30];
        }
        // iOS 27 深色 Liquid Glass 官方功能键通透白阶
        return [UIColor colorWithWhite:1.0 alpha:0.16];
    }
    if (highlighted) {
        return [UIColor colorWithWhite:1.0 alpha:0.96];
    }
    // iOS 27 浅色 Liquid Glass 轻透浅银灰功能键（告别沉重暗灰，与高透白键协调一致）
    return [UIColor colorWithRed:0.60 green:0.63 blue:0.68 alpha:0.13];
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

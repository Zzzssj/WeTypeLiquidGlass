#import "WTLGConfig.h"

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

        // 5 列精确均分参数（420pt 屏宽下：5 + 77.2*5 + 6*4 + 5 = 420）
        _horizontalOuterMargin = 5.0;
        _horizontalKeyGap = 6.0;

        // 苹果 iOS 26/27 官方连续圆角
        _keyCornerRadius = 8.5;
    }
    return self;
}

#pragma mark - Official Apple iOS Keyboard Colors

- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.44];
        }
        // 苹果官方深色主按键（通透浅灰玻璃）
        return [UIColor colorWithWhite:1.0 alpha:0.30];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.89 green:0.90 blue:0.92 alpha:1.0];
    }
    // 苹果官方浅色主按键（纯净 #FFFFFF，不发灰）
    return [UIColor whiteColor];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.28];
        }
        // 苹果官方深色功能键（低透明深灰玻璃）
        return [UIColor colorWithWhite:1.0 alpha:0.14];
    }
    if (highlighted) {
        return [UIColor whiteColor];
    }
    // 苹果官方浅色功能键（轻透冷灰，叠在 iOS 27 原生浅灰玻璃上呈清透 #D7DAE0，不再发暗发闷）
    return [UIColor colorWithRed:0.74 green:0.76 blue:0.80 alpha:0.36];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.40 blue:0.88 alpha:1.0];
    }
    if (isDark) {
        return [UIColor colorWithRed:0.039 green:0.518 blue:1.0 alpha:1.0];
    }
    return [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0];
}

- (UIColor *)keyDropShadowColorForDark:(BOOL)isDark {
    return [UIColor blackColor];
}

- (CGFloat)keyDropShadowOpacityForDark:(BOOL)isDark {
    // 还原苹果官方键盘清晰的 1pt 底部微投影
    return isDark ? 0.45 : 0.28;
}

@end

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
            return [UIColor colorWithWhite:1.0 alpha:0.42];
        }
        // 苹果官方深色主按键（通透浅灰玻璃）
        return [UIColor colorWithWhite:1.0 alpha:0.28];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.88 green:0.89 blue:0.91 alpha:0.96];
    }
    // 苹果官方浅色主按键（纯净白）
    return [UIColor colorWithWhite:1.0 alpha:0.96];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.28];
        }
        // 苹果官方深色功能键（低透明深灰玻璃）
        return [UIColor colorWithWhite:1.0 alpha:0.12];
    }
    if (highlighted) {
        return [UIColor colorWithWhite:1.0 alpha:0.92];
    }
    // 苹果官方浅色功能键（原生冷灰半透明）
    return [UIColor colorWithRed:0.68 green:0.70 blue:0.74 alpha:0.48];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.40 blue:0.88 alpha:1.0];
    }
    if (isDark) {
        return [UIColor colorWithRed:0.04 green:0.52 blue:1.0 alpha:1.0];
    }
    return [UIColor colorWithRed:0.0 green:0.48 blue:1.0 alpha:1.0];
}

- (UIColor *)keyDropShadowColorForDark:(BOOL)isDark {
    return [UIColor blackColor];
}

- (CGFloat)keyDropShadowOpacityForDark:(BOOL)isDark {
    return isDark ? 0.28 : 0.14;
}

@end

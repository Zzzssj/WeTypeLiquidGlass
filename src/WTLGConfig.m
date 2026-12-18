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
        _preferNativeLiquidGlass = YES;
        _enableHierarchyInspector = YES;

        // 苹果原生 iOS 26/27 九宫格与数字键盘按键间距约水平 6pt、垂直 7-8pt
        // 通过视觉 keycap 内缩，保持微信输入法原有点击热区不变，同时视觉尺寸与间距对齐原生
        _t9PrimaryKeyInsets = UIEdgeInsetsMake(3.5, 3.0, 3.5, 3.0);
        _t9SecondaryKeyInsets = UIEdgeInsetsMake(3.5, 3.0, 3.5, 3.0);
        _numpadPrimaryKeyInsets = UIEdgeInsetsMake(3.5, 3.0, 3.5, 3.0);
        _numpadSecondaryKeyInsets = UIEdgeInsetsMake(3.5, 3.0, 3.5, 3.0);

        // iOS 26/27 Liquid Glass 偏圆润的胶囊圆角（经典 iOS 18 约为 5.0pt，iOS 26/27 约为 8.5~9.5pt）
        _primaryKeyCornerRadius = 9.0;
        _secondaryKeyCornerRadius = 9.0;

        // 留空时使用通用几何 + 文本启发式识别；抓取视图树后可填入精确类名
        _explicitKeyClassNames = @[];
        _ignoredClassNamePrefixes = @[
            @"_UI",
            @"UIInput",
            @"UIVisualEffect",
            @"UITableView",
            @"UICollectionView",
            @"UIScrollView",
        ];
    }
    return self;
}

#pragma mark - Liquid Glass Color Tokens

- (UIColor *)backdropTintColorForDark:(BOOL)isDark {
    if (isDark) {
        // 深色模式：通透深灰玻璃基底，避免发黑发死
        return [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:0.32];
    }
    // 浅色模式：苹果原生浅冷灰玻璃基底，避免纯色背板发灰发脏
    return [UIColor colorWithRed:0.82 green:0.84 blue:0.87 alpha:0.26];
}

- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.38];
        }
        return [UIColor colorWithRed:0.36 green:0.36 blue:0.38 alpha:0.68];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.90 green:0.91 blue:0.93 alpha:0.95];
    }
    return [UIColor colorWithWhite:1.0 alpha:0.88];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:0.28];
        }
        return [UIColor colorWithRed:0.20 green:0.20 blue:0.22 alpha:0.62];
    }
    if (highlighted) {
        return [UIColor colorWithWhite:1.0 alpha:0.82];
    }
    return [UIColor colorWithRed:0.67 green:0.70 blue:0.75 alpha:0.42];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.40 blue:0.88 alpha:0.95];
    }
    if (isDark) {
        return [UIColor colorWithRed:0.04 green:0.52 blue:1.0 alpha:0.92];
    }
    return [UIColor colorWithRed:0.0 green:0.48 blue:1.0 alpha:0.94];
}

- (UIColor *)keySpecularBorderColorForDark:(BOOL)isDark role:(WTLGKeyRole)role {
    if (role == WTLGKeyRoleAccent) {
        return [UIColor colorWithWhite:1.0 alpha:0.28];
    }
    if (isDark) {
        // Liquid Glass 极细高光玻璃边缘
        return [UIColor colorWithWhite:1.0 alpha:0.15];
    }
    return [UIColor colorWithWhite:1.0 alpha:0.68];
}

- (UIColor *)keyDropShadowColorForDark:(BOOL)isDark {
    // 始终使用纯黑低透明度微阴影，绝不出现发白的脏阴影
    return [UIColor blackColor];
}

- (CGFloat)keyDropShadowOpacityForDark:(BOOL)isDark {
    return isDark ? 0.30 : 0.14;
}

- (UIColor *)primaryTextColorForDark:(BOOL)isDark {
    return isDark ? [UIColor colorWithWhite:1.0 alpha:0.96] : [UIColor colorWithWhite:0.0 alpha:0.92];
}

- (UIColor *)secondaryTextColorForDark:(BOOL)isDark {
    return isDark ? [UIColor colorWithWhite:0.94 alpha:0.88] : [UIColor colorWithWhite:0.08 alpha:0.82];
}

@end

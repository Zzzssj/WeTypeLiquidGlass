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
        // 只缩小大于 15.0pt 的九宫格大字母，与两侧功能键原小字号齐平，绝不放大功能键
        _unifiedKeycapFontSize = 15.0;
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
    // 使用 Display P3 纯净冷雪白（alpha=0.91）：消除微信界面偏黄感，同时在 App Store 彩底上保留柔和微透，无凸面气泡边
    return [UIColor colorWithDisplayP3Red:0.985 green:0.992 blue:1.0 alpha:0.91];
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
    // 功能区与字母键完全统一的 Display P3 纯净冷雪白
    return [UIColor colorWithDisplayP3Red:0.985 green:0.992 blue:1.0 alpha:0.91];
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

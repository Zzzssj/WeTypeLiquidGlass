#import "WTLGConfig.h"

static NSString * const kWTLGDefaultsKey = @"WTLGUserConfiguration_v1";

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
        [self applyDefaultValues];
        [self loadFromDefaults];
    }
    return self;
}

- (void)applyDefaultValues {
    _enabled = YES;
    _enableHierarchyInspector = YES;
    _enableT9EqualFiveColumns = YES;
    _enableT26Lowercase = YES;
    _enableT26CleanBottomRow = YES;
    _enableReturnIcons = YES;

    _lightKeyAlpha = 0.96;
    _lightCoolTint = 0.004;
    _darkKeyWhiteAlpha = 0.16;
    _lightKeyShadowOpacity = 0.09;

    _horizontalOuterMargin = 5.0;
    _horizontalKeyGap = 6.0;
    _keyCornerRadius = 12.0;
    _t26KeyCornerRadius = 9.0;
    _t26SideKeyRatio = 0.248;

    _unifiedKeycapFontSize = 15.5;
    _t26LetterFontSize = 24.0;
    _t26LetterWeight = WTLGFontWeightLight; // 默认细体，贴近苹果官方 26 键
    _t26LowercaseOffsetY = -2.0;
}

- (void)loadFromDefaults {
    NSDictionary *dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kWTLGDefaultsKey];
    if (![dict isKindOfClass:[NSDictionary class]]) return;

    if (dict[@"enabled"])                 _enabled                 = [dict[@"enabled"] boolValue];
    if (dict[@"enableT9EqualFiveColumns"]) _enableT9EqualFiveColumns = [dict[@"enableT9EqualFiveColumns"] boolValue];
    if (dict[@"enableT26Lowercase"])      _enableT26Lowercase      = [dict[@"enableT26Lowercase"] boolValue];
    if (dict[@"enableT26CleanBottomRow"]) _enableT26CleanBottomRow = [dict[@"enableT26CleanBottomRow"] boolValue];
    if (dict[@"enableReturnIcons"])       _enableReturnIcons       = [dict[@"enableReturnIcons"] boolValue];

    if (dict[@"lightKeyAlpha"])           _lightKeyAlpha           = [dict[@"lightKeyAlpha"] doubleValue];
    if (dict[@"lightCoolTint"])           _lightCoolTint           = [dict[@"lightCoolTint"] doubleValue];
    if (dict[@"darkKeyWhiteAlpha"])       _darkKeyWhiteAlpha       = [dict[@"darkKeyWhiteAlpha"] doubleValue];
    if (dict[@"lightKeyShadowOpacity"])   _lightKeyShadowOpacity   = [dict[@"lightKeyShadowOpacity"] doubleValue];

    if (dict[@"keyCornerRadius"])         _keyCornerRadius         = [dict[@"keyCornerRadius"] doubleValue];
    if (dict[@"t26KeyCornerRadius"])      _t26KeyCornerRadius      = [dict[@"t26KeyCornerRadius"] doubleValue];
    if (dict[@"t26SideKeyRatio"])         _t26SideKeyRatio         = [dict[@"t26SideKeyRatio"] doubleValue];

    if (dict[@"unifiedKeycapFontSize"])   _unifiedKeycapFontSize   = [dict[@"unifiedKeycapFontSize"] doubleValue];
    if (dict[@"t26LetterFontSize"])       _t26LetterFontSize       = [dict[@"t26LetterFontSize"] doubleValue];
    if (dict[@"t26LetterWeight"])         _t26LetterWeight         = (WTLGFontWeightChoice)[dict[@"t26LetterWeight"] integerValue];
    if (dict[@"t26LowercaseOffsetY"])     _t26LowercaseOffsetY     = [dict[@"t26LowercaseOffsetY"] doubleValue];
}

- (void)saveToDefaults {
    NSDictionary *dict = @{
        @"enabled": @(_enabled),
        @"enableT9EqualFiveColumns": @(_enableT9EqualFiveColumns),
        @"enableT26Lowercase": @(_enableT26Lowercase),
        @"enableT26CleanBottomRow": @(_enableT26CleanBottomRow),
        @"enableReturnIcons": @(_enableReturnIcons),
        @"lightKeyAlpha": @(_lightKeyAlpha),
        @"lightCoolTint": @(_lightCoolTint),
        @"darkKeyWhiteAlpha": @(_darkKeyWhiteAlpha),
        @"lightKeyShadowOpacity": @(_lightKeyShadowOpacity),
        @"keyCornerRadius": @(_keyCornerRadius),
        @"t26KeyCornerRadius": @(_t26KeyCornerRadius),
        @"t26SideKeyRatio": @(_t26SideKeyRatio),
        @"unifiedKeycapFontSize": @(_unifiedKeycapFontSize),
        @"t26LetterFontSize": @(_t26LetterFontSize),
        @"t26LetterWeight": @(_t26LetterWeight),
        @"t26LowercaseOffsetY": @(_t26LowercaseOffsetY),
    };
    [[NSUserDefaults standardUserDefaults] setObject:dict forKey:kWTLGDefaultsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)resetToDefaults {
    [self applyDefaultValues];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kWTLGDefaultsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (UIFontWeight)uiFontWeightForT26 {
    switch (_t26LetterWeight) {
        case WTLGFontWeightLight:   return UIFontWeightLight;
        case WTLGFontWeightMedium:  return UIFontWeightMedium;
        case WTLGFontWeightRegular:
        default:                    return UIFontWeightRegular;
    }
}

- (UIColor *)appleBlueColorForDark:(BOOL)isDark {
    if (isDark) {
        return [UIColor colorWithRed:0.039 green:0.518 blue:1.0 alpha:1.0];
    }
    return [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0];
}

#pragma mark - Dynamic Key Colors

- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (isDark) {
        if (highlighted) {
            return [UIColor colorWithWhite:1.0 alpha:MIN(0.60, _darkKeyWhiteAlpha + 0.16)];
        }
        return [UIColor colorWithWhite:1.0 alpha:_darkKeyWhiteAlpha];
    }
    if (highlighted) {
        return [UIColor colorWithRed:0.86 green:0.88 blue:0.91 alpha:0.92];
    }
    CGFloat r = MAX(0.92, 1.0 - _lightCoolTint);
    CGFloat g = MAX(0.95, 1.0 - _lightCoolTint * 0.5);
    return [UIColor colorWithDisplayP3Red:r green:g blue:1.0 alpha:_lightKeyAlpha];
}

- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    return [self primaryKeyFillColorForDark:isDark highlighted:highlighted];
}

- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted {
    if (highlighted) {
        return [UIColor colorWithRed:0.0 green:0.39 blue:0.86 alpha:1.0];
    }
    return [self appleBlueColorForDark:isDark];
}

- (UIColor *)keyShadowColorForDark:(BOOL)isDark {
    if (isDark) {
        return [UIColor colorWithWhite:0.0 alpha:0.18];
    }
    if (_lightKeyShadowOpacity < 0.005) {
        return [UIColor clearColor];
    }
    return [UIColor colorWithWhite:0.0 alpha:_lightKeyShadowOpacity];
}

- (UIColor *)candidateTextColorForDark:(BOOL)isDark {
    return isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)candidateHighlightBgForDark:(BOOL)isDark {
    return isDark ? [UIColor colorWithWhite:1.0 alpha:0.12] : [UIColor colorWithWhite:0.0 alpha:0.06];
}

@end

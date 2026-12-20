#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WTLGKeyboardMode) {
    WTLGKeyboardModeOther = 0,
    WTLGKeyboardModeT9Pinyin = 1,
    WTLGKeyboardModeNumberPad = 2,
};

typedef NS_ENUM(NSInteger, WTLGKeyRole) {
    WTLGKeyRoleIgnore = 0,
    WTLGKeyRolePrimary = 1,
    WTLGKeyRoleSecondary = 2,
    WTLGKeyRoleAccent = 3,
};

typedef NS_ENUM(NSInteger, WTLGFontWeightChoice) {
    WTLGFontWeightLight   = 0, // 细体（贴近苹果 26 键官方）
    WTLGFontWeightRegular = 1, // 常规
    WTLGFontWeightMedium  = 2, // 中等
};

BOOL WTLGIsWeChatGreen(UIColor * _Nullable color);

@interface WTLGConfig : NSObject

+ (instancetype)sharedConfig;

/// 持久化读取 / 保存 / 重置默认
- (void)loadFromDefaults;
- (void)saveToDefaults;
- (void)resetToDefaults;

// 总开关与功能开关
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL enableHierarchyInspector;
@property (nonatomic, assign) BOOL enableT9EqualFiveColumns;
@property (nonatomic, assign) BOOL enableT26Lowercase;
@property (nonatomic, assign) BOOL enableT26CleanBottomRow;
@property (nonatomic, assign) BOOL enableReturnIcons;

// 颜色与通透度参数（可实时滑动微调）
@property (nonatomic, assign) CGFloat lightKeyAlpha;          // 0.65 ~ 1.00 (默认 0.96)
@property (nonatomic, assign) CGFloat lightCoolTint;          // 0.00 ~ 0.04 (默认 0.004，越大越偏冷白)
@property (nonatomic, assign) CGFloat darkKeyWhiteAlpha;      // 0.08 ~ 0.35 (默认 0.16)
@property (nonatomic, assign) CGFloat lightKeyShadowOpacity;  // 0.00 ~ 0.25 (默认 0.09)

// 布局与圆角参数
@property (nonatomic, assign) CGFloat horizontalOuterMargin;
@property (nonatomic, assign) CGFloat horizontalKeyGap;
@property (nonatomic, assign) CGFloat keyCornerRadius;        // 九宫格/数字圆角 6 ~ 16 (默认 12.0)
@property (nonatomic, assign) CGFloat t26KeyCornerRadius;     // 26 键圆角 5 ~ 14 (默认 9.0)
@property (nonatomic, assign) CGFloat t26SideKeyRatio;        // 26 键底行左右键宽占比 0.18 ~ 0.28 (默认 0.248)

// 字体与垂直居中参数
@property (nonatomic, assign) CGFloat unifiedKeycapFontSize;  // 九宫格字号 13 ~ 19 (默认 15.5)
@property (nonatomic, assign) CGFloat t26LetterFontSize;      // 26 键小写字母字号 19 ~ 27 (默认 24.0)
@property (nonatomic, assign) WTLGFontWeightChoice t26LetterWeight; // 默认 Light（细体）
@property (nonatomic, assign) CGFloat t26LowercaseOffsetY;    // 26 键小写垂直偏移 -8 ~ +4 (默认 -2.0)

// 动态配色查询
- (UIFontWeight)uiFontWeightForT26;
- (UIColor *)appleBlueColorForDark:(BOOL)isDark;
- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)keyShadowColorForDark:(BOOL)isDark;
- (UIColor *)candidateTextColorForDark:(BOOL)isDark;
- (UIColor *)candidateHighlightBgForDark:(BOOL)isDark;

@end

NS_ASSUME_NONNULL_END

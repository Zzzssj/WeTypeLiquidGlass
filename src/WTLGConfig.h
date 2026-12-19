#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WTLGKeyboardMode) {
    WTLGKeyboardModeOther = 0,
    WTLGKeyboardModeT9Pinyin = 1,
    WTLGKeyboardModeNumberPad = 2,
};

typedef NS_ENUM(NSInteger, WTLGKeyRole) {
    WTLGKeyRoleIgnore = 0,
    WTLGKeyRolePrimary = 1,   // 九宫格拼音键 / 数字键 0-9 / 空格
    WTLGKeyRoleSecondary = 2, // 左侧符号栏、符号、123、删除、换行/重输
    WTLGKeyRoleAccent = 3,    // 苹果蓝回车/发送/搜索/确认键
};

/// 判断颜色是否为微信标志性绿色（用于统一替换为苹果蓝）
BOOL WTLGIsWeChatGreen(UIColor * _Nullable color);

@interface WTLGConfig : NSObject

+ (instancetype)sharedConfig;

@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL onlyT9AndNumberPad;
@property (nonatomic, assign) BOOL enableHierarchyInspector;

/// 5 列均分布局参数（仅调整 X 轴位置与宽度，Y 轴高度完全交由微信输入法自身设置）
@property (nonatomic, assign) CGFloat horizontalOuterMargin;
@property (nonatomic, assign) CGFloat horizontalKeyGap;

/// 苹果官方 iOS 27 圆角半径
@property (nonatomic, assign) CGFloat keyCornerRadius;

/// 九宫格主字母与功能键统一目标字号（pt）
@property (nonatomic, assign) CGFloat unifiedKeycapFontSize;

// 苹果官方 iOS 27 配色
- (UIColor *)appleBlueColorForDark:(BOOL)isDark;
- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)keyShadowColorForDark:(BOOL)isDark;
- (UIColor *)candidateTextColorForDark:(BOOL)isDark;
- (UIColor *)candidateHighlightBgForDark:(BOOL)isDark;

@end

NS_ASSUME_NONNULL_END

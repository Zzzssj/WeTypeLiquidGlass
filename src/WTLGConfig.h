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
    WTLGKeyRoleSecondary = 2, // 左侧符号列、删除、重输、切换、换行等
    WTLGKeyRoleAccent = 3,    // 搜索 / 发送 / 确认等蓝色主操作键
};

@interface WTLGConfig : NSObject

+ (instancetype)sharedConfig;

/// 是否启用插件（默认 YES）
@property (nonatomic, assign) BOOL enabled;

/// 是否仅对九宫格拼音与数字键盘生效（默认 YES）
@property (nonatomic, assign) BOOL onlyT9AndNumberPad;

/// 是否优先使用 iOS 26+ 原生 UIGlassEffect（若系统支持，默认 YES）
@property (nonatomic, assign) BOOL preferNativeLiquidGlass;

/// 是否启用三指三击导出视图结构到剪贴板（默认 YES）
@property (nonatomic, assign) BOOL enableHierarchyInspector;

/// 按键视觉内边距（用于在不破坏微信输入法原始布局的前提下，对齐苹果系统键盘按键尺寸与间距）
@property (nonatomic, assign) UIEdgeInsets t9PrimaryKeyInsets;
@property (nonatomic, assign) UIEdgeInsets t9SecondaryKeyInsets;
@property (nonatomic, assign) UIEdgeInsets numpadPrimaryKeyInsets;
@property (nonatomic, assign) UIEdgeInsets numpadSecondaryKeyInsets;

/// iOS 26/27 Liquid Glass 按键圆角半径
@property (nonatomic, assign) CGFloat primaryKeyCornerRadius;
@property (nonatomic, assign) CGFloat secondaryKeyCornerRadius;

/// 若已通过视图抓取器获取到微信输入法的精确按键类名，可填入此处实现 100% 精准匹配
@property (nonatomic, copy) NSArray<NSString *> *explicitKeyClassNames;
@property (nonatomic, copy) NSArray<NSString *> *ignoredClassNamePrefixes;

// 动态色彩 Token（自动适配浅色 / 深色模式）
- (UIColor *)backdropTintColorForDark:(BOOL)isDark;
- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)keySpecularBorderColorForDark:(BOOL)isDark role:(WTLGKeyRole)role;
- (UIColor *)keyDropShadowColorForDark:(BOOL)isDark;
- (CGFloat)keyDropShadowOpacityForDark:(BOOL)isDark;
- (UIColor *)primaryTextColorForDark:(BOOL)isDark;
- (UIColor *)secondaryTextColorForDark:(BOOL)isDark;

@end

NS_ASSUME_NONNULL_END

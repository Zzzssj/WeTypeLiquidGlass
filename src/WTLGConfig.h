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
    WTLGKeyRoleAccent = 3,    // 蓝色确认/发送/搜索键
};

@interface WTLGConfig : NSObject

+ (instancetype)sharedConfig;

/// 是否启用插件
@property (nonatomic, assign) BOOL enabled;

/// 是否仅对九宫格拼音与数字键盘生效
@property (nonatomic, assign) BOOL onlyT9AndNumberPad;

/// 是否开启三指三击导出视图结构
@property (nonatomic, assign) BOOL enableHierarchyInspector;

/// 5 列均分布局参数（与微信输入法原外边距/间距保持和谐一致）
@property (nonatomic, assign) CGFloat horizontalOuterMargin;
@property (nonatomic, assign) CGFloat horizontalKeyGap;

/// 苹果官方圆角半径（无双层框）
@property (nonatomic, assign) CGFloat keyCornerRadius;

// 苹果官方键盘浅色 / 深色按键配色
- (UIColor *)primaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)secondaryKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)accentKeyFillColorForDark:(BOOL)isDark highlighted:(BOOL)highlighted;
- (UIColor *)keyDropShadowColorForDark:(BOOL)isDark;
- (CGFloat)keyDropShadowOpacityForDark:(BOOL)isDark;

@end

NS_ASSUME_NONNULL_END

#import <UIKit/UIKit.h>
#import "WTLGConfig.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT const NSInteger kWTLGBackdropViewTag;
FOUNDATION_EXPORT const NSInteger kWTLGKeyCapViewTag;
FOUNDATION_EXPORT const NSInteger kWTLGReturnIconTag;
FOUNDATION_EXPORT const NSInteger kWTLGKeyGlassTag;

/// 查询当前系统是否支持 iOS 26/27 原生 UIGlassEffect
BOOL WTLGHasNativeGlassEffect(void);

/// 统一可靠判断当前键盘是否处于深色模式（兼容 Spotlight 与任意 App 深色输入框）
BOOL WTLGIsDarkAppearance(UIView * _Nullable view);

/// 记录当前活跃的 UIInputViewController（供深色模式判定使用）
void WTLGSetActiveInputViewController(UIInputViewController * _Nullable vc);

@interface WTLGStyler : NSObject

+ (instancetype)sharedStyler;

- (void)scheduleStylePassForRootView:(UIView *)rootView;

/// 判断某个 WBKeyView 是否位于当前九宫格拼音或数字面板内（基于原生 item.config.name 精准分类）
- (BOOL)isKeyViewInTargetPanel:(UIView *)keyView outRole:(WTLGKeyRole * _Nullable)outRole;

/// 获取某个按键的角色（基于原生键名，不再因点击/布局时序闪烁变灰）
- (WTLGKeyRole)roleForKeyView:(UIView *)keyView;

/// 对键盘根视图执行：原生玻璃底板透出 + 5 列均分 + 键帽字号微调 + 回车图标 + 绿转蓝
- (void)applyStyleToRootView:(UIView *)rootView;

/// 调参面板滑块拖动时立即强制刷新所有按键颜色、圆角与字号
- (void)forceRefreshAllKeysInRootView:(UIView *)rootView;

/// 为单个按键安装或同步 iOS 27 原生 UIGlassEffect 液态玻璃底层（蓝色强调键自动隐藏以保持纯蓝高对比度）
- (void)syncNativeGlassForKeyView:(UIView *)keyView isAccentBlue:(BOOL)isAccentBlue isHighlighted:(BOOL)isHighlighted;

/// 更新单个回车键的图标显示（支持传入当前是否激活为蓝色状态）
- (void)updateReturnIconForKeyView:(UIView *)returnKeyView isActiveBlue:(BOOL)isActiveBlue;

/// 像素级将微信 Logo 中的绿色笔画转为苹果蓝（完整保留白色圆底）
- (void)applyAppleBlueToLogoButton:(UIButton * _Nullable)logoButton;

/// 将候选词 Cell 中的微信绿文字/底色改为苹果官方黑（浅色）/ 白（深色）
- (void)applyOfficialCandidateStyleToCell:(UIView *)cell;

/// 将界面中残留的微信绿色元素统一替换为苹果蓝
- (void)recolorWeChatGreenToAppleBlueInView:(UIView *)rootView;

@end

NS_ASSUME_NONNULL_END

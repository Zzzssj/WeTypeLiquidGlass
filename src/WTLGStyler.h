#import <UIKit/UIKit.h>
#import "WTLGConfig.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT const NSInteger kWTLGBackdropViewTag;
FOUNDATION_EXPORT const NSInteger kWTLGKeyCapViewTag;
FOUNDATION_EXPORT const NSInteger kWTLGReturnIconTag;

@interface WTLGStyler : NSObject

+ (instancetype)sharedStyler;

/// 防抖调度：在同一 RunLoop 内合并多次布局刷新
- (void)scheduleStylePassForRootView:(UIView *)rootView;

/// 判断某个 WBKeyView 是否位于当前九宫格拼音或数字面板内
- (BOOL)isKeyViewInTargetPanel:(UIView *)keyView outRole:(WTLGKeyRole * _Nullable)outRole;

/// 获取某个按键的角色（供原生 backgroundColorForCurrentState 等 Hook 调用）
- (WTLGKeyRole)roleForKeyView:(UIView *)keyView;

/// 对键盘根视图执行：原生玻璃底板透出 + 5 列均分 + 键帽字号微调 + 回车图标 + 绿转蓝
- (void)applyStyleToRootView:(UIView *)rootView;

/// 更新单个回车键的图标显示（前往 / 发送 / 已完成 / 换行 / 搜索 / 确定）
- (void)updateReturnIconForKeyView:(UIView *)returnKeyView titleOverride:(NSString * _Nullable)title;

/// 将微信输入法 Logo 按钮从微信绿转为苹果蓝
- (void)applyAppleBlueToLogoButton:(UIButton * _Nullable)logoButton;

/// 将候选词 Cell 中的微信绿文字/底色改为苹果官方黑（浅色）/ 白（深色）
- (void)applyOfficialCandidateStyleToCell:(UIView *)cell;

/// 将界面中残留的微信绿色元素统一替换为苹果蓝
- (void)recolorWeChatGreenToAppleBlueInView:(UIView *)rootView;

@end

NS_ASSUME_NONNULL_END

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "WTLGConfig.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT const NSInteger kWTLGBackdropViewTag;
FOUNDATION_EXPORT const NSInteger kWTLGKeyCapViewTag;

/// 供 CALayer Hook 查询：当前图层是否禁止外部覆写阴影（彻底防止白色阴影被刷回来）
BOOL WTLGLayerShouldBlockExternalShadow(CALayer *layer);

/// 供 CALayer Hook 查询：当前是否正处于插件内部样式写入阶段
BOOL WTLGIsInsideInternalStylePass(void);

@interface WTLGStyler : NSObject

+ (instancetype)sharedStyler;

/// 防抖调度：在同一 RunLoop 内合并多次 layoutSubviews
- (void)scheduleStylePassForRootView:(UIView *)rootView;

/// 对键盘根视图执行一次模式识别、5 列均分布局与官方配色覆盖
- (void)applyStyleToRootView:(UIView *)rootView;

/// 当按键高亮状态变化时，同步更新按键颜色
- (void)updateHighlightState:(BOOL)highlighted forKeyView:(UIView *)keyView;

@end

NS_ASSUME_NONNULL_END

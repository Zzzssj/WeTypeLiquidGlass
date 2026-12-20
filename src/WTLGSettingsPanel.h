#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT const NSInteger kWTLGSettingsPanelTag;

@interface WTLGSettingsPanel : UIView

/// 在键盘根视图内弹出或关闭实时调参面板
+ (void)toggleInRootView:(UIView *)rootView onChanged:(dispatch_block_t)onChanged;
+ (void)dismissFromRootView:(UIView *)rootView;

@end

NS_ASSUME_NONNULL_END

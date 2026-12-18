#import <UIKit/UIKit.h>
#import "WTLGConfig.h"

NS_ASSUME_NONNULL_BEGIN

@interface WTLGKeyCandidate : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, assign) WTLGKeyRole role;
@property (nonatomic, copy) NSString *detectedText;
@end

@interface WTLGKeyboardClassifier : NSObject

/// 定位微信输入法内部的键盘主面板（如 WBKeyboardView -> WBT9Panel / 数字面板），绝不触碰 WBTopBar
+ (nullable UIView *)findActiveKeyPanelInRootView:(UIView *)rootView outMode:(WTLGKeyboardMode *)outMode;

/// 仅返回该面板下的按键视图及角色（严格限定在面板内部）
+ (NSArray<WTLGKeyCandidate *> *)collectKeysInPanel:(UIView *)panel mode:(WTLGKeyboardMode)mode;

@end

NS_ASSUME_NONNULL_END

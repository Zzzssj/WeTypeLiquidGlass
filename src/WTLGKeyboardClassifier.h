#import <UIKit/UIKit.h>
#import "WTLGConfig.h"

NS_ASSUME_NONNULL_BEGIN

@interface WTLGKeyCandidate : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, assign) WTLGKeyRole role;
@property (nonatomic, copy) NSString *detectedText;
@property (nonatomic, assign) CGRect frameInRoot;
@end

@interface WTLGKeyboardClassifier : NSObject

/// 分析键盘根视图，判断当前是否为九宫格拼音或数字键盘
+ (WTLGKeyboardMode)detectModeForRootView:(UIView *)rootView;

/// 提取当前键盘面板中的所有按键视图，并标注每个按键的角色（主按键 / 功能键 / 强调键）
+ (NSArray<WTLGKeyCandidate *> *)collectKeysInRootView:(UIView *)rootView mode:(WTLGKeyboardMode)mode;

@end

NS_ASSUME_NONNULL_END

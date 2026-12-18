#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WTLGInspector : NSObject

+ (instancetype)sharedInspector;

/// 在键盘根视图上挂载三指三击手势（不拦截正常打字触摸事件）
- (void)attachToRootView:(UIView *)rootView;

/// 导出当前键盘完整视图树、类名与阴影属性到剪贴板及临时文件
- (NSString *)dumpHierarchyForRootView:(UIView *)rootView;

@end

NS_ASSUME_NONNULL_END

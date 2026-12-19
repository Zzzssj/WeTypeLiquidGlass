#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 根据回车键当前文字（前往/发送/已完成/完成/换行/搜索/确定/确认）返回内嵌的模板渲染图标
UIImage * _Nullable WTLGReturnIconForTitle(NSString * _Nullable title);

NS_ASSUME_NONNULL_END

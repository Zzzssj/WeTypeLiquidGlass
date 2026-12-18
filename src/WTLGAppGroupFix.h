#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 安装自签 App Group 兜底修复（解决纯原版微信输入法自签后因 App Group 容器为 nil 导致的启动闪退）
void WTLGInstallAppGroupFix(void);

NS_ASSUME_NONNULL_END

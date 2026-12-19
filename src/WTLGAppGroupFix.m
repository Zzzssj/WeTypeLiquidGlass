#import "WTLGAppGroupFix.h"
#import <objc/runtime.h>
#import <os/log.h>

static NSString *gWTLGProvisionedAppGroup = nil;

/// 从当前签名包的 embedded.mobileprovision 中提取证书真实拥有的 App Group（若有）
static NSString *WTLGReadProvisionedAppGroup(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray<NSString *> *candidatePaths = @[
            [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"embedded.mobileprovision"],
            [[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"../.."] stringByAppendingPathComponent:@"embedded.mobileprovision"]
        ];

        for (NSString *path in candidatePaths) {
            NSData *raw = [NSData dataWithContentsOfFile:path];
            if (raw.length == 0) continue;

            NSData *startTag = [@"<plist" dataUsingEncoding:NSUTF8StringEncoding];
            NSData *endTag = [@"</plist>" dataUsingEncoding:NSUTF8StringEncoding];

            NSRange startRange = [raw rangeOfData:startTag options:0 range:NSMakeRange(0, raw.length)];
            if (startRange.location == NSNotFound) continue;

            NSRange endRange = [raw rangeOfData:endTag options:0 range:NSMakeRange(startRange.location, raw.length - startRange.location)];
            if (endRange.location == NSNotFound) continue;

            NSRange plistRange = NSMakeRange(startRange.location, NSMaxRange(endRange) - startRange.location);
            NSData *plistData = [raw subdataWithRange:plistRange];

            id plist = [NSPropertyListSerialization propertyListWithData:plistData options:0 format:NULL error:nil];
            if (![plist isKindOfClass:[NSDictionary class]]) continue;

            NSDictionary *entitlements = plist[@"Entitlements"];
            if (![entitlements isKindOfClass:[NSDictionary class]]) continue;

            NSArray *groups = entitlements[@"com.apple.security.application-groups"];
            if ([groups isKindOfClass:[NSArray class]] && groups.count > 0) {
                id first = groups.firstObject;
                if ([first isKindOfClass:[NSString class]] && ((NSString *)first).length > 0) {
                    gWTLGProvisionedAppGroup = (NSString *)first;
                    os_log(OS_LOG_DEFAULT, "[WeTypeLiquidGlass] Found provisioned App Group: %{public}@", gWTLGProvisionedAppGroup);
                    break;
                }
            }
        }
    });
    return gWTLGProvisionedAppGroup;
}

static NSURL *WTLGFallbackSandboxGroupURL(NSString *groupIdentifier) {
    NSString *safeName = groupIdentifier.length > 0 ? groupIdentifier : @"default_group";
    safeName = [[safeName componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\:"]] componentsJoinedByString:@"_"];

    NSArray<NSURL *> *urls = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask];
    NSURL *base = urls.firstObject ?: [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    NSURL *groupDir = [[base URLByAppendingPathComponent:@"WTLGAppGroup" isDirectory:YES] URLByAppendingPathComponent:safeName isDirectory:YES];

    [[NSFileManager defaultManager] createDirectoryAtURL:groupDir withIntermediateDirectories:YES attributes:nil error:nil];
    return groupDir;
}

@implementation NSFileManager (WTLGAppGroupFix)

- (nullable NSURL *)wtlg_containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier {
    // 1. 先尝试系统原始返回
    NSURL *origURL = [self wtlg_containerURLForSecurityApplicationGroupIdentifier:groupIdentifier];
    if (origURL) {
        return origURL;
    }

    // 2. 若返回 nil，优先重定向到当前自签证书真实包含的 App Group（支持主 App 与键盘插件共享数据）
    NSString *provisionedGroup = WTLGReadProvisionedAppGroup();
    if (provisionedGroup.length > 0 && ![provisionedGroup isEqualToString:groupIdentifier]) {
        NSURL *remappedURL = [self wtlg_containerURLForSecurityApplicationGroupIdentifier:provisionedGroup];
        if (remappedURL) {
            return remappedURL;
        }
    }

    // 3. 若证书未配置任何 App Group，兜底到应用沙盒可写目录，彻底避免 writeToFile: nil 崩溃
    return WTLGFallbackSandboxGroupURL(groupIdentifier);
}

@end

@implementation NSUserDefaults (WTLGAppGroupFix)

- (nullable instancetype)wtlg_initWithSuiteName:(nullable NSString *)suitename {
    if (suitename.length > 0 && [suitename hasPrefix:@"group."]) {
        NSString *provisionedGroup = WTLGReadProvisionedAppGroup();
        if (provisionedGroup.length > 0 && ![provisionedGroup isEqualToString:suitename]) {
            return [self wtlg_initWithSuiteName:provisionedGroup];
        }
    }
    return [self wtlg_initWithSuiteName:suitename];
}

@end

static void WTLGSwizzleAppGroupMethod(Class cls, SEL origSel, SEL swizSel) {
    Method m1 = class_getInstanceMethod(cls, origSel);
    Method m2 = class_getInstanceMethod(cls, swizSel);
    if (!m1 || !m2) return;
    method_exchangeImplementations(m1, m2);
}

void WTLGInstallAppGroupFix(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // 进程级防重入锁：防止主程序同时加载 WeTypeAppFix.dylib 与 WeTypeLiquidGlass.dylib 时重复交换方法导致“负负得正”失效
        if (getenv("WTLG_APPGROUP_FIX_INSTALLED") != NULL) {
            os_log(OS_LOG_DEFAULT, "[WeTypeLiquidGlass] App Group fix already active in process, skipping duplicate install.");
            return;
        }
        setenv("WTLG_APPGROUP_FIX_INSTALLED", "1", 1);

        WTLGSwizzleAppGroupMethod([NSFileManager class],
                                  @selector(containerURLForSecurityApplicationGroupIdentifier:),
                                  @selector(wtlg_containerURLForSecurityApplicationGroupIdentifier:));
        WTLGSwizzleAppGroupMethod([NSUserDefaults class],
                                  @selector(initWithSuiteName:),
                                  @selector(wtlg_initWithSuiteName:));
        os_log(OS_LOG_DEFAULT, "[WeTypeLiquidGlass] App Group self-sign fix installed.");
    });
}

#import "WTLGInspector.h"
#import "WTLGConfig.h"
#import "WTLGKeyboardClassifier.h"
#import "WTLGStyler.h"
#import "WTLGSettingsPanel.h"
#import <objc/runtime.h>
#import <os/log.h>

static const void *kWTLGInspectorAttachedKey = &kWTLGInspectorAttachedKey;
static const NSInteger kWTLGToastViewTag = 0x57544C03;

@implementation WTLGInspector

+ (instancetype)sharedInspector {
    static WTLGInspector *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[WTLGInspector alloc] init];
    });
    return instance;
}

- (void)attachToRootView:(UIView *)rootView {
    if (!rootView || ![WTLGConfig sharedConfig].enableHierarchyInspector) return;
    if ([objc_getAssociatedObject(rootView, kWTLGInspectorAttachedKey) boolValue]) return;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleInspectorGesture:)];
    tap.numberOfTouchesRequired = 3;
    tap.numberOfTapsRequired = 3;
    tap.cancelsTouchesInView = NO;
    tap.delaysTouchesBegan = NO;
    tap.delaysTouchesEnded = NO;
    [rootView addGestureRecognizer:tap];

    // 备用入口：三指双击也可呼出实时调参面板
    UITapGestureRecognizer *settingsTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleSettingsGesture:)];
    settingsTap.numberOfTouchesRequired = 3;
    settingsTap.numberOfTapsRequired = 2;
    settingsTap.cancelsTouchesInView = NO;
    settingsTap.delaysTouchesBegan = NO;
    settingsTap.delaysTouchesEnded = NO;
    [rootView addGestureRecognizer:settingsTap];

    objc_setAssociatedObject(rootView, kWTLGInspectorAttachedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)handleSettingsGesture:(UITapGestureRecognizer *)gesture {
    UIView *rootView = gesture.view;
    if (!rootView) return;
    __weak UIView *weakRoot = rootView;
    [WTLGSettingsPanel toggleInRootView:rootView onChanged:^{
        UIView *strongRoot = weakRoot;
        if (strongRoot) {
            [[WTLGStyler sharedStyler] forceRefreshAllKeysInRootView:strongRoot];
        }
    }];
}

- (void)handleInspectorGesture:(UITapGestureRecognizer *)gesture {
    UIView *rootView = gesture.view;
    if (!rootView) return;

    NSString *report = [self dumpHierarchyForRootView:rootView];
    UIPasteboard.generalPasteboard.string = report;

    NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"wetype_hierarchy.txt"];
    [report writeToFile:tmpPath atomically:YES encoding:NSUTF8StringEncoding error:nil];

    os_log(OS_LOG_DEFAULT, "[WeTypeLiquidGlass] Hierarchy dumped (%lu chars) to pasteboard & %{public}@",
           (unsigned long)report.length, tmpPath);

    [self showToast:@"已复制键盘视图结构到剪贴板" inView:rootView];
}

- (NSString *)dumpHierarchyForRootView:(UIView *)rootView {
    NSMutableString *out = [NSMutableString string];
    WTLGKeyboardMode mode = WTLGKeyboardModeOther;
    [WTLGKeyboardClassifier findActiveKeyPanelInRootView:rootView outMode:&mode];
    NSString *modeName = (mode == WTLGKeyboardModeT9Pinyin) ? @"T9Pinyin"
                        : (mode == WTLGKeyboardModeNumberPad ? @"NumberPad" : @"Other");
    BOOL isDark = (rootView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    BOOL hasGlass = (NSClassFromString(@"UIGlassEffect") != nil);

    [out appendFormat:@"=== WeTypeLiquidGlass Hierarchy Dump ===\n"];
    [out appendFormat:@"iOS: %@ | Dark: %@ | NativeUIGlassEffect: %@ | DetectedMode: %@\n",
                      UIDevice.currentDevice.systemVersion,
                      isDark ? @"YES" : @"NO",
                      hasGlass ? @"YES" : @"NO",
                      modeName];
    [out appendFormat:@"BundleID: %@ | RootBounds: %@\n\n",
                      NSBundle.mainBundle.bundleIdentifier ?: @"(nil)",
                      NSStringFromCGRect(rootView.bounds)];

    [self appendView:rootView rootView:rootView depth:0 into:out];
    return out;
}

- (NSString *)describeColor:(UIColor *)color {
    if (!color) return @"nil";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        return [NSString stringWithFormat:@"rgba(%.2f,%.2f,%.2f,%.2f)", r, g, b, a];
    }
    CGFloat w = 0;
    if ([color getWhite:&w alpha:&a]) {
        return [NSString stringWithFormat:@"white(%.2f,a=%.2f)", w, a];
    }
    return color.description;
}

- (void)appendView:(UIView *)view rootView:(UIView *)rootView depth:(NSInteger)depth into:(NSMutableString *)out {
    if (!view || depth > 8) return;
    if (view.tag == kWTLGToastViewTag) return;

    NSMutableString *indent = [NSMutableString string];
    for (NSInteger i = 0; i < depth; i++) {
        [indent appendString:@"  "];
    }

    CGRect f = [view convertRect:view.bounds toView:rootView];
    NSMutableString *extras = [NSMutableString string];

    if (view.tag == kWTLGBackdropViewTag) [extras appendString:@" [WTLG_BACKDROP]"];
    if (view.tag == kWTLGKeyCapViewTag)   [extras appendString:@" [WTLG_KEYCAP]"];
    if (view.hidden)                      [extras appendString:@" hidden"];
    if (view.alpha < 0.99)                [extras appendFormat:@" a=%.2f", view.alpha];
    if (view.layer.cornerRadius > 0.1)    [extras appendFormat:@" r=%.1f", view.layer.cornerRadius];
    if (view.backgroundColor)             [extras appendFormat:@" bg=%@", [self describeColor:view.backgroundColor]];
    if (view.layer.shadowOpacity > 0.01) {
        UIColor *sc = view.layer.shadowColor ? [UIColor colorWithCGColor:view.layer.shadowColor] : nil;
        [extras appendFormat:@" shadow(op=%.2f,off=%@,c=%@)",
         view.layer.shadowOpacity,
         NSStringFromCGSize(view.layer.shadowOffset),
         [self describeColor:sc]];
    }
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)view).text;
        if (t.length > 0) [extras appendFormat:@" text=\"%@\"", t];
    } else if ([view isKindOfClass:[UIImageView class]]) {
        UIImage *img = ((UIImageView *)view).image;
        if (img) [extras appendFormat:@" img=%.0fx%.0f", img.size.width, img.size.height];
    }

    [out appendFormat:@"%@<%@> (%.0f,%.0f %.0fx%.0f)%@\n",
                      indent,
                      NSStringFromClass([view class]),
                      f.origin.x, f.origin.y, f.size.width, f.size.height,
                      extras];

    for (UIView *sub in view.subviews) {
        [self appendView:sub rootView:rootView depth:depth + 1 into:out];
    }
}

- (void)showToast:(NSString *)message inView:(UIView *)rootView {
    UIView *old = [rootView viewWithTag:kWTLGToastViewTag];
    [old removeFromSuperview];

    UILabel *toast = [[UILabel alloc] init];
    toast.tag = kWTLGToastViewTag;
    toast.text = message;
    toast.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    toast.textColor = [UIColor whiteColor];
    toast.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.84];
    toast.textAlignment = NSTextAlignmentCenter;
    toast.layer.cornerRadius = 12.0;
    toast.layer.masksToBounds = YES;
    toast.userInteractionEnabled = NO;

    CGFloat w = MIN(rootView.bounds.size.width - 32.0, 230.0);
    toast.frame = CGRectMake((rootView.bounds.size.width - w) * 0.5, 8.0, w, 26.0);
    toast.alpha = 0.0;
    [rootView addSubview:toast];

    [UIView animateWithDuration:0.2 animations:^{
        toast.alpha = 1.0;
    } completion:^(BOOL finished) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.25 animations:^{
                toast.alpha = 0.0;
            } completion:^(BOOL done) {
                [toast removeFromSuperview];
            }];
        });
    }];
}

@end

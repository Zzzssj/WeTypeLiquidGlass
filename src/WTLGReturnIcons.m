#import "WTLGReturnIcons.h"
#import "WTLGReturnIconsData.h"

static UIImage *WTLGLoadEmbeddedIcon(const unsigned char *bytes, NSUInteger length, NSString *cacheKey) {
    static NSMutableDictionary<NSString *, UIImage *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [NSMutableDictionary dictionary];
    });

    UIImage *cached = cache[cacheKey];
    if (cached) return cached;

    NSData *data = [NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
    UIImage *img = [UIImage imageWithData:data scale:3.0];
    if (!img) return nil;

    // 转为模板模式，方便按蓝键(白图标) / 灰键(黑或白图标)自动着纯色
    UIImage *templateImg = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    cache[cacheKey] = templateImg;
    return templateImg;
}

UIImage * _Nullable WTLGReturnIconForTitle(NSString * _Nullable title) {
    if (title.length == 0) return nil;
    NSString *t = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    if ([t isEqualToString:@"前往"] || [t caseInsensitiveCompare:@"Go"] == NSOrderedSame) {
        return WTLGLoadEmbeddedIcon(kWTLGIconGoBytes, kWTLGIconGoLength, @"go");
    }
    if ([t isEqualToString:@"发送"] || [t caseInsensitiveCompare:@"Send"] == NSOrderedSame) {
        return WTLGLoadEmbeddedIcon(kWTLGIconSendBytes, kWTLGIconSendLength, @"send");
    }
    if ([t isEqualToString:@"已完成"] || [t isEqualToString:@"完成"] || [t caseInsensitiveCompare:@"Done"] == NSOrderedSame) {
        return WTLGLoadEmbeddedIcon(kWTLGIconDoneBytes, kWTLGIconDoneLength, @"done");
    }
    if ([t isEqualToString:@"换行"] || [t caseInsensitiveCompare:@"Return"] == NSOrderedSame) {
        return WTLGLoadEmbeddedIcon(kWTLGIconNewlineBytes, kWTLGIconNewlineLength, @"newline");
    }
    if ([t isEqualToString:@"搜索"] || [t caseInsensitiveCompare:@"Search"] == NSOrderedSame) {
        return WTLGLoadEmbeddedIcon(kWTLGIconSearchBytes, kWTLGIconSearchLength, @"search");
    }
    if ([t isEqualToString:@"确定"] || [t isEqualToString:@"确认"] || [t caseInsensitiveCompare:@"OK"] == NSOrderedSame) {
        return WTLGLoadEmbeddedIcon(kWTLGIconConfirmBytes, kWTLGIconConfirmLength, @"confirm");
    }
    return nil;
}

#import "WTLGSettingsPanel.h"
#import "WTLGConfig.h"
#import "WTLGStyler.h"
#import "WTLGInspector.h"
#import <objc/runtime.h>

const NSInteger kWTLGSettingsPanelTag = 0x57544C09;

typedef NS_ENUM(NSInteger, WTLGControlID) {
    WTLGControlLightAlpha = 100,
    WTLGControlLightCool,
    WTLGControlDarkAlpha,
    WTLGControlShadowOpacity,
    WTLGControlT9Radius,
    WTLGControlT26Radius,
    WTLGControlT26SideRatio,
    WTLGControlT9FontSize,
    WTLGControlT26FontSize,
    WTLGControlT26FontWeight,
    WTLGControlT26OffsetY,
    WTLGControlSwitchT26Lower,
    WTLGControlSwitchT26Clean,
    WTLGControlSwitchT9Equal,
    WTLGControlSwitchReturnIcon,
};

@interface WTLGSettingsPanel ()
@property (nonatomic, weak) UIView *hostRootView;
@property (nonatomic, copy) dispatch_block_t onChanged;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, UILabel *> *valueLabels;
@property (nonatomic, strong) UIScrollView *scrollView;
@end

@implementation WTLGSettingsPanel

+ (void)toggleInRootView:(UIView *)rootView onChanged:(dispatch_block_t)onChanged {
    if (!rootView) return;
    UIView *existing = [rootView viewWithTag:kWTLGSettingsPanelTag];
    if (existing) {
        [self dismissFromRootView:rootView];
        return;
    }

    WTLGSettingsPanel *panel = [[WTLGSettingsPanel alloc] initWithFrame:rootView.bounds rootView:rootView onChanged:onChanged];
    panel.alpha = 0.0;
    [rootView addSubview:panel];
    [rootView bringSubviewToFront:panel];
    [UIView animateWithDuration:0.18 animations:^{
        panel.alpha = 1.0;
    }];
}

+ (void)dismissFromRootView:(UIView *)rootView {
    UIView *existing = [rootView viewWithTag:kWTLGSettingsPanelTag];
    if (!existing) return;
    [UIView animateWithDuration:0.15 animations:^{
        existing.alpha = 0.0;
    } completion:^(BOOL finished) {
        [existing removeFromSuperview];
    }];
}

- (instancetype)initWithFrame:(CGRect)frame rootView:(UIView *)rootView onChanged:(dispatch_block_t)onChanged {
    self = [super initWithFrame:frame];
    if (self) {
        _hostRootView = rootView;
        _onChanged = [onChanged copy];
        _valueLabels = [NSMutableDictionary dictionary];
        self.tag = kWTLGSettingsPanelTag;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        BOOL isDark = WTLGIsDarkAppearance(rootView);
        UIColor *bgCol = isDark ? [UIColor colorWithRed:0.12 green:0.12 blue:0.14 alpha:0.93]
                                : [UIColor colorWithRed:0.96 green:0.97 blue:0.98 alpha:0.94];
        UIColor *textCol = isDark ? [UIColor whiteColor] : [UIColor blackColor];
        UIColor *subCol  = isDark ? [UIColor colorWithWhite:0.78 alpha:1.0] : [UIColor colorWithWhite:0.35 alpha:1.0];

        self.backgroundColor = bgCol;
        self.layer.cornerRadius = 18.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        // 顶部标题栏
        CGFloat headerH = 38.0;
        UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, frame.size.width, headerH)];
        header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self addSubview:header];

        UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, 170, headerH)];
        titleLbl.text = @"Liquid Glass 实时调参";
        titleLbl.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        titleLbl.textColor = textCol;
        [header addSubview:titleLbl];

        UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        resetBtn.frame = CGRectMake(frame.size.width - 122, 4, 52, 30);
        resetBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [resetBtn setTitle:@"重置" forState:UIControlStateNormal];
        [resetBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
        resetBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
        [resetBtn addTarget:self action:@selector(handleReset) forControlEvents:UIControlEventTouchUpInside];
        [header addSubview:resetBtn];

        UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        doneBtn.frame = CGRectMake(frame.size.width - 64, 4, 54, 30);
        doneBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [doneBtn setTitle:@"完成" forState:UIControlStateNormal];
        [doneBtn setTitleColor:[[WTLGConfig sharedConfig] appleBlueColorForDark:isDark] forState:UIControlStateNormal];
        doneBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        [doneBtn addTarget:self action:@selector(handleDone) forControlEvents:UIControlEventTouchUpInside];
        [header addSubview:doneBtn];

        UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(0, headerH - 0.5, frame.size.width, 0.5)];
        sep.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        sep.backgroundColor = isDark ? [UIColor colorWithWhite:1.0 alpha:0.12] : [UIColor colorWithWhite:0.0 alpha:0.10];
        [header addSubview:sep];

        // 滚动参数列表
        _scrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, headerH, frame.size.width, frame.size.height - headerH)];
        _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _scrollView.alwaysBounceVertical = YES;
        [self addSubview:_scrollView];

        [self buildControlsWithTextColor:textCol subColor:subCol isDark:isDark];
    }
    return self;
}

- (void)buildControlsWithTextColor:(UIColor *)textCol subColor:(UIColor *)subCol isDark:(BOOL)isDark {
    for (UIView *sub in _scrollView.subviews) {
        [sub removeFromSuperview];
    }
    [_valueLabels removeAllObjects];

    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    CGFloat w = self.bounds.size.width;
    CGFloat y = 8.0;

    // 分组 1：26 键字体与居中
    y = [self addSectionHeader:@"26 键字母与位置（拖动时自动半透明预览）" atY:y width:w color:subCol];
    y = [self addSliderRow:@"26键字母字号" cid:WTLGControlT26FontSize min:19.0 max:27.0 val:cfg.t26LetterFontSize fmt:@"%.1fpt" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addSliderRow:@"26键小写上下偏移" cid:WTLGControlT26OffsetY min:-8.0 max:4.0 val:cfg.t26LowercaseOffsetY fmt:@"%.1fpt" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addWeightRow:@"26键字母粗细" cid:WTLGControlT26FontWeight selected:cfg.t26LetterWeight atY:y width:w textCol:textCol];
    y = [self addSliderRow:@"26键左右键宽度" cid:WTLGControlT26SideRatio min:0.18 max:0.28 val:cfg.t26SideKeyRatio fmt:@"%.0f%%" scaleDisplay:100.0 atY:y width:w textCol:textCol subCol:subCol];

    // 分组 2：颜色与通透度
    y = [self addSectionHeader:@"颜色、通透度与阴影" atY:y + 4 width:w color:subCol];
    y = [self addSliderRow:@"浅色白键透明度" cid:WTLGControlLightAlpha min:0.65 max:1.00 val:cfg.lightKeyAlpha fmt:@"%.2f" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addSliderRow:@"浅色冷白校正" cid:WTLGControlLightCool min:0.00 max:0.035 val:cfg.lightCoolTint fmt:@"%.3f" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addSliderRow:@"深色按键亮度" cid:WTLGControlDarkAlpha min:0.08 max:0.35 val:cfg.darkKeyWhiteAlpha fmt:@"%.2f" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addSliderRow:@"浅色底部微影" cid:WTLGControlShadowOpacity min:0.00 max:0.25 val:cfg.lightKeyShadowOpacity fmt:@"%.2f" atY:y width:w textCol:textCol subCol:subCol];

    // 分组 3：圆角与九宫格字号
    y = [self addSectionHeader:@"圆角与九宫格字号" atY:y + 4 width:w color:subCol];
    y = [self addSliderRow:@"九宫格圆角" cid:WTLGControlT9Radius min:6.0 max:16.0 val:cfg.keyCornerRadius fmt:@"%.1fpt" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addSliderRow:@"26键圆角" cid:WTLGControlT26Radius min:5.0 max:14.0 val:cfg.t26KeyCornerRadius fmt:@"%.1fpt" atY:y width:w textCol:textCol subCol:subCol];
    y = [self addSliderRow:@"九宫格字号" cid:WTLGControlT9FontSize min:13.0 max:19.0 val:cfg.unifiedKeycapFontSize fmt:@"%.1fpt" atY:y width:w textCol:textCol subCol:subCol];

    // 分组 4：功能开关
    y = [self addSectionHeader:@"布局与功能开关" atY:y + 4 width:w color:subCol];
    y = [self addSwitchRow:@"26键默认小写字母" cid:WTLGControlSwitchT26Lower on:cfg.enableT26Lowercase atY:y width:w textCol:textCol];
    y = [self addSwitchRow:@"26键精简底行（去逗号/表情/1234/换行）" cid:WTLGControlSwitchT26Clean on:cfg.enableT26CleanBottomRow atY:y width:w textCol:textCol];
    y = [self addSwitchRow:@"九宫格 5 列精确均分" cid:WTLGControlSwitchT9Equal on:cfg.enableT9EqualFiveColumns atY:y width:w textCol:textCol];
    y = [self addSwitchRow:@"回车键使用自定义图标" cid:WTLGControlSwitchReturnIcon on:cfg.enableReturnIcons atY:y width:w textCol:textCol];

    _scrollView.contentSize = CGSizeMake(w, y + 18.0);
}

#pragma mark - Row Builders

- (CGFloat)addSectionHeader:(NSString *)title atY:(CGFloat)y width:(CGFloat)w color:(UIColor *)color {
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, w - 28, 20)];
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    lbl.textColor = color;
    [_scrollView addSubview:lbl];
    return y + 22.0;
}

- (CGFloat)addSliderRow:(NSString *)title cid:(WTLGControlID)cid min:(float)min max:(float)max val:(float)val fmt:(NSString *)fmt atY:(CGFloat)y width:(CGFloat)w textCol:(UIColor *)textCol subCol:(UIColor *)subCol {
    return [self addSliderRow:title cid:cid min:min max:max val:val fmt:fmt scaleDisplay:1.0 atY:y width:w textCol:textCol subCol:subCol];
}

- (CGFloat)addSliderRow:(NSString *)title cid:(WTLGControlID)cid min:(float)min max:(float)max val:(float)val fmt:(NSString *)fmt scaleDisplay:(CGFloat)scale atY:(CGFloat)y width:(CGFloat)w textCol:(UIColor *)textCol subCol:(UIColor *)subCol {
    CGFloat rowH = 34.0;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 128, rowH)];
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:12.5];
    lbl.textColor = textCol;
    [_scrollView addSubview:lbl];

    UILabel *valLbl = [[UILabel alloc] initWithFrame:CGRectMake(w - 58, y, 46, rowH)];
    valLbl.text = [NSString stringWithFormat:fmt, val * scale];
    valLbl.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightMedium];
    valLbl.textColor = subCol;
    valLbl.textAlignment = NSTextAlignmentRight;
    [_scrollView addSubview:valLbl];
    _valueLabels[@(cid)] = valLbl;

    UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(142, y + 2, w - 204, 30)];
    slider.tag = cid;
    slider.minimumValue = min;
    slider.maximumValue = max;
    slider.value = val;
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self action:@selector(sliderTouchDown:) forControlEvents:UIControlEventTouchDown];
    [slider addTarget:self action:@selector(sliderTouchUp:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [_scrollView addSubview:slider];

    return y + rowH;
}

- (CGFloat)addWeightRow:(NSString *)title cid:(WTLGControlID)cid selected:(WTLGFontWeightChoice)sel atY:(CGFloat)y width:(CGFloat)w textCol:(UIColor *)textCol {
    CGFloat rowH = 36.0;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 120, rowH)];
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:12.5];
    lbl.textColor = textCol;
    [_scrollView addSubview:lbl];

    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"细体", @"常规", @"中等"]];
    seg.tag = cid;
    seg.selectedSegmentIndex = (NSInteger)sel;
    seg.frame = CGRectMake(142, y + 4, w - 156, 28);
    [seg addTarget:self action:@selector(segmentChanged:) forControlEvents:UIControlEventValueChanged];
    [_scrollView addSubview:seg];
    return y + rowH;
}

- (CGFloat)addSwitchRow:(NSString *)title cid:(WTLGControlID)cid on:(BOOL)on atY:(CGFloat)y width:(CGFloat)w textCol:(UIColor *)textCol {
    CGFloat rowH = 36.0;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, w - 80, rowH)];
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:12.5];
    lbl.textColor = textCol;
    [_scrollView addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] init];
    sw.tag = cid;
    sw.on = on;
    sw.transform = CGAffineTransformMakeScale(0.82, 0.82);
    sw.center = CGPointMake(w - 38, y + rowH * 0.5);
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    [_scrollView addSubview:sw];
    return y + rowH;
}

#pragma mark - Live Preview & Actions

- (void)sliderTouchDown:(UISlider *)sender {
    // 拖动滑块时面板变半透明，方便直接看背后键盘的实时变化！
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = 0.32;
    }];
}

- (void)sliderTouchUp:(UISlider *)sender {
    [UIView animateWithDuration:0.15 animations:^{
        self.alpha = 1.0;
    }];
    [[WTLGConfig sharedConfig] saveToDefaults];
}

- (void)sliderChanged:(UISlider *)sender {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    UILabel *valLbl = _valueLabels[@(sender.tag)];
    float v = sender.value;

    switch ((WTLGControlID)sender.tag) {
        case WTLGControlLightAlpha:
            cfg.lightKeyAlpha = v;
            valLbl.text = [NSString stringWithFormat:@"%.2f", v];
            break;
        case WTLGControlLightCool:
            cfg.lightCoolTint = v;
            valLbl.text = [NSString stringWithFormat:@"%.3f", v];
            break;
        case WTLGControlDarkAlpha:
            cfg.darkKeyWhiteAlpha = v;
            valLbl.text = [NSString stringWithFormat:@"%.2f", v];
            break;
        case WTLGControlShadowOpacity:
            cfg.lightKeyShadowOpacity = v;
            valLbl.text = [NSString stringWithFormat:@"%.2f", v];
            break;
        case WTLGControlT9Radius:
            cfg.keyCornerRadius = v;
            valLbl.text = [NSString stringWithFormat:@"%.1fpt", v];
            break;
        case WTLGControlT26Radius:
            cfg.t26KeyCornerRadius = v;
            valLbl.text = [NSString stringWithFormat:@"%.1fpt", v];
            break;
        case WTLGControlT26SideRatio:
            cfg.t26SideKeyRatio = v;
            valLbl.text = [NSString stringWithFormat:@"%.0f%%", v * 100.0];
            break;
        case WTLGControlT9FontSize:
            cfg.unifiedKeycapFontSize = v;
            valLbl.text = [NSString stringWithFormat:@"%.1fpt", v];
            break;
        case WTLGControlT26FontSize:
            cfg.t26LetterFontSize = v;
            valLbl.text = [NSString stringWithFormat:@"%.1fpt", v];
            break;
        case WTLGControlT26OffsetY:
            cfg.t26LowercaseOffsetY = v;
            valLbl.text = [NSString stringWithFormat:@"%.1fpt", v];
            break;
        default:
            break;
    }
    [self notifyLiveRefresh];
}

- (void)segmentChanged:(UISegmentedControl *)sender {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    if (sender.tag == WTLGControlT26FontWeight) {
        cfg.t26LetterWeight = (WTLGFontWeightChoice)sender.selectedSegmentIndex;
    }
    [cfg saveToDefaults];
    [self notifyLiveRefresh];
}

- (void)switchChanged:(UISwitch *)sender {
    WTLGConfig *cfg = [WTLGConfig sharedConfig];
    switch ((WTLGControlID)sender.tag) {
        case WTLGControlSwitchT26Lower:    cfg.enableT26Lowercase = sender.isOn; break;
        case WTLGControlSwitchT26Clean:    cfg.enableT26CleanBottomRow = sender.isOn; break;
        case WTLGControlSwitchT9Equal:     cfg.enableT9EqualFiveColumns = sender.isOn; break;
        case WTLGControlSwitchReturnIcon:  cfg.enableReturnIcons = sender.isOn; break;
        default: break;
    }
    [cfg saveToDefaults];
    [self notifyLiveRefresh];
}

- (void)handleReset {
    [[WTLGConfig sharedConfig] resetToDefaults];
    BOOL isDark = WTLGIsDarkAppearance(self.hostRootView);
    UIColor *textCol = isDark ? [UIColor whiteColor] : [UIColor blackColor];
    UIColor *subCol  = isDark ? [UIColor colorWithWhite:0.78 alpha:1.0] : [UIColor colorWithWhite:0.35 alpha:1.0];
    [self buildControlsWithTextColor:textCol subColor:subCol isDark:isDark];
    [self notifyLiveRefresh];
}

- (void)handleDone {
    [[WTLGConfig sharedConfig] saveToDefaults];
    [self notifyLiveRefresh];
    [WTLGSettingsPanel dismissFromRootView:self.hostRootView];
}

- (void)notifyLiveRefresh {
    if (self.onChanged) {
        self.onChanged();
    }
}

@end

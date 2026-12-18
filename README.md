# WeTypeLiquidGlass

专为**自签免越狱微信输入法（WeType）**打造的 iOS 26/27 原生 **Liquid Glass（液态玻璃）** 视觉改造插件。

## 核心特性

- **零外部依赖（免越狱自签安全）**：纯 Objective-C Runtime Hook，仅链接系统自带的 `Foundation / UIKit / QuartzCore`，不依赖 `CydiaSubstrate` / `ElleKit`，单文件直接注入不闪退。
- **只改九宫格拼音 & 数字键盘**：保留微信输入法原有布局与操作习惯，自动识别当前是否为**九宫格拼音**或**数字键盘**；切到 26 键、表情、手写等面板时自动还原，互不干扰。
- **解决背板调色不和谐**：运行时动态启用 iOS 26+ 原生 `UIGlassEffect`（低版本自动回退 `UIBlurEffectStyleSystemUltraThinMaterial`），并清理中间容器与皮肤插件遗留的纯色背板/贴图，让系统毛玻璃与按键透明层自然融合。
- **彻底去除按键白色阴影**：在 `CALayer` 层级拦截 `setShadowColor:` / `setShadowOpacity:`，防止微信输入法或其它美化插件在 `layoutSubviews` 时把白色阴影刷回来，并替换为苹果原生极细深色微投影。
- **对齐苹果按键尺寸与圆角**：不破坏微信输入法原始点击热区，通过内置 Liquid Glass 按键帽内缩（`UIEdgeInsets`）与连续圆角（`kCACornerCurveContinuous`）还原苹果原生按键比例与间距。
- **内置视图结构抓取器**：在键盘区域**三指三击**即可自动将当前键盘的完整视图树、类名、阴影属性复制到剪贴板，方便进一步像素级精调。

---

## 一、如何云端编译获取 `.dylib`（无需 Mac）

1. 在 GitHub 新建一个仓库（公开或私有均可），将本目录全部文件推送上去。
2. 打开仓库顶部的 **Actions** 标签页，点击 **Build WeTypeLiquidGlass.dylib** -> **Run workflow**。
3. 等待约 30 秒编译完成后，在页面底部的 **Artifacts** 区域下载 `WeTypeLiquidGlass-arm64-dylib.zip`，解压即可得到 `WeTypeLiquidGlass.dylib`。

> 如果你有 Mac + Xcode，直接在终端执行 `make` 即可在 `build/WeTypeLiquidGlass.dylib` 生成成品。

---

## 二、如何注入到自签微信输入法（关键注意事项）

> ⚠️ **最重要的一点**：iOS 第三方输入法真正渲染键盘的进程是 **Keyboard Extension（`PlugIns/WeTypeKeyboard.appex` 或类似的 `.appex` 插件）**，而不是主 App！

使用 **轻松签（ESign）/ 签名工具 / Sideloadly / Cyan** 注入时：
1. **务必勾选注入到 Keyboard Extension（`.appex`）**（若工具支持同时注入主程序与插件，选注入插件即可；插件内已做进程判断，同时注入主程序也不会有副作用）。
2. **建议先关闭或移除之前冲突的「改背板/改按键阴影」类美化插件**，避免多个插件互相抢着改样式；如果想保留其它功能型插件（如语音、剪贴板增强等）则完全兼容。
3. 重签安装后，在 iOS **设置 -> 通用 -> 键盘 -> 微信输入法** 中确认已开启。

---

## 三、如果遇到个别按键没对齐或需要像素级精调

由于微信输入法不同版本内部的私有视图类名可能略有差异，如果注入后你发现：
- 某个特殊按键（例如左侧符号栏、重输键或数字键盘小数点）样式没完全命中，或者
- 微信输入法某个版本使用自定义绘制层导致仍有残留底图

可以按以下步骤抓取真实视图结构：
1. 切到微信输入法的**九宫格拼音**界面，在键盘空白或按键区域用**三根手指连续点击 3 下（三指三击）**。
2. 键盘顶部会弹出提示：`已复制键盘视图结构到剪贴板`。
3. 把剪贴板里的文本直接发给我，我可以立刻把精确类名填入 `src/WTLGConfig.m` 的 `explicitKeyClassNames` 中，并针对你的微信输入法版本做到 **100% 像素级精准还原**。

---

## 四、自定义参数微调（`src/WTLGConfig.m`）

你可以直接在 `src/WTLGConfig.m` 中按个人喜好调整：
- `t9PrimaryKeyInsets` / `numpadPrimaryKeyInsets`：微调按键视觉大小与键距（数值越大，按键越小、缝隙越宽）。
- `primaryKeyCornerRadius` / `secondaryKeyCornerRadius`：按键圆角大小（默认 `9.0pt` 贴近 iOS 26/27 液态玻璃圆润风格；喜欢更方正可改为 `6.0pt`）。
- `backdropTintColorForDark:` / `primaryKeyFillColorForDark:highlighted:`：微调深浅色模式下的玻璃通透度与键帽亮度。

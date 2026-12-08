# Coda 插件（dylib 注入）可行性分析 — 阶段一报告

日期：2026-12-09
目标：把 Safari 风格底栏做成 dylib，注入官方 Coda IPA，自签安装后可用，不越狱。
目标 IPA：官方 Coda **0.1.6-beta1（build 15）**，`wow.caicai.coda`，最低 iOS 16.0。

## 结论：可行（带条件），核心路径已打通

- **隐藏原底栏、叠加自绘胶囊、切页、播放控制、曲名显示、三档设置，全部有落地方案。**
- 最关键的好消息：官方 IPA 的 Mach-O **没有 strip**，符号表完整（290,262 个符号），PlayerService 的 Swift 方法地址可以直接拿到；而且 IPA **本身未签名**（无 `_CodeSignature`、无 `embedded.mobileprovision`），注入后不用脱签，AltStore/SideStore 安装时重签整个包即可。
- 不能做的两件事：直接 hook SwiftUI 结构体（GlassTabBar / IOSMiniPlayerBar 是 struct，无法 swizzle）；直接用 `objc_msgSend` 调 PlayerService 的方法（它的方法不是 `@objc`，不在 ObjC 方法表里）。
- 需真机验证的风险点（见文末）：mini player accessory 视图的定位方式、PlayerService 地址调用的线程要求、滚动收缩档的滚动监听。

---

## 一、目标 IPA 结构

| 项目 | 结果 |
|---|---|
| 文件 | `CodaIOS`，Mach-O 64-bit arm64，37.5 MB |
| 模块 | 主代码在 **`CodaCore`** 模块（不是分叉版的 `Coda` 模块；源码路径是 `CodaCore/IOSMainWindow.swift` 等，说明官方 0.1.6-beta1 的源码布局与公开 0.1.5 分叉不同） |
| 链接库 | SwiftUI、UIKit、MediaPlayer、AVFoundation、AVFAudio、Combine、JavaScriptCore 等 |
| 生命周期 | SwiftUI App（无 `UIApplicationSceneManifest`），根是 UIHostingController |
| 后台模式 | `audio`（锁屏/控制中心/耳机线控都能用，说明已注册 remote command） |
| 签名 | **未签名**（`code_signature: None`，无 `_CodeSignature`，无 `embedded.mobileprovision`） |
| 符号表 | **完整未 strip**：290,262 个符号，含内部 Swift 方法符号；动态导出符号 450 个 |
| ObjC 可见 Swift 类 | 159 个（`_TtC8CodaCore…`），含 PlayerService、SettingsManager、NowPlayingManager、PlayerChromeState |

## 二、底栏相关的符号（已验证存在）

### 2.1 SwiftUI 视图（struct，不可 hook）
`IOSMainWindow`、`GlassTabBar`、`IOSMiniPlayerBar`、`IOSTab`、`SafariStyleBottomBar`（分叉版才有）都是 SwiftUI struct，只存在于 Swift 类型元数据里，没有 ObjC 类、没有可 swizzle 的方法。**不要尝试直接 hook 它们。**

### 2.2 PlayerService（ObjC 可见类，但方法非 @objc）
- 类符号 `_TtC8CodaCore13PlayerService` 存在 → 运行时 `objc_getClass("CodaCore.PlayerService")` 能拿到类。
- 但 `next` / `previous` / `togglePlayPause` **不在 ObjC 方法表里**（`__objc_methname` 中只有 `nextTrackCommand` / `previousTrackCommand` / `togglePlayPauseCommand` 这些 MediaPlayer 的 selector，没有裸的 `next` / `previous`）。所以不能 `objc_msgSend`。
- 替代：直接按 Mach-O 符号表里的地址调用 Swift 方法（见 2.3）。

### 2.3 关键 Swift 方法地址（image base `0x100000000`，已从 symtab 实测）

| 用途 | 符号 | VM 地址 | 文件偏移 |
|---|---|---|---|
| 取 PlayerService 单例 | `PlayerService.shared` accessor (`…6shared_Wz`) | `0x100e1e558` | `0xe1e558` |
| 播放/暂停 | `togglePlayPause()` (`…15togglePlayPauseyyF`) | `0x1004b156c` | `0x4b156c` |
| 上一首 | `previous()` (`…8previousyyF`) | `0x1004b1fa0` | `0x4b1fa0` |
| 下一首 | `advanceToNext(userInitiated:)`（`next()` 被内联，用这个代替，传 `true`） | `0x1004c271c` | `0x4c271c` |
| 取 SettingsManager 单例 | `SettingsManager.shared` accessor | `0x100e1e6d8` | `0xe1e6d8` |
| 取 NowPlayingManager 单例 | `NowPlayingManager.shared` accessor | `0x100e1e520` | `0xe1e520` |

- 运行时地址 = 上表 VM 地址 + dyld slide（`_dyld_get_image_vmaddr_slide(0)`）。这些符号不在动态导出表里，`dlsym` 找不到，必须按地址硬编码调用。
- 调用约定（arm64 Swift 方法）：`self` 在 x0；`advanceToNext(userInitiated:)` 的 Bool 在 x1（传 1）；返回 Void。**必须在主线程调用**（PlayerService 是 `@MainActor`，后台线程调会触发 actor 隔离检查而闪退；dylib 里用 `dispatch_async(dispatch_get_main_queue(), …)` 包一层）。
- **版本锁定是必须的**：地址只对这个 exact build（0.1.6-beta1，`CFBundleVersion` = 15）有效。dylib 加载时先校验 `CFBundleVersion == "15"`，不匹配就什么都不做（宁可不生效，也别调错地址闪退）。

### 2.4 ObjC selectors（证实可用）
`__objc_methname` 里确认存在：`tabBar`、`isTabBarHidden`、`setTabBarHidden:animated:`、`selectedIndex`。说明官方 App 内部也在用 UITabBarController（横屏时隐藏 tab bar 用）。`setTabBarHidden:animated:` / `isTabBarHidden` 是 iOS 26 新增的 UITabBarController 公开 API。

### 2.5 Tab 顺序（与分叉版一致）
`TabView` 顺序：`home`（推荐）→ `search`（探索）→ `library`（音乐库），对应 `UITabBarController.selectedIndex` = 0 / 1 / 2。

### 2.6 mini player 按钮（官方 iOS 26 形态）
官方 iOS 26 用原生 TabView + bottom accessory（`IOSMiniPlayerBar(presentation: .bottomAccessory)`），含上一首 / 播放暂停 / 下一首三个按钮，分别调 `player.previous` / `player.togglePlayPause` / `player.next`。

### 2.7 Now Playing（公开 API 可读）
`NowPlayingManager` 注册了 `MPRemoteCommandCenter` 的 play / pause / togglePlayPause / nextTrack / previousTrack / changePlaybackPosition / like，并写 `MPNowPlayingInfoCenter`。所以 dylib 的迷你播放窗可以直接读 `MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo` 拿曲名/艺人/封面，用 `MPNowPlayingInfoPropertyPlaybackRate`（1.0=播放中，0=暂停）判断播放状态，不用碰 PlayerService。

### 2.8 设置键
官方 App 的 UserDefaults 键是 `settings.*` 前缀（`settings.appearance`、`settings.keepNowPlayingAwake` 等）。插件沿用分叉版的键 **`settings.bottomBarStyle`**（值 `original` / `scrollCollapse` / `safari`，默认 `safari`），与分叉版互通。

---

## 三、Hook 方案（按模块）

### A. 找到 UITabBarController（稳，公开 API）
从 `keyWindow.rootViewController` 出发递归遍历 `children`，找 `UITabBarController`（分叉版 `NativeTabBarVisibility.tabBarController(in:)` 就是这个写法，照抄）。SwiftUI App 的根是 UIHostingController，TabView 在其 child 里。

### B. 隐藏原底栏（稳，公开 API + 一处待验证）
- **原生 tab bar**：`[tabBarController setTabBarHidden:YES animated:NO]`（iOS 26 公开 API）。
- **mini player accessory**：它是 TabView 的 bottom accessory，在 UIKit 层级里是一个 hosting view，是 `UITabBarController.view` 的子视图。**定位方式需真机验证**（类名未知）。策略按优先级：
  1. 遍历 `tabBarController.view` 的子视图，按位置/尺寸找（底部、高度约 52pt、不是 tabBar、不是 contentView）。
  2. 找不到时用兜底：在底部加一层全宽毛玻璃遮罩（`UIVisualEffectView`）盖住原 chrome，再把胶囊放上去。
- 隐藏方式用「移出屏幕外」而非 `hidden=YES`，这样万一要用 `accessibilityActivate()` 点它里面的按钮还能点到（备选播放控制路线的需要）。

### C. 叠加 Safari 胶囊（稳，纯 UIKit）
自己画一个 `UIView`（`UIVisualEffectView` 毛玻璃胶囊），加到 `keyWindow` 或 `tabBarController.view` 上，底部居中。左「推荐」、右「音乐库」、中间迷你播放窗（封面 + 曲名 + 播放暂停）。手势：
- 中间上划：`UIImpactFeedbackGenerator(style: .medium)` 触感 → `selectedIndex = 1`（探索）。
- 中间左滑 → 下一首，右滑 → 上一首。
- 点中间曲名 → 打开 Now Playing（备选：先不做，或发一个打开播放页的通知；真机验证后再定）。
- 点左右按钮 → `selectedIndex = 0 / 2`；点已选中的 → 回到该 tab 根部（分叉版 `popToRoot` 的行为，dylib 里可用 `selectedViewController` 的 navigationController `popToRootViewController` 近似，或先不做）。

### D. 切页（稳，公开 API）
`UITabBarController.selectedIndex = 0/1/2`。不用模拟点按。

### E. 播放控制（两条路，主备）
- **主路：按地址调 PlayerService 的 Swift 方法**（地址见 2.3）。`shared` accessor 取实例 → 主线程调 `togglePlayPause()` / `previous()` / `advanceToNext(userInitiated: true)`。必须先校验 `CFBundleVersion == "15"`。
- **备路：`accessibilityActivate()` 点 mini player 的按钮**（纯公开 API，不依赖地址）。在 mini player 的 accessibility 元素里找播放/上一首/下一首按钮并激活。需真机验证 SwiftUI 按钮是否响应；且要求 mini player 未被 `hidden`（用移出屏幕外的方式隐藏）。

### F. 迷你播放窗显示（稳，公开 API）
读 `MPNowPlayingInfoCenter`（曲名/艺人/封面/播放状态），定时或监听 `MPNowPlayingInfoCenter` 变化刷新胶囊。封面用 `MPMediaItemArtwork` 的 image。

### G. 三档设置（稳）
- `Settings.bundle` 加进 IPA（`PSMultiValueSpecifier`，三项 `original` / `scrollCollapse` / `safari`，默认 `safari`），出现在系统设置 → Coda 下面，写标准 UserDefaults。
- dylib 读 `settings.bottomBarStyle`，监听 `NSUserDefaultsDidChangeNotification` 实时切换：
  - `safari`：隐藏 tab bar + accessory，显示胶囊。
  - `original`：什么都不做（官方原版就是 tab bar 常驻、`.never`，不用改）。
  - `scrollCollapse`：需监听滚动方向，下滑隐藏 tab bar、上滑恢复。实现方式：找到当前页的 `UIScrollView` 做 KVO（`contentOffset`）或复用已有的滚动观察；这是三档里唯一需要额外运行时工作的，**建议先实现 Safari，滚动收缩后补**。

### H. 注入机制（稳）
- `insert_dylib` / `optool` 给 `CodaIOS` 加 `LC_LOAD_DYLIB`，dylib 放进 `Payload/CodaIOS.app/Frameworks/`。
- 引用方式用 `@executable_path/Frameworks/xxx.dylib`（或 `@rpath`，App 的 rpath 已含 `@executable_path/Frameworks`，注入工具一般会自动处理）。
- IPA 未签名，**不用脱签**；AltStore/SideStore 安装时用主人的 Apple ID 重签整个包（含 dylib）。
- dylib 入口用 `__attribute__((constructor))`，只做轻量注册，不做重活；等 `keyWindow` 出现（监听 `UIWindowDidBecomeVisibleNotification` / `UIApplicationDidBecomeActiveNotification`）后再装底栏，避免启动时序问题导致闪退。

---

## 四、风险与待真机验证项

| # | 风险 | 影响 | 缓解 |
|---|---|---|---|
| 1 | mini player accessory 视图的类名/定位方式未知 | 可能盖不住原迷你播放器 | 多策略定位 + 毛玻璃遮罩兜底；真机验证后定 |
| 2 | PlayerService 地址调用只对 build 15 有效 | Coda 更新后地址变了会闪退 | 加载时校验 `CFBundleVersion == "15"`，不匹配则不激活；备路用 `accessibilityActivate()` |
| 3 | PlayerService 是 `@MainActor` | 后台线程调用会闪退 | 所有调用包在主线程 dispatch 里 |
| 4 | `advanceToNext` 是 file-private 方法 | 地址可能随编译变化 | 已锁定 build 15 的地址；且有备路 |
| 5 | 滚动收缩档需监听滚动 | 实现复杂度高于 Safari 档 | 先做 Safari，滚动收缩后补；或首版只做 Safari + 原始两档 |
| 6 | dylib 加载时序 | constructor 里操作 UI 可能闪退 | constructor 只注册，UI 操作延迟到 app 活跃后 |
| 7 | Now Playing 打开（点中间进播放页） | 需找到打开播放页的路径 | 首版可先不做点按进播放页，只做手势和按钮；真机验证后再补 |

## 五、下一步（阶段二）建议

1. 写 dylib（Objective-C，少量 Swift 桥接都不用，纯 ObjC + C）：constructor 注册 → 等 app 活跃 → 找 UITabBarController → 按 `settings.bottomBarStyle` 装底栏；播放控制主路用 2.3 的地址（带版本校验），备路用 `accessibilityActivate()`。
2. 先实现 Safari 档 + 原始档（不做任何事），滚动收缩档第二批。
3. 编译用 GitHub Actions macos-15 runner 即可（dylib 只用稳定系统 API，不用 iOS 26 SDK，不用等 macos-26）。
4. 注入用 `insert_dylib`，产出注入好的 IPA；签名由主人安装时重签。
5. 真机验证清单（给主人）：App 正常启动不闪退；Safari 胶囊出现；左右按钮切页；上划进探索带触感；左右滑切歌；播放暂停；三档切换；系统设置里能看到开关。

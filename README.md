# CodaTweak — 把 Safari 风格底栏做成可注入的 dylib，给官方 Coda 用

目标：官方 Coda **0.1.6-beta1（build 15）**，bundle `wow.caicai.coda`，最低 iOS 16.0。不越狱：dylib 在打包时注入 IPA，安装时整个包重新签名（AltStore/SideStore）。

## 状态（2026-12-09，第三阶段进行中——源码和工具已就绪，正在编译）

- [x] 分析（`ANALYSIS.md`）——可行（带条件）。
- [x] **地址验证（独立复核）**——所有 PlayerService 地址都用本地解析器从 Mach-O 符号表重新推导，并经反汇编确认。分析里有一处错误，已纠正（见下）。
- [x] dylib 源码（`src/CodaTweak.m`，纯 ObjC + C）。
- [x] GitHub Actions 工作流（`.github/workflows/build.yml`，macos-15）。
- [x] Settings.bundle（系统设置 → Coda → 底栏样式，三档）。
- [x] 注入脚本（`inject/inject.py`，基于 LIEF，可在 Linux 上跑）。
- [x] 注入流程干跑验证通过（用假 dylib 走完了重打包和校验全流程）。
- [x] 仓库已建好：`meizijiu-18/CodaTweak`。
- [ ] CI 编译真正的 dylib（macos-15）——第一次编译失败（5 个编译错误），已修复并重新提交，正在重新编译。
- [ ] 真实注入 + 交付 IPA。
- [ ] 真机验证（清单见 ANALYSIS.md 第五节）。

## 对 ANALYSIS.md §2.3 的关键纠正（反汇编发现）

分析里把 `PlayerService.shared` 的 accessor 写成 `…6shared_Wz`，地址 `0x100e1e558`，说“调用它”就能拿到单例。**这是错的，调了会闪退。**反汇编和段布局显示：

- `0x100e1e558`（`…6shared_Wz`）在 `__DATA,__data` 里——它是 `swift_once` 的 TOKEN（数据），不是函数。调它等于跳进数据里执行。
- `0x1004b3bf4`（`…6shared_WZ`，在 `__TEXT` 里）才是初始化函数：它创建 PlayerService 并存到 `0x100ea6850`。
- `0x100ea6850`（`…6sharedACvpZ`，在 `__DATA,__common` 里）是存单例指针的全局变量。

所以 dylib **直接从 `0x100ea6850 + slide` 读**实例指针，并做空值检查（App 启动时就会初始化 PlayerService，dylib 运行时它已经在了）。它永远不会调用 `_Wz` 那个 token。

已验证的方法地址（都在 `__TEXT` 里，是真正的函数，函数开头有 MainActor 隔离检查——只能在主线程调用）：

| 方法 | VM 地址 |
|---|---|
| PlayerService 实例存储（`ACvpZ`） | `0x100ea6850` |
| `togglePlayPause()` | `0x1004b156c` |
| `previous()` | `0x1004b1fa0` |
| `advanceToNext(userInitiated:)`（传 `true`） | `0x1004c271c` |

所有地址只对 build 15 有效。dylib 只有在 `CFBundleIdentifier == wow.caicai.coda` 且 `CFBundleVersion == "15"` 时才激活，否则什么都不做。

## 工作原理

- constructor 只注册监听器（加载时不做 UI 操作）。
- App 活跃、key window 出现后，dylib 找到 `UITabBarController`（递归遍历 `children`，和分叉版的 `NativeTabBarVisibility.tabBarController(in:)` 同一个写法）。
- 样式来自 UserDefaults 的键 `settings.bottomBarStyle`（`original` / `scrollCollapse` / `safari`，默认 `safari`），通过 `NSUserDefaultsDidChangeNotification` 实时切换。
- **safari**：隐藏原生 tab bar（`setTabBarHidden:animated:`，iOS 26 的 API，运行时通过 `objc_msgSend` 调用，这样 dylib 用旧版 SDK 也能编译），把 mini-player accessory 用 transform 移出屏幕（找不到它时用毛玻璃遮罩兜底），再叠加一个 UIKit 毛玻璃胶囊（左推荐 / 中间迷你播放窗 / 右音乐库）。中间上划 → 触感（medium）→ 进入探索（`selectedIndex = 1`）；左滑 → 下一首，右滑 → 上一首；点左右 → 推荐/音乐库。播放控制用上面按地址直接调 PlayerService 的方法（主线程）；备选是用 `accessibilityActivate()` 点 mini-player 的按钮。曲名/封面/播放状态从 `MPNowPlayingInfoCenter` 读。
- **original**：恢复原版底栏（除此之外什么都不做）。
- **scrollCollapse**：v1 里和 original 一样（还没实现）。
- 点中间曲名打开 Now Playing：v1 里没有。
- 弹出 modal（比如 Now Playing）时胶囊会隐藏。

## 编译（GitHub Actions，macos-15）

dylib 只用稳定的系统 API，所以不需要 iOS 26 SDK，也不用等 macos-26 跑手。工作流用 `xcrun -sdk iphoneos clang` 编译单个文件（`src/CodaTweak.m`，arm64，最低 iOS 16.0），把 `CodaTweak.dylib` 作为 artifact 上传。见 `.github/workflows/build.yml`。

## 注入（Linux，LIEF）

`insert_dylib` / `optool` 也能做同样的事（加一个 `LC_LOAD_DYLIB`），但它们是 macOS 程序；这台机器是 Linux，所以注入器用 LIEF，已经在官方二进制上验证过：它能加上 `@executable_path/Frameworks/CodaTweak.dylib`，保留原有的 rpath，290,262 个符号的符号表和所有 PlayerService 地址都保持不变。

```
python3 inject/inject.py <官方-ipa> <CodaTweak.dylib> <输出-ipa>
```

输出是**未签名**的 IPA（原包本身也没签名）。用 AltStore/SideStore 安装，安装时会用你的 Apple ID 重新签名整个包。

官方 IPA 只在本地读，永远不会上传到任何地方。

## 安装（给用户）

1. 用 AltStore 或 SideStore 安装注入好的 IPA（用自己的 Apple ID）。
2. 系统设置 → Coda → 底栏样式：原始版本 / 滚动收缩 / Safari 风格（默认 Safari 风格）。改了实时生效，不用重装。
3. 测试：App 正常启动不闪退；Safari 胶囊出现；左右按钮切页；中间上划进探索带触感；左右滑切歌；播放暂停能用；三档都能切；弹出 Now Playing 时胶囊隐藏。

## 已知风险（需要真机验证）

- mini-player accessory 视图的定位是启发式的（按位置/尺寸找）；找不到就用毛玻璃遮罩兜底——要验证原迷你播放器是不是真的被盖住了。
- 按地址直接调 PlayerService 只对 build 15 有效（有版本校验），而且必须在主线程调；accessibility 备选方案是尽力而为。
- dylib 只在官方 App 用 UITabBarController 的地方激活（iOS 26 路径）。iOS 16–25 上官方 App 用的是旧版自定义底栏，dylib 在那里不生效。
- 滚动收缩档在 v1 里没实现（表现和原始版本一样）。
- 点中间曲名打开 Now Playing 在 v1 里没有。

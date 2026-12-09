# CodaTweak — 把 Safari 风格底栏做成可注入的 dylib，给官方 Coda 用

目标：官方 Coda **0.1.6-beta1（build 15）**，bundle `wow.caicai.coda`，最低 iOS 16.0。不越狱：dylib 在打包时注入 IPA，安装时整个包重新签名（AltStore/SideStore）。

## 状态（2026-12-09，v3 已重写，待 CI 编译）

- [x] 分析（`ANALYSIS.md`）——可行（带条件）。
- [x] **地址验证（独立复核）**——所有 PlayerService 地址都用本地解析器从 Mach-O 符号表重新推导，并经反汇编确认。分析里有一处错误，已纠正（见下）。
- [x] dylib v1 源码（`src/CodaTweak.m`，纯 ObjC + C）+ GitHub Actions 工作流（`.github/workflows/build.yml`，macos-15）+ Settings.bundle + 注入脚本（`inject/inject.py`，基于 LIEF）。
- [x] v1 dylib 已编译并交付（2026-12-09）。
- [x] **v1 无效的原因已确认**（见下节）——注到了官方 0.1.5 上，版本门把它拦住了。
- [x] **v2 已重写**：UI 改成当前分叉版 beta2（build 23）的 Safari 底栏设计（三个独立胶囊、圆形按钮、跑马灯、新手势）；**版本门已去掉**，播放地址运行时查符号表自适应；build 15 硬编码地址只作兜底。
- [x] **v2 dylib 已编译并交付（2026-12-09）**，但真机上出现底部灰带（见下节）。
- [x] **v3 已重写**：修掉灰带（毛玻璃遮罩已删除）；新增**长按中间胶囊切换底栏样式**（应用内切换）；新增**设置页导航栏“底栏样式”入口按钮**（见下节）；版本门继续去掉，播放地址继续运行时自适应。
- [ ] CI 编译 v3 dylib（macos-15）。
- [ ] 真机验证（清单见“安装（给用户）”一节）。
- [ ] 注入由用户自己做（不代劳）。

## 旧版 v1 为什么没效果（已确认，2026-12-09）

v1 的 dylib 本身没有问题（Mach-O 有效、LC_ID_DYLIB 正确、注入干跑验证通过）。无效的根因是**注错了包**：

- v1 的 constructor 要求 `CFBundleIdentifier == wow.caicai.coda` **且** `CFBundleVersion == "15"`（官方 0.1.6-beta1 build 15）才激活。
- 用户实际把它注入了**官方 Coda 0.1.5**，构建号不是 15，版本门直接把它拦住，constructor 在注册任何监听器之前就返回了——dylib 完全没生效：没有胶囊、没有隐藏底栏、什么都没有。
- 另外 v1 的 PlayerService 直接调用地址也是从 build 15 的二进制里取的，0.1.5 的二进制布局不同，那些地址在 0.1.5 上本来就是错的，就算门没拦住，调了也会闪退。

**v2 的教训**：版本门不能把整个插件拦住；地址不能只认一个构建的硬编码值。见下一节。

## v2 的底部灰带问题（已确认，v3 已修掉）

v2 注入官方 0.1.6-beta1 后，三个胶囊确实出来了，但底部多了一条**整宽的浅灰带**（约 120pt 高），胶囊压在它上面。分叉版 yinfu beta2 里没有这条灰带——胶囊是直接浮在内容上的。

**原因**：那条灰带就是 v2 的“毛玻璃遮罩”兜底——一个 120pt 高、整宽的 `UIVisualEffectView`，钉在窗口底部，本意是在找不到 mini-player accessory 时把它盖住。它不该出现，却出现了，原因是 `hideAccessory` 会被反复调用：

- `installIfNeeded` 挂在 `UIApplicationDidBecomeActive` 和 `UIWindowDidBecomeVisible` 通知上，App 每次回到前台、每个窗口出现都会重跑一次，每次都调 `hideAccessory`。
- 第一次调用时 accessory 找到了，被 transform 移出屏幕（往下 2000pt），没问题。
- 第二次调用时，v2 重新从头找 accessory，但它已经被移出屏幕了——`frame` 是 transform 后的包围盒，底部离容器底边约 −2000pt，通不过“底部锚定”的几何检查——所以找不到了，代码就掉进兜底，弹出了 120pt 的毛玻璃遮罩，也就是截图里那条灰带。

**v3 的修法**（三处，`src/CodaTweak.m`）：

1. `hideAccessory` 先复用已经找到的 `accessoryView`（还在层级里就直接重新移出屏幕），不再每次都重新找。
2. 定位器改成**递归、坐标正确、transform 感知**：全子树递归找；用 `center + bounds` 算出不带 transform 的帧（`center` 不受 transform 影响），再换算到容器坐标系——已经被移出屏幕的 accessory 也能再找到。
3. **毛玻璃遮罩兜底整个删除**。分叉版的做法就是藏 tab bar + 不渲染 accessory，根本不用遮罩；插件也一样（藏 tab bar + 把 accessory 移出屏幕），三个胶囊直接浮在内容上，和分叉版 beta2 完全一致，不再留下任何背景色带。

## 切换底栏样式的三种方法（v3）

### 1. 应用内切换：长按中间播放窗胶囊（v3 新增）

**长按中间播放窗胶囊**，弹出选择框（三个选项：原始版本 / 滚动收缩 / Safari 风格，当前那项前面打勾 ✓），选了立即生效，并写进 UserDefaults（键仍是 `settings.bottomBarStyle`）。长按后松手不会误触发打开 Now Playing。

### 2. 设置页入口：Coda 设置页导航栏上的“底栏样式”按钮（v3 新增）

打开 Coda 自己的**设置页**（音乐库 → 右上角齿轮），导航栏左上角会出现一个 **“底栏样式”** 按钮。点它弹出同样的选择框（三个选项，当前项打勾），选了立即生效。打开设置页后按钮最多 1 秒出现（插件每秒检查一次设置页是否在前台）。

**注意：这个入口是设置页导航栏上的按钮，不是“杂项”里的一行。** 分叉版 yinfu 的设置 > 杂项里有个“底栏样式”三段选择器，那是改源码编译进 App 的。**dylib 改不了 App 自己的 SwiftUI 设置页**——SwiftUI 的设置列表是编译进主程序的，运行时注入只能叠加 UIKit 覆盖层、调公开 API，没法往它的列表里塞一个原生行。所以注入版在设置页里没有、也不可能有杂项里的那一行；导航栏上的按钮是最接近“在 Coda 设置里”的做法，和长按胶囊一样都能改风格。

### 3. 系统设置切换：系统设置 → Coda → 底栏样式（一直都有）

`Settings.bundle`（`Settings.bundle/Root.plist`）在 iOS 系统设置 → Coda → 底栏样式里切换三档，改了实时生效，不用重装。

**注意：注入时要把 `Settings.bundle` 一起放进 IPA**（`Payload/CodaIOS.app/Settings.bundle/`）。只注入 dylib、不放 Settings.bundle 的话，系统设置里不会出现“底栏样式”这一项。注入脚本 `inject/inject.py` 的干跑流程里已经包含这一步；自己手动注入时别漏了。

## v2 设计（复制分叉版 beta2 build 23 的 Safari 底栏）

以分叉版（yinfu）0.1.6-beta2 build 23 的 Safari 风格底栏为准：

- **三个独立的玻璃元素**，左右边距 27pt，元素之间空隙 13pt，底边离屏幕底边 28pt（Face ID 机型上约等于安全区底边 −6pt）。
- **左**：圆形按钮（直径 49pt，图标 20pt，只有图标没有文字），点按切到推荐；选中态用主题强调色。
- **中**：播放窗胶囊（高 49pt）：封面 + 歌名（主行）+ 歌手 · 专辑小字（副行）+ 播放/暂停按钮。歌名和小字太长时横向滚动显示（跑马灯，约 30pt/s，两端各停 1 秒）。
- **右**：圆形按钮（直径 49pt，图标 20pt，只有图标没有文字），点按切到音乐库；选中态用主题强调色。
- **手势（都在中间播放窗上）**：上划——越过阈值（28pt）立刻震一下（.medium，整个拖拽只震一次），松手时手指还在阈值之上才进探索页，没松开滑回去就取消；拖拽时胶囊跟着手指微微上移（0.35 倍，上限 20pt）、取消时弹簧弹回。左右滑——左滑下一首、右滑上一首，切歌时内容按滑动方向滑入滑出（Apple Music 式滑动过渡，0.3 秒）；轻点中间——打开 Now Playing（尽力而为，见下）。左右滑切歌时不会误触发打开 Now Playing。
- **三档设置**（原始版本 / 滚动收缩 / Safari 风格，默认 Safari），通过 Settings.bundle（系统设置 → Coda → 底栏样式）切换；Safari 档隐藏原生 tab bar + mini player accessory、显示三个胶囊；原始档什么都不做；滚动收缩档 v2 里仍按原始档处理（不实现）。
- 弹出 modal（比如 Now Playing）时胶囊会隐藏。
- 注意：不要把这个 dylib 注入分叉版 yinfu——它自己已经有 Safari 底栏了，会出现**两套重叠的底栏**。插件只给官方 Coda 用。

## 运行时自适应：版本门已去掉

**v2 没有 `CFBundleVersion` 版本门。** UI 部分只认 bundle ID（`wow.caicai.coda`），用公开 API 实现，注到任何一个 Coda 构建上都应正常工作。

播放控制的地址按这个顺序解析（`CodaResolvePlayerAddresses`，只解析一次并缓存）：

1. **首选：运行时查符号表。** 插件启动时解析主程序自身的 Mach-O 符号表（LC_SYMTAB；官方二进制没 strip，符号名都在），按符号名找到 PlayerService 的单例存储和 `togglePlayPause` / `previous` / `advanceToNext` 的真实地址（vmaddr + slide）。这样不管注到哪个版本，用的都是那个版本自己的正确地址，真正做到“直接适配”。
2. **兜底：build 15 的硬编码地址。** 只有在查符号失败、**并且**运行的版本确实是 build 15 时（`CFBundleVersion == "15"`）才能用。这个判断只是“这组硬编码地址能不能用”的条件，**不是把整个插件拦住的版本门**——版本门本身已经去掉了，UI 在任何版本上都照常工作。
3. **最后：无障碍兜底。** 如果版本不是 15 且查符号失败，播放控制只走 `accessibilityActivate` 去点 mini player 的按钮（纯公开 API，不依赖地址）。**绝不在未知版本上直接调 build 15 的地址**——不同构建的方法地址不一样，调错了会闪退。

**以后 beta2、beta3 能不能直接用？** 按这个设计，只要新版没改 PlayerService 的方法名、没改底栏结构、没把符号表去掉，插件应该能直接用，不用重做。`advanceToNext` 是 file-private 方法，它的符号名里带一个随文件变化的哈希，v2 是按形状匹配的（PlayerService + 含 `advanceToNext` + 以 `userInitiated:` 签名结尾、排除闭包），哈希变了也能找到。

## 对 ANALYSIS.md §2.3 的关键纠正（反汇编发现）

分析里把 `PlayerService.shared` 的 accessor 写成 `…6shared_Wz`，地址 `0x100e1e558`，说“调用它”就能拿到单例。**这是错的，调了会闪退。**反汇编和段布局显示：

- `0x100e1e558`（`…6shared_Wz`）在 `__DATA,__data` 里——它是 `swift_once` 的 TOKEN（数据），不是函数。调它等于跳进数据里执行。
- `0x1004b3bf4`（`…6shared_WZ`，在 `__TEXT` 里）才是初始化函数：它创建 PlayerService 并存到 `0x100ea6850`。
- `0x100ea6850`（`…6sharedACvpZ`，在 `__DATA,__common` 里）是存单例指针的全局变量。

所以 dylib **直接从 `0x100ea6850 + slide` 读**实例指针，并做空值检查（App 启动时就会初始化 PlayerService，dylib 运行时它已经在了）。它永远不会调用 `_Wz` 那个 token。

已验证的方法地址（都在 `__TEXT` 里，是真正的函数，函数开头有 MainActor 隔离检查——只能在主线程调用）。下面这组地址是 **build 15 的兜底值**，只在 `CFBundleVersion == "15"` 且查符号失败时用；平时 v2 用运行时查符号表得到的新地址：

| 方法 | VM 地址（build 15） | 运行时查的符号名 |
|---|---|---|
| PlayerService 实例存储（`ACvpZ`） | `0x100ea6850` | `_$s8CodaCore13PlayerServiceC6sharedACvpZ` |
| `togglePlayPause()` | `0x1004b156c` | `_$s8CodaCore13PlayerServiceC15togglePlayPauseyyF` |
| `previous()` | `0x1004b1fa0` | `_$s8CodaCore13PlayerServiceC8previousyyF` |
| `advanceToNext(userInitiated:)`（传 `true`） | `0x1004c271c` | 按形状匹配：`…13advanceToNext…13userInitiatedySb_tF` |

四个符号都已在目标包（官方 0.1.6-beta1 build 15，主二进制 SHA-256 `b7c6fa1c…8216c`，与分析用的二进制一致）的符号表里复核通过，运行时查到的地址与上表完全一致。

## 工作原理

- constructor 只做轻量注册（加载时不做 UI 操作），只认 bundle ID，不认版本号。
- App 活跃、key window 出现后，dylib 找到 `UITabBarController`（递归遍历 `children`，和分叉版的 `NativeTabBarVisibility.tabBarController(in:)` 同一个写法）。v2 加了重试定时器（1 秒一次、最多 15 次），v1 只有通知 + 一次延迟调用，App 晚设 root view controller 时可能完全错过。
- 样式来自 UserDefaults 的键 `settings.bottomBarStyle`（`original` / `scrollCollapse` / `safari`，默认 `safari`），通过 `NSUserDefaultsDidChangeNotification` 实时切换。
- **safari**：隐藏原生 tab bar（`setTabBarHidden:animated:`，iOS 26 的 API，运行时通过 `objc_msgSend` 调用，这样 dylib 用旧版 SDK 也能编译），把 mini-player accessory 用 transform 移出屏幕（**v3 已删除毛玻璃遮罩兜底**——找不到 accessory 时什么都不盖，三个胶囊直接浮在内容上，和分叉版完全一致），再叠加三个 UIKit 毛玻璃元素（左圆形推荐按钮 / 中间播放窗胶囊 / 右圆形音乐库按钮）。手势见“v2 设计”一节，另加**长按中间胶囊切换底栏样式**（v3）。播放控制优先用运行时解析的 PlayerService 地址直接调（主线程）；备选是用 `accessibilityActivate()` 点 mini-player 的按钮。曲名/封面/播放状态从 `MPNowPlayingInfoCenter` 读。
- **original**：恢复原版底栏（除此之外什么都不做）。
- **scrollCollapse**：v2 里和 original 一样（还没实现）。
- 点中间胶囊打开 Now Playing：尽力而为——去点原来 mini player 的曲名元素（`accessibilityActivate`），找不到就不做任何事（没有 ObjC 可见的 `showNowPlaying` 接口）。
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

1. 注入时把 `CodaTweak.dylib` 放进 `Payload/CodaIOS.app/Frameworks/`，**同时把 `Settings.bundle` 放进 `Payload/CodaIOS.app/`**，再加 `LC_LOAD_DYLIB`（可用 `inject/inject.py`）。用 AltStore 或 SideStore 安装注入好的 IPA（用自己的 Apple ID）。
2. 切换底栏样式（三选一）：**长按中间播放窗胶囊**弹出选择框；或打开 Coda 设置页点导航栏左上角的 **“底栏样式”** 按钮；或系统设置 → Coda → 底栏样式。默认 Safari 风格，改了实时生效，不用重装。注意：设置页里不会出现杂项里的一行选择器（dylib 改不了 SwiftUI 设置列表，见上节），入口是导航栏上的按钮。
3. 测试：App 正常启动不闪退；Safari 三个胶囊出现，**底部没有任何灰带**（胶囊直接浮在内容上）；左右按钮切页；中间上划进探索带触感（松手才进、滑回去取消）；左右滑切歌带滑动过渡；播放暂停能用；长按中间胶囊能切换三档；打开 Coda 设置页，导航栏左上角出现“底栏样式”按钮，点了能切换三档；三档都能切；弹出 Now Playing 时胶囊隐藏。

## 已知风险（需要真机验证）

- mini-player accessory 视图的定位是启发式的（按位置/尺寸找）；v3 改成递归、坐标正确、transform 感知的查找，找不到时不再用毛玻璃遮罩（遮罩已删除），而是只靠藏 tab bar——要验证原迷你播放器是不是真的不在屏幕上了，且底部没有任何灰带。
- 运行时查符号表要求二进制没 strip（官方包目前没 strip）。如果以后官方包 strip 了符号表，直接播放会退到 build-15 兜底（仅 build 15）或无障碍兜底。
- build 15 的硬编码地址只在 `CFBundleVersion == "15"` 时用；其他版本一律不调，避免闪退。
- dylib 只在官方 App 用 UITabBarController 的地方激活（iOS 26 路径）。iOS 16–25 上官方 App 用的是旧版自定义底栏，dylib 在那里不生效。
- 滚动收缩档在 v2 里没实现（表现和原始版本一样）。
- 点中间胶囊打开 Now Playing 是尽力而为，找不到原 mini player 的曲名元素时就不做任何事。

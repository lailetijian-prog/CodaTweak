# CodaTweak — 把 Safari 风格底栏做成可注入的 dylib，给官方 Coda 用

目标：官方 Coda **0.1.6-beta1（build 15）**，bundle `wow.caicai.coda`，最低 iOS 16.0。不越狱：dylib 在打包时注入 IPA，安装时整个包重新签名（AltStore/SideStore）。

## 状态（2026-12-09，v21 已重写，待 CI 编译）

- [x] 分析（`ANALYSIS.md`）——可行（带条件）。
- [x] **地址验证（独立复核）**——所有 PlayerService 地址都用本地解析器从 Mach-O 符号表重新推导，并经反汇编确认。分析里有一处错误，已纠正（见下）。
- [x] dylib v1 源码（`src/CodaTweak.m`，纯 ObjC + C）+ GitHub Actions 工作流（`.github/workflows/build.yml`，macos-15）+ Settings.bundle + 注入脚本（`inject/inject.py`，基于 LIEF）。
- [x] v1 dylib 已编译并交付（2026-12-09）。
- [x] **v1 无效的原因已确认**（见下节）——注到了官方 0.1.5 上，版本门把它拦住了。
- [x] **v2 已重写**：UI 改成当前分叉版 beta2（build 23）的 Safari 底栏设计（三个独立胶囊、圆形按钮、跑马灯、新手势）；**版本门已去掉**，播放地址运行时查符号表自适应；build 15 硬编码地址只作兜底。
- [x] **v2 dylib 已编译并交付（2026-12-09）**，但真机上出现底部灰带（见下节）。
- [x] **v3 已重写**：修掉灰带（毛玻璃遮罩已删除）；新增**长按中间胶囊切换底栏样式**（应用内切换）；新增**设置页导航栏“底栏样式”入口按钮**（见下节）；版本门继续去掉，播放地址继续运行时自适应。
- [x] **v3 dylib 已编译并交付（2026-12-09）**，但真机上报了 5 个问题（见“v4 的 5 项修复”）。
- [x] **v4 已重写**：设置入口检测改成递归查找 + 多信号判定，加浮动兜底入口；长按原生 tab 栏可换回来；滚动收缩已实现；胶囊换成 iOS 26 液态玻璃；左右图标直接读 App 自身 tab 栏的原图。
- [x] **v4 dylib 已编译并交付（2026-12-09）**，但真机上报：点底栏播放器和左右滑动会闪退（见“v5 的闪退修复”）。
- [x] **v5 已重写**：闪退已修（见下节）；设置入口改成“x插件”二级菜单（见下节）；自检了滚动收缩小字和右侧按钮错位（见下节）。
- [x] **v5 dylib 已编译并交付（2026-12-09）**，但真机上报 3 个问题（见“v6 的 3 项修复”；用户撤回了颜色那一项，v6 不改左右按钮选中色）。
- [x] **v6 已重写**：点胶囊进播放页、滚动收缩、beta3 找不到入口，三个问题都已修（见下节）。
- [x] **v6 dylib 已编译并交付（2026-12-09）**，但真机上报 4 个问题（见“v7 的 4 项修复”；截图为证）。
- [x] **v7 已重写**：滚动收缩改原生机制、accessory 留原位、删掉悬浮药丸、设置页检测再放宽（见下节）。
- [x] **v7 dylib 已编译并交付（2026-12-09）**，但真机上报 2 个问题（见“v8 的 2 项修复”）。
- [x] **v8 已重写**：滚动收缩持续维持 + 叠“歌手 · 专辑”小字、点胶囊进播放页改“先恢复再触发”（见下节）。
- [x] **v8 dylib 已编译并交付（2026-12-09）**，但真机上报 2 个问题（见“v9 的 2 项修复”；截图为证）。
- [x] **v9 已重写**：小字位置修对（查找不再认 tab 栏 + 位置硬校验）、点胶囊进播放页彻底自检（加专用点按手势）、长按出插件设置整个删掉（见下节）。
- [x] **v9 dylib 已编译并交付（2026-12-09）**，但真机上报 3 个问题（见“v10 的 3 项修复”；截图为证）。
- [x] **v10 已重写**：滚动收缩档拆干净 + 心跳守卫、小字叠加整个取消、只改竖屏（横屏不动、旋转先复位再应用）、关闭播放页时 Safari 底栏立即出现（见下节）。
- [x] **v10 dylib 已编译并交付（2026-12-09）**，但真机上报 2 个问题（见“v11 的 2 项修复”；截图为证）。
- [x] **v11 已重写**：Safari 底栏冷启动重复（accessory 重试隐藏 + 胶囊行单入口）、退出播放页不再藏底栏 + 收缩回底栏的过渡（见下节）。
- [x] **v11 dylib 已编译并交付（2026-12-09）**，但真机上报 2 个问题（见“v12/v13/v14 废弃 + v15 的 2 项修复”；截图为证）。
- [x] **v12 已废弃（2026-12-09）**：修了 beta3 被 strip 的误判（beta3 其实有完整符号表），但滚动收缩被改坏、beta3 入口还是没有，用户说还不如 v11。v12 不发。
- [x] **v13 已废弃（2026-12-09）**：从 v11 出发只改两处，但 Safari 胶囊直接没了、只剩长条，beta3 还是没有入口。原因已确认（见“v14 的 2 项修复”第 1 条）。v13 不发。
- [x] **v14 已废弃（2026-12-09）**：从 v11 出发、只改两处——长条改成从视图层级移除，但真机上 Safari 底栏还是重叠。removeFromSuperview 跟 SwiftUI 拔河，App 一重建 accessory，移除就永远慢一拍。用户说 v9 的 Safari 底栏是对的。v14 不发。
- [x] **v15 已重写**：从 v11 出发、只改两处——Safari 藏法**恢复 v9 的 alpha 0 留原位**，只补**一行补丁**（缓存的 accessory 一旦脱离窗口就重新定位）；beta3 设置入口沿用 v14 的修法（它是对的，见下节）。v12/v13/v14 的改动一律不带过来。
- [x] **v15 dylib 已编译并交付（2026-12-09）**，但真机上报：开 Safari 样式冷启动底栏还是重叠，切一下横屏回来就没有了（和 v10 的症状一模一样，见“v16 的 1 项修复”）。
- [x] **v16 已重写**：从 v15 出发、只修冷启动/心跳这条路——心跳检测到重叠还看得见时，清掉可能被污染的缓存、跑一次完整 Safari 重应用（见下节）。藏法本身还是 v9 的，beta3 入口还是 v15 的，一行没动。
- [x] **v16 dylib 已编译并交付（2026-12-09）**，但真机上报：冷启动还是重叠，转横屏才能消除，偶尔点播放也能消除（见“v16 的冷启动重叠 + v17 的 1 项修复”）。
- [x] **v17 已重写**：从 v16 出发、只修 Safari 底部重叠——不再依赖定位器认 accessory，改成底部区域按 frame 粗筛、全部藏掉（见下节）。beta3 入口、滚动收缩、播放控制、横竖屏分流、退出播放页过渡，一行没动。
- [x] **v17 dylib 已编译并交付（2026-12-09）**，用户确认：**底部已经没有重叠了**，很不错了。但真机上报 2 个冷启动问题（见“v17 的冷启动 2 个问题 + v18 的 2 项修复”）。
- [x] **v18 已废弃（2026-12-09）**：注入完打开 App 直接闪退。原因已确认（见“v18 的闪退 + v19 的 2 项修复”）：`PlayerService.isPlaying` 的 getter 地址是对的，但它不是普通的 `(self in x0) -> Bool` 方法，而是一个 key-path thunk（对象从 x20 取，插件从没设过 x20），一调就 EXC_BAD_ACCESS。v18 不发。
- [x] **v19 已重写**：从 v17 出发（v18 的 isPlaying 调用整个删掉），只加两处——v18 的几何兜底定位（它是对的，只在点胶囊时触发）和播放状态的**安全陈旧速率守卫**（只用公开 info-center 数据，不调任何 Swift getter 地址、不碰 valueForKey:）。v17 的底部扫法、beta3 入口、滚动收缩、播放控制、横竖屏分流、退出播放页过渡，一行没动。
- [x] **v19 dylib 已编译并交付（2026-12-09）**，用户确认：在 beta1 上能用，但在 beta3 上还是找不到入口（设置左上角没有“x插件”，截图为证；另发了一个 beta3 IPA，经核对和之前那个 beta3 是同一文件，见“v19 的 beta3 入口问题 + v20 的 1 项修复”）。
- [x] **v20 已重写**：从 v19 出发、只修 beta3 入口——控制器路径和 v15 导航栏兜底一行没动，只加第三条通用兜底：设置页根视图左上角直接加“x插件”按钮（tag 9002），检测只靠各版都有的通用信号（可见“设置”标题 + 账号/登录/退出登录/检查更新/清除缓存/隐私/通用），无视版本号、类名和版本特有的分区名（见下节）。
- [x] **v20 dylib 已编译并交付（2026-12-09）**，但真机上报：beta3 上还是没有入口。用户发了两张截图：第一张是设置页向下滚动到 AutoMix/自定义源管理区（账号管理区已滚出屏幕）；第二张是设置页**顶部、没滚动**，大标题“设置”和账号管理区（“账号”、“登录账号”）全都可见——v20 通用检测的两个条件都满足了，但入口还是没有（见下节）。
- [x] **v21 已重写**：从 v20 出发、只修 beta3 入口——诊断：粘性判断被导航项数组骗了（SwiftUI 根本不渲染 UIKit 加的导航项按钮，数组里一直有，miss 数永远到不了 2）；修法：检测改成认导航栏本身（标题“设置”+ 右上角“完成”，不随滚动消失、不看关键词），按钮直接进导航栏左上角（tag 9003，每轮询确保、不再等 miss 数），控制器路径绝对不再删任何子视图按钮，v20 根视图按钮停用（见下节）。
- [ ] CI 编译 v21 dylib（macos-15）。
- [ ] 真机验证（清单见“安装（给用户）”一节）。
- [ ] 注入由用户自己做（不代劳）。

## v4 的 5 项修复（2026-12-09，用户试 v3 后反馈）

### 1. 设置里还是没有插件入口（v3 的检测根本没命中）

**原因**：v3 找设置页只跟 presented / nav / tab 三条线，不往 child 里找。但设置页是 sheet，根是 UIHostingController，里面包着 NavigationStack，真正的设置页是 NavigationStack 内部的 UIHostingController——它是 sheet 根的**子控制器**，v3 的查找永远到不了它，按钮也就从没加上。另外 v3 要求导航标题**严格等于**“设置”，sheet 根的标题本来就是空的，也命中不了。

**v4 修法**：递归查找设置页（presented + 子控制器都往下找，最多 10 层），判定放宽——标题**含有**“设置”就认（导航标题、控制器标题、导航栏顶部标题，任一命中即可）。导航栏按钮照常加在左侧（右侧已有“完成”按钮）。

**兜底**：光加到导航项里还不够——SwiftUI 可能把手动加的按钮抹掉，肉眼看不见。所以 v4 每秒检查一次按钮是不是**真的渲染在导航栏里**（搜导航栏的子视图里有没有“x插件”这几个字）。如果加了 2 秒还没渲染出来，就在设置页底部显示一个浮动的 **“x插件”** 药丸按钮（点它一样打开二级菜单），保证用户在设置页里一定能看到入口，绝不静默失败。设置页一关，浮动按钮跟着消失。v5 把按钮改名“x插件”，点它打开二级菜单（不再是选择框）。

**注意**：入口是设置页导航栏上的按钮，不是“杂项”里的一行。dylib 改不了 App 自己的 SwiftUI 设置列表，见下节。（v4 当时还加了底部浮动药丸兜底，v7 已删掉——现在只剩导航栏左上角这一个入口。）

### 2. 长按换样式后调不回来了（原来是单程票）

**原因**：切到“原始版本”后，插件的三个胶囊被拆掉了，没东西可长按；设置入口又没出现（问题 1）；系统设置里又没加 Settings.bundle——三条路全断，换不回去了。

**v4 修法**：设置入口修好后就是换回来的主路（它在任何样式下都工作）。再加一道保险：**长按原生 tab 栏也能调出样式选择**（0.6 秒，轻点 tab 不受影响）。原始版本 / 滚动收缩下 tab 栏本来就是可见的，所以任何时候都有路换回来。

**换回来的路（v5，四条；v9 已改成两条——长按出插件设置整个删了，见“v9 的 2 项修复”第 2 条）**：
1. 设置页 → 导航栏左上角“x插件”按钮（或设置页底部的浮动“x插件”药丸）→ 二级菜单。
2. 长按原生 tab 栏（原始版本 / 滚动收缩下）。
3. 长按中间播放窗胶囊（Safari 风格下）。
4. 系统设置 → Coda → 底栏样式（要注入时把 Settings.bundle 一起放进 IPA）。

### 3. 滚动收缩模式没有效果（v4 已实现，v6 修了定时器不触发的问题，v7 改成原生机制）

v3 之前是“滚动收缩按原始档处理（不实现）”，v4 实现了：插件每 0.1 秒看一次当前页主滚动视图的 `contentOffset`，**向下持续滚过约 24pt 藏原生 tab 栏，向上滚约 8pt 或回到顶部恢复**——和分叉版的阈值一致。只藏 tab 栏，mini player 一直留着（分叉版也是这样）。只在滚动收缩档生效，Safari 档和原始档不受影响。

**v6 修了 v4/v5 滚动收缩“失效”的根因**：v4 的定时器只挂在默认 run loop 模式，手指拖着滑的时候（tracking 模式）根本不触发，24pt 永远攒不够。v6 把定时器加到 `NSRunLoopCommonModes`（拖动时也触发），再给正在观察的滚动视图的 `panGestureRecognizer` 挂一个目标，拖动时实时响应。没用 KVO——KVO 观察 App 自己的视图，视图释放时没摘掉会闪退；手势目标是跟着识别器一起释放的，不会悬空。找主滚动视图时取当前页最大、最可见、可竖向滚动的那个（SwiftUI 列表底层就是 UICollectionView）。

实现细节见“v6 的 3 项修复”第 2 条。

**v7 把整套模拟删掉了**（见“v7 的 4 项修复”第 1 条）：滚动收缩档下插件恢复原生底栏、设 `tabBarMinimizeBehavior = .onScrollDown`，由系统自己收/显 tab 栏，和分叉版 0.1.5-beta2 同一套机制。上面这段 v4/v6 的轮询做法已不存在，只留作历史记录。

### 4. Safari 模式下底栏是灰的，不是液态玻璃（v4 已换）

**原因**：v2/v3 的胶囊用的是 `UIBlurEffectStyleSystemMaterial`，在 iOS 26 上它就是一片实色灰，不是液态玻璃。分叉版在 iOS 26 上用的是 `.glassEffect(.regular)`。

**v4 修法**：三个胶囊（左右圆按钮 + 中间播放窗）都换成 iOS 26 的 `UIGlassEffect`（液态玻璃）。因为插件用 macos-15 / 较老 SDK 编译，没有 `UIGlassEffect` 的编译期符号，所以用运行时方式创建（`NSClassFromString(@"UIGlassEffect")` + 动态调用 `+glassEffect`，没有就 `alloc/init`）；iOS 26 以下没有这个类，自动回退到原来的系统材质。观感和分叉版 beta2 的 `LegacyTabSurface` / `FloatingGlassSurface` 一致。

### 5. 两边图标和 Coda 原版不一样（v4 直接读原图）

**原因**：插件之前是猜 SF Symbol：左边 `house`，右边 `coda.library.stack`——但音乐库那个根本不是 SF Symbol（它是 Coda 自定义手绘的 glyph，分叉版里叫 `NavigationSymbol.library`，由 `LibraryStackIcon` 手绘），`systemImageNamed:` 永远拿不到它，只能 fallback 到 `square.stack`，长得当然不一样。

**v4 修法**：不再猜。直接从正在运行的 App 的 UITabBar 上读：`tabBar.items[0].image`（推荐）和 `tabBar.items[2].image`（音乐库），原样用到左右圆形按钮上。图标就是 Coda 原版自己的图（包括那个手绘的音乐库 glyph），想不一样都难。SF Symbol 只在 tab 栏还没建好时作临时 fallback，tab 栏一出现就自动换成原图。选中态颜色仍用主题强调色。

## v5 的闪退修复与“x插件”二级菜单（2026-12-09，用户试 v4 后反馈）

用户反馈：v4 注入后，**点底栏播放器**和**左右滑动切歌**时会闪退。定位到三处原因，都已修掉。

### 闪退原因 1：无障碍遍历无界，SwiftUI 层级上指数爆炸

**原因**：v4 的两个无障碍收集器（找 mini player 按钮、找曲名元素）在找不到 accessory 时会走**整个 tab 栏控制器视图**，而且同时往 `accessibilityElements` 和 `subviews` 两条线递归。SwiftUI 的宿主视图经常把自己的子视图同时暴露为无障碍元素——同一棵子树被反复遍历，`containsObject:` 只给输出数组去重，拦不住重复遍历，层级一深就指数爆炸，栈溢出闪退。点播放器（找曲名元素）和左右滑动（播放兜底也要收集按钮）都走这条路，所以两处都会闪。

**v5 修法**：收集只走 **mini-player accessory 这一棵子树**，永远不走整个 tab 栏视图；单次遍历用**已访问集合（按指针去重）+ 2000 次访问上限**，每个视图/元素最多访问一次，遍历一定有穷。找不到 accessory 时直接返回空，什么都不做。

### 闪退原因 2：打开 Now Playing 兜底是“随便点一个按钮”

**原因**：v4 的 `findNowPlayingTrackElement` 找不到曲名元素时，兜底返回 `candidates.firstObject`——也就是层级里随便一个按钮。点一个没确认过的元素（可能是失效的 SwiftUI 无障碍节点）本身就可能闪退。

**v5 修法**：只认**正面识别**的元素——提示含“打开正在播放”或“正在播放”，或标签含当前歌名；认不出就返回空，`openNowPlaying` 什么都不做。随机兜底已删除。

### 闪退原因 3：`advanceToNext` 的形状匹配没验证地址是不是代码

**原因**：`advanceToNext` 是 file-private 方法，符号名里的文件哈希会变，v2 起按形状匹配（前缀 + 含 `advanceToNext` + 以 `userInitiated:` 签名结尾、排除闭包）。形状匹配从没验证匹配到的地址是不是真正的函数——如果它落在 `__DATA` 里（方法描述符、函数指针表之类的数据），直接调用等于跳进数据里执行，立刻闪退。v4 的播放顺序还是“先直接调地址、失败再走无障碍”，地址一错，连兜底的机会都没有。

**v5 修法（两道）**：

1. **地址验证**：解析到的四个地址全部验证——三个方法地址必须落在主程序的 `__TEXT` 段（真正的机器码），单例存储地址必须落在 `__DATA` / `__DATA_CONST` 段（真正的全局变量）。任何一个不对，整组直接地址作废，直接播放功能关闭。`advanceToNext` 的形状匹配在查符号时就跳过非 `__TEXT` 的匹配、继续找下一个。build 15 的硬编码兜底地址同样要过这一关（只是防御性检查——这组地址本来就是对的）。
2. **播放顺序反过来**：无障碍**优先**——先去点 mini player 上真实存在的上一首/播放/下一首按钮（纯公开 API，不依赖任何地址，地址错了也闪不了）；无障碍点不到，再走已验证的直接地址；两条路都不可用就什么都不做，**绝不调一个未经验证的地址**。按钮识别优先按标签（上一首/下一首/播放/暂停），位置映射（左/中/右）只在恰好有 3 个按钮时才用。

**自检（构建前逐行推演）**：

- 点胶囊 → 手势收尾、位移 < 10pt → `openNowPlaying` → accessory 找不到返回空；找到也只认提示/标签匹配的元素；否则什么都不做。没有任何随机按钮、没有任何地址调用。
- 左右滑 → `swipeTrackLeft:` → `performPlayerAction` → 先无障碍（有界、只走 accessory 子树、标签优先、3 个按钮才用位置映射）→ 不成再走直接地址（四地址全验证 + 单例非空 + 空指针检查）→ 都不成什么都不做。
- 播放/暂停按钮 → 同一条 `performPlayerAction` 安全路径。
- `CodaPlayerCallVoid` / `CodaPlayerCallBool` 全仓库只有 `performPlayerAction` 一个调用点，且调用前地址已验证、单例已判空。**不存在“调一个未经验证的地址”的路径。**

### “x插件”二级菜单（v5，替代 v3/v4 的选择框）

设置页左上角的入口按钮改名 **“x插件”**（浮动兜底药丸也叫“x插件”）。点它不再只弹一个选择框，而是打开一个**二级菜单**——插件自己的 UIKit 设置页：

- 从设置页点“x插件”：推到设置页的导航栈里（有返回按钮）。
- 从长按（中间胶囊 / 原生 tab 栏）：以 sheet 呈现（自带导航栏 + 完成按钮）。
- 页面内容和分叉版 yinfu 0.1.5-beta2 的设置 > 杂项 > 底栏样式**一模一样**：标题“底栏样式”，分段选择器“原始版本 / 滚动收缩 / Safari 风格”，下面一行小字说明“Safari 风格：竖屏底栏收成小胶囊，左推荐、右音乐库，中间上划进探索”。
- 点 Safari 风格时弹确认框，和分叉版一致：标题“Safari 风格底栏”，内容“向上滑动播放胶囊进入探索页”，按钮“确认开启”和“取消”；取消保持原来的样式不变，分段选择器弹回原来的档。原始版本和滚动收缩之间切换直接生效，不弹框。
- 入口检测沿用 v4 的递归查找（设置页在 sheet 里多层，标题含“设置”就认）；长按切换和系统设置（Settings.bundle）都保留，作为备用入口。四个入口现在都打开**同一个**二级菜单。

### v5 自检：滚动收缩的小字（对照分叉版 build 24）

**结论（v5 时）：插件在滚动收缩档下不动官方的 mini player，所以小字是官方 App 自己渲染的原样，插件不会把它弄丢。**

推演：切到滚动收缩档时，`applyCurrentStyle` 调 `restoreStockBar`，把 accessory 的 transform 还原回原位（`CGAffineTransformIdentity`）、把插件自己的三个胶囊拆掉、停掉 Now Playing 定时器——官方的 mini player accessory 被**原样恢复**，插件从没改过它的内容。插件改不了官方 SwiftUI accessory 里显示什么（那是编译进主程序的 SwiftUI 视图），所以滚动收缩档的小字就是官方 App 本来渲染的那个；自检能保证的是插件恢复 accessory 时不把它压住、不把它藏起来。

**v10 已取消（2026-12-09，用户反馈）**：滚动收缩档的小字老是错位，用户说“小字不要了”，v10 已把小字叠加逻辑整个删掉（`refreshScrollCollapseSubtitle` / `removeScrollCollapseSubtitle` / `titleLabelInView` / `coverRightEdgeInView` 全部删除）。滚动收缩档下屏幕上就是 100% 的原生 App，插件不往 accessory 上叠任何东西。以下 1b 节只留作历史记录。

插件自己的胶囊（Safari 档）的小字一直有：歌名 + “歌手 · 专辑”（从 `MPNowPlayingInfoCenter` 读歌手和专辑名，两者都有就“歌手 · 专辑”，只有一个就只显示那个，两个都没有显示“Coda”），过长时横向滚动（跑马灯）。

### v5 自检：右侧按钮错位（对照分叉版 build 26/27 的教训）

**结论：插件的 UIKit 布局里，下一首按钮不可能被推出胶囊边缘。**

分叉版 build 26/27 的教训是：按钮布局优先级 + 文字区实时量宽，不要用一个会被清零的旧宽度。插件的 UIKit 胶囊天然满足这两点：

- 播放/暂停按钮是 **36pt 固定尺寸**（宽高约束各 36pt）+ **横向内容抗压缩优先级 Required**，文字区是左右两端分别钉在封面和按钮上的弹性区（`texts.leading = 封面.trailing + 8`，`texts.trailing = 按钮.leading − 8`），先给按钮留位、剩下的才是文字区。
- 文字区容器是普通 `UIView`，跑马灯是普通 `UIView` 子类，**都没有 intrinsicContentSize**，没有任何内容尺寸能把按钮往外挤；跑马灯的宽度每次都在 `layoutSubviews` 里从**当前布局的 bounds**实时读，没有跨布局的旧宽度状态，也就不存在“清零”这回事（分叉版 build 27 的回归根源在插件里不存在）。
- 胶囊宽度是屏幕宽减边距，三个元素（封面固定 + 文字区弹性 + 按钮固定 36pt）永远有解。

## v6 的 3 项修复（2026-12-09，用户试 v5 后反馈）

用户试 v5 后报了 3 个问题（另外还有一个“左右按钮选中时改成 Coda 原版红色 #EC4949”的要求，**用户随后撤回了，v6 不做**，左右按钮选中态保持原样）。三个问题都已修。

### 1. Safari 样式点播放器进不了播放页（v6 已修）

**原因**：v5 为了修闪退，把打开 Now Playing 收紧成只认正面识别的无障碍元素（提示含“打开正在播放”/“正在播放”，或标签含当前歌名），认不出就什么都不做。但官方 App 的 mini player 的无障碍提示/标签和分叉版不一样，匹配不上，点胶囊就什么反应都没有——修闪退修得太保守了。

**v6 修法**：点胶囊现在按顺序走四条路，每条都先确认目标存在再动手，不存在就降级，绝不调没验证过的东西：

1. **hit-test（主路）**：在 accessory 视图上做 hit-test（点位在 accessory 左边 25% 宽、中间高度——曲名区在左边，右边的上一首/播放/下一首按钮碰不到），沿着命中视图往上找到最近的 UIControl（SwiftUI 的 Button 在视图层级里就是一个 UIButton），调 `sendActionsForControlEvents:UIControlEventTouchUpInside`——触发 App 自己给曲名按钮绑的 `trackSummaryTapped`，也就是分叉版里 `player.showNowPlaying = true` 那条路。不依赖任何无障碍字符串，不调任何地址。
2. **点按手势**：如果曲名区不是 Button 而是 `onTapGesture`，沿着 accessory 子树找 `UITapGestureRecognizer`，通过它自己的 target-action 触发（KVC 取 targets，整段包在 `@try/@catch` 里——私有结构对不上就吞掉，绝不闪退）。
3. **无障碍位置识别**：accessory 里最宽的按钮就是曲名按钮（封面 + 歌名占了大半宽度，上一首/播放/下一首按钮只有约 36pt）。要求最宽的按钮明显宽于第二宽的（1.5 倍以上且大于 60pt），这样只有上一首/播放/下一首三个按钮的 accessory 不会误触发。
4. **无障碍提示/标签**：v5 原来的匹配（提示“打开正在播放”或标签含当前歌名），作为最后兜底。

**为什么不会闪退**：四条路全是公开 API / 视图操作，没有任何地址调用；手势那条唯一的私有结构访问包在 `@try/@catch` 里。`showNowPlaying` 的 setter 本来也调不了——查过官方 beta1 的符号表，`showNowPlaying` 只有 getter（`$s...showNowPlayingSbvg`），setter 被编译器内联掉了，符号表里根本没有，所以 v6 不走这条路。

**自检**：点胶囊 → 位移 < 10pt → `openNowPlaying` → 先找 accessory（找不到就重新定位，再找不到就什么都不做）→ 四条路依次试，第一条成功就返回；四条都不成什么都不做。没有任何随机按钮、没有任何地址调用。

### 2. 滚动收缩还是失效（v6 已修）

**原因**：v4/v5 的 0.1 秒轮询定时器是用 `scheduledTimerWithTimeInterval` 建的，它只挂在**默认 run loop 模式**。手指拖着列表滑的时候，run loop 切到 `UITrackingRunLoopMode`，默认模式的定时器**根本不触发**——offset 只在拖动时变化，24pt 向下累积只在松手后的减速阶段才有机会发生，慢慢拖就永远攒不够，底栏也就永远不藏。看起来就是“滚动收缩失效”。

**v6 修法（两条信号，走同一套阈值逻辑）**：

1. **定时器进 common modes**：定时器改用 `timerWithTimeInterval` 创建，显式加到 `NSRunLoopCommonModes`——拖动时（tracking 模式）和空闲时都触发，0.1 秒一次，减速阶段也能抓到。
2. **滚动视图的 pan 手势上挂目标**：给正在观察的滚动视图的 `panGestureRecognizer` 加一个 target，手指一拖就实时拿到 `contentOffset`，和 KVO 一样的实时信号，但没有 KVO 的风险——KVO 观察 App 自己的视图，视图释放时没及时摘掉观察者会闪退；手势识别器的 target 是跟着识别器一起释放的，没有任何东西需要摘，也就不可能悬空。切换滚动视图时把旧的 target 摘掉、新的加上。

两条信号都调同一个 `handleScrollOffset:`（阈值和分叉版一致：向下持续约 24pt 藏 tab 栏，向上约 8pt 或回到顶部恢复，只藏 tab 栏、mini player 一直留着）。藏/显动作本身没变（`setTabBarHidden:animated:`，Safari 档藏 tab 栏用的就是它，是通的）。

**自检**：切到滚动收缩档 → `applyCurrentStyle` → `restoreStockBar`（恢复原版底栏）+ `startScrollMonitor`（定时器进 common modes）→ 定时器每 0.1 秒找主滚动视图，视图变了就换 pan 手势目标、重置累积量 → 拖动时 pan 手势实时回调 `handleScrollOffset:`，减速时定时器回调同一方法 → 向下攒够 24pt 藏 tab 栏，向上 8pt 或回到顶部恢复。切回其他档时 `stopScrollMonitor` 停掉定时器、摘掉 pan 目标。

### 3. 官方 0.1.6-beta3 找不到插件入口（v6 已修）

**原因**：v5 的设置页检测只认标题含“设置”（导航标题 / 控制器标题 / 导航栏顶部标题）。beta3 的设置页结构变了，标题这条路命中不了，导航栏上的“x插件”按钮也就加不上；底部浮动药丸也只在“设置页已找到但按钮没渲染”时才出现，设置页本身都找不到，药丸也不出——用户在 beta3 上完全进不去插件设置。

**v6 修法（两道）**：

1. **检测放宽**：除了标题含“设置”，也接受设置页自己的内容——页面里出现“杂项”或“关于”这种只有设置页才有的行，就认它是设置页。内容搜索是有界的（500 个节点），只在标题检查失败时才跑，1 秒一次的轮询不会卡。
2. **兜底入口（根本保证）**：加一个**不依赖设置页的常驻“x插件”小药丸**——App 在前台时一直可见，点它直接打开“x插件”二级菜单。药丸很小（84×36pt，半透明），默认在屏幕右侧中部，**可以拖动**（按住拖到不挡事的地方，位置会夹在窗口内，旋转后自动重新夹回），**长按 0.6 秒可以隐藏**（藏到下次启动 App——这个开关只存在内存里，重启就回来，永远不会把入口彻底弄丢）。入口本身不依赖设置页的任何结构，beta3、以后 0.1.6、0.1.7 的设置页再怎么变，药丸都在。

**换回来的路（v6，五条）**：
1. 设置页 → 导航栏左上角“x插件”按钮（或设置页底部的浮动“x插件”药丸）→ 二级菜单。
2. **常驻“x插件”小药丸（v6 新增）**：屏幕右侧，一直可见，点它进二级菜单；可拖动；长按隐藏到下次启动。
3. 长按原生 tab 栏（原始版本 / 滚动收缩下）。
4. 长按中间播放窗胶囊（Safari 风格下）。
5. 系统设置 → Coda → 底栏样式（要注入时把 Settings.bundle 一起放进 IPA）。

## v7 的 4 项修复（2026-12-09，用户试 v6 后反馈，带截图）

用户试 v6 后报了 4 个问题，两张截图为证：音乐库页底部出现插件自己的 Safari 行（房子是兜底图标、右边蓝色音符是选中态），屏幕中间还飘着“x插件”小药丸压在 BIGBANG 专辑封面上；另一张是“By The Water”胶囊被拉得几乎和屏幕一样宽、压在歌单内容上。两张都不是 0.1.5-beta2 该有的样子。

### 1. 滚动收缩还是有问题：改成和 0.1.5-beta2 一模一样的样式和动态效果逻辑（v7 改原生机制）

**原因**：插件一直在用“轮询 contentOffset + 手动藏/显 tab 栏”来模拟滚动收缩（v4 的 0.1 秒定时器，v6 又加了 common modes + pan 手势）。这条路在官方 App 上出来的样子就是错的——插件自己的 Safari 行卡在底部不走、胶囊被拉满屏、原生底栏和插件的覆盖层打架。分叉版 0.1.5-beta2 根本不是这么做的：分叉版是 SwiftUI 里 `.tabBarMinimizeBehavior(.onScrollDown)`，也就是 **iOS 26 原生的 tab 栏最小化行为**。

**v7 修法（整个模拟逻辑删掉）**：

- 滚动收缩档下，插件把原生 tab 栏和原生 mini player accessory **完整恢复出来**（自己的三个胶囊全拆掉、accessory 的 alpha 还原成 1、transform 还原成 identity），然后给 `UITabBarController` 设置 iOS 26 原生的 tab 栏最小化行为：`tabBarMinimizeBehavior = .onScrollDown`（运行时调 `setTabBarMinimizeBehavior:`，枚举值 Automatic=0、Never=1、OnScrollDown=2、OnScrollUp=3，查过 Apple 的头文件定义）。这样滚动收缩就是**系统原生的**，和分叉版 0.1.5-beta2 走的是同一套机制——往下滑动 tab 栏收起来、mini player 留着并 inline 显示，往上滑或回顶部恢复，样式和动态效果自然一致。
- 其他档（Safari / 原始版本）设成 `.never`，和分叉版一模一样（分叉版是 `.tabBarMinimizeBehavior(滚动收缩 ? .onScrollDown : .never)`）。
- 删掉的东西：0.1 秒轮询定时器、pan 手势目标、主滚动视图查找、24pt/8pt 累积量、以及 `restoreStockBarPreservingTabBar`（没有监听器要保状态了，恢复时永远把 tab 栏完整显示出来，系统会在下一次滚动时再按需收起）。

**自检**：切到滚动收缩档 → `applyCurrentStyle` → `restoreStockBar`（原生底栏完整回来、插件覆盖层全拆）+ `CodaSetTabBarMinimizeBehavior(tabs, 2)` → 之后的一切收/显都由系统管，插件不再碰 tab 栏。切回 Safari 档时先把行为设回 `.never` 再藏 tab 栏，不影响 Safari 档。

### 2. Safari 样式点播放器还是进不了播放页（v7：accessory 留原位）

**原因**：v6 的 hit-test 是对着被移出屏幕的 accessory 做的——`hideAccessory` 把它 translate 了 2000pt，UIKit 的 hitTest 对不在屏幕上的视图根本命中不了；而且 `ensureAccessoryView` 也可能根本没找到 accessory，后面四条路全是空跑。

**v7 修法**：

- **accessory 不再移出屏幕**。Safari 档下它留在原来的位置，只用 **alpha 0 藏起来**（看不见，但 frame 和子视图原封不动，曲名按钮一直都在屏幕上）。切出 Safari 档时 `restoreStockBar` 把 alpha 还原成 1。
- 点插件胶囊时，把点位换算到 accessory 的坐标系里做 hit-test，找到曲名按钮就触发它（App 自己那条打开播放页的路）。但 UIKit 的 `hitTest` 对 alpha < 0.01 的视图返回 nil，所以插件用自己的 frame 遍历（`manualHitTestInView:`）——按 frame 一层层往下找，跳过 hidden 的视图，**忽略 alpha 和 userInteractionEnabled**（SwiftUI 容器经常把交互关掉、里面的真按钮才开着），找到最深的那个视图再往上找最近的 UIControl 触发。
- 找不到 accessory 时再退到 v6 的其他三条路（点按手势 / 最宽按钮 / 提示标签匹配），主路始终是“accessory 在原位、可点到”。

**自检**：点胶囊 → 位移 < 10pt → `openNowPlaying` → `ensureAccessoryView`（accessory 在原位、alpha 0、frame 就是屏幕上的 frame）→ 手动 frame 遍历在 25% 宽、中间高度命中曲名区的 UIControl → `sendActionsForControlEvents:UIControlEventTouchUpInside`。没有任何地址调用；手势那条唯一的私有结构访问包在 `@try/@catch` 里。

### 3. 删掉悬浮“x插件”小药丸，入口只做在设置页左上角（v7）

**原因**：v6 的常驻小药丸一直在屏幕上飘着，压在专辑封面上，主人不要。

**v7 修法**：**整个删掉**——常驻小药丸、设置页底部的浮动药丸，全部删除，不留任何飘在内容上的入口。插件入口**只做一个地方**：Coda 设置页导航栏**左上角**的“x插件”按钮，点它进二级菜单。长按胶囊 / 长按原生 tab 栏切样式、系统设置里的底栏样式，这两个备用入口保留（它们不在屏幕上飘着）。

### 4. 0.1.6-beta3 还是没有插件入口（v7：检测再放宽 + 每页出现时检查）

**原因**：v6 的设置页检测（标题含“设置”，或内容含“杂项”/“关于”）在 beta3 上还是命中不了，所以设置页左上角的“x插件”按钮加不上。v6 的常驻药丸删掉后，beta3 的入口就全靠设置页检测了，必须让它生效。

**v7 修法（四道）**：

1. **每页出现时都检查，不只靠 1 秒轮询**：交换 `UIViewController.viewDidAppear:`（`CodaInstallViewDidAppearSwizzle`，标准 `method_exchangeImplementations`，原实现先跑、再跑插件的检查），任何页面一出现就立刻检查是不是设置页、补上“x插件”按钮。1 秒轮询只留作兜底（SwiftUI 重渲染把按钮抹掉时补回来）。
2. **搜全部窗口**：`findSettingsViewController` 现在遍历 `UIApplication.sharedApplication.windows` 里的每一个窗口（不只 key window），beta3 万一把设置页放在自己的窗口里也能找到。
3. **信号再放宽**：标题含“设置”；或内容含设置才有的行——词汇表扩大到“杂项 / 关于 / 账号 / 通用 / 退出登录 / 清除缓存 / 隐私 / 版本号 / 检查更新”，查 UILabel 文字、UIButton 标题**和无障碍标签**（SwiftUI 的行经常只在无障碍里暴露文字），搜索上限从 500 放到 1000 个节点；或**带返回按钮的列表页**：在导航栈里不是根页面（有返回按钮）+ 视图里有 UITableView/UICollectionView + 内容是设置项。返回按钮 + 列表这个结构要求是防误伤的：推荐/探索/音乐库是根页面、没有返回按钮，永远不会匹配；歌单/专辑页没有设置行，也不会匹配。
4. **只加一次**：按钮按标题“x插件”去重，同一个设置页不会重复加；只加到检测命中的设置页上，不会出现在别的页面。

**说明**：手里没有 beta3 的包，没法直接分析它的设置页结构，所以这些是尽量宽、尽量不依赖某一个具体结构的稳健措施，不是已验证的匹配。真机上如果 beta3 的设置页入口还是出不来，需要主人把 beta3 设置页的截图发回来，再针对性调。

**换回来的路（v7，四条——常驻药丸和浮动药丸都已删除；v9 又删了长按，只剩两条，见“v9 的 2 项修复”第 2 条）**：
1. 设置页 → 导航栏左上角“x插件”按钮 → 二级菜单。
2. 长按原生 tab 栏（原始版本 / 滚动收缩下）。
3. 长按中间播放窗胶囊（Safari 风格下）。
4. 系统设置 → Coda → 底栏样式（要注入时把 Settings.bundle 一起放进 IPA）。

## v8 的 2 项修复（2026-12-09，用户试 v7 后反馈）

### 1. 滚动收缩样式对了，但只有切过去那一次能收缩，后面就收不了了；还要加小字“歌手 · 专辑”显示

> **v10 已取消小字**：下面 1b 节的小字叠加逻辑已在 v10 整个删掉（用户说“小字不要了，老是错位”）。滚动收缩档下不再叠任何小字，屏幕上就是 100% 原生 App。1b 节只留作历史记录。

**1a. 只生效一次的原因**：v7 只在切档那一刻设了一次 `tabBarMinimizeBehavior = .onScrollDown`。App 自己的 SwiftUI 重新渲染（切页面、切歌、界面刷新）之后，会把 tab 栏控制器的这个值改回去，插件没有再补回来，所以第一次能收、后面再滑就收不了了。

**v8 修法——持续维持**：滚动收缩档下不再只设一次。1 秒心跳（设置入口轮询那个定时器）和每次页面出现（`viewDidAppear` 检查点）都会跑 `maintainScrollCollapse`：只要当前档是滚动收缩，就读一遍现在的 `tabBarMinimizeBehavior`（运行时调 getter，iOS 26 才有），不是 `.onScrollDown` 就重新设成 `.onScrollDown`；已经是这个值就不重复设。其他档切过去时 `applyCurrentStyle` 照常设回 `.never`，心跳不会在背后把它改回去。

**1b. 滚动收缩档加小字“歌手 · 专辑”**：分叉版 0.1.5-beta2 的滚动收缩档是有小字的（build 24，`IOSMiniPlayerBar.showsSubtitle`），官方 App 自己的 accessory 不显示小字，插件又改不了 SwiftUI accessory 里面画什么，所以小字只能由插件自己叠上去。

**v8 修法——叠一个小字标签**：滚动收缩档下，插件在原生 accessory 的位置上叠一个自己的小字标签，显示当前歌曲的“歌手 · 专辑”（从 MPNowPlayingInfoCenter 读歌手和专辑名，格式“歌手 · 专辑”，缺一则只显示有的，过长时跑马灯滚动，和分叉版一致）。标签是 `CodaMarqueeLabel`（和 Safari 胶囊里的小字同一个类，11pt、次要文字色）：

- 位置：锚在 accessory 里真正的歌名标签下面（同 x、同宽、往下 1pt）；找不到歌名标签时按几何位置估（封面右边 + 8pt，右边给播放/暂停按钮留 48pt），上下都夹在 accessory 里面，不会溢出被裁掉。
- 跟随：标签是 accessory 的子视图，tab 栏收起来、accessory 变成 inline 小条时它跟着一起动；`userInteractionEnabled = NO`，永远不挡点按。
- 刷新：1 秒心跳和每次页面出现时都刷新——歌换了更新文字，SwiftUI 重渲染把标签抹掉了就重新加上。切到别的档时标签拆掉（`restoreStockBar` 和 Safari 档都会拆）。

**自检**：切到滚动收缩档 → `applyCurrentStyle` 设 `.onScrollDown` + 叠小字 → 之后每 1 秒心跳 + 每次页面出现都重新确认行为值和小字；切页面、切歌之后行为值被 App 改回去也会在 1 秒内补回来。

### 2. Safari 样式点播放器还是进不了播放页（v8：先恢复再触发）

**原因**：v7 的手动 frame 遍历跑在 `ensureAccessoryView` 找到的 accessory 上——但这个 accessory 可能从一开始就没找到（官方 App 的 accessory 藏在 SwiftUI 宿主视图里，查找认不出来），后面所有路都是空跑；就算找到了，曲名那块也可能是 Text + onTapGesture，没有 UIControl 可触发。这是第三次修点播放器，必须换个不依赖“accessory 早被找到”的思路。

**v8 修法——先恢复再触发（`openNowPlayingViaReveal`，现在的主路）**：

点胶囊时，插件先把原生界面**在原地短暂恢复出来**——取消隐藏 tab 栏（accessory 只有在 tab 栏显示时才一定在层级里）、把 accessory 的 alpha 设回 1、把自己的胶囊藏起来——再强制布局一次；然后**重新找一次 accessory**（这时它一定在层级里、可见），用 UIKit 真正的 `hitTest`（alpha 是 1 就能用，胶囊也让开了）点中曲名区的 UIControl 就触发它；没有 UIControl 就触发点按手势、再不行就激活最宽的按钮；**最后在同一个 run-loop 里把一切同步恢复原样**（tab 栏重新藏起来、accessory alpha 回 0、胶囊重新显示）——中间没有重绘，tab 栏不会 visibly 闪一下。如果触发成功打开了播放页，播放页的遮罩盖住了恢复好的界面，`refreshBarVisibility` 会在有遮罩时把胶囊藏起来；如果触发失败，Safari 档也和原来一模一样，不会留下任何痕迹。

- accessory 查找也放宽了（配合这条主路）：两遍查找——先跳过 hidden 的视图，找不到再把 hidden 的也算上（tab 栏藏着时 accessory 或它的祖先可能被藏起来）；高度放宽到 30–80pt。
- v7 的四条路（手动 frame 遍历 / 点按手势 / 最宽按钮 / 提示标签匹配）保留作兜底，`openNowPlaying` 现在是：先恢复再触发 → 手动 frame 遍历 → 点按手势 → 最宽按钮 → 提示标签匹配。每一层都找不到就降级、不闪退，但降级不再等于“什么都不做”——主路不依赖 accessory 早被找到。

**自检**：点胶囊 → 位移 < 10pt → `openNowPlaying` → `openNowPlayingViaReveal`（tab 栏取消隐藏 + accessory alpha 1 + 胶囊隐藏 → `layoutIfNeeded` → 重新定位 accessory → 真实 hitTest 命中曲名区 UIControl → `sendActionsForControlEvents` → 同步恢复 tab 栏隐藏 + accessory alpha 0 + 胶囊显示）。没有任何地址调用；手势那条唯一的私有结构访问包在 `@try/@catch` 里。

## v9 的 2 项修复（2026-12-09，用户试 v8 后反馈，带截图）

### 1. 滚动收缩小字位置不对，放回歌名正下方

**原因**：v8 叠小字时位置算错了。小字被加到了错误的父视图上——`locateAccessoryInView` 在 tab 栏控制器视图里做深度优先查找，返回第一个几何形状匹配的视图；它会递归进 `UITabBar` 的子树，而 tab 栏的背景视图正好符合 accessory 的几何条件（贴底、约 50pt 高、整宽），于是被当成 accessory 返回。`titleLabelInView` 的兜底又在里面认了个 tab 栏项目标签（“探索”）当“歌名”，小字就被锚到了它下面，压在 tab 栏的“探索”那一项上。截图里小字是“ok · it's ok! (Explicit)”——其实是“corook · it's ok! (Explicit)”的后半截，标签被加到了 tab 栏背景上（在 tab 栏项目下面一层），左边“cor”三个字被项目盖住了。

**v9 修法（四道）**：

1. **查找不再进 tab 栏**：`locateAccessoryFromView` 遇到 `UITabBar` 直接跳过，不递归它的子树——tab 栏背景视图再也进不了候选。
2. **候选必须有内容**：几何形状匹配的视图，子树里还必须有封面图（`UIImageView`，≥ 20pt 宽）或文字标签才算 accessory。mini player 永远有这两样，tab 栏背景、工具条、横幅都没有。
3. **锚点必须在 accessory 里面**：找到的歌名标签换算到 accessory 坐标系后，frame 必须完全落在 accessory 的 bounds 里面，否则视为没找到，走几何兜底。兜底只认字号 ≥ 13pt 的标签（歌名约 15pt，tab 栏项目约 10pt，再也不会认错）。
4. **硬校验**：算好的小字 frame 必须完全落在 accessory 的 bounds 里面，否则**不显示**——宁可没有小字，也不要小字出现在错误的位置。

内容不变：还是“歌手 · 专辑”格式（从 MPNowPlayingInfoCenter 读歌手和专辑名），过长跑马灯滚动。

### 2. Safari 点播放器还是进不了播放页——彻底自检；长按出插件设置删掉

这是第四次修不好点播放器，这次从手指点下开始逐行推演：

1. **触摸能到胶囊**：全屏 host 是透传视图（`CodaPassthroughView`，点到自己返回 nil），胶囊是它的子视图，点歌名文字会落到胶囊里的跑马灯视图上，手势能收到。——这层没问题。
2. **胶囊上的手势**：只有一个 `UIPanGestureRecognizer`（拖）和一个 `UILongPressGestureRecognizer`（长按），**根本没有点按手势**。所谓“点按”是在 pan 的 Ended 分支里推断的（“位移 < 10pt 就是点按”）。
3. **根因**：`UIPanGestureRecognizer` 在手指几乎不动的纯点按上**永远不会开始**（要先移动约 10pt 才开始），手指一抬起它直接变成 Failed，switch 走 `default: break;`，`openNowPlaying` **根本没被调到**。v5–v8 修的全是 `openNowPlaying`（点按被检测到之后跑的代码），点按本身从来没被检测到——这就是四版都修不好的原因。
4. **长按的干扰**：胶囊上的长按和 pan 共用触摸流，点按时两者都要等对方失败；主人已经说了可以删，那就整个删掉，点按/拖动手势栈只剩一对干净的组合。

**v9 修法**：

- **加专用点按手势**：胶囊上加一个 `UITapGestureRecognizer`（`handleCapsuleTap:`），要求 pan 先失败才触发——拖还是走 pan，点按在抬起时触发，点位（窗口坐标）一路传给 `openNowPlayingAtPoint:`。pan 的 Ended 分支不再推断点按。
- **主路改成窗口 hitTest**：`openNowPlayingViaRevealAtPoint:` 先恢复原生界面（取消隐藏 tab 栏、accessory alpha 回 1、胶囊藏起来、强制布局），重新定位 accessory 后，把 accessory 的曲名区点位（用户的实际点位在 accessory 里面就用它，否则用 25% 宽处）换算到窗口坐标，用 UIKit 真正的 `hitTest` 在窗口上找——尊重真实的前后层级顺序——找到最近的 `UIControl` 就触发它；再不行触发点按手势、激活最宽按钮；最后同步恢复原样。老的几条路（手动 frame 遍历 / 点按手势 / 最宽按钮 / 提示标签匹配）保留作兜底。
- **长按整个删掉**：胶囊长按和原生 tab 栏长按都删了（手势、处理方法、安装方法、`suppressCapsuleTap` 标志全清）。入口只剩两条：设置页左上角“x插件”按钮，和系统设置 → Coda → 底栏样式。

**自检结论**：点胶囊 → 点按手势触发（pan 已失败）→ `handleCapsuleTap:` → `openNowPlayingAtPoint:` → `openNowPlayingViaRevealAtPoint:`（恢复原生界面 → 重新定位 accessory → 窗口 hitTest 命中曲名区 UIControl → `sendActionsForControlEvents` → 同步恢复）。没有任何地址调用；手势那条唯一的私有结构访问包在 `@try/@catch` 里。

## v10 的 3 项修复（2026-12-09，用户试 v9 后反馈，带截图）

### 1. 滚动收缩模式还有异常：插件自己的胶囊/按钮没拆干净，和原生 tab 栏叠在一起

**原因**：切到滚动收缩档时，`restoreStockBar` 会拆掉插件的三个胶囊，但之后没有任何地方再检查——一个因样式切换或旋转残留下来的胶囊行会一直留在屏幕上，和原生 tab 栏叠在一起（截图 1 左边那个房子圆按钮压在 mini player 上、截图 2 胶囊和 tab 栏上下重叠，都是这个）。另一半原因：App 自己的 SwiftUI 重新渲染会把 tab 栏重新显示出来，Safari 档下胶囊和原生 tab 栏就同时出现了。

**v10 修法**：

- **拆干净 + 心跳守卫**：`restoreStockBar` 改成调统一的 `removePluginBar`（拆掉整个 host、清掉引用、停掉 Now Playing 定时器）。1 秒心跳和每次页面出现时都跑 `removeLeakedPluginBarIfNeeded`——只要当前档不是 Safari（或在横屏），屏幕上有插件胶囊行就立刻拆掉；残留的胶囊最多活 1 秒。
- **Safari 守卫**：心跳和每次页面出现时还跑 `maintainSafariBar`——Safari 档竖屏时，tab 栏必须一直藏着、accessory 必须一直 alpha 0，App 在背后把它改回来了就重新藏回去；胶囊行本身丢了就重建；最后调 `refreshBarVisibility`，让“有遮罩时藏胶囊”的判断说了算（播放页打开时胶囊照样藏着）。
- **小字取消**：v8 叠的“歌手 · 专辑”小字老是错位，用户说“小字不要了”，v10 把小字叠加逻辑整个删掉（`refreshScrollCollapseSubtitle` / `removeScrollCollapseSubtitle` / `titleLabelInView` / `coverRightEdgeInView` 全部删除，创建、刷新、拆掉都没有了）。滚动收缩档下屏幕上就是 100% 的原生 App，插件不往 accessory 上叠任何东西。

### 2. 插件只改竖屏的底栏，横屏不动；横屏后底栏重叠，切回竖屏也重叠

**原因**：这是分叉版一开始就有的要求（“竖屏时这样改，横屏不变”），但插件一直没做横竖屏区分。横屏时插件的胶囊还按竖屏的布局钉在窗口上，原生 tab 栏也在，两个就叠在一起；切回竖屏后残留状态没清干净，继续叠。

**v10 修法——只改竖屏**：

- **方向判断**：`isPortraitInterface`，以 host 窗口的宽高比为准（竖屏高 > 宽），`statusBarOrientation` 作交叉检查。
- **`applyCurrentStyle` 里分流**：横屏时直接走恢复分支——`restoreStockBar`（tab 栏显示、accessory alpha 回 1、胶囊行拆掉、定时器停掉）+ minimize 行为设回 `.never`（原始档的值，这样竖屏滚动收缩的 `.onScrollDown` 不会漏进横屏），然后返回，插件在横屏什么都不做。
- **旋转时先复位再应用**：方向变化通知（`UIApplicationDidChangeStatusBarOrientationNotification` + `UIDeviceOrientationDidChangeNotification`）和 1 秒心跳都调 `handleOrientationIfChanged`——方向真的变了才调 `applyCurrentStyle`（先拆干净、恢复原生，再按新方向应用；横屏→竖屏时按当前档位重新建胶囊行，不留横屏的残留）。`maintainScrollCollapse` 和 `maintainSafariBar` 也都只在竖屏跑。

**自检——“竖屏 Safari → 转横屏 → 转回竖屏”全过程**：

1. 竖屏 Safari：tab 栏藏着、accessory alpha 0、三个胶囊可见。
2. 转横屏：通知触发 `handleOrientationIfChanged` → 方向变了 → `applyCurrentStyle` 走横屏分支 → `restoreStockBar`（tab 栏显示、accessory alpha 1、胶囊行拆掉、定时器停掉）+ minimize `.never`。屏幕上只剩原生 App，没有任何插件 UI 能叠。
3. 转回竖屏：通知触发 → `applyCurrentStyle` 走竖屏 Safari 分支 → `applySafariStyle`（藏 tab 栏、accessory alpha 0、`showBarRow` 全新建胶囊行、启动定时器）。胶囊行是横屏时拆掉后新建的，没有旧约束残留，不会重叠。
4. 通知万一漏了：1 秒心跳的 `handleOrientationIfChanged` 会在 1 秒内发现方向变了，做同样的事。

### 3. Safari 风格关闭播放页时，底栏过很久才显示

**原因**：关闭播放页后，胶囊要等 1 秒 Now Playing 定时器的下一跳（`refreshNowPlaying` → `refreshBarVisibility`）才重新显示；关闭手势期间 run loop 在 tracking 模式，定时器不跑，所以感觉“过很久”。

**v10 修法——关闭时立即恢复**：`viewDidAppear` 交换里加调 `refreshBarVisibility`——播放页关掉的瞬间，底下的页面出现（`viewDidAppear`），胶囊立刻重新显示，不等 1 秒定时器。1 秒心跳里的 `maintainSafariBar`（最后也调 `refreshBarVisibility`）只作兜底。

> **v11 已取代这个做法（2026-12-09）**：v10 还是“播放页打开时藏胶囊、关掉时再显示”，`viewDidAppear` 要等关闭动画走完才触发，所以还是慢、也没有过渡。v11 改成播放页打开时根本不藏胶囊（见下节），关闭时胶囊本来就在那里，外加一个收缩回底栏的过渡。

## v11 的 2 项修复（2026-12-09，用户试 v10 后反馈，带截图）

### 1. Safari 样式首次进软件底栏就是重复的，切换一次横屏回来才正常

**原因（两个）**：

- **原生 accessory 没藏住，重影**：`hideAccessory` 只在 `applySafariStyle` 里跑一次。冷启动时 SwiftUI 还没渲染出 accessory，`locateAccessoryInView` 找不到，`accessoryView` 一直是 nil；而 `maintainSafariBar` 只在 `accessoryView` 非空时才重新藏——nil 就永远跳过。accessory 随后以 alpha 1 出现在磨砂胶囊正后方，它的歌名透过磨砂漏出来，就是截图里标题后面那层淡淡的“Re...scences”重影，accessory 的边缘也从胶囊两边露出来，看起来整个底栏是重复的。
- **胶囊行不是单入口**：`showBarRow` 每次调用都会新建并激活一套 host↔window 约束；冷启动时窗口一换，旧的那套可能还活着，两套约束一起作用会把行的布局撑坏（左右按钮被压到胶囊上，截图里房子和音符图标就是这样叠上去的）。

**v11 修法**：

- **accessory 重试隐藏**：`maintainSafariBar` 里 `accessoryView` 为空时重新调 `hideAccessory` 定位一次（1 秒心跳 + 每次页面出现都跑），accessory 一渲染出来就藏掉；tab 栏改成无条件重藏（`CodaIsTabBarHidden` 的返回值在 SwiftUI 重渲染后可能撒谎，对已藏好的 tab 栏再设一次是视觉无操作）。
- **胶囊行单入口**：`showBarRow` 里 host 已经装在当前窗口就直接返回、只刷新；换窗口时先停用存下来的旧约束（新增 `barHostWindowConstraints` 属性）再建新的；加之前先扫一遍窗口，把不是自己的 `CodaBarHostView` 删掉——窗口里永远只有一套胶囊行。`removePluginBar` 拆掉时也把存的约束清掉。

**自检——冷启动全过程推演**：

1. 插件加载（constructor）：`dispatch_async` 主队列 → 装 `viewDidAppear` / `viewWillAppear` 交换 → 启动 1 秒安装重试定时器 → `installIfNeeded`。此时 tab 栏控制器可能还没出现，重试定时器每秒再找，最多 15 次。
2. 首次应用 Safari 样式：`applySafariStyle` → 藏 tab 栏 → `hideAccessory`（accessory 可能还没渲染出来，找不到就先不管，`accessoryView` 留空）→ `showBarRow` 新建 host + 行（唯一一次创建）→ 启动 Now Playing 定时器。
3. 第一次 `viewDidAppear`：`maintainSafariBar` → tab 栏无条件重藏 → `accessoryView` 为空，重试 `hideAccessory`（accessory 渲染出来了就藏掉）→ `barHost` 已在窗口，`showBarRow` 直接返回，不重建。
4. 第一次 1 秒心跳：同样三步，行已在位不重建；accessory 只要还没藏住就继续重试。
5. 全程总共只建了一次 host、一套行；accessory 一出现就被藏掉，不会再有重影；窗口换了也只会停用旧约束、建一套新的。

### 2. 退出播放页时底栏还是要隔一点时间生成，要求有退出收缩到底栏播放器的过渡

**原因**：v10 还是“播放页打开时藏胶囊、关掉时再显示”，而 `viewDidAppear` 要等关闭动画走完才触发，所以胶囊还是慢半拍出现；而且胶囊是突然出现的，没有任何过渡。

**v11 修法——播放页打开时根本不藏胶囊**：

- `refreshBarVisibility` 不再藏胶囊（`barHost.hidden` 永远是 NO）。播放页是全屏盖在上面的，胶囊被它自己的视图盖住、实际上看不见；关闭时胶囊本来就在那里，不用等任何回调重新生成，也就不会慢。改管**层级**：有遮罩时把 host 沉到最上面那个 presented 视图下面（不会浮在播放页上面），没遮罩时把 host 浮到 tab 栏视图上面。两个顺序检查都是已正确就无操作。
- **收缩过渡**：新增 `viewWillAppear` 交换。播放页被关闭时，底下页面的 `viewWillAppear` 在关闭动画**开始**时就触发（`viewDidAppear` 要等动画走完，太晚了），还带着 `transitionCoordinator`。`nowPlayingDismissalWillBeginFromViewController:` 只在真的有关闭进行时才跑（出现中的页面此时仍有 `presentedViewController`，普通 push 和首次出现都没有，不会误触发；`dismissalTransitionInFlight` 标志防重复）：胶囊行先缩到 0.92 倍 + 0.55 透明度，再跟着 `animateAlongsideTransition` 恢复到正常大小和不透明——下滑关闭时胶囊跟着播放页一起出现、长回原样；用户中途取消关闭，系统会自动把过渡动画倒回去。没有 transitionCoordinator 时退到 0.35 秒的淡入放大动画。

### 打开和回收与别的样式一致（v11，用户补充要求）

对照标准是原始版本和滚动收缩档：它们用的是原生 mini player accessory，打开和回收都是系统原生的。Safari 胶囊的打开和回收要和它们看起来、感觉起来一样：

- **打开**：点 Safari 胶囊走的是 App 原生那条路（v9 修好的 `openNowPlayingViaRevealAtPoint`：先把原生界面短暂恢复出来，在窗口上 hit-test 到 accessory 自己的曲名按钮并触发它，再同步恢复插件界面）。触发的是 App 自己的曲名按钮，所以打开的动画和原生 mini player 点开时完全一致——插件没有自己的一套打开方式。
- **回收**：关闭播放页时，播放页像原生那样收缩回到底栏播放器（mini player 胶囊）上——胶囊在关闭的瞬间就已经在那里（v11 不藏胶囊），还跟着关闭过渡一起出现（上节的 0.92 倍 + 0.55 透明度恢复到正常）。和原始版本/滚动收缩档的原生 accessory 回收看起来、感觉起来一样。

v1 的 dylib 本身没有问题（Mach-O 有效、LC_ID_DYLIB 正确、注入干跑验证通过）。无效的根因是**注错了包**：

- v1 的 constructor 要求 `CFBundleIdentifier == wow.caicai.coda` **且** `CFBundleVersion == "15"`（官方 0.1.6-beta1 build 15）才激活。
- 用户实际把它注入了**官方 Coda 0.1.5**，构建号不是 15，版本门直接把它拦住，constructor 在注册任何监听器之前就返回了——dylib 完全没生效：没有胶囊、没有隐藏底栏、什么都没有。
- 另外 v1 的 PlayerService 直接调用地址也是从 build 15 的二进制里取的，0.1.5 的二进制布局不同，那些地址在 0.1.5 上本来就是错的，就算门没拦住，调了也会闪退。

**v2 的教训**：版本门不能把整个插件拦住；地址不能只认一个构建的硬编码值。见下一节。

## v12/v13 废弃 + v14 的 2 项修复（2026-12-09，用户试 v13 后反馈）

### v12 废弃原因

v12（提交 b112a80）纠正了“beta3 被 strip”的误判（beta3 其实有完整符号表，317,019 个符号），但它的修法改坏了滚动收缩（collect-all + translate 漏进去了），beta3 入口还是没有。用户说还不如 v11，v12 废弃，dylib 不发。

### v13 废弃原因

v13（提交 216f709）从 v11 出发只改两处，但真机上 Safari 胶囊直接没了、只剩长条，beta3 还是没有入口。v13 废弃，dylib 不发。

### 1. v13 为什么 Safari 胶囊没了（已确认）

**原因**：v13 给 `hideAccessory` 加了 host-window 兜底——找不到 accessory 时去整个 host window 里找。插件自己的胶囊行（`barRow`，在 `barHost` 里，挂在 host window 上）正好完全符合 `viewLooksLikeAccessory` 的判定：贴着底部、49pt 高、接近全宽、子树里有封面 UIImageView（≥20pt）+ 歌名/副标题 UILabel。于是 `locateAccessoryInView:host window` 返回的是**插件自己的行**，`hideAccessory` 把它自己的 alpha 设成 0——三个胶囊全没了。而真正的 accessory 在被跳过的 UITabBar 子树里，从没被藏过，所以屏幕上只剩那条长条播放器。`maintainSafariBar` 每秒都会跑一次，只要 `accessoryView` 为空或不在窗口里就重找，行就一直被藏着，永远出不来。

**v14 修法（按用户的思路：长条直接删掉/移除，不再 alpha 藏）**：

- **accessory 改成 `removeFromSuperview` 移除**：alpha 藏这条路 v7–v13 试了好几版都藏不住——SwiftUI 一重渲染，alpha 就被重置回 1。移除是唯一不会被重渲染撤销的办法。移除时记下它的父视图和在父视图里的位置（index），切到别的档时 `restoreStockBar` 原样加回去（`restoreRemovedAccessory`）。
- **搜索永远不出 `tabs.view`**：`barHost` 挂在 window 上，不在 `tabs.view` 里，所以只搜 `tabs.view` 就永远碰不到自己的行；另外再显式跳过 `barHost` 子树，双保险。v13 的 host-window 兜底整个删掉。
- **标题锚定**：先按当前播放的歌名找（accessory 里一定有这行字，tab 栏背景/工具条没有），再按几何兜底；找歌名时排除滚动视图里的（列表里同名的一行也在滚动视图里，accessory 不在）。
- **tab 栏子树不再整棵跳过**：v9 为了躲 tab 栏背景整棵跳过了 UITabBar，accessory 在 tab 栏里时也找不到了。v14 只跳过已知的 chrome 类（背景、毛玻璃、item 按钮、item 文字），SwiftUI 托管的 accessory 不在这些类里，不会被跳过。
- **心跳重新移除**：SwiftUI 可能重建 accessory（重渲染时造一个新的），`maintainSafariBar` 每秒都会重新定位一次，有新出现的就再移除；旧的记录会被替换，旧的 accessory 已死，不用管。

**点胶囊打开播放页怎么还能走通**：被移除的 accessory 由强引用 `removedAccessory` 托着（`accessoryView` 是弱引用，托不住），连同里面的曲名按钮一起活着。点胶囊时走 v9 的 reveal 路径——先把 accessory **临时加回去**（`restoreRemovedAccessory`，原父视图原位置）、取消 tab 栏隐藏、把胶囊藏起来、强制布局，然后在窗口上 hit-test 到 App 自己的曲名按钮并触发，最后**同步再移除**（`removeAccessory`），tab 栏重新藏好。整个过程在同一个 run-loop 里完成，没有重绘，界面不会闪。播放控制不动 v11 的路（直接调 PlayerService 地址 + 无障碍兜底；beta3 有完整符号表，地址能查到）。

**自检**：

1. 搜索只在 `tabs.view` 内，`barHost` 不在其中；`barRow` 是 `barHost` 的子视图，显式跳过——v13 的误藏不可能重演。
2. `removeAccessory` 三个分支都闭合：已移除且不在窗口里→只找新的；已记录的又回到层级里→再移除；还没移除→定位并移除。没有“找到了却不处理”的分支。
3. reveal 路径：`hadRemovedAccessory` 在 `restoreRemovedAccessory` 清掉记录之前就记下来了，触发完一定再移除；没移除过时（原始/滚动收缩档）不动 accessory。
4. 滚动收缩、播放控制、横竖屏、退出播放页过渡、长按删除，v14 一行没动——v11 那几块是好的。

### 2. 0.1.6-beta3 还是没有插件入口（v14 修检测这一个点）

**beta1 / beta3 设置页结构对比**（`strings` + 符号表，已确认）：

- 设置页类型**没变**：两边都是 `CodaCore.SettingsView`（NavigationStack + Form），同一个文件哈希 `33_53A677AFAEF4D1E02E79F8CE3FB16927LL`。
- beta3 只多了自动混音（`AutoMixSettingsSection`）和 RunLog 两个区，表单变长了。
- 关键词实测（整个文件 UTF-8 搜）：“杂项” 0/0、“关于” 0/0、“版本号” 0/0——v6/v7/v12/v13 用的这三个词在两个二进制里**一次都没出现**，永远匹配不上，这就是 beta3 入口一直没有的主因；“音乐账号” 1/2、“自动混音” 1/1、“自定义源” 0/1、“存储空间” 3/3、“同步设置” 1/1、“开源” 5/5、“检查更新” 4/8、“清除缓存” 0/1、“账号” 41/55、“通用” 1/1、“退出登录” 2/2、“隐私” 1/1、“设置” 6/8。

**v14 修法（只修检测，不换思路）**：

- **关键词修正**：去掉“杂项”/“关于”/“版本号”，加上“音乐账号”/“自动混音”/“自定义源”/“存储空间”/“同步设置”/“开源”；保留“账号”/“通用”/“退出登录”/“清除缓存”/“隐私”/“检查更新”。
- **搜索预算 1000 → 5000**：beta3 表单更长，1000 个节点走不到底；5000 够覆盖。
- **导航栏兜底改做法**：v13 的兜底是无条件跑，但它改的是 `topItem.leftBarButtonItems`——SwiftUI 会按视图的 toolbar 状态重建导航项，手动加的按钮会被抹掉。v14 改成在可见的设置导航栏上**直接加一个 UIButton 子视图**（tag 9001，左上角）——导航栏的子视图不受 SwiftUI 导航项重建影响。找栏分两步：先看标题（`topItem.title` 或栏里的“设置”文字）；标题找不到，再按内容找（哪个窗口的层级里有设置行，就用它最前面的可见导航栏，从最前面往后搜，免得预算耗在底下 tab 的内容上）。
- **防误触**：只有没返回按钮的栏才加子视图按钮（push 进去的子页面有返回箭头，加上去会盖住它——那种页面本来就由控制器那条路处理）；栏上已有“x插件”导航项时不重复加；设置页一关、或用户在设置里进了子页面（返回按钮出现），按钮就被拆掉，不会留在别的页面上。
- **beta1 不动**：beta1 上已有的控制器路径入口原样保留；导航栏兜底只在控制器路径找不到设置页时才跑。

## v12/v13/v14 废弃 + v15 的 2 项修复（2026-12-09，用户试 v14 后反馈）

### v14 废弃原因

v14（提交 13aa96a）从 v11 出发只改两处，把长条改成 `removeFromSuperview` 从层级里移除，但真机上 Safari 底栏还是重叠。removeFromSuperview 跟 SwiftUI 拔河：App 一重建 accessory，移除就永远慢一拍，新 accessory 贴出来、旧记录还指着已死的视图。用户说 **v9 的 Safari 底栏是对的**。v14 废弃，dylib 不发。

### 考古结论（v9 是对的，重叠从 v10 开始）

代码考古对照了 v2–v14 每个版本藏长条的做法：

- **v9 的藏法 = alpha 0 留在原位**：视图还在、只是不可见，不跟 SwiftUI 的状态打架；点胶囊的 reveal 路径和无障碍播放控制还能找到它；不会漏 transform 到别的样式。定位器也是 v9 的：只搜 `tabs.view`、**跳过整个 UITabBar 子树**、必须有封面或文字内容才认。v9 的 Safari 底栏在真机上是对的。
- **v10 加了 `maintainSafariBar` 心跳守卫**，但守卫里留了一个 stale 引用盲点：`if (!self.accessoryView)` 只在缓存为空时才重找。SwiftUI 重建 accessory 后，旧视图可能还活着（弱引用非空）却已脱离窗口，守卫就永远跳过重找，新 accessory 以 alpha 1 贴在胶囊后面——这就是 v10 之后一直重叠的根因。
- **v12/v13/v14 的藏法本身就是错的**：v12 是 collect-all + translate（漏进滚动收缩）；v13 是 host-window 兜底（把插件自己的胶囊行当 accessory 藏掉）；v14 是 removeFromSuperview（跟 SwiftUI 拔河）。全部丢掉。

### 1. Safari 底栏重叠（v15：恢复 v9 藏法 + 一行补丁）

**修法**：

- **藏法恢复 v9**：`hideAccessory`、`locateAccessoryInView`、`viewLooksLikeAccessory`、`subtreeContainsImageOrLabel` 四个函数和 v9 **逐字节相同**（diff 验证过）。alpha 0 留原位，不用 translate、不用 removeFromSuperview、不用 collect-all；只搜 `tabs.view`，不进 tab 栏子树、不搜 host window；`hideAccessory` 只从 `applySafariStyle` 触发（切档、安装、激活、默认值变、旋转），不让心跳直接调它。
- **只补一行**（真正的根因）：`maintainSafariBar` 里 `if (!self.accessoryView)` 改成 **`if (!self.accessoryView || !self.accessoryView.window)`**。缓存的 accessory 一旦 detached（SwiftUI 重建了新的），就清掉、调 `hideAccessory` 重新定位并藏新的。`hideAccessory` 本身已经是 `.window` 感知的，这行补丁只是让每秒跑的守卫也用上同一判断。
- **保留 v11 的**：`showBarRow` 单入口 + 换窗口先停用旧约束 + 清掉别的 host；`maintainSafariBar` 的 tab 栏无条件重藏；`refreshBarVisibility` 的层级排序（永不隐藏 host，只调顺序）；v10 的横竖屏分流 + `handleOrientationIfChanged`；v8 的 `maintainScrollCollapse`。滚动收缩、播放控制、横竖屏、退出播放页过渡、长按删除，一行没动。

**自检**：括号平衡（`{`/`}`、`(`/`)`、`[`/`]` 各自相等）；v11→v15 的 diff 只有文件头 v15 说明、maintainSafariBar 一行补丁、设置检测三处（关键词、预算、导航栏兜底）这几个区域；二进制里没有 `removedAccessory`、`collectAccessories`、`removeAccessoryView`、host-window 兜底的残留；`hideAccessory` 等四个函数与 v9 逐字节相同。

### 2. 0.1.6-beta3 还是没有插件入口（v15 沿用 v14 的修法，它是对的）

v14 的入口修法没动坏、方向是对的，v15 原样沿用：关键词修正（去掉“杂项”/“关于”/“版本号”，加上“音乐账号”/“自动混音”/“自定义源”/“存储空间”/“同步设置”/“开源”）、搜索预算 1000 → 5000、导航栏兜底在可见设置导航栏上直接加 UIButton 子视图（tag 9001，左上角）而不是改 `topItem.leftBarButtonItems`。beta1 的控制器路径入口原样不动。细节见上一节第 2 条。

## v15 的冷启动重叠 + v16 的 1 项修复（2026-12-09，用户试 v15 后反馈）

### 用户反馈

v15：开 Safari 样式，冷启动（或刚开 Safari 样式）底栏还是重叠，**切一下横屏回来就没有了**。和 v10 的症状一模一样（“切换一次横屏回来才正常”）。

### 诊断：为什么旋转能修好、冷启动/心跳修不好

旋转和心跳走的是两条不同的路，差别有三点：

- **旋转会无条件清掉缓存**。转横屏时 `applyCurrentStyle` 走恢复分支，`restoreStockBar` 把 `accessoryView` 设成 nil；再转回竖屏，`applySafariStyle` → `hideAccessory` 只能重新定位，于是找到当前屏幕上那条 accessory，alpha 0 藏住。
- **心跳只在缓存为空或脱离窗口时才重找**。`accessoryView` 是弱引用，SwiftUI 重建 accessory 后，旧视图可能还活着、还挂在某个窗口里的容器上（弱引用非空、`.window` 非空），v15 的 `.window` 判断只认“完全脱离窗口”这一种情况，碰上“还挂在窗口里、但不是屏幕上那条”的 stale twin，守卫就永远跳过重找。心跳每秒都在给那条旧视图设 alpha 0，屏幕上那条新的以 alpha 1 贴在胶囊后面，歌名透出来就是重叠。冷启动时的第一次定位就可能把缓存污染成这样：它跑在 SwiftUI 还没布局完的时候，抓到的可能是个过渡态/两个宿主视图里的第一个。
- **旋转会把胶囊行整个重建**（横屏拆掉、竖屏重建），心跳永远不重建（`barHost` 还在就跳过）。这是次要的——重叠里透出来的是 accessory 的歌名，而 `refreshBarVisibility` 早就把胶囊放到了 `tabs.view` 上面，所以不是 z-order 的问题。

一句话：**v15 的一行补丁只防住了“缓存 detached”，没防住“缓存还挂在窗口里、但指的不是屏幕上那条”**。心跳的零散重试（只藏 tab 栏 + 只调 `hideAccessory`）恢复不了，只有旋转那种“清缓存 + 完整重应用”能恢复。

### 修法（只修冷启动/心跳这条路）

`maintainSafariBar` 在原有步骤跑完之后，检查重叠是不是**还看得见**：

- **accessory 还看得见**：`hasVisibleAccessoryInView:` 扫 `tabs.view`，找任何一条符合 accessory 判定（和定位器同一套几何 + 内容校验、同一棵子树、不进 tab 栏子树、不搜 host window）且实际可见的视图——alpha > 0、没隐藏、在窗口里、往上没有 alpha 0 或隐藏的祖先。缓存可能漏掉第二条可见的 twin，这次扫描就是为了抓它。
- **tab 栏还看得见**：`tabBarLooksVisible:`，`isTabBarHidden` 的值不可信（v11 已确认它会撒谎），所以同时看 tab 栏视图本身——在窗口里、没隐藏、alpha > 0、frame 还在屏幕内。

只要有一项还看得见，就**清掉可能被污染的缓存（`accessoryView = nil`，和旋转时 `restoreStockBar` 做的事一样），跑一次完整 Safari 重应用（`applySafariStyle`：藏 tab 栏 + 重新定位并藏 accessory + 显示胶囊行）**。带 3 秒冷却：第一次检测到立即触发；修好了，下一次心跳就看不到重叠、不再触发；万一定位一直失败，最多每 3 秒重试一次，不会每秒都重应用。

**没动的东西**：藏法本身还是 v9 的 alpha 0 留原位、定位器还是 v9 的，不用 translate、不用 removeFromSuperview、不用 collect-all、不搜 host window、不进 tab 栏子树；`applySafariStyle`、`hideAccessory`、`showBarRow` 一个字没改；滚动收缩、播放控制、横竖屏分流、退出播放页过渡、beta3 入口，一行没动。完整重应用是幂等的：`showBarRow` 是单入口（已装好就只刷新）、`startNowPlayingTimer` 会先停掉旧定时器、`refreshNowPlaying` 只在换歌时才做动画。

**自检**：括号平衡（`{`/`}`、`(`/`)`、`[`/`]` 各自相等）；v15→v16 的 diff 只有文件头 v16 说明、一个冷却时间属性、maintainSafariBar 里的检测 + 重应用、两个检测 helper 这几处，**零删除**；两个 helper 只搜 `tabs.view`，绝不会撞上插件自己的 barHost（v13 的教训）。

## v16 的冷启动重叠 + v17 的 1 项修复（2026-12-09，用户试 v16 后反馈）

### 用户反馈

v16：开 Safari 样式，冷启动底栏还是重叠，**还是需要横屏才能消除下面的重叠，偶尔点播放也能消除底部重叠**。

### 诊断：为什么 v16 的可见重叠检测没生效

1 秒心跳定时器本身在跑（代码已确认：`startSettingsEntryTimer` 每 tick 都调 `maintainSafariBar`），问题不在定时器。问题在检测本身是**循环论证**：

- `hasVisibleAccessoryInView` 用的是 `viewLooksLikeAccessory`——和定位器**同一套**几何（30–80pt 高、bottomGap ≤ 130、宽 ≥ 50%）+ 内容（封面 UIImageView ≥ 20pt 或有文字的 UILabel，300 节点预算）判定。定位器认不出来的 accessory，检测也认不出来——返回 NO，重应用永远不触发，重叠就一直留着。就算检测触发了，重应用也是走同一套判定（`hideAccessory` → `locateAccessoryInView`），一样可能藏不住。v9 到 v16 全都依赖定位器先认出 accessory 再藏它，定位器一认不出来就全盘皆输。
- 定位器冷启动认不出来的可能原因（没有真机调试手段，无法逐一证实，v17 也不需要证实）：accessory 在冷启动时可能落在被跳过的 UITabBar 子树里；歌还没加载出来时它可能没有封面图、歌名是空的，内容校验直接失败；冷启动布局可能让它的高度/bottomGap 落在 30–80pt / ≤ 130 的规则之外；stale twin 缓存让 `hideAccessory` 一直复用错的那条。
- **点播放偶尔能消除**：点播放改了播放状态，SwiftUI 重渲染 accessory，建出新视图、旧缓存脱离窗口（`.window` 变 nil），v15 的守卫在下一个心跳触发全新定位——新视图内容已加载出来，判定有时能认出来，就藏住了。是重渲染和 1 秒心跳之间的时序竞争，所以只是“偶尔”。
- **转横屏总能消除**：`restoreStockBar` 无条件清缓存，竖屏重应用时层级已稳定，全新定位能认出来。

### 修法：换思路，不再依赖定位器认 accessory

v9 到 v16 的藏法都是“先认出哪一个是 accessory，再把它藏起来”。v17 改成：**Safari 档竖屏下，直接藏住底部区域内所有非插件视图**——不用认出来它是谁。

- `maintainSafariBar` 末尾新增 `hideBottomChromeViews`（1 秒心跳 + 每页出现都跑）：扫 `tabs.view`，把底部贴边（底边距容器底部 ≤ 110pt）、矮（≤ 160pt）、宽（≥ 容器宽 50%）的视图全部设 alpha 0，记进强引用数组 `hiddenBottomViews`（只记 alpha 真被改掉的视图）。tab 栏、accessory、或包着它俩的 wrapper，全都符合这个 frame 条件，全都藏掉；插件自己的 `barHost` 不碰。
- **不进滚动视图**：页面内容（列表、歌单）都在 UIScrollView 里，扫到滚动视图就跳过、不往里走，屏幕底部的列表 cell 永远不会被藏掉。递归只往非滚动的布局容器里走（accessory 可能嵌在 TabView 的布局 wrapper 里）。
- **tab 栏子树不用跳过**：v9–v16 的定位器整棵跳过 UITabBar 子树，accessory 要是嵌在里面就永远找不到。扫法反过来——tab 栏本身就是底部 chrome，直接藏掉它，连带藏掉嵌在里面的所有东西。
- 只用 alpha 0：不用 translate（v12 的教训：会漏进滚动收缩）、不用 removeFromSuperview（v14 的教训：跟 SwiftUI 拔河，永远慢一拍）。SwiftUI 重建出新的 accessory，下一个心跳扫到底部区域就再藏掉，不用认出来它是谁。
- **恢复必须完整**：`restoreHiddenBottomViews` 把列表里所有视图的 alpha 设回 1，清掉列表；`restoreStockBar` 和 `removePluginBar`（所有离开 Safari 的路都经过它：切档、转横屏、漏网的胶囊行拆除）都调它，设两次 alpha 1 是幂等的。
- **没动的东西**：`hideAccessory` / `locateAccessoryInView` 本身一行没动，留着当定位路——点胶囊进播放页的 reveal 路径和无障碍播放控制靠它找 accessory（功能），扫法只管视觉上的藏；v16 的可见重叠检测留着当兜底；beta3 入口、滚动收缩、播放控制、横竖屏分流、退出播放页过渡，一行没动。3000 节点预算，扫法不卡主线程。

**自检**：括号平衡（`{`/`}` 391/391、`(`/`)` 1514/1514、`[`/`]` 675/675）；v16→v17 的 diff 只有文件头 v17 说明、`hiddenBottomViews` 属性、`maintainSafariBar` 末尾的扫法调用、`restoreStockBar` / `removePluginBar` 的恢复调用、四个新方法这几处，**零删除**；新代码里没有 `removeFromSuperview` / `collectAccessories` / `removedAccessory`；扫法只搜 `tabs.view`，不搜 host window，绝不会撞上插件自己的 barHost（v13 的教训）。

## v17 的冷启动 2 个问题 + v18 的 2 项修复（2026-12-09，用户试 v17 后反馈）

### 用户反馈

v17：**已经很不错了，底部已经没有重叠了**。但还有两个问题，都是第一次进程序、没放音乐的时候：

1. Safari 样式的底栏播放器（中间胶囊）显示的是**播放状态**（暂停图标），应该是**未播放状态**（播放三角）。
2. 第一次进来、没放音乐的时候，**单击中间胶囊进不了播放页**。

### 诊断 1：冷启动播放状态显示错了

胶囊的播放/暂停图标只来自 `refreshNowPlaying` 里读的 `MPNowPlayingInfoCenter` 播放速率（`rate > 0` = 播放中）。这个速率在冷启动是**陈旧的**：上一次会话的 now-playing 信息会留在系统 info center 里，速率 1.0，即使这次会话根本没放音乐。胶囊创建时图标是对的（`play.fill`），但 1 秒定时器第一次跑 `refreshNowPlaying` 就被陈旧速率翻成了 `pause.fill`。官方 App 自己的 mini player 不会错，因为它直接读自己 PlayerService 的状态。

### 修法 1：播放状态改读 PlayerService.isPlaying（真值）

- `PlayerService.isPlaying`（`@Published`）就是 App 自己的播放状态，冷启动没放音乐时是 NO。它的 getter 符号 `_$s8CodaCore13PlayerServiceC9isPlayingSbvg` 已在 beta1（`0x1004b1400`）和 beta3（`0x100572c48`）的符号表里核实存在，是真实函数、没被内联掉。
- 按 `togglePlayPause` 同一套办法运行时解析：符号表查找 + `__TEXT` 校验，build-15 硬编码地址（`0x1004b1400`）只在 `CFBundleVersion == "15"` 时作兜底。单独解析、单独缓存，和播放控制的四个地址分开——isPlaying 解析不到**绝不**影响直接播放，播放地址解析不到也**绝不**逼图标回到陈旧速率。
- `refreshNowPlaying` 里：先按原来的速率算一次，再用 `CodaPlayerServiceIsPlayingNumber()` 的结果覆盖（读不到就返回 nil、保持速率判断，绝不瞎猜）。调用只在主线程（PlayerService 是 `@MainActor`；定时器本来就在主线程跑）。

### 诊断 2：冷启动没放音乐时点胶囊进不了播放页

点胶囊的四条路全都经过 `locateAccessoryInView`，它的内容校验要求 accessory 子树里有封面图（≥ 20pt）或有文字的标签。冷启动没放音乐时，accessory 是个**空条**——没有封面、没有歌名——内容校验直接失败，定位返回 nil，四条路全死。accessory 本身是存在的（v17 的 frame 扫法在冷启动能把它藏掉，说明它在层级里），只是没有内容。

### 修法 2：reveal 路加几何兜底定位（只用在点按这条路）

- `openNowPlayingViaRevealAtPoint`（主路）里，内容校验定位不到时，退回到 `locateAccessoryByGeometryInView`：只按几何找（底部贴边、30–80pt 高、宽 ≥ 容器一半，和 `viewLooksLikeAccessory` 同一套几何规则，抽成了 `viewLooksLikeAccessoryGeometry`，主定位器行为一字没变），同样跳过整个 UITabBar 子树（tab 栏背景永远不会被当成 accessory），再加一个**不需要内容**的安全检查——子树里必须有 UIControl 或 UITapGestureRecognizer（accessory 的曲名区本来就是可点的，点按要触发的就是它；光秃秃的背景/工具条什么都没有）。两遍查找（先可见、再含隐藏），和主定位器一样。
- 兜底**只用在 reveal 路**，绝不进播放控制（`ensureAccessoryView` 不动）：播控按错按钮的代价比点按进不了播放页大得多。
- 顺带修一个冷启动才有的小毛病：reveal 之前 accessory 从没被定位过（`accessoryView` 是 nil），恢复时没有保存过的 alpha 可放回去，旧代码就把它留在 alpha 1，直到下一次心跳扫法才重新藏掉——点一下失败会闪一下长条。现在恢复时直接放回 alpha 0（这条路只从 Safari 胶囊点按触发，Safari 档下 alpha 0 就是对的）。

### 没动的东西

v17 的底部区域扫法、beta3 入口、滚动收缩、播放控制（顺序和地址都不动）、横竖屏分流、退出播放页过渡，一行没动。`hideAccessory` / `locateAccessoryInView` 本身一行没动（主定位器只做了几何抽取，行为不变）。

**自检**：括号平衡（`{`/`}` 407/407、`(`/`)` 1604/1604、`[`/`]` 696/696）；v17→v18 的 diff 只有文件头 v18 说明、isPlaying 符号常量 + VM 兜底地址、Bool getter 类型 + 三个全局量、isPlaying 解析 + 读取两个函数、`refreshNowPlaying` 里的真值覆盖、`viewLooksLikeAccessory` 的几何抽取、几何兜底定位器四个方法、reveal 路的兜底调用 + 恢复时 alpha 0 这几处；主定位器、播控、扫法、入口一行没动；新代码里没有 `removeFromSuperview` / `collectAccessories`。

## v18 的闪退 + v19 的 2 项修复（2026-12-09，用户试 v18 后反馈）

### 用户反馈

v18 注入完，打开 App **直接闪退**。v17 是好的（底部没重叠），v18 一注入就闪退，所以闪退就是 v18 新加的东西引起的。

### 诊断：闪退原因已确认（反汇编核实）

v18 的两处新东西里，几何兜底定位只在**点胶囊**时触发，不是在打开时，不可能是打开就闪退的原因。闪退的是另一处——**直接调用 `PlayerService.isPlaying` 的 Swift getter 地址**。

v18 的假设是错的：getter 符号 `_$s8CodaCore13PlayerServiceC9isPlayingSbvg` 的地址是对的（beta1 `0x1004b1400`、beta3 `0x100572c48`，符号表里核实存在），但它**不是**一个普通的 `(self in x0) -> Bool` 方法（`togglePlayPause` / `previous` / `advanceToNext` 是这种形状，插件调它们没问题）。反汇编证明它是一个 **20 字节的 thunk**：

```
adrp x0, #...; add x0, x0, #...   ; x0 = 元数据指针 1
adrp x1, #...; add x1, x1, #...   ; x1 = 元数据指针 2
b    #0x1003bf068                  ; 跳到 key-path 读取 helper
```

这个 thunk 把调用方传进来的 `self`（x0）直接丢掉，改传两个元数据指针；跳过去的 helper 把**基对象从 x20 取**（`mov x0, x20`）——x20 是插件从没设过的寄存器，里面是调用点留下的垃圾值。helper 拿垃圾值当对象做 key-path 读取 → 解引用垃圾地址 → **EXC_BAD_ACCESS**。beta1 和 beta3 的 getter 是**完全相同的 thunk 形状**（都已反汇编核实），所以两个版本都会闪退。

调用时机也对得上：`refreshNowPlaying` 在安装时就跑一次（`[self refreshNowPlaying]`），之后每 1 秒定时器再跑一次，里面 `CodaPlayerServiceIsPlayingNumber()` 第一行就调这个 getter——App 一打开就崩。

教训：**符号地址对 ≠ 调用约定对**。Swift 的 property getter 不一定是 `(self in x0)` 的普通方法——`@Published` / Observation 的 getter 可能是 key-path thunk，对象根本不在 x0。以后再也不直接调 Swift 的 getter 地址。

### 修法 1：isPlaying 的直接调用整个删掉

- `kPlayerServiceIsPlayingSymbol`、`kPlayerServiceIsPlayingVMAddr`、`CodaPlayerBoolGetterFn` 类型、`gPlayerIsPlayingAddr/Resolved/Available` 三个全局量、`CodaResolvePlayerIsPlaying`、`CodaPlayerServiceIsPlayingNumber`——**全部删掉**，一个不留。`refreshNowPlaying` 里用它覆盖播放状态的那几行也删掉。
- 也不用 `valueForKey:@"isPlaying"` 去碰它：Swift 类不一定支持 KVO，`valueForKey:` 遇到不存在的 key 会抛 `NSUnknownKeyException`，一样闪退。
- 播放控制（`togglePlayPause` / `previous` / `advanceToNext`）**不动**：那三个是普通方法形状，v2–v17 一直调，没问题。

### 修法 2：播放状态改用安全的陈旧速率守卫（只用公开 info-center 数据）

冷启动播放状态显示错的问题（v18 想修的那个）还在，改用**不调任何地址**的办法修：

- 胶囊创建时默认就是 `play.fill`（未播放），这点本来就是对的，不动。
- `refreshNowPlaying` 里，速率 `> 0` 不再直接等于“播放中”。只有**本进程见过真实播放**之后，速率才可信。真实播放的证据有两个（任一即可）：
  - **曲目变了**：这次刷新读到的原始标题和上次刷新读到的不一样（第一次刷新不算——冷启动第一眼看到的陈旧标题不能当证据）；
  - **播放进度前进了**：`MPNowPlayingInfoPropertyElapsedPlaybackTime` 比上次刷新读到的变大了。
- 陈旧速率通不过这两条：冷启动的陈旧信息标题固定、进度冻结，永远翻不成“播放中”，胶囊保持未播放。
- 一旦见过真实播放，标志位在本进程内一直保留，暂停/恢复、切歌都按速率正常显示（恢复同一首歌时进度会前进，立刻就能确认；切歌时标题会变，也能确认）。点胶囊上的播放键后，`performPlayerAction` 里 0.5 秒后的那次 `refreshNowPlaying` 就会看到进度前进，图标在半秒内翻成播放中，不用等 1 秒定时器。
- 标题只在“速率 > 0 且有真实标题”时才记录：暂停时切歌，标题变化不会被“消费”掉，按播放后仍能靠标题变化确认。

### 保留的东西：v18 的几何兜底定位

v18 的修法 2（reveal 路的几何兜底定位 + 恢复时 alpha 0）**原样保留**：它只在点胶囊时触发，和闪退无关，而且它修的是“冷启动没放音乐时点胶囊进不了播放页”那个问题。`viewLooksLikeAccessory` 的几何抽取（行为不变）、`locateAccessoryByGeometryInView` 等四个方法、reveal 路的兜底调用、恢复时 alpha 0，一行没动。

### 没动的东西

v17 的底部区域扫法、beta3 入口、滚动收缩、播放控制（顺序和地址都不动）、横竖屏分流、退出播放页过渡，一行没动。`hideAccessory` / `locateAccessoryInView` 主定位器一行没动。

**自检**：括号平衡（`{`/`}` 404/404、`(`/`)` 1585/1585、`[`/`]` 695/695）；v17→v19 的 diff 只有文件头 v19 说明、安全守卫的三个全局量、`viewLooksLikeAccessory` 的几何抽取、几何兜底定位器四个方法、reveal 路的兜底调用 + 恢复时 alpha 0、`refreshNowPlaying` 里的安全守卫这几处；**没有任何 isPlaying 的代码残留**（只剩注释里写明的删除记录）；主定位器、播控、扫法、入口一行没动；新代码里没有 `removeFromSuperview` / `collectAccessories` / `removeAccessory`。

## v19 的 beta3 入口问题 + v20 的 1 项修复（2026-12-09，用户试 v19 后反馈）

用户说：v19 在 beta1 上能用，但在 beta3 上还是找不到入口，设置左上角没有“x插件”。附了一张 beta3 设置页截图和一个新的 beta3 IPA。用户还补充要求：**找一下原因，要求无视版本号，以后 Coda 出新版也能找到插件入口。**

### 诊断：为什么 beta3 上找不到入口

**先核对新发的 beta3 IPA**：和之前那个 beta3 是同一文件（SHA-256 `cc1cfc1a…21b19`、主程序 `023b4c7f…0daf6f87`、版本 0.1.6-beta3、构建号 18，逐字节一致），所以之前的 beta3 二进制分析仍然适用，不用重做。

**截图**：设置页是 sheet，右上角是“完成”胶囊按钮，左上角空着；大标题“设置”在导航栏区域下方（滚动视图里）；内容是账号管理（QQ音乐、汽水音乐、网易云音乐、酷狗音乐、波点音乐，登录账号、导出登录数据到剪贴板、从剪贴板导入登录数据）。

**根因**（代码核实过的机制，不是猜的）：控制器路径在 beta3 上**是能找到**设置页控制器的——beta3 的 `SettingsView` 和 beta1 是同一类型、同一文件哈希，而且可见的“账号管理”分区头就命中了“账号”这个关键词（内容搜索只看得见的行，这个分区头在首屏）。找到之后，它把“x插件”加到 `navItem.leftBarButtonItems`，然后**直接 return，并且把所有 tag 9001 的子视图按钮从导航栏上删掉**——所以 v15 的导航栏兜底在 beta3 上根本没机会跑。问题是 SwiftUI 的 NavigationStack 每次重渲染都会按 toolbar 状态重建导航项，把 UIKit 手动加的 `leftBarButtonItems` 抹掉。beta3 的设置页重渲染得非常频繁（五个音乐平台卡片带异步头像和登录状态，还有新增的自动混音/RunLog 分区），按钮在每次 1 秒轮询重加上去之后几毫秒就被抹掉，肉眼上就是从来没有。beta1 的设置页重渲染得少，同样的按钮就留得住。这就是 beta1 能用、beta3 不能用的差别。

### 修法：第三条通用兜底——设置页根视图左上角直接加按钮（tag 9002）

不再依赖导航栏和导航项。控制器路径和 v15 导航栏兜底**一行没动**，只加第三条路（`src/CodaTweak.m`，v20 新增方法 + 触发点上两个调用）：

1. **通用检测**（`genericSettingsRootView`）：找最前面被 present 出来的控制器的根视图，要求同时满足两点——(a) 有一个**可见的**“设置”标题标签（沿父视图链检查，父级隐藏或透明都算不可见）；(b) 同一视图里有一个**可见的通用设置关键词**。关键词只用各版设置页都有的通用词：**账号 / 登录 / 退出登录 / 检查更新 / 清除缓存 / 隐私 / 通用**。**无视版本号**：不用任何类名（从来不用 `CodaCore.SettingsView`）、不用版本号和构建号、不用版本特有的分区名（自动混音是 beta3 才有的，音乐账号/自定义源/存储空间/同步设置/开源也可能只在某些版本里有，通用检测一个都不用）。进子页面时可见的“设置”标题就没了（根页视图在 push 后离开层级），所以兜底不会跟进子页面；还有一道返回按钮守卫（可见导航栏有返回项就不加）。
2. **粘性判断**（`v20ObserveSettingsEntry` / `v20ApplySettingsEntryRootButton`，分观察/执行两步）：正常路径的导航项按钮每轮询都会被重加上，所以“现在有”证明不了什么，必须**在两轮询之间留得住**才算数。观察步在每轮询的正常路径**之前**跑，数连续几轮询里“设置页开着、但轮询开始时入口不在”；执行步在正常路径**之后**跑，连续两轮询都 miss 才加根视图按钮（tag 9002，左上角，纵向对齐导航栏标准区）。一旦根视图按钮在位，每轮询都把导航项里的“x插件”清掉（防止两个“x插件”重叠），并把根视图按钮提到最前面（SwiftUI 重渲染盖不住它）。在 beta1 这种正常入口留得住的版本上，miss 数永远到不了 2，兜底一次都不会触发，beta1 完全不变。
3. **点按**：复用已有的 `settingsEntrySubviewButtonTapped:`（找到设置页控制器就 push 插件设置页，找不到就模态弹出）。按钮只在设置页开着时出现，设置页一关就拆掉；进插件自己的设置页（标题变成“底栏样式”）时通用检测失效，按钮也跟着拆掉。

### 没动的东西

控制器路径（`findSettingsViewController` / `isSettingsPageViewController` / 关键词表 / 5000 预算）和 v15 导航栏兜底（`findSettingsNavBar` / `addSettingsEntrySubviewButtonToNavBar:`）**一行没动**；v17 的底部区域扫法、v19 的闪退修复和几何兜底定位、滚动收缩、播放控制、横竖屏分流、退出播放页过渡、冷启动播放状态，一行没动。触发点（1 秒定时器和 viewDidAppear）只多了两个调用，原有调用的顺序和内容不变。

**自检**：括号平衡（`{`/`}` 447/447、`(`/`)` 1723/1723、`[`/`]` 765/765）；v19→v20 的 diff 是**纯新增 355 行、0 行删除**（和远程 v19 的 blob 逐行核对过）；新代码里没有 `removeFromSuperview` / `collectAccessories` / `removeAccessory` / `isPlaying`；新代码不引用任何 Coda 类名和版本号。

## v20 的 beta3 入口问题 + v21 的 1 项修复（2026-12-09，用户试 v20 后反馈）

用户说：v20 在 beta3 上还是没有入口。发了两张截图：第一张是设置页向下滚动到 AutoMix 和自定义源管理区（账号管理区已滚出屏幕）；第二张是设置页**顶部、没滚动**，大标题“设置”在左上角，“完成”在右上角，账号管理区（QQ音乐、汽水音乐、网易云音乐、酷狗音乐、波点音乐）和登录账号、导出/导入登录数据全都在屏幕上，左上角还是没有“x插件”。

### 诊断：为什么 v20 没生效

**第二张截图是关键证据**：顶部没滚动时，v20 通用检测的两个条件（可见的“设置”大标题 + 可见的通用关键词“账号”/“登录”）**都满足了**，但入口还是没有。所以 v20 没生效**不只是**滚动把关键词滚出屏幕的问题。即使条件都满足，根视图按钮也没出现。逐个排除：

1. **粘性判断根本没触发——主因**。`settingsEntryIsInPlace` 判导航项按钮是查**数组**（`navigationItem.leftBarButtonItems` 里有没有“x插件”），不是查**可见性**。控制器路径每轮询都把导航项按钮重加上，问题是 beta3 上 SwiftUI 的 NavigationStack 是按 SwiftUI 视图自己的 toolbar 状态渲染导航栏的，UIKit 手动加的 `leftBarButtonItems` **根本不渲染**——按钮一直在数组里、从来不可见。所以每轮询的观察步都看到“入口在位”，miss 数清零、永远到不了 2，根视图按钮永远不加。v20 的“重渲染几毫秒内抹掉”这个猜测是错的：要是真从数组里抹掉了，miss 数**会**到 2、兜底**会**触发。反过来想也一样：beta1 上同样的导航项按钮是可见的，说明 beta1 的设置页会渲染 UIKit 加的导航项，beta3 不会——这才是 beta1 能用、beta3 不能用的差别。
2. **根视图按钮加上去了但看不见——排除**。miss 数永远到不了 2，根视图按钮根本没加上去，不存在“加上了但看不见”的问题。
3. **通用检测本身没找到设置页根视图——次要**。顶部截图里标题和关键词都可见，检测应该能找到根视图；但滚动后关键词滚出屏幕，检测确实会失效（这是第二张截图之外的另一个独立失败点）。v21 的修法把检测改成认导航栏本身，两个失败点一起修掉。

另外两个机制也确认了：控制器路径找到设置页后会把所有 tag 9001 的子视图按钮从导航栏上删掉（每轮询一次），所以 v15 的导航栏兜底按钮在 beta3 上活不过一个轮询；而 v15 兜底只在“找不到设置控制器”时才跑，beta3 上控制器找得到，所以兜底根本不跑。三条路同时被堵死：导航项在数组里但不可见、9001 子视图每轮询被删、9002 被 miss 数门槛拦住。

### 修法：入口检测改成认导航栏本身，按钮直接进导航栏（tag 9003），不再等 miss 数

（`src/CodaTweak.m`，只改 beta3 入口这一处；v17 的底部区域扫法、v19 的闪退修复和几何兜底定位、滚动收缩、播放控制、横竖屏分流、退出播放页过渡、冷启动播放状态，一行没动。）

1. **检测不再依赖可见关键词**：新方法 `findSettingsNavBarWithDoneButton` 直接找可见的 `UINavigationBar`——标题是“设置”（`topItem.title` 或导航栏里的“设置”标签，复用已有的 `findNavigationBarWithSettingsTitleInView`），右上角有“完成”按钮（`navigationBarShowsDoneButton`：先查 `rightBarButtonItems` / `rightBarButtonItem` 的标题，再有界扫描导航栏子视图里的 UIButton / UILabel；“完成”是 sheet 的关闭按钮，确认这是设置页 sheet），没有返回按钮（有返回按钮就是进了子页面）。优先要“完成”也有的栏，找不到时退回到只有标题“设置”且无返回按钮的栏（标题本身就够独特——三个 tab 是推荐/探索/音乐库，App 里没有别的页面叫“设置”）。**无视版本号**：不用类名、版本号、某一版特有的分区名，也不看任何内容关键词——导航栏不随滚动消失，所以滚动再也影响不了检测。
2. **按钮直接进导航栏**：`addSettingsEntrySubviewButtonToNavBar:` 改用新 tag **9003**（控制器路径从来不删这个 tag），位置不变（导航栏左上角 x=12，纵向居中在 44pt 标准区）。已存在时提到最前面；不存在时加上。删掉了旧的守卫“导航项里已有 x插件 就不加”——beta3 上导航项按钮在数组里但不可见，这个守卫会把真正可见的入口拦住。
3. **控制器路径绝对不再删任何子视图按钮**：`refreshSettingsEntryButton` 里的 tag 9001 删除循环整个删掉；控制器路径只负责加导航项按钮，而且**不再提前 return**——导航栏确保步骤每轮询都无条件跑在它后面。`removeStraySettingsEntryButtons`（现在同时清 9001 和 9003）只在“找不到设置导航栏、或导航栏有返回按钮（子页面）”时才跑，也就是只在设置页没开、或进了子页面时清理，绝不在设置页根页时删按钮。
4. **不再用 miss 数做门槛**：只要检测到设置页开着（导航栏标题“设置”+ 右上角“完成”），每轮询（1 秒定时器 + viewDidAppear）都确保导航栏左上角有一个“x插件”按钮——没有就加上，有就不重复加。`v20ObserveSettingsEntry` 留着（只计一个无害的数），`v20ApplySettingsEntryRootButton` 改成只清理（删掉残留的 v20 根视图按钮，**不再加**根视图按钮）：导航栏是比设置页根视图严格更好的宿主——根视图按钮会被导航栏盖住、坐标容易错，而且 UIHostingController 根视图上的外来子视图可能活不过一次重渲染。
5. **防重叠**：子视图按钮一旦就位，每轮询都把导航项里的“x插件”清掉（`removeSettingsEntryNavItemFromSettingsVC`，复用 v20 已有的方法），所以 beta1 上也不会出现两个“x插件”重叠。控制器路径每轮询会把导航项按钮重加上、确保步骤随即清掉——都在同一个主线程轮询里，没有渲染发生在中间，不会闪。

### 没动的东西

beta1 的入口（控制器路径加导航项按钮）原样保留，只是删了它删子视图按钮的循环；`findSettingsViewController` / 关键词表 / 5000 预算、`findSettingsNavBar`（v21 起停用，留着备查）、v20 的 `genericSettingsRootView` / `addSettingsEntryRootButtonToView`（停用，留着备查）一行没动；v17 的底部区域扫法、v19 的闪退修复和几何兜底定位、滚动收缩、播放控制、横竖屏分流、退出播放页过渡、冷启动播放状态，一行没动。

**自检**：括号平衡（`{`/`}` 451/451、`(`/`)` 1771/1771、`[`/`]` 771/771）；v20→v21 的 diff 只有文件头 v21 说明、导航栏子视图方法改 tag 9003 + 删旧守卫、清理方法同时清 9001/9003、三个新方法（`navigationBarShowsDoneButton` / `viewSubtreeHasDoneButton` / `findSettingsNavBarWithDoneButton`）、`refreshSettingsEntryButton` 重构、v20 apply 改成只清理、定时器注释和 `findSettingsNavBar` 注释这几处；**不再有任何代码添加 tag 9001 按钮**（9001 只出现在清理和只读的可见性检查里），**不再有任何 miss 数门槛**（`< 2` 检查已删），**不再有任何代码添加 tag 9002 按钮**（`addSettingsEntryRootButtonToView` 已无调用方）；新方法里没有 `removeFromSuperview` / `collectAccessories` / `removeAccessory` / `isPlaying`；新代码不引用任何 Coda 类名和版本号。

## v21 的 beta3 入口问题 + v22 的 1 项修复（2026-12-09，用户试 v21 后反馈）

用户说：v21 在 beta3 上还是一样没有入口。

### 诊断：为什么 v21 没生效

v21 的前提在 beta3 上不成立：**根本没有一个能找到、能放得住按钮的 UINavigationBar**。

1. **大标题模式下没有可匹配的导航栏——主因**。第一张截图是设置页顶部，大标题“设置”在左上角。iOS 26 的 SwiftUI NavigationStack 里，大标题是 SwiftUI 在滚动内容区渲染的，不在任何 UINavigationBar 的子树里；那个状态下的导航栏也没有 `topItem.title` 含“设置”、也没有栏内的“设置”标签，所以 `findNavigationBarWithSettingsTitleInView` 找不到栏。右上角的“完成”胶囊也是 SwiftUI 的 toolbar 项，渲染成毛玻璃胶囊，不是标准 UIBarButtonItem / UIButton / UILabel，`navigationBarShowsDoneButton` 也认不出来——pass 0（要“完成”）和 pass 1（只要标题）都在页面顶部同时失败，正好是用户一打开设置页、最先看入口的地方。
2. **即使滚到小标题模式出现导航栏，外来子视图也放不住**。UINavigationBar 会在 SwiftUI 重渲染时重建/重排自己的内部层级，直接加进去的 UIButton 可能被丢掉或盖住，v21 每轮询“确保”的动作本身就不可靠。

三条路（导航项、根视图、导航栏子视图）全都依赖 SwiftUI 的导航栏配合，在 beta3 上全都不配合。

### 修法：按钮不进导航栏，改加到窗口上（tag 9004）

（`src/CodaTweak.m`，只改 beta3 入口这一处；v17 的底部区域扫法、v19 的闪退修复和几何兜底定位、滚动收缩、播放控制、横竖屏分流、退出播放页过渡、冷启动播放状态，一行没动。）

1. **检测不再要导航栏**：新方法 `settingsRootPageIsOpenInWindow:` 直接认窗口——(a) 一个可见的“设置”标题标签，且 frame 真的在屏幕内（`windowHasOnScreenSettingsTitle:`：大标题在顶部时算，滚出屏幕就不算，滚后导航栏里的小标题算；frame 检查让检测对滚动敏感）；(b) 窗口层级里任何地方有通用设置内容（`windowHierarchyContainsGenericSettingsKeyword:`，只用通用词 账号/登录/退出登录/检查更新/清除缓存/隐私/通用，可见不可见都算，滚出屏幕的行还在层级里）；(c) 子页面守卫：窗口里可见的导航栏有返回按钮就是进了子页面，不算根页；可见导航栏的非空标题不是“设置”也不是根页。**无视版本号**：不用类名、版本号、某一版特有的分区名。
2. **按钮加到 key window 上**：`ensureWindowSettingsEntryButton` 每轮询（1 秒定时器 + viewDidAppear）跑一次。按钮是 UIButton（tag 9004，标题“x插件”，17pt），直接加为窗口的子视图，挂在窗口层级的最前面——SwiftUI 的导航项重建、根视图重渲染、导航栏重排全都碰不到它（它根本不在 SwiftUI 的层级里）。位置在屏幕左上角 x=12，纵向对齐“完成”按钮所在的行（能找到“完成”控件就取它的中心 Y，找不到就用安全区顶部 + 22），每轮询重新定位，横竖屏切换也跟得上。点按复用已有的 `settingsEntrySubviewButtonTapped:`（找到设置页控制器就 push 插件设置页，找不到就模态弹出）。
3. **这不是悬浮 pill**：按钮只在设置页根页开着时存在，设置页一关、或进子页面（标题不再是“设置”、或出现返回按钮）就拆掉；它出现的位置就是之前要求的“设置左上角”，只是实现上挂在窗口上、不依赖导航栏。
4. **不碰 beta1**：只有 v21 的导航栏子视图（tag 9003）**没有**可见地在位时，窗口按钮才会出现；beta1 上 9003 在位，窗口按钮一次都不会加。窗口按钮出现时，导航项里的“x插件”也会被清掉（`removeSettingsEntryNavItemFromSettingsVC`），所以任何版本上都不会出现两个“x插件”重叠。

### 没动的东西

beta1 的入口（控制器路径加导航项按钮 + v21 的导航栏子视图）原样保留；`findSettingsViewController` / 关键词表 / 5000 预算、`findSettingsNavBarWithDoneButton` / `addSettingsEntrySubviewButtonToNavBar:`（v21 的路，留着当第一选择）、v20 的 `genericSettingsRootView` / `addSettingsEntryRootButtonToView`（停用，留着备查）一行没动；v17 的底部区域扫法、v19 的闪退修复和几何兜底定位、滚动收缩、播放控制、横竖屏分流、退出播放页过渡、冷启动播放状态，一行没动。触发点（1 秒定时器和 viewDidAppear）只多了 `ensureWindowSettingsEntryButton` 一个调用，原有调用的顺序和内容不变。

**自检**：括号平衡（`{`/`}` 479/479、`(`/`)` 1879/1879、`[`/`]` 820/820）；v21→v22 的 diff 只有文件头 v22 说明、`windowSettingsEntryButton` 属性、六个新方法（`settingsRootPageIsOpenInWindow` / `windowHasOnScreenSettingsTitle` / `windowHierarchyContainsGenericSettingsKeyword` / `settingsDoneButtonCenterYInWindow` / `ensureWindowSettingsEntryButton` / `removeWindowSettingsEntryButton`）、两个触发点的调用这几处；新代码里没有 `collectAccessories` / `removeAccessory` / `isPlaying` 调用（`isPlaying` 只出现在历史注释里）；新代码不引用任何 Coda 类名和版本号。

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

## 切换底栏样式的两种方法（v9）

**换回来的路一共两条。v9 删掉了长按出插件设置（胶囊长按和原生 tab 栏长按都删了），两个入口都打开同一个“x插件”二级菜单。v7 删掉了常驻小药丸和设置页底部浮动药丸——屏幕上不再有任何飘着的入口。**

### 1. 设置页入口：Coda 设置页导航栏左上角的“x插件”按钮（v3 新增，v4 修好检测，v5 改名 + 改成二级菜单，v6/v7 放宽检测）

打开 Coda 自己的**设置页**（音乐库 → 右上角齿轮），导航栏左上角会出现一个 **“x插件”** 按钮。点它推到二级菜单（导航栈里，有返回按钮），内容和分叉版设置 > 杂项 > 底栏样式一致：标题“底栏样式”，分段选择器“原始版本 / 滚动收缩 / Safari 风格”，下面一行小字说明“Safari 风格：竖屏底栏收成小胶囊，左推荐、右音乐库，中间上划进探索”。点 Safari 风格时弹确认框，取消保持原样式。打开设置页后按钮立刻出现（v7：每页出现时都检查；1 秒轮询只作兜底）。

**检测方式（v7）**：标题含“设置”；或页面里出现“杂项 / 关于 / 账号 / 通用 / 退出登录 / 清除缓存 / 隐私 / 版本号 / 检查更新”这类只有设置页才有的行（查文字、按钮标题和无障碍标签）；或带返回按钮的列表页（导航栈里的非根页面 + 有 UITableView/UICollectionView + 内容是设置项）。检测在每页出现时跑（`viewDidAppear` 交换），也搜全部窗口。返回按钮的要求保证了按钮不会出现在推荐/探索/音乐库（根页面，没有返回按钮）。

**注意：这个入口是设置页导航栏上的按钮，不是“杂项”里的一行。** 分叉版 yinfu 的设置 > 杂项里有个“底栏样式”三段选择器，那是改源码编译进 App 的。**dylib 改不了 App 自己的 SwiftUI 设置页**——SwiftUI 的设置列表是编译进主程序的，运行时注入只能叠加 UIKit 覆盖层、调公开 API，没法往它的列表里塞一个原生行。所以注入版在设置页里没有、也不可能有杂项里的那一行；导航栏上的“x插件”按钮是最接近“在 Coda 设置里”的做法，点进去的二级菜单内容和分叉版一致。

### 2. 系统设置切换：系统设置 → Coda → 底栏样式（一直都有）

`Settings.bundle`（`Settings.bundle/Root.plist`）在 iOS 系统设置 → Coda → 底栏样式里切换三档，改了实时生效，不用重装。

**注意：注入时要把 `Settings.bundle` 一起放进 IPA**（`Payload/CodaIOS.app/Settings.bundle/`）。只注入 dylib、不放 Settings.bundle 的话，系统设置里不会出现“底栏样式”这一项。注入脚本 `inject/inject.py` 的干跑流程里已经包含这一步；自己手动注入时别漏了。

## v2 设计（复制分叉版 beta2 build 23 的 Safari 底栏）

以分叉版（yinfu）0.1.6-beta2 build 23 的 Safari 风格底栏为准：

- **三个独立的玻璃元素**，左右边距 27pt，元素之间空隙 13pt，底边离屏幕底边 28pt（Face ID 机型上约等于安全区底边 −6pt）。
- **左**：圆形按钮（直径 49pt，图标 20pt，只有图标没有文字），点按切到推荐；选中态用主题强调色。
- **中**：播放窗胶囊（高 49pt）：封面 + 歌名（主行）+ 歌手 · 专辑小字（副行）+ 播放/暂停按钮。歌名和小字太长时横向滚动显示（跑马灯，约 30pt/s，两端各停 1 秒）。
- **右**：圆形按钮（直径 49pt，图标 20pt，只有图标没有文字），点按切到音乐库；选中态用主题强调色。
- **手势（都在中间播放窗上）**：上划——越过阈值（28pt）立刻震一下（.medium，整个拖拽只震一次），松手时手指还在阈值之上才进探索页，没松开滑回去就取消；拖拽时胶囊跟着手指微微上移（0.35 倍，上限 20pt）、取消时弹簧弹回。左右滑——左滑下一首、右滑上一首，切歌时内容按滑动方向滑入滑出（Apple Music 式滑动过渡，0.3 秒）；轻点中间——打开 Now Playing（尽力而为，见下）。左右滑切歌时不会误触发打开 Now Playing。
- **三档设置**（原始版本 / 滚动收缩 / Safari 风格，默认 Safari），通过 Settings.bundle（系统设置 → Coda → 底栏样式）切换；Safari 档隐藏原生 tab bar + mini player accessory、显示三个胶囊；原始档什么都不做；滚动收缩档 **v7 改原生机制**：恢复原生底栏后设 `tabBarMinimizeBehavior = .onScrollDown`，系统自己收/显 tab 栏（和分叉版 0.1.5-beta2 同一套机制），插件不再轮询、不再手动藏 tab 栏。
- 弹出 modal（比如 Now Playing）时胶囊会隐藏。
- 注意：不要把这个 dylib 注入分叉版 yinfu——它自己已经有 Safari 底栏了，会出现**两套重叠的底栏**。插件只给官方 Coda 用。

## 运行时自适应：版本门已去掉（v5：播放顺序反过来 + 地址验证）

**v2 没有 `CFBundleVersion` 版本门。** UI 部分只认 bundle ID（`wow.caicai.coda`），用公开 API 实现，注到任何一个 Coda 构建上都应正常工作。

播放控制的地址按这个顺序解析（`CodaResolvePlayerAddresses`，只解析一次并缓存）：

1. **首选：运行时查符号表。** 插件启动时解析主程序自身的 Mach-O 符号表（LC_SYMTAB；官方二进制没 strip，符号名都在），按符号名找到 PlayerService 的单例存储和 `togglePlayPause` / `previous` / `advanceToNext` 的真实地址（vmaddr + slide）。这样不管注到哪个版本，用的都是那个版本自己的正确地址，真正做到“直接适配”。
2. **兜底：build 15 的硬编码地址。** 只有在查符号失败、**并且**运行的版本确实是 build 15 时（`CFBundleVersion == "15"`）才能用。这个判断只是“这组硬编码地址能不能用”的条件，**不是把整个插件拦住的版本门**——版本门本身已经去掉了，UI 在任何版本上都照常工作。
3. **v5 新增：地址验证。** 上面两条路得到的地址，全部要过验证才算可信：三个方法地址必须落在主程序的 `__TEXT` 段（真正的机器码），单例存储地址必须落在 `__DATA` / `__DATA_CONST` 段（真正的全局变量）。任何一个不对，整组直接地址作废，直接播放功能关闭。`advanceToNext` 的形状匹配在查符号时就跳过非 `__TEXT` 的匹配、继续找下一个。

播放控制的执行顺序（**v5 反过来了**）：

1. **先走无障碍**——去点 mini player 上真实存在的上一首/播放/下一首按钮（`accessibilityActivate`，纯公开 API，不依赖任何地址）。按钮识别优先按标签（上一首/下一首/播放/暂停），位置映射只在恰好有 3 个按钮时才用。
2. **再走直接地址**——只在上面验证通过、且单例指针非空时才调（主线程）。
3. **两条路都不可用就什么都不做。绝不调一个未经验证的地址。**

v4 是“先直接调地址、失败再走无障碍”，地址一错就直接闪退，连兜底的机会都没有——这是 v4 左右滑动闪退的根因之一。

**以后 0.1.6、0.1.7 能不能直接用？** 按这个设计，只要新版没改 PlayerService 的方法名、没改底栏结构、没把符号表去掉，插件应该能直接用，不用重做。`advanceToNext` 是 file-private 方法，它的符号名里带一个随文件变化的哈希，v2 是按形状匹配的（PlayerService + 含 `advanceToNext` + 以 `userInitiated:` 签名结尾、排除闭包），哈希变了也能找到；v5 又加了 `__TEXT` 验证，形状匹配万一找错也不会调错地址。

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
- **safari**：隐藏原生 tab bar（`setTabBarHidden:animated:`，iOS 26 的 API，运行时通过 `objc_msgSend` 调用，这样 dylib 用旧版 SDK 也能编译），把 mini-player accessory **留在原位、用 alpha 0 藏起来**（**v7**——以前是 translate 移出屏幕，点胶囊的 hit-test 命中不了；alpha 0 让它看不见但 frame 和子视图原封不动，曲名按钮一直可以被点到；切出 Safari 档时 alpha 还原成 1。**v3 已删除毛玻璃遮罩兜底**——找不到 accessory 时什么都不盖，三个胶囊直接浮在内容上，和分叉版完全一致），再叠加三个 UIKit 液态玻璃元素（左圆形推荐按钮 / 中间播放窗胶囊 / 右圆形音乐库按钮，**v4：`UIGlassEffect` 运行时创建**，iOS 26 以下回退到系统材质）。左右按钮的图标直接读 App 自身 tab 栏的原图（**v4**）。手势见“v2 设计”一节；**v9 删掉了长按出插件设置**（胶囊长按和原生 tab 栏长按都删了），入口只剩设置页左上角“x插件”按钮和系统设置。播放控制**先走无障碍点 mini player 的真实按钮，再走已验证的直接地址（主线程），两条路都不成就什么都不做**（v5 顺序，见“运行时自适应”）。曲名/封面/播放状态从 `MPNowPlayingInfoCenter` 读。
- **original**：恢复原版底栏（除此之外什么都不做），`tabBarMinimizeBehavior` 设回 `.never`。
- **scrollCollapse**：**v7 改原生机制**——恢复原版底栏（插件覆盖层全拆、accessory 的 alpha 还原成 1）后设 `tabBarMinimizeBehavior = .onScrollDown`（运行时调 `setTabBarMinimizeBehavior:`，枚举 Automatic=0、Never=1、OnScrollDown=2、OnScrollUp=3），系统自己收/显 tab 栏，和分叉版 0.1.5-beta2 同一套机制。v4–v6 的轮询定时器、pan 手势目标、主滚动视图查找、24pt/8pt 累积量已全部删除。
- 点中间胶囊打开 Now Playing：**v9 胶囊上有专用点按手势**（`UITapGestureRecognizer`，要求 pan 先失败——之前靠 pan 的 Ended 分支推断点按，但 pan 在纯点按上根本不会开始，所以四版都没触发）。点按触发后依次尝试：**先恢复再触发（主路，v9 改成对窗口做真实 hitTest）** → 手动 frame 遍历命中曲名区的 UIControl → 点按手势（KVC，`@try/@catch`）→ 无障碍位置识别（最宽按钮）→ 无障碍提示/标签匹配。都不成就什么都不做。**v5 的随机兜底已删除，收集只走 accessory 子树、有界（2000 次）且有已访问集合。**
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
2. 切换底栏样式（二选一，v9）：打开 Coda 设置页点导航栏左上角的 **“x插件”** 按钮进二级菜单；或系统设置 → Coda → 底栏样式。默认 Safari 风格，改了实时生效，不用重装。注意：设置页里不会出现杂项里的一行选择器（dylib 改不了 SwiftUI 设置列表，见上节），入口是导航栏左上角的“x插件”按钮，点进去的二级菜单内容和分叉版一致。**v7 已删掉常驻小药丸和设置页底部浮动药丸，屏幕上不再有任何飘着的入口。v9 删掉了长按出插件设置（胶囊长按和原生 tab 栏长按都删了）。**
3. 测试：App 正常启动不闪退；**点中间播放窗胶囊打开 Now Playing，不闪退**；**左右滑切歌不闪退**；Safari 三个胶囊出现，**底部没有任何灰带**（胶囊直接浮在内容上）；**三个胶囊是液态玻璃（通透、有折射感），不是实色灰**；左右按钮图标和 Coda 原版 tab 栏一致；左右按钮切页；中间上划进探索带触感（松手才进、滑回去取消）；左右滑切歌带滑动过渡；播放暂停能用；打开 Coda 设置页，导航栏左上角出现“x插件”按钮，点了进二级菜单，菜单内容和分叉版一致（标题“底栏样式”+ 三段选择器 + 说明小字），**点 Safari 风格弹确认框（“Safari 风格底栏”/“向上滑动播放胶囊进入探索页”/确认开启/取消），取消保持原样式**；切到滚动收缩后，**向下滚底栏收起来（系统原生收起，mini player 留着），向上滚或回到顶部恢复，和分叉版 0.1.5-beta2 的样子和动效一致**，小播放胶囊里有歌手 · 专辑小字（在歌名正下方，不压 tab 栏）；**屏幕上没有任何飘着的“x插件”药丸**；三档都能切；弹出 Now Playing 时胶囊隐藏。beta3 上也要测：设置页左上角有没有“x插件”按钮。（v9：长按出插件设置已删，不用再测长按。）

## 已知风险（需要真机验证）

- mini-player accessory 视图的定位是启发式的（按位置/尺寸找）；v3 改成递归、坐标正确、transform 感知的查找，找不到时不再用毛玻璃遮罩（遮罩已删除），而是只靠藏 tab bar——要验证原迷你播放器是不是真的不在屏幕上了，且底部没有任何灰带。
- 运行时查符号表要求二进制没 strip（官方包目前没 strip）。如果以后官方包 strip 了符号表，直接播放会退到 build-15 兜底（仅 build 15）或无障碍兜底。
- build 15 的硬编码地址只在 `CFBundleVersion == "15"` 时用；其他版本一律不调，避免闪退。
- dylib 只在官方 App 用 UITabBarController 的地方激活（iOS 26 路径）。iOS 16–25 上官方 App 用的是旧版自定义底栏，dylib 在那里不生效。
- 滚动收缩档在 v7 改成原生机制（`tabBarMinimizeBehavior = .onScrollDown`，和分叉版 0.1.5-beta2 同一套），插件不再轮询、不再手动藏 tab 栏。iOS 26 以下没有这个 API，调用会被跳过，滚动收缩在那里不生效（和分叉版一样，iOS 26 以下分叉版走 legacy 底栏）。
- 点中间胶囊打开 Now Playing：胶囊上有专用 `UITapGestureRecognizer`（v9——之前靠 pan 的 Ended 分支推断点按，但 pan 在纯点按上根本不会开始，所以四版都没触发）。点按触发后依次尝试：先恢复再触发（主路，v9 改成对窗口做真实 hitTest）→ 手动 frame 遍历命中曲名区的 UIControl → 点按手势（KVC，`@try/@catch`）→ 无障碍位置识别（最宽按钮）→ 无障碍提示/标签匹配。四条都不成就什么都不做。`showNowPlaying` 的 setter 没有符号（被内联了），调不了。
- 液态玻璃（`UIGlassEffect`）是运行时查找的；iOS 26 以下自动回退到系统材质。真机上要确认 iOS 26 的胶囊确实是液态玻璃观感。
- 设置页导航栏按钮依赖 SwiftUI 不抹掉手动加的按钮项；1 秒轮询 + 每页出现时的检查（`viewDidAppear` 交换）会补回来。设置页检测在 v7 放宽到标题含“设置”、内容含设置行（杂项/关于/账号/通用/退出登录/清除缓存/隐私/版本号/检查更新）、带返回按钮的列表页，并搜全部窗口。beta3 的设置页结构没直接验证过（手里没有 beta3 的包），如果入口还是出不来，需要 beta3 设置页的截图再针对性调。**v7 已删掉常驻小药丸和设置页底部浮动药丸，屏幕上不再有任何飘着的入口。**

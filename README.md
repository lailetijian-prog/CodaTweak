# CodaTweak — 把 Safari 风格底栏做成可注入的 dylib，给官方 Coda 用

目标：官方 Coda **0.1.6-beta1（build 15）**，bundle `wow.caicai.coda`，最低 iOS 16.0。不越狱：dylib 在打包时注入 IPA，安装时整个包重新签名（AltStore/SideStore）。

## 状态（2026-12-09，v4 已重写，待 CI 编译）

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
- [ ] CI 编译 v5 dylib（macos-15）。
- [ ] 真机验证（清单见“安装（给用户）”一节）。
- [ ] 注入由用户自己做（不代劳）。

## v4 的 5 项修复（2026-12-09，用户试 v3 后反馈）

### 1. 设置里还是没有插件入口（v3 的检测根本没命中）

**原因**：v3 找设置页只跟 presented / nav / tab 三条线，不往 child 里找。但设置页是 sheet，根是 UIHostingController，里面包着 NavigationStack，真正的设置页是 NavigationStack 内部的 UIHostingController——它是 sheet 根的**子控制器**，v3 的查找永远到不了它，按钮也就从没加上。另外 v3 要求导航标题**严格等于**“设置”，sheet 根的标题本来就是空的，也命中不了。

**v4 修法**：递归查找设置页（presented + 子控制器都往下找，最多 10 层），判定放宽——标题**含有**“设置”就认（导航标题、控制器标题、导航栏顶部标题，任一命中即可）。导航栏按钮照常加在左侧（右侧已有“完成”按钮）。

**兜底**：光加到导航项里还不够——SwiftUI 可能把手动加的按钮抹掉，肉眼看不见。所以 v4 每秒检查一次按钮是不是**真的渲染在导航栏里**（搜导航栏的子视图里有没有“x插件”这几个字）。如果加了 2 秒还没渲染出来，就在设置页底部显示一个浮动的 **“x插件”** 药丸按钮（点它一样打开二级菜单），保证用户在设置页里一定能看到入口，绝不静默失败。设置页一关，浮动按钮跟着消失。v5 把按钮改名“x插件”，点它打开二级菜单（不再是选择框）。

**注意**：入口是设置页导航栏上的按钮（或底部的浮动药丸），不是“杂项”里的一行。dylib 改不了 App 自己的 SwiftUI 设置列表，见下节。

### 2. 长按换样式后调不回来了（原来是单程票）

**原因**：切到“原始版本”后，插件的三个胶囊被拆掉了，没东西可长按；设置入口又没出现（问题 1）；系统设置里又没加 Settings.bundle——三条路全断，换不回去了。

**v4 修法**：设置入口修好后就是换回来的主路（它在任何样式下都工作）。再加一道保险：**长按原生 tab 栏也能调出样式选择**（0.6 秒，轻点 tab 不受影响）。原始版本 / 滚动收缩下 tab 栏本来就是可见的，所以任何时候都有路换回来。

**换回来的路（v5，四条）**：
1. 设置页 → 导航栏左上角“x插件”按钮（或设置页底部的浮动“x插件”药丸）→ 二级菜单。
2. 长按原生 tab 栏（原始版本 / 滚动收缩下）。
3. 长按中间播放窗胶囊（Safari 风格下）。
4. 系统设置 → Coda → 底栏样式（要注入时把 Settings.bundle 一起放进 IPA）。

### 3. 滚动收缩模式没有效果（v4 已实现）

v3 之前是“滚动收缩按原始档处理（不实现）”，现在实现了：插件每 0.1 秒看一次当前页主滚动视图的 `contentOffset`，**向下持续滚过约 24pt 藏原生 tab 栏，向上滚约 8pt 或回到顶部恢复**——和分叉版的阈值一致。只藏 tab 栏，mini player 一直留着（分叉版也是这样）。只在滚动收缩档生效，Safari 档和原始档不受影响。

实现细节：用轮询不用 KVO——dylib 没法安全地持有 App 滚动视图的 KVO（视图释放了会闪退），而藏/显是离散的状态变化，0.1 秒轮询足够。找主滚动视图时取当前页最大、最可见、可竖向滚动的那个（SwiftUI 列表底层就是 UICollectionView）。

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

**结论：插件在滚动收缩档下不动官方的 mini player，所以小字是官方 App 自己渲染的原样，插件不会把它弄丢。**

推演：切到滚动收缩档时，`applyCurrentStyle` 调 `restoreStockBar`，把 accessory 的 transform 还原回原位（`CGAffineTransformIdentity`）、把插件自己的三个胶囊拆掉、停掉 Now Playing 定时器——官方的 mini player accessory 被**原样恢复**，插件从没改过它的内容。插件改不了官方 SwiftUI accessory 里显示什么（那是编译进主程序的 SwiftUI 视图），所以滚动收缩档的小字就是官方 App 本来渲染的那个；自检能保证的是插件恢复 accessory 时不把它压住、不把它藏起来。

插件自己的胶囊（Safari 档）的小字一直有：歌名 + “歌手 · 专辑”（从 `MPNowPlayingInfoCenter` 读歌手和专辑名，两者都有就“歌手 · 专辑”，只有一个就只显示那个，两个都没有显示“Coda”），过长时横向滚动（跑马灯）。

### v5 自检：右侧按钮错位（对照分叉版 build 26/27 的教训）

**结论：插件的 UIKit 布局里，下一首按钮不可能被推出胶囊边缘。**

分叉版 build 26/27 的教训是：按钮布局优先级 + 文字区实时量宽，不要用一个会被清零的旧宽度。插件的 UIKit 胶囊天然满足这两点：

- 播放/暂停按钮是 **36pt 固定尺寸**（宽高约束各 36pt）+ **横向内容抗压缩优先级 Required**，文字区是左右两端分别钉在封面和按钮上的弹性区（`texts.leading = 封面.trailing + 8`，`texts.trailing = 按钮.leading − 8`），先给按钮留位、剩下的才是文字区。
- 文字区容器是普通 `UIView`，跑马灯是普通 `UIView` 子类，**都没有 intrinsicContentSize**，没有任何内容尺寸能把按钮往外挤；跑马灯的宽度每次都在 `layoutSubviews` 里从**当前布局的 bounds**实时读，没有跨布局的旧宽度状态，也就不存在“清零”这回事（分叉版 build 27 的回归根源在插件里不存在）。
- 胶囊宽度是屏幕宽减边距，三个元素（封面固定 + 文字区弹性 + 按钮固定 36pt）永远有解。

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

## 切换底栏样式的四种方法（v5）

**换回来的路一共有四条，任何时候都有路换回来，不会再卡住。四个入口都打开同一个“x插件”二级菜单。**

### 1. 应用内切换：长按中间播放窗胶囊（Safari 风格下）

**长按中间播放窗胶囊**，打开“x插件”二级菜单（sheet 呈现），里面是和分叉版一致的三段选择器（原始版本 / 滚动收缩 / Safari 风格）+ 说明小字。点 Safari 风格时弹确认框（“Safari 风格底栏” / “向上滑动播放胶囊进入探索页” / 确认开启 / 取消）。长按后松手不会误触发打开 Now Playing。

### 2. 应用内切换：长按原生 tab 栏（原始版本 / 滚动收缩下，v4 新增）

**长按底部的原生 tab 栏**（按住 0.6 秒），同样打开“x插件”二级菜单。原始版本 / 滚动收缩下插件的胶囊被拆掉了，长按胶囊没东西可按——tab 栏就是那时的换回路。轻点 tab 切换页面不受影响。

### 3. 设置页入口：Coda 设置页导航栏上的“x插件”按钮（v3 新增，v4 修好检测，v5 改名 + 改成二级菜单）

打开 Coda 自己的**设置页**（音乐库 → 右上角齿轮），导航栏左上角会出现一个 **“x插件”** 按钮。点它推到二级菜单（导航栈里，有返回按钮），内容和分叉版设置 > 杂项 > 底栏样式一致：标题“底栏样式”，分段选择器“原始版本 / 滚动收缩 / Safari 风格”，下面一行小字说明“Safari 风格：竖屏底栏收成小胶囊，左推荐、右音乐库，中间上划进探索”。点 Safari 风格时弹确认框，取消保持原样式。打开设置页后按钮最多 1 秒出现（插件每秒检查一次设置页是否在前台）。

**如果导航栏按钮还是看不到**：v4 加了兜底——按钮加了 2 秒还没在导航栏里渲染出来，设置页底部会出现一个浮动的 **“x插件”** 药丸按钮，点它一样进二级菜单。设置页一关它就消失。两种入口至少有一种一定能看到。

**注意：这个入口是设置页导航栏上的按钮（或底部的浮动药丸），不是“杂项”里的一行。** 分叉版 yinfu 的设置 > 杂项里有个“底栏样式”三段选择器，那是改源码编译进 App 的。**dylib 改不了 App 自己的 SwiftUI 设置页**——SwiftUI 的设置列表是编译进主程序的，运行时注入只能叠加 UIKit 覆盖层、调公开 API，没法往它的列表里塞一个原生行。所以注入版在设置页里没有、也不可能有杂项里的那一行；导航栏上的“x插件”按钮（加底部浮动药丸兜底）是最接近“在 Coda 设置里”的做法，点进去的二级菜单内容和分叉版一致。

### 4. 系统设置切换：系统设置 → Coda → 底栏样式（一直都有）

`Settings.bundle`（`Settings.bundle/Root.plist`）在 iOS 系统设置 → Coda → 底栏样式里切换三档，改了实时生效，不用重装。

**注意：注入时要把 `Settings.bundle` 一起放进 IPA**（`Payload/CodaIOS.app/Settings.bundle/`）。只注入 dylib、不放 Settings.bundle 的话，系统设置里不会出现“底栏样式”这一项。注入脚本 `inject/inject.py` 的干跑流程里已经包含这一步；自己手动注入时别漏了。

## v2 设计（复制分叉版 beta2 build 23 的 Safari 底栏）

以分叉版（yinfu）0.1.6-beta2 build 23 的 Safari 风格底栏为准：

- **三个独立的玻璃元素**，左右边距 27pt，元素之间空隙 13pt，底边离屏幕底边 28pt（Face ID 机型上约等于安全区底边 −6pt）。
- **左**：圆形按钮（直径 49pt，图标 20pt，只有图标没有文字），点按切到推荐；选中态用主题强调色。
- **中**：播放窗胶囊（高 49pt）：封面 + 歌名（主行）+ 歌手 · 专辑小字（副行）+ 播放/暂停按钮。歌名和小字太长时横向滚动显示（跑马灯，约 30pt/s，两端各停 1 秒）。
- **右**：圆形按钮（直径 49pt，图标 20pt，只有图标没有文字），点按切到音乐库；选中态用主题强调色。
- **手势（都在中间播放窗上）**：上划——越过阈值（28pt）立刻震一下（.medium，整个拖拽只震一次），松手时手指还在阈值之上才进探索页，没松开滑回去就取消；拖拽时胶囊跟着手指微微上移（0.35 倍，上限 20pt）、取消时弹簧弹回。左右滑——左滑下一首、右滑上一首，切歌时内容按滑动方向滑入滑出（Apple Music 式滑动过渡，0.3 秒）；轻点中间——打开 Now Playing（尽力而为，见下）。左右滑切歌时不会误触发打开 Now Playing。
- **三档设置**（原始版本 / 滚动收缩 / Safari 风格，默认 Safari），通过 Settings.bundle（系统设置 → Coda → 底栏样式）切换；Safari 档隐藏原生 tab bar + mini player accessory、显示三个胶囊；原始档什么都不做；滚动收缩档 **v4 已实现**：向下滚约 24pt 藏原生 tab 栏，向上滚约 8pt 或回到顶部恢复，只藏 tab 栏、mini player 一直留着（和分叉版一致）。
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
- **safari**：隐藏原生 tab bar（`setTabBarHidden:animated:`，iOS 26 的 API，运行时通过 `objc_msgSend` 调用，这样 dylib 用旧版 SDK 也能编译），把 mini-player accessory 用 transform 移出屏幕（**v3 已删除毛玻璃遮罩兜底**——找不到 accessory 时什么都不盖，三个胶囊直接浮在内容上，和分叉版完全一致），再叠加三个 UIKit 液态玻璃元素（左圆形推荐按钮 / 中间播放窗胶囊 / 右圆形音乐库按钮，**v4：`UIGlassEffect` 运行时创建**，iOS 26 以下回退到系统材质）。左右按钮的图标直接读 App 自身 tab 栏的原图（**v4**）。手势见“v2 设计”一节，另加**长按中间胶囊 / 长按原生 tab 栏打开“x插件”二级菜单**（v3 长按、v4 补 tab 栏、v5 改成二级菜单）。播放控制**先走无障碍点 mini player 的真实按钮，再走已验证的直接地址（主线程），两条路都不成就什么都不做**（v5 顺序，见“运行时自适应”）。曲名/封面/播放状态从 `MPNowPlayingInfoCenter` 读。
- **original**：恢复原版底栏（除此之外什么都不做）。
- **scrollCollapse**：**v4 已实现**——恢复原版底栏后，每 0.1 秒轮询当前页主滚动视图的 `contentOffset`，向下持续滚过约 24pt 藏 tab 栏，向上滚约 8pt 或回到顶部恢复；只藏 tab 栏，mini player 一直留着。切回其他档时轮询停掉。
- 点中间胶囊打开 Now Playing：尽力而为——只认正面识别的原 mini player 曲名元素（提示含“打开正在播放”/“正在播放”，或标签含当前歌名），用 `accessibilityActivate` 触发；认不出就不做任何事（没有 ObjC 可见的 `showNowPlaying` 接口）。**v5：随机兜底已删除，收集只走 accessory 子树、有界（2000 次）且有已访问集合。**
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
2. 切换底栏样式（四选一）：**长按中间播放窗胶囊**打开“x插件”二级菜单（Safari 风格下）；**长按原生 tab 栏**打开二级菜单（原始版本 / 滚动收缩下）；打开 Coda 设置页点导航栏左上角的 **“x插件”** 按钮（或设置页底部的浮动“x插件”药丸）进二级菜单；或系统设置 → Coda → 底栏样式。默认 Safari 风格，改了实时生效，不用重装。注意：设置页里不会出现杂项里的一行选择器（dylib 改不了 SwiftUI 设置列表，见上节），入口是导航栏上的“x插件”按钮（加底部浮动药丸兜底），点进去的二级菜单内容和分叉版一致。
3. 测试：App 正常启动不闪退；**点中间播放窗胶囊不闪退（打开 Now Playing 或什么都不做）**；**左右滑切歌不闪退**；Safari 三个胶囊出现，**底部没有任何灰带**（胶囊直接浮在内容上）；**三个胶囊是液态玻璃（通透、有折射感），不是实色灰**；左右按钮图标和 Coda 原版 tab 栏一致；左右按钮切页；中间上划进探索带触感（松手才进、滑回去取消）；左右滑切歌带滑动过渡；播放暂停能用；长按中间胶囊打开“x插件”二级菜单；切到原始版本后，**长按原生 tab 栏能换回来**；打开 Coda 设置页，导航栏左上角出现“x插件”按钮（或底部出现浮动药丸），点了进二级菜单，菜单内容和分叉版一致（标题“底栏样式”+ 三段选择器 + 说明小字），**点 Safari 风格弹确认框（“Safari 风格底栏”/“向上滑动播放胶囊进入探索页”/确认开启/取消），取消保持原样式**；切到滚动收缩后，**向下滚底栏藏起来，向上滚或回到顶部恢复**，小播放胶囊里有歌手 · 专辑小字；**收缩展开多次后下一首按钮位置正常**；三档都能切；弹出 Now Playing 时胶囊隐藏。

## 已知风险（需要真机验证）

- mini-player accessory 视图的定位是启发式的（按位置/尺寸找）；v3 改成递归、坐标正确、transform 感知的查找，找不到时不再用毛玻璃遮罩（遮罩已删除），而是只靠藏 tab bar——要验证原迷你播放器是不是真的不在屏幕上了，且底部没有任何灰带。
- 运行时查符号表要求二进制没 strip（官方包目前没 strip）。如果以后官方包 strip 了符号表，直接播放会退到 build-15 兜底（仅 build 15）或无障碍兜底。
- build 15 的硬编码地址只在 `CFBundleVersion == "15"` 时用；其他版本一律不调，避免闪退。
- dylib 只在官方 App 用 UITabBarController 的地方激活（iOS 26 路径）。iOS 16–25 上官方 App 用的是旧版自定义底栏，dylib 在那里不生效。
- 滚动收缩档在 v4 已实现（0.1 秒轮询主滚动视图的 contentOffset）。找主滚动视图是启发式的（取当前页最大、最可见、可竖向滚动的那个）；如果页面结构特殊导致找错，藏/显可能不准。
- 点中间胶囊打开 Now Playing 是尽力而为，找不到原 mini player 的曲名元素时就不做任何事。
- 液态玻璃（`UIGlassEffect`）是运行时查找的；iOS 26 以下自动回退到系统材质。真机上要确认 iOS 26 的胶囊确实是液态玻璃观感。
- 设置页导航栏按钮依赖 SwiftUI 不抹掉手动加的按钮项；v4 加了“渲染检查 + 底部浮动药丸”兜底，两种入口至少有一种一定能看到。

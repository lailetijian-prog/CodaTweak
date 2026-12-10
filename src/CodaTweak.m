//
//  CodaTweak.m
//  Safari-style bottom bar dylib for official Coda — v4.
//
//  Pure Objective-C + C. No Swift. No hook of SwiftUI structs.
//  Design copied from the fork (yinfu) 0.1.6-beta2 (build 23) Safari bar:
//  three separate floating glass elements — a round 推荐 button on the
//  left, the mini-player capsule in the middle, a round 音乐库 button on
//  the right — 13pt gaps, 27pt side margins, bottom edge 28pt above the
//  physical screen bottom (safe-area bottom − 6pt on Face ID iPhones).
//  Title + artist/album subtitle scroll (marquee) when too long.
//  Swipe up on the capsule: haptic at the commit threshold, enter 探索
//  on release, cancel if the finger slides back. Swipe left/right:
//  next/previous track with an Apple Music-style slide transition.
//  Tap the capsule: open Now Playing (best-effort, see below).
//  Long-press the capsule: switch the bar style (original /
//  scrollCollapse / Safari) in an action sheet — the in-app switcher,
//  because a dylib cannot add a control to the app's own SwiftUI
//  Settings page. The same picker is also reachable from a "底栏样式"
//  button added to the Settings page's navigation bar (v3, see
//  refreshSettingsEntryButton): it is a nav-bar button, not a row in
//  the settings list, because a dylib cannot insert a native row into
//  a SwiftUI List. v4 adds a floating "底栏样式" pill at the bottom of
//  the Settings page as a guaranteed fallback, and a long-press on the
//  native tab bar as a second way back (see "STYLE SWITCHING" below).
//
//  v4 fixes (2026-12-09, user report on v3):
//   1. Settings entry never appeared: v3's Settings detection only
//      followed presented/nav/tab view controllers, so it never reached
//      the Settings page — the Settings sheet's root is a
//      UIHostingController wrapping a NavigationStack, and the real
//      Settings view lives in an INNER UIHostingController inside that
//      NavigationStack's own UINavigationController (a CHILD of the
//      sheet root). v4 searches recursively (presented + children) and
//      accepts several signals (title contains "设置"). If the nav-bar
//      button still cannot be added or rendered, a floating "底栏样式"
//      pill is shown at the bottom of the Settings page instead.
//   2. Long-press style switch was a one-way trip: switching to
//      "original" removed the capsules (nothing left to long-press),
//      the Settings entry was missing (fix 1), and Settings.bundle was
//      never added. v4 fixes the Settings entry (the main way back)
//      and adds a long-press on the NATIVE tab bar as a backup — the
//      tab bar is always visible in original/scrollCollapse, so the
//      user can always long-press it to switch back.
//   3. scrollCollapse now implemented (v4): a 0.1s poll watches the
//      main content scroller's contentOffset; ~24pt of sustained
//      downward scrolling hides the native tab bar, ~8pt of upward
//      scrolling or returning to the top shows it again — mirroring
//      the fork's BottomChromeScrollObserver thresholds. Only the tab
//      bar collapses; the mini-player accessory stays visible.
//   4. Liquid glass (v4): the capsules used UIBlurEffect
//      SystemMaterial, which renders as flat grey on iOS 26, not
//      liquid glass. v4 uses UIGlassEffect (iOS 26, looked up at
//      runtime — this dylib is built against an older SDK with no
//      UIGlassEffect symbol), falling back to the system material on
//      older iOS. Same as the fork's .glassEffect(.regular).
//   5. Side icons (v4): the plugin guessed SF Symbols ("house" and a
//      "coda.library.stack" that is not a real SF Symbol, so it fell
//      back to "square.stack"). The 音乐库 glyph is a custom-drawn
//      icon in Coda, so guessing can never match it. v4 reads the
//      real images from the running app's own UITabBar items
//      (tabBar.items[0].image = 推荐, items[2].image = 音乐库) and
//      uses those, so the icons are Coda's originals by construction.
//
//  v5 fixes (2026-12-09, user report: tap capsule / swipe crashes):
//   1. CRASH — tap capsule / swipe left-right crashed. Three causes,
//      all fixed: (a) the accessibility collectors walked the WHOLE
//      tabBarController.view when the accessory was not located, and
//      recursed into BOTH accessibilityElements and subviews with no
//      visited-set and no cap — exponential blow-up on a SwiftUI
//      hierarchy (stack overflow). Now every collection is restricted
//      to the accessory subtree, has a visited set and a 2000-visit
//      budget. (b) openNowPlaying fell back to candidates.firstObject
//      — a RANDOM button anywhere in the app. Now it only activates a
//      positively identified track element (hint "打开正在播放" or
//      label == track title); otherwise it does nothing. (c) the
//      advanceToNext shape match never verified the address was real
//      code. Now every resolved PlayerService address is validated:
//      the three method addresses must lie in the main image's __TEXT
//      segment, the storage address in __DATA/__DATA_CONST; anything
//      else is rejected and direct playback is disabled.
//   2. Playback priority flipped (v5): accessibility FIRST (activate
//      the real accessory buttons — pure public API, cannot crash on
//      a wrong address); direct-address calls only when the addresses
//      passed __TEXT validation; if neither works, do nothing.
//   3. Settings entry is now "x插件" (v5): a nav-bar button on the
//      LEFT of Coda's Settings page that opens a second-level menu —
//      a real UIKit settings page (grouped table) mirroring the
//      fork's Settings > 杂项 > 底栏样式: title "底栏样式", segmented
//      picker 原始版本 / 滚动收缩 / Safari 风格, caption "Safari
//      风格：竖屏底栏收成小胶囊，左推荐、右音乐库，中间上划进探索".
//      Tapping Safari shows the fork's confirmation dialog
//      ("Safari 风格底栏" / "向上滑动播放胶囊进入探索页" / 确认开启 /
//      取消; cancel keeps the previous style). Long-press (capsule
//      and tab bar) and Settings.bundle still open the same page /
//      switch styles as backup entries.
//   4. Self-checks (v5, against the fork's build 24/26/27 fixes):
//      scroll-collapse shows the official app's own native mini
//      player (restored untouched, subtitle as the app renders it);
//      the plugin's own capsule (Safari) shows title + artist/album
//      subtitle from MPNowPlayingInfoCenter with marquee. The right
//      (play/pause) button cannot be pushed out: it is 36pt fixed
//      with required hugging priority, the text area is flexible and
//      the marquee width is read from the current layout (no stale
//      @State to be zeroed) — the fork's build 26/27 lesson, already
//      satisfied by the UIKit Auto Layout here.
//   5. Universal build (v5, unchanged design): NO version gate (only
//      the bundle ID), playback addresses resolved at runtime from
//      the running binary's own symbol table, accessibility fallback
//      when they cannot be resolved, build-15 hard-coded addresses
//      only when the build really is 15. Should work directly on
//      Coda 0.1.6 / 0.1.7 as long as PlayerService symbol names, the
//      tab-bar structure and the symbol table are unchanged.
//
//  v6 fixes (2026-12-09, user report on v5 — three issues; the colour
//  request was withdrawn by the user, so the side-button selected
//  colour is UNCHANGED in v6):
//   1. Tap capsule does not open Now Playing. v5 only had the
//      accessibility hint/label match, and the official app's
//      hint/label did not match it, so the tap did nothing. v6 tries
//      four verified routes in order: (a) hit-test the accessory's
//      track-summary area and press the UIControl the app put there
//      (SwiftUI Button renders as a UIButton — the app's own
//      trackSummaryTapped path); (b) fire a UITapGestureRecognizer
//      on the accessory via its target-action under @try/@catch;
//      (c) accessibility-activate the widest button in the accessory
//      (the track summary, far wider than the ~36pt transport
//      buttons); (d) the v5 hint/label match. The showNowPlaying
//      setter cannot be called directly — the binary has no setter
//      symbol for it (it was inlined; only the getter exists).
//   2. scrollCollapse still dead. Root cause: the 0.1s timer was
//      scheduled in the DEFAULT run loop mode, so it never fired
//      while the user was dragging (the run loop is in tracking
//      mode then) — the 24pt downward accumulation only ever
//      happened during deceleration, and a slow drag never hid the
//      tab bar. v6 adds the timer to NSRunLoopCommonModes and adds
//      a target on the observed scroll view's panGestureRecognizer,
//      so drags are answered live (the same signal KVO would give,
//      without KVO's risk: an app-owned view deallocated while
//      observed crashes, while a gesture-recognizer target is
//      released with the recognizer and can never dangle).
//   3. beta3: no plugin entry. v5's Settings detection only matched
//      a title containing "设置"; beta3's Settings page is not
//      found by title. v6 widens detection to also accept the
//      page's own rows ("杂项" / "关于", bounded search), AND adds
//      a settings-independent fallback: a small persistent "x插件"
//      pill, always visible in the foreground, draggable, tap to
//      open the plugin settings, long-press to hide until the next
//      app launch — so the settings are reachable even if the
//      Settings page changes shape again.
//
//  v7 fixes (2026-12-09, user report on v6 — screenshots):
//   1. scrollCollapse is STILL wrong. The screenshots show the
//      plugin's own Safari row stuck at the bottom (with the
//      fallback house icon and a blue note) and a capsule
//      stretched full-width over the content — the polling +
//      manual hide/show simulation fights the native tab bar and
//      accessory and produces a bar that is neither the fork's
//      nor the stock one. v7 DELETES the whole simulation (0.1s
//      timer, pan-gesture target, scroll-view search, 24pt/8pt
//      accumulators) and uses the iOS 26 native mechanism instead:
//      in scrollCollapse the plugin restores the native tab bar
//      and accessory completely (its own overlays are gone) and
//      sets UITabBarController.tabBarMinimizeBehavior =
//      .onScrollDown (runtime selector, enum Automatic=0,
//      Never=1, OnScrollDown=2, OnScrollUp=3). That is the SAME
//      mechanism as the fork's
//      .tabBarMinimizeBehavior(.onScrollDown), so the style and
//      the animation are the system's own — identical to yinfu
//      0.1.5-beta2 by construction. Other styles set .never
//      (exactly like the fork).
//   2. Safari tap still does not open Now Playing. v6's hit-test
//      ran against an accessory that had been translated 2000pt
//      off-screen — UIKit's hitTest never lands on a view that is
//      not on screen. v7 keeps the accessory IN PLACE in Safari
//      mode and hides it with alpha 0 (invisible, but frame and
//      subviews untouched, so the track-name button is still on
//      screen). The tap is hit-tested in accessory coordinates
//      with the plugin's OWN frame walk (manualHitTestInView:),
//      because UIKit's hitTest returns nil for alpha < 0.01.
//      restoreStockBar resets alpha to 1 when leaving Safari.
//   3. The persistent "x插件" pill is GONE (v7): the user does
//      not want any floating entry — it sat on top of album
//      covers. The floating Settings-page pill is gone too. The
//      ONLY in-app entry is the "x插件" button on the LEFT of
//      Coda's Settings page nav bar. Long-press (capsule / native
//      tab bar) and system Settings remain as the two backup
//      entries (neither floats on content).
//   4. beta3 STILL has no entry. v7 makes Settings detection
//      check on EVERY page appearance (viewDidAppear swizzle,
//      plus the 1s poll as backup), searches ALL windows (not
//      just the key window), and widens the signals: title
//      contains "设置"; content contains a settings-only row
//      ("杂项" / "关于" / "账号" / "通用" / "退出登录" /
//      "清除缓存" / "隐私" / "版本号" / "检查更新", labels +
//      button titles + accessibility labels, budget 1000); or a
//      pushed list page (back button + UITableView/UICollectionView)
//      whose content is settings items. The back-button + list
//      requirement is what keeps the button off 推荐/探索/音乐库
//      (root tabs, no back button). beta3's exact Settings shape
//      is still unknown (no beta3 binary here), so these are
//      best-effort robustness measures, not a verified match.
//
//  v8 fixes (2026-12-09, user report on v7 — two issues):
//   1. scrollCollapse works only ONCE. Root cause: the plugin
//      sets tabBarMinimizeBehavior = .onScrollDown exactly once
//      (when the style is applied), and the app's own SwiftUI
//      re-render later resets it (the stock TabView's own
//      minimize behaviour), so after the first collapse it
//      never collapses again. v8 MAINTAINS the setting: a 1s
//      heartbeat (the Settings-entry poll) and every page
//      appearance re-check it and re-apply .onScrollDown while
//      the style is scrollCollapse (read-then-set: the runtime
//      getter is consulted first, so an already-correct value
//      is not re-set). Other styles keep .never.
//      Also new in v8: the scrollCollapse mini player gets the
//      "歌手 · 专辑" subtitle the fork has (build 24). The
//      official app's own accessory does not render a subtitle,
//      and the plugin cannot change what the SwiftUI accessory
//      shows — so the plugin overlays its own small marquee
//      label (11pt, secondary colour, "歌手 · 专辑" from
//      MPNowPlayingInfoCenter, marquee when too long) directly
//      under the accessory's title, anchored to the real title
//      label when it can be found. It is a subview of the
//      accessory (so it moves with it when the tab bar
//      minimizes), userInteractionEnabled = NO (never blocks a
//      tap), refreshed by the same 1s heartbeat, removed when
//      leaving scrollCollapse.
//   2. Safari tap STILL does not open Now Playing (third
//      attempt). v7's manual frame walk runs against an
//      accessory that ensureAccessoryView may never have
//      located at all — and even when located, the track area
//      may be Text + onTapGesture with no UIControl to press.
//      v8 adds a route that does not depend on the accessory
//      having been found earlier: REVEAL AND TRIGGER. On tap,
//      the plugin briefly restores the native UI in place —
//      unhides the tab bar, sets the accessory alpha back to 1,
//      hides its own capsule — forces layout, then locates the
//      accessory FRESH and hit-tests it with UIKit's real
//      hitTest (which works now that alpha is 1 and the capsule
//      is out of the way), presses the UIControl / fires the
//      tap gesture / activates the widest button, and restores
//      everything synchronously in the same run-loop turn (no
//      redraw in between, so the tab bar never visibly
//      flashes). The v7 routes remain as fallbacks. The
//      accessory locator is widened too (two passes: first
//      skipping hidden views, then including them; height
//      30–80pt), because the accessory — or an ancestor — can
//      be hidden while the tab bar is hidden.
//
//  v9 fixes (2026-12-09, user report on v8 — two issues, screenshot):
//   1. scrollCollapse subtitle in the WRONG place. The "歌手 ·
//      专辑" label ended up at the very bottom, over the tab
//      bar's 探索 item, instead of directly under the song title
//      in the mini player. Root cause: locateAccessoryInView
//      walks the whole tab-bar-controller view and returns the
//      FIRST geometry match — and it recursed INTO the UITabBar's
//      subtree, whose background view matches the accessory's
//      geometry (bottom-anchored, ~50pt tall, full width) and was
//      returned instead of the real accessory; titleLabelInView's
//      fallback then picked a tab-bar item label as the "title",
//      and the subtitle was anchored under it. v9: (a) the finder
//      never descends into a UITabBar subtree; (b) a geometry
//      match must also contain cover art or a text label in its
//      subtree (the mini player always has both, a tab-bar
//      background has neither); (c) the title label used as the
//      anchor must lie inside the accessory's bounds (and the
//      fallback only accepts labels with font >= 13pt, so a
//      ~10pt tab-bar item label can never be the anchor); (d) the
//      computed subtitle frame must lie fully inside the
//      accessory's bounds, otherwise the label is not shown at
//      all — a missing subtitle is better than one in the wrong
//      place. Content note: the screenshot's "ok · it's ok!
//      (Explicit)" is the tail of "corook · it's ok!
//      (Explicit)" — the label was added to the tab-bar
//      background, which sits BEHIND the tab-bar items, so its
//      left part ("cor") was covered by them.
//   2. Safari tap STILL does not open Now Playing (fourth
//      attempt) — SELF-CHECK, traced from the finger down:
//      (a) the touch DOES reach the capsule (passthrough host,
//      marquee label hit-tests to the capsule); (b) the capsule
//      has a UIPanGestureRecognizer and a UILongPressGesture-
//      Recognizer, but NO tap recognizer — the "tap" was inferred
//      in handleCapsulePan: at StateEnded ("moved < 10pt"); (c) a
//      UIPanGestureRecognizer NEVER BEGINS on a tap that barely
//      moves (it needs ~10pt of movement first), so for a real
//      tap the pan transitions to Failed, the switch hits
//      `default: break;`, and openNowPlaying is NEVER CALLED.
//      v5–v8 all "fixed" openNowPlaying — the code that runs
//      AFTER a tap is detected — while the tap itself was never
//      detected. That is why four versions failed. v9 adds a
//      dedicated UITapGestureRecognizer on the capsule (requires
//      the pan to fail, so drags still go to the pan and taps
//      fire on lift) and deletes the pan's tap inference. (d)
//      openNowPlaying itself is also strengthened: the reveal
//      route now hit-tests the WINDOW at the accessory's
//      track-summary point (converted to window coordinates)
//      with UIKit's real hitTest, instead of hit-testing the
//      accessory's own subtree — the real front-to-back order,
//      and it no longer depends on the accessory subtree walk.
//      (e) LONG-PRESS IS DELETED ENTIRELY at the user's request:
//      the capsule long-press and the native tab-bar long-press
//      are both gone (recognizers, handlers, installers, and the
//      suppressCapsuleTap flag). Entry points are now only the
//      Settings page "x插件" button and system Settings. The
//      long-press also shared the capsule's touch stream with
//      the pan, so removing it leaves the tap/pan pair clean.
//
//  v10 fixes (2026-12-09, user report on v9 — three issues, screenshots):
//   1. scrollCollapse still abnormal: the plugin's own Safari row
//      (round 推荐 button, middle capsule) was still on screen
//      overlapping the native tab bar, and the subtitle text was
//      wrong. Two causes, both fixed: (a) a bar row that survived
//      a style switch or a rotation was never torn down —
//      restoreStockBar removed it on the switch, but nothing
//      re-checked afterwards, so a leaked row stayed on screen
//      forever. v10 adds a heartbeat/viewDidAppear guard
//      (removeLeakedPluginBarIfNeeded) that tears down ANY bar
//      row whenever the style is not Safari, plus a Safari guard
//      (maintainSafariBar) that re-hides a tab bar the app's own
//      SwiftUI re-render un-hid behind the plugin's back (the
//      other half of the same overlap). (b) the v8 subtitle
//      overlay is DELETED ENTIRELY at the user's request
//      (2026-12-09 17:23: "小字不要了，老是错位") —
//      refreshScrollCollapseSubtitle, removeScrollCollapseSubtitle,
//      titleLabelInView and coverRightEdgeInView are all gone.
//      In scrollCollapse the screen is now 100% the native app:
//      the plugin overlays NOTHING on the accessory.
//   2. PORTRAIT ONLY (v10 — the fork's rule from day one:
//      "竖屏时这样改，横屏不变", which the plugin never enforced).
//      applyCurrentStyle now gates on interface orientation
//      (isPortraitInterface, host window aspect ratio):
//      landscape restores the native bar completely (tab bar
//      shown, accessory alpha 1, bar row removed, minimize
//      Never) and the plugin does nothing else there.
//      Rotation is handled by an orientation notification plus
//      a 1s heartbeat check (handleOrientationIfChanged): the
//      direction change resets first, then re-applies for the
//      new orientation — landscape leaves nothing behind to
//      overlap when the phone comes back to portrait, and
//      portrait re-builds the row fresh. maintainScrollCollapse
//      and maintainSafariBar are also portrait-gated.
//   3. Safari bar slow to come back after closing Now Playing.
//      It only came back on the 1s Now Playing timer tick
//      (refreshNowPlaying -> refreshBarVisibility), and a
//      dismissal gesture holds the run loop in tracking mode,
//      so the tick could be late. v10 calls refreshBarVisibility
//      from the viewDidAppear swizzle as well: the moment the
//      page under the dismissed sheet appears, the bar is back
//      immediately — no waiting for the timer.
//
///  v11 fixes (2026-12-09, user report on v10 — two issues, screenshot):
///   1. Safari bar DUPLICATED on cold start (first launch): the row
///      looked doubled — side buttons pressed onto the capsule and
///      the track title ghosted behind it — and one landscape
///      rotation fixed it. Two causes, both fixed: (a) the native
///      accessory was never hidden on cold start: hideAccessory
///      runs once at install, before SwiftUI has rendered the
///      accessory, so accessoryView stayed nil — and maintainSafariBar
///      only re-hid when accessoryView was non-nil, so the accessory
///      later appeared at alpha 1 right behind the frosted capsule
///      and its title bled through as the ghost. v11 retries the
///      locate-and-hide in maintainSafariBar (heartbeat + every page
///      appearance) until the accessory is found, and re-asserts the
///      tab-bar hidden state unconditionally (the isTabBarHidden
///      getter can lie after a SwiftUI re-render). (b) the row build
///      was not single-entry: showBarRow re-created and re-activated
///      a fresh set of host<->window constraints on every call, so a
///      cold-start window change could leave two sets live and break
///      the row's layout. v11 makes showBarRow idempotent (already
///      installed in this window → just refresh), stores the host's
///      window constraints and deactivates them before re-attaching,
///      and sweeps the window for any other CodaBarHostView before
///      adding ours — exactly one row, ever.
///   2. Now Playing exit: the bar still came back late, and there was
///      no shrink-back transition. v11 stops hiding the bar while a
///      modal is up entirely — the sheet's own view covers it, so it
///      is already there underneath when the sheet starts sliding
///      away (refreshBarVisibility now only manages z-order: host
///      below the topmost presented view, above the tab bar's view).
///      Plus a viewWillAppear swizzle: when a modal is being
///      dismissed, the presenting VC's viewWillAppear fires at the
///      START of the dismissal with a transitionCoordinator, and the
///      bar row animates from scale 0.92 + alpha 0.55 back to full
///      size alongside the dismissal — "the player shrinks back
///      into the bottom bar".
///
///  v15 fixes (2026-12-09, user report on v14 — Safari bar STILL
///  overlapping, and "v9 的 safari 底栏是对的"): code archaeology
///  confirmed v9's Safari bar was correct and the overlap started
///  in v10; v11's maintainSafariBar left one stale-reference blind
///  spot. v15 restores v9's hide method EXACTLY and adds one line:
///   1. Hide = alpha 0 IN PLACE (v9), never translate, never
///      removeFromSuperview, never collect-all. The accessory stays
///      in the hierarchy, invisible, so the tap-to-open reveal path
///      and the accessibility playback controls can still reach
///      it, and alpha 0 never fights SwiftUI state. The locator is
///      v9's: tabs.view only, NEVER descend into the UITabBar
///      subtree, content check (cover UIImageView or text UILabel)
///      required. No host-window search — it can only ever match
///      the plugin's own barHost (the v13 bug).
///   2. The one-line root fix: maintainSafariBar's guard changes
///      from `if (!self.accessoryView)` to
///      `if (!self.accessoryView || !self.accessoryView.window)`.
///      When SwiftUI rebuilds the accessory, the cached (weak)
///      reference can stay non-nil while detached from the
///      window; the old guard then set alpha 0 on the DETACHED
///      view forever and never re-searched, so the new accessory
///      sat at alpha 1 behind the capsules. hideAccessory was
///      already .window-aware; the heartbeat guard now uses the
///      same test. Nothing else in the Safari path changes:
///      showBarRow single-entry, tab-bar unconditional re-hide,
///      refreshBarVisibility z-order, portrait-only, scrollCollapse
///      maintain — all v10/v11, untouched.
///   3. beta3 Settings entry (v14's fix, kept — it was correct):
///      dead keywords dropped, budget 1000 → 5000, nav-bar
///      fallback adds a UIButton subview (tag 9001) instead of
///      leftBarButtonItems.
///
///  v16 fix (2026-12-09, user report on v15 — Safari bar STILL
///  overlapping on cold start, but one landscape rotation fixes
///  it, exactly the v10 symptom): v15's one-line patch did not
///  cover the real cold-start case. Diagnosis — why rotation
///  fixes it but the heartbeat does not:
///   * Rotation runs restoreStockBar (landscape), which clears
///     the accessoryView cache UNCONDITIONALLY (accessoryView =
///     nil), and the portrait re-apply then does a FRESH locate
///     and hides the accessory that is actually on screen.
///   * The heartbeat never clears the cache except when it is
///     nil or detached (.window == nil). accessoryView is a WEAK
///     reference; SwiftUI can rebuild the accessory and keep the
///     OLD view alive in a window (an off-screen hosting
///     container still attached to the window hierarchy), so the
///     weak ref stays non-nil AND .window stays non-nil — the
///     v15 guard skips the re-search forever. The heartbeat then
///     keeps setting alpha 0 on the stale twin while the new
///     accessory sits at alpha 1 behind the frosted capsule
///     (the ghost title). The cold-start locate can poison the
///     cache this way: it runs while SwiftUI is still settling
///     and can grab a transient / first-of-two hosting view.
///   * Rotation also rebuilds the plugin row from scratch
///     (removePluginBar → showBarRow); the heartbeat never does
///     (barHost non-nil → skip). Secondary — the ghost title is
///     the accessory, and refreshBarVisibility already puts the
///     capsules above tabs.view, so this is not a z-order bug.
///  Fix (only the cold-start / heartbeat path, nothing else):
///  maintainSafariBar, AFTER its normal steps, checks whether
///  overlap is STILL visible in Safari portrait — any
///  effectively-visible accessory-like view under tabs.view
///  (hasVisibleAccessoryInView: same subtree and match as the
///  locator, but it looks for a view with alpha > 0, not hidden,
///  in a window, no alpha-0/hidden ancestor — the cache can
///  miss a second visible twin), or a tab bar that still looks
///  visible (tabBarLooksVisible: getter OR the tab bar view
///  itself — the getter can lie, v11). If overlap is found, it
///  clears the possibly-poisoned cache (accessoryView = nil,
///  exactly what rotation gets from restoreStockBar) and runs
///  the FULL Safari apply (applySafariStyle: hide tab bar +
///  fresh hideAccessory + showBarRow), with a 3s cooldown so a
///  persistent locate failure cannot re-apply every second.
///  Nothing else changes: the hide method is still v9's alpha 0
///  in place, the locator is still v9's, no translate, no
///  removeFromSuperview, no collect-all, no host-window search,
///  no tab-bar-subtree descent. scrollCollapse, playback,
///  orientation split, dismissal transition and the beta3 entry
///  are untouched.
///
///  v17 fix (2026-12-09, user report on v16 — Safari bar STILL
///  overlapping on cold start; one landscape rotation clears it,
///  and OCCASIONALLY tapping play clears it too): v16's visible-
///  overlap detection did not fire, because it is CIRCULAR.
///  Diagnosis:
///   * hasVisibleAccessoryInView uses viewLooksLikeAccessory —
///     the EXACT same geometry (30–80pt tall, bottomGap ≤ 130,
///     width ≥ 50%) + content (cover UIImageView ≥ 20pt or a
///     UILabel with text, 300-node budget) matcher as the
///     locator. If the locator cannot recognise the accessory,
///     the detection cannot either — it returns NO, no re-apply
///     is triggered, and the overlap stays. Even when it does
///     fire, the re-apply hides via the same matcher
///     (hideAccessory → locateAccessoryInView), so it can fail
///     the same way. v9–v16 all depend on the matcher first
///     recognising the accessory; when it does not, everything
///     downstream is dead.
///   * Why the matcher misses it on cold start (most likely,
///     in order): the accessory can sit inside the UITabBar
///     subtree, which the locator AND the detection both skip
///     entirely (v9 rule); before the track loads it may have
///     no cover image and an empty title, so the content check
///     fails; its cold-start geometry may fall outside the
///     30–80pt / bottomGap ≤ 130 rules; and the stale-twin cache
///     makes hideAccessory re-use the wrong view. No device
///     access, so the exact sub-cause cannot be proven — and
///     v17 does not need it.
///   * Tapping play only SOMETIMES clears it: play changes the
///     playback state, SwiftUI re-renders the accessory, a new
///     view is created and the old cached view detaches
///     (window == nil), so the v15 guard fires on the next
///     heartbeat and a fresh locate SOMETIMES recognises the
///     new view (content is loaded by then). Race between the
///     re-render and the 1s heartbeat tick — hence "偶尔".
///   * Rotation ALWAYS clears it: restoreStockBar clears the
///     cache unconditionally and the portrait re-apply does a
///     fresh locate once the hierarchy is stable.
///   * The 1s heartbeat timer itself IS running (confirmed in
///     code: startSettingsEntryTimer calls maintainSafariBar
///     every tick) — this is not a timer problem.
///  Fix — stop asking the matcher to RECOGNISE the accessory.
///  maintainSafariBar now also runs a BOTTOM-REGION FRAME
///  SWEEP (hideBottomChromeViews): walk tabs.view and hide, by
///  frame alone, every bottom-anchored (bottom edge within
///  110pt of the container bottom), short (≤ 160pt tall),
///  wide (≥ 50% of container width) view — the tab bar, the
///  accessory, or a wrapper holding them — except the plugin's
///  own barHost and anything inside a UIScrollView (page
///  content lives there; list cells at the bottom of the screen
///  must never be hidden). No geometry+content matching, no
///  tab-bar-subtree skip (the tab bar itself IS bottom chrome
///  and is hidden, which also hides anything nested inside
///  it), no host-window search. Alpha 0 only — never translate
///  (v12: leaks into scrollCollapse), never removeFromSuperview
///  (v14: fights SwiftUI, always one step behind). Hidden views
///  are tracked in hiddenBottomViews (strong refs, only views
///  whose alpha actually changed); restoreHiddenBottomViews
///  sets them all back to alpha 1 when leaving Safari
///  (restoreStockBar AND removePluginBar — the funnel every
///  leave-Safari path goes through — setting alpha 1 twice is
///  idempotent). SwiftUI rebuilding the accessory is no longer
///  a problem: the next heartbeat sweep hides the new view
///  without needing to recognise it. The matcher-based
///  hideAccessory / locateAccessoryInView are left untouched
///  as the locate path for the tap-to-open reveal route and
///  the accessibility playback controls (function), while the
///  sweep owns the visuals (hiding).
///  v12 DISCARDED: collect-all + translate broke scrollCollapse
///  and did not fix beta3's entry; user said worse than v11.
///  v13 DISCARDED: host-window fallback hid the plugin's own
///  barRow (Safari bar vanished); beta3 entry still missing.
///  v14 DISCARDED: removeFromSuperview fought SwiftUI (the app
///  rebuilds the accessory; removal is always one step behind),
///  so the Safari bar still overlapped.
///
///  v18 fix (2026-12-09, user report on v17 — bottom overlap is
///  GONE, but two cold-start issues remain, both when the app is
///  first opened and nothing has played yet):
///   1. The capsule shows PLAYING (pause icon) on cold start,
///      but nothing is playing — it should show NOT PLAYING
///      (play triangle). Diagnosis: the play/pause icon in
///      refreshNowPlaying came only from the MPNowPlayingInfoCenter
///      playback rate, and that rate is STALE on cold start — the
///      last session's now-playing info survives in the system
///      info center with rate 1.0 even though nothing is playing
///      in this session. The capsule starts as play.fill, then
///      the first 1s timer tick flips it to pause.fill from the
///      stale rate.
///   2. Tapping the capsule on cold start (nothing played) does
///      NOT open Now Playing. Diagnosis: every tap route goes
///      through locateAccessoryInView, whose content check needs
///      cover art or a title label in the accessory's subtree —
///      on cold start the accessory is an EMPTY bar (no cover,
///      no title), so the locator returns nil and all routes
///      die. The accessory DOES exist on cold start (v17's
///      frame sweep hides it), it just has no content. Fix: the
///      reveal route (route 0) falls back to a GEOMETRY-ONLY
///      locate when the content-check locate fails — same
///      bottom-anchored 30–80pt tall, ≥ 50% wide rules, same
///      UITabBar-subtree skip (so the tab-bar background can
///      never be returned), plus one safety check that needs no
///      content: the view must contain a UIControl or a
///      UITapGestureRecognizer in its subtree (the accessory's
///      track area is tappable — that is what the tap has to
///      trigger; a bare chrome view has neither). The fallback
///      is used ONLY in the reveal route, never in playback
///      control (a wrong view there would press the wrong
///      button). Also: when the accessory was unknown before
///      the reveal (cold start, never located), the restore
///      used to leave it at alpha 1 (no saved alpha to put
///      back) — now it puts it back to alpha 0 in Safari mode
///      instead of flashing the long bar until the next
///      heartbeat sweep.
///  v18's fix (1) — reading PlayerService.isPlaying by calling
///  its Swift getter address — CRASHED the app on launch (see
///  v19 note below) and was removed. Fix (2) — the geometry
///  fallback — is kept: it only runs on capsule tap, never at
///  launch, and is not the crash cause.
///
///  v19 fix (2026-12-09, user report on v18 — the app crashes
///  immediately on open after injecting v18; v17 was fine):
///  DIAGNOSIS, verified by disassembling the beta1 and beta3
///  binaries: the isPlaying getter symbol
///  (_$s8CodaCore13PlayerServiceC9isPlayingSbvg, beta1
///  0x1004b1400, beta3 0x100572c48 — the address was right) is
///  NOT a plain (self in x0) -> Bool method like
///  togglePlayPause. It is a 20-byte thunk that overwrites x0/x1
///  with two metadata pointers and branches to a key-path read
///  helper that takes the base object from x20 — a register the
///  plugin never sets. Calling it as fn(svc) dereferences
///  whatever garbage is in x20 -> EXC_BAD_ACCESS. The call ran
///  in refreshNowPlaying, which executes during install and on
///  every 1s timer tick, so the app crashed immediately on open.
///  Both beta1 and beta3 getters have the identical thunk shape.
///  Fix: the isPlaying symbol, its hard-coded address, its
///  resolver and its call are ALL DELETED — no Swift getter is
///  ever called for the icon again, and valueForKey: is never
///  used either (a Swift class need not support KVO; an unknown
///  key throws and crashes). The icon instead uses a SAFE
///  stale-rate guard on public info-center data only: rate > 0
///  is trusted only after this process has seen REAL playback —
///  the track changed, or the elapsed time advanced between two
///  refreshes. Until then the capsule stays on "not playing"
///  (play triangle, which is also its creation default). A stale
///  rate 1.0 with a frozen elapsed time and an unchanged title
///  can never flip it to "playing". Once real playback is seen,
///  the flag stays set for the session, so pause/resume and
///  track changes follow the rate normally. The geometry
///  fallback from v18 (2) is kept unchanged.
///  v17's bottom-region sweep, beta3 entry, scrollCollapse,
///  playback control, orientation split and dismissal
///  transition are untouched.
///
///  v23 (2026-12-09, user request — beta3 Settings entry still
///  missing after v20/v21/v22, "你实在不行给我做成双指长按
///  跳出插件设置吧"):
///  BASE is v19 (confirmed working on beta1), NOT v22: the
///  v20 root-view button (tag 9002), v21 nav-bar subview
///  (tag 9003) and v22 window button (tag 9004) all failed on
///  beta3 and are NOT carried over — v23 is clean v19 plus
///  this one addition. NEW (additive — the v19 beta1 entry,
///  bottom sweep, stale-rate guard and geometry fallback are
///  all kept as-is): a TWO-finger long press (~0.6s,
///  UILongPressGestureRecognizer with numberOfTouchesRequired
///  = 2) on the key window opens the same "底栏样式" plugin
///  settings page as the "x插件" entry (title "底栏样式",
///  segmented picker 原始版本 / 滚动收缩 / Safari 风格,
///  Safari confirmation dialog). It works on the main pages
///  (推荐 / 探索 / 音乐库) on any Coda version — it depends
///  on no class name, no version number, no Settings page
///  structure at all. It does not conflict with existing
///  gestures: tap / swipe-up / swipe left-right on the capsule
///  are all single-touch, and the two-finger press needs two
///  fingers held still, so it can never fire by accident from
///  a normal tap or swipe. cancelsTouchesInView is NO so a
///  two-finger hold never steals a scroll/drag. It fires once
///  (state Began only) and does nothing if the plugin settings
///  page is already open. This is NOT the v9 single-finger
///  long press (capsule / native tab bar) that the user asked
///  to delete — that one stays deleted; two fingers is a
///  different gesture.
//
//  STYLE SWITCHING (v9) — two ways:
//   - "x插件" entry on the Settings page nav bar (left) → second-level
//     settings page (pushed). This is the main entry.
//   - System Settings → Coda → 底栏样式 (Settings.bundle, must be
//     added to the IPA at injection time).
//   - v23: TWO-finger long press (~0.6s) anywhere on the main
//     pages → the same plugin settings page (see v23 note above).
//
//  Strategy (see ../ANALYSIS.md):
//   - Safari style: hide the native UITabBarController tab bar
//     (iOS 26 public API) and hide the mini-player bottom
//     accessory IN PLACE with alpha 0 (v7 — never translate it
//     off-screen, so its track-name button stays hittable). There
//     is NO frosted mask any more (see "GREY BAND" below).
//   - scrollCollapse / original: restore the native tab bar and
//     accessory completely (alpha 1, identity transform, no
//     plugin overlays) and let the SYSTEM own the tab bar:
//     scrollCollapse sets tabBarMinimizeBehavior = .onScrollDown
//     (the fork's mechanism), the other styles set .never.
//   - Overlay our own UIKit glass elements on the app window
//     (Safari style only).
//   - Playback control: call PlayerService Swift methods by address,
//     main thread only. The addresses are resolved at runtime from the
//     main binary's own symbol table (see "RUNTIME ADAPTATION" below).
//     Fallback: accessibilityActivate() on the mini-player buttons.
//
//  GREY BAND BUG (v2, fixed in v3):
//  v2 showed a full-width light-grey strip (~120pt tall) at the bottom,
//  with the three capsules sitting on top of it. The strip was v2's
//  fallback "mask": a 120pt-tall UIVisualEffectView pinned to the window
//  bottom, meant to cover the mini-player accessory when it could not
//  be located. It appeared because hideAccessory ran MORE THAN ONCE:
//  installIfNeeded is re-invoked on every UIApplicationDidBecomeActive /
//  UIWindowDidBecomeVisible notification, and on the second run the
//  already-moved accessory could no longer be found — its transform
//  (translate 0, 2000) had pushed its frame off-screen, so the
//  bottom-anchored geometry check failed — and the code fell through
//  to the mask. v3 fixes this three ways: (1) hideAccessory first
//  re-uses the already-located accessoryView instead of re-searching;
//  (2) the locator is recursive, coordinate-correct and transform-aware,
//  so a moved accessory is still found; (3) the mask fallback is GONE:
//  the fork hides the tab bar and simply does not render the accessory,
//  and the plugin mirrors that (hide tab bar + move accessory
//  off-screen), so no cover strip is ever needed — the three capsules
//  float directly over the content, exactly like the fork.
//
//  WHY v1 HAD NO EFFECT (confirmed 2026-12-09):
//  v1 gated EVERYTHING on CFBundleVersion == "15" (official Coda
//  0.1.6-beta1 build 15). The user actually injected v1 into official
//  Coda 0.1.5, whose build number is not 15, so the constructor returned
//  before registering any observer: the dylib was completely inert —
//  no capsule, no tab-bar hiding, nothing. The PlayerService addresses
//  in v1 were also taken from the build-15 binary and would have been
//  wrong for 0.1.5 anyway.
//
//  RUNTIME ADAPTATION (v2) — NO VERSION GATE:
//  There is no CFBundleVersion gate any more.
//
//  BUNDLE-ID GATE REMOVED (v25) — WHY:
//  v2–v24 gated the UI on the bundle ID (wow.caicai.coda). That broke
//  on 2026-12-09: the user re-signed official 0.1.6-beta3 with her own
//  provisioning profile, which changed the bundle ID to
//  app.jasper5922.grapefruit6605, so the constructor returned before
//  registering anything — no Settings entry, no two-finger long press,
//  nothing. (v24's "key window + simultaneous recognition" diagnosis
//  of the same symptom was wrong; the real cause was this gate.)
//  The UI is now gated ONLY on the main executable name (CodaIOS):
//  re-signing changes the bundle ID but never renames the executable,
//  so a changed bundle ID no longer disables the plugin. The gate is
//  kept (rather than dropped entirely) so the dylib stays inert if it
//  is ever injected into a different app by mistake. It does not
//  distinguish official Coda from the yinfu fork (both executables
//  are CodaIOS) — injecting into a build that already has the Safari
//  bar (e.g. the yinfu fork) will show TWO sets of bars on top of
//  each other; the plugin is meant for official Coda, which has no
//  Safari bar of its own.
//
//  v1.25 — TEXT ONLY (from v25, nothing else changed):
//  The plugin settings page title is now "CodaTweak v1.25" (was
//  "底栏样式"); the section header above the picker stays "底栏样式".
//  The Safari caption gained "，左右滑动切歌". The plugin version
//  is now called v1.25.
//  Playback addresses are resolved at runtime, in this order:
//   1. Look up the four PlayerService symbols in the running binary's
//      own Mach-O symbol table (LC_SYMTAB; the binary is not stripped,
//      so the Swift symbol names are present). The found vmaddr + slide
//      is that build's own correct address — this is what makes the
//      plugin adapt to other builds instead of crashing on a wrong
//      hard-coded address.
//   2. If the lookup fails AND the running build really is build 15
//      (CFBundleVersion == "15"), fall back to the build-15 hard-coded
//      addresses below (verified from the build-15 symtab). This check
//      is only a condition on whether THIS set of addresses may be
//      used — it is NOT a gate on the plugin: the UI works regardless.
//   3. If neither works, playback uses the accessibility fallback
//      only. The build-15 addresses are NEVER called on any other
//      build — calling a wrong build's address would crash.
//  As long as a future build (e.g. beta2/beta3) keeps the same
//  PlayerService symbol names, the same tab-bar structure and its
//  symbol table, this dylib should work on it directly, no rebuild
//  needed.
//  TARGET: official Coda 0.1.6-beta1 (build 15). The target IPA's main
//  binary SHA-256 matches the binary the addresses were derived from,
//  so the build-15 fallback addresses are valid here.
//

#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <string.h>

// NOTE: setTabBarHidden:animated: / isTabBarHidden are iOS 26 APIs, so they
// must NOT be referenced at compile time (this dylib is built against an
// older SDK on purpose). They are invoked at runtime via objc_msgSend
// after a respondsToSelector: check. On iOS < 26 the selectors do not
// exist and the calls are skipped.

#pragma mark - Constants

// v25: gate on the main executable name, not the bundle ID —
// re-signing changes the bundle ID (e.g. to app.jasper5922.grapefruit6605)
// but never renames the executable, which stays CodaIOS.
static NSString * const kCodaExecutableName = @"CodaIOS";

// TARGET BUILD: official Coda 0.1.6-beta1, CFBundleVersion 15.
// kCodaBundleVersion is NOT a gate any more — it is only the condition
// for using the build-15 hard-coded fallback addresses below. The UI
// runs in any Coda build; the fallback addresses may only be used when
// the running build really is build 15.
static NSString * const kCodaBundleVersion = @"15";

static NSString * const kStyleDefaultsKey = @"settings.bottomBarStyle";
static NSString * const kStyleOriginal = @"original";
static NSString * const kStyleScrollCollapse = @"scrollCollapse";
static NSString * const kStyleSafari = @"safari";

// PlayerService symbol names, looked up at runtime in the running
// binary's own symbol table (LC_SYMTAB). These are stable Swift
// manglings, so the same names work across builds. advanceToNext is a
// file-private method, so its mangled name carries a per-file hash
// (33_7AEF89B230C34051CD2694A802FE7833LL); it is matched by pattern
// instead of by exact name, so a changed hash in another build still
// resolves. (The supposed `shared` accessor 0x100e1e558 must NEVER be
// called: it is a swift_once TOKEN in __DATA, not a function.)
static const char * const kPlayerServiceSharedSymbol = "_$s8CodaCore13PlayerServiceC6sharedACvpZ";
static const char * const kPlayerServiceToggleSymbol = "_$s8CodaCore13PlayerServiceC15togglePlayPauseyyF";
static const char * const kPlayerServicePreviousSymbol = "_$s8CodaCore13PlayerServiceC8previousyyF";
static const char * const kPlayerServiceNextPrefix = "_$s8CodaCore13PlayerServiceC";
static const char * const kPlayerServiceNextContains = "advanceToNext";
static const char * const kPlayerServiceNextSuffix = "13userInitiatedySb_tF";

// Build-15 fallback VM addresses (image base 0x100000000), verified
// from the Mach-O symtab and disassembly (see ANALYSIS.md). ONLY valid
// for official 0.1.6-beta1 build 15 — they are used ONLY when the
// runtime symbol lookup fails AND CFBundleVersion == "15". NEVER
// call them on any other build: the addresses differ per build and
// calling a wrong one crashes.
static const uintptr_t kPlayerServiceStorageVMAddr = 0x100ea6850ULL; // ACvpZ
static const uintptr_t kPlayerTogglePlayPauseVMAddr = 0x1004b156cULL;
static const uintptr_t kPlayerPreviousVMAddr       = 0x1004b1fa0ULL;
static const uintptr_t kPlayerAdvanceNextVMAddr    = 0x1004c271cULL; // advanceToNext(userInitiated:)

// Geometry, measured from Apple Music's collapsed bar (beta2, build 23).
static const CGFloat kBarHeight = 49.0;          // middle capsule height
static const CGFloat kSideButtonDiameter = 49.0; // round side buttons
static const CGFloat kSideButtonIconSize = 20.0;
static const CGFloat kBarElementGap = 13.0;      // gap between the 3 elements
static const CGFloat kBarHorizontalMargin = 27.0; // side margins
static const CGFloat kBarBottomGap = -6.0;       // vs safe-area bottom edge
static const CGFloat kBarBottomMin = 8.0;        // never closer to the physical bottom
static const CGFloat kCoverSize = 30.0;
static const CGFloat kSwipeCommitDistance = 28.0; // swipe-up / horizontal commit threshold
static const CGFloat kSwipePredictedDistance = 72.0;
static const CGFloat kDragLiftFactor = 0.35;     // pill follows the finger
static const CGFloat kDragLiftMax = 20.0;
static const CGFloat kMarqueeSpeed = 30.0;       // pt per second

#pragma mark - Liquid glass (iOS 26 UIGlassEffect, runtime lookup)

/// The glass effect for the three capsules. On iOS 26 this is the real
/// liquid-glass UIGlassEffect — the same as the fork's
/// .glassEffect(.regular) — looked up at runtime, because this dylib
/// is built against an older SDK (macos-15 / Xcode 16) that has no
/// UIGlassEffect symbol at all. On older iOS it falls back to the
/// system material blur. (v4: the v2/v3 capsules used SystemMaterial,
/// which renders as flat grey on iOS 26, not liquid glass.)
static UIVisualEffect *CodaGlassEffect(void) {
    static UIVisualEffect *cached = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class glassClass = NSClassFromString(@"UIGlassEffect");
        if (glassClass) {
            UIVisualEffect *effect = nil;
            SEL glassEffectSel = NSSelectorFromString(@"glassEffect");
            if ([glassClass respondsToSelector:glassEffectSel]) {
                effect = ((id (*)(id, SEL))objc_msgSend)(glassClass, glassEffectSel);
            }
            if (!effect) {
                effect = [[glassClass alloc] init];
            }
            if ([effect isKindOfClass:[UIVisualEffect class]]) cached = effect;
        }
        if (!cached) {
            cached = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        }
    });
    return cached;
}

#pragma mark - PlayerService bridge (runtime-resolved addresses)

typedef void (*CodaPlayerVoidFn)(id);
typedef void (*CodaPlayerBoolFn)(id, BOOL);

/// Resolved runtime addresses (vmaddr + slide). 0 = not resolved.
static uintptr_t gPlayerStorageAddr = 0;
static uintptr_t gPlayerToggleAddr = 0;
static uintptr_t gPlayerPreviousAddr = 0;
static uintptr_t gPlayerAdvanceNextAddr = 0;
static BOOL gPlayerAddressesResolved = NO;
static BOOL gDirectPlaybackAvailable = NO;

/// v19: stale-rate guard state for the capsule play/pause icon.
/// MPNowPlayingInfoCenter can hold the PREVIOUS session's info
/// (title + rate 1.0) even though nothing is playing in this
/// session — trusting rate > 0 alone makes the capsule show
/// "playing" on cold start. Rate > 0 is trusted only after this
/// process has seen REAL playback: the track changed, or the
/// elapsed time advanced between two refreshes. Until then the
/// capsule stays on "not playing" (play triangle, which is also
/// its creation default). Pure public info-center data — no Swift
/// address, no valueForKey:, nothing that can crash. Once real
/// playback is seen, the flag stays set for the session, so
/// pause/resume and track changes follow the rate normally.
static BOOL gCodaSeenRealPlayback = NO;
static NSString *gCodaLastRawTitle = nil;
static double gCodaLastElapsed = -1.0;

/// Convert a Mach-O file offset to a pointer into the mapped image:
/// find the segment whose file range contains the offset and translate
/// through its vmaddr (+ slide). The symbol/string tables live in
/// __LINKEDIT, which is mapped read-only when the image is loaded.
static const void *CodaMachOFileOffsetToPointer(const struct mach_header_64 *header,
                                                uint32_t fileoff,
                                                uintptr_t slide) {
    uintptr_t cursor = (uintptr_t)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        struct load_command *lc = (struct load_command *)cursor;
        if (lc->cmd == LC_SEGMENT_64) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            if (fileoff >= seg->fileoff && fileoff < seg->fileoff + seg->filesize) {
                return (const void *)(seg->vmaddr + (fileoff - seg->fileoff) + slide);
            }
        }
        cursor += lc->cmdsize;
    }
    return NULL;
}

/// Fetch the main executable's symbol table. Returns NO if the binary
/// is stripped (no LC_SYMTAB) or the tables cannot be mapped.
static BOOL CodaMainBinarySymtab(const struct nlist_64 **outSymbols,
                                 const char **outStrings,
                                 uint32_t *outCount,
                                 uint32_t *outStrsize,
                                 uintptr_t *outSlide) {
    const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(0);
    if (!header || header->magic != MH_MAGIC_64) return NO;
    uintptr_t slide = (uintptr_t)_dyld_get_image_vmaddr_slide(0);
    uintptr_t cursor = (uintptr_t)(header + 1);
    struct symtab_command *symtab = NULL;
    for (uint32_t i = 0; i < header->ncmds; i++) {
        struct load_command *lc = (struct load_command *)cursor;
        if (lc->cmd == LC_SYMTAB) { symtab = (struct symtab_command *)lc; break; }
        cursor += lc->cmdsize;
    }
    if (!symtab || symtab->nsyms == 0) return NO;
    const struct nlist_64 *symbols = CodaMachOFileOffsetToPointer(header, symtab->symoff, slide);
    const char *strings = CodaMachOFileOffsetToPointer(header, symtab->stroff, slide);
    if (!symbols || !strings) return NO;
    *outSymbols = symbols;
    *outStrings = strings;
    *outCount = symtab->nsyms;
    *outStrsize = symtab->strsize;
    *outSlide = slide;
    return YES;
}

/// Range of a named segment in the main executable image, in runtime
/// addresses (vmaddr + slide .. vmaddr + vmsize + slide). v5.
static BOOL CodaMainImageSegmentRange(const char *segName,
                                      uintptr_t *outStart,
                                      uintptr_t *outEnd) {
    const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(0);
    if (!header || header->magic != MH_MAGIC_64) return NO;
    uintptr_t slide = (uintptr_t)_dyld_get_image_vmaddr_slide(0);
    uintptr_t cursor = (uintptr_t)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        struct load_command *lc = (struct load_command *)cursor;
        if (lc->cmd == LC_SEGMENT_64) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            if (strncmp(seg->segname, segName, sizeof(seg->segname)) == 0) {
                *outStart = (uintptr_t)seg->vmaddr + slide;
                *outEnd = (uintptr_t)(seg->vmaddr + seg->vmsize) + slide;
                return YES;
            }
        }
        cursor += lc->cmdsize;
    }
    return NO;
}

/// Is this runtime address inside the main executable's __TEXT
/// segment (real machine code)? A resolved PlayerService method
/// address MUST be here. If a symbol lookup returns an address in
/// __DATA (or anywhere else), it matched the wrong symbol — calling
/// it as a function would jump into data and crash. v5: this is the
/// guard that makes the direct-address path safe.
static BOOL CodaAddressIsInTextSegment(uintptr_t addr) {
    uintptr_t start = 0, end = 0;
    if (!CodaMainImageSegmentRange("__TEXT", &start, &end)) return NO;
    return addr >= start && addr < end;
}

/// Is this runtime address inside a data segment (__DATA or
/// __DATA_CONST)? A global-variable address (PlayerService.shared
/// storage) must be here. If it is in __TEXT, it is not a variable.
static BOOL CodaAddressIsInDataSegment(uintptr_t addr) {
    uintptr_t start = 0, end = 0;
    if (CodaMainImageSegmentRange("__DATA", &start, &end) && addr >= start && addr < end) return YES;
    if (CodaMainImageSegmentRange("__DATA_CONST", &start, &end) && addr >= start && addr < end) return YES;
    return NO;
}

static BOOL CodaStringEndsWith(const char *str, const char *suffix) {
    size_t strLen = strlen(str);
    size_t suffixLen = strlen(suffix);
    if (suffixLen > strLen) return NO;
    return strcmp(str + (strLen - suffixLen), suffix) == 0;
}

/// Look up one symbol by exact name in the main executable's symbol
/// table (LC_SYMTAB). Returns the runtime address (vmaddr + slide),
/// or 0 if the binary is stripped or the symbol is absent. Each symbol
/// appears twice in the table (a plain N_SECT entry and an external
/// entry with the same address); the first defined match wins.
static uintptr_t CodaLookupSymbolInMainBinary(const char *name) {
    const struct nlist_64 *symbols = NULL;
    const char *strings = NULL;
    uint32_t count = 0, strsize = 0;
    uintptr_t slide = 0;
    if (!CodaMainBinarySymtab(&symbols, &strings, &count, &strsize, &slide)) return 0;
    size_t nameLen = strlen(name);
    for (uint32_t i = 0; i < count; i++) {
        const struct nlist_64 *nl = &symbols[i];
        if (nl->n_un.n_strx == 0 || nl->n_un.n_strx >= strsize) continue;
        if (nl->n_value == 0 || nl->n_sect == 0) continue; // undefined / absolute
        const char *symName = strings + nl->n_un.n_strx;
        if (strncmp(symName, name, nameLen) == 0 && symName[nameLen] == '\0') {
            return (uintptr_t)nl->n_value + slide;
        }
    }
    return 0;
}

/// advanceToNext is file-private, so its mangled name carries a
/// per-file hash that may change between builds. Match it by shape
/// instead: a PlayerService symbol containing advanceToNext, ending
/// with the userInitiated: signature, and not a closure (no "acfU").
static uintptr_t CodaLookupAdvanceToNextInMainBinary(void) {
    const struct nlist_64 *symbols = NULL;
    const char *strings = NULL;
    uint32_t count = 0, strsize = 0;
    uintptr_t slide = 0;
    if (!CodaMainBinarySymtab(&symbols, &strings, &count, &strsize, &slide)) return 0;
    size_t prefixLen = strlen(kPlayerServiceNextPrefix);
    for (uint32_t i = 0; i < count; i++) {
        const struct nlist_64 *nl = &symbols[i];
        if (nl->n_un.n_strx == 0 || nl->n_un.n_strx >= strsize) continue;
        if (nl->n_value == 0 || nl->n_sect == 0) continue;
        const char *symName = strings + nl->n_un.n_strx;
        if (strncmp(symName, kPlayerServiceNextPrefix, prefixLen) != 0) continue;
        if (strstr(symName, kPlayerServiceNextContains) == NULL) continue;
        if (!CodaStringEndsWith(symName, kPlayerServiceNextSuffix)) continue;
        if (strstr(symName, "acfU") != NULL) continue; // closure, not the method
        // v5: only a match in __TEXT is real code. A matching symbol
        // in __DATA (descriptor, pointer table, ...) is not callable —
        // skip it and keep searching instead of returning a crash.
        uintptr_t addr = (uintptr_t)nl->n_value + slide;
        if (!CodaAddressIsInTextSegment(addr)) continue;
        return addr;
    }
    return 0;
}

/// Resolve the four PlayerService addresses, once, in this order:
///  1. Runtime symbol-table lookup (adapts to any build).
///  2. Build-15 hard-coded addresses — ONLY when the running build
///     really is build 15 (CFBundleVersion == "15"). This is a
///     condition on this address set, not a gate on the plugin.
///  3. Otherwise direct playback is unavailable and the caller must
///     use the accessibility fallback. The build-15 addresses are
///     NEVER used on any other build (calling a wrong address crashes).
/// Safe to call on any thread; the result is cached. All actual calls
/// happen on the main thread (PlayerService is @MainActor).
static BOOL CodaResolvePlayerAddresses(void) {
    if (gPlayerAddressesResolved) return gDirectPlaybackAvailable;
    gPlayerAddressesResolved = YES;
    uintptr_t storage = CodaLookupSymbolInMainBinary(kPlayerServiceSharedSymbol);
    uintptr_t toggle = CodaLookupSymbolInMainBinary(kPlayerServiceToggleSymbol);
    uintptr_t prev = CodaLookupSymbolInMainBinary(kPlayerServicePreviousSymbol);
    uintptr_t next = CodaLookupAdvanceToNextInMainBinary();
    // v5: validate before trusting. The method addresses must be real
    // code (__TEXT) and the storage address a real global (__DATA /
    // __DATA_CONST). A lookup that returns an address outside those
    // segments matched the wrong symbol — using it would crash, so the
    // whole direct path is disabled and playback uses accessibility.
    if (storage && toggle && prev && next &&
        CodaAddressIsInDataSegment(storage) &&
        CodaAddressIsInTextSegment(toggle) &&
        CodaAddressIsInTextSegment(prev) &&
        CodaAddressIsInTextSegment(next)) {
        gPlayerStorageAddr = storage;
        gPlayerToggleAddr = toggle;
        gPlayerPreviousAddr = prev;
        gPlayerAdvanceNextAddr = next;
        gDirectPlaybackAvailable = YES;
        return YES;
    }
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"];
    if ([version isEqualToString:kCodaBundleVersion] &&
        kPlayerServiceStorageVMAddr != 0 &&
        kPlayerTogglePlayPauseVMAddr != 0 &&
        kPlayerPreviousVMAddr != 0 &&
        kPlayerAdvanceNextVMAddr != 0) {
        uintptr_t slide = (uintptr_t)_dyld_get_image_vmaddr_slide(0);
        uintptr_t fbStorage = kPlayerServiceStorageVMAddr + slide;
        uintptr_t fbToggle = kPlayerTogglePlayPauseVMAddr + slide;
        uintptr_t fbPrev = kPlayerPreviousVMAddr + slide;
        uintptr_t fbNext = kPlayerAdvanceNextVMAddr + slide;
        // Same validation for the hard-coded fallback (defense in depth).
        if (CodaAddressIsInDataSegment(fbStorage) &&
            CodaAddressIsInTextSegment(fbToggle) &&
            CodaAddressIsInTextSegment(fbPrev) &&
            CodaAddressIsInTextSegment(fbNext)) {
            gPlayerStorageAddr = fbStorage;
            gPlayerToggleAddr = fbToggle;
            gPlayerPreviousAddr = fbPrev;
            gPlayerAdvanceNextAddr = fbNext;
            gDirectPlaybackAvailable = YES;
            return YES;
        }
    }
    return NO;
}

/// Read the PlayerService.shared instance from its global storage.
/// Returns nil if the singleton has not been initialised yet, or if the
/// storage address is not known for this build.
static id CodaPlayerServiceInstance(void) {
    if (gPlayerStorageAddr == 0) return nil;
    // Read the stored pointer as a plain void* and bridge it to id:
    // casting an integer straight to `id *` is disallowed under ARC
    // (it would imply a __strong reference the compiler cannot manage).
    void *raw = *(void **)gPlayerStorageAddr;
    if (!raw) return nil;
    return (__bridge id)raw;
}

static void CodaPlayerCallVoid(uintptr_t runtimeAddr, id svc) {
    if (!svc || runtimeAddr == 0) return;
    CodaPlayerVoidFn fn = (CodaPlayerVoidFn)runtimeAddr;
    if (!fn) return;
    fn(svc);
}

static void CodaPlayerCallBool(uintptr_t runtimeAddr, id svc, BOOL arg) {
    if (!svc || runtimeAddr == 0) return;
    CodaPlayerBoolFn fn = (CodaPlayerBoolFn)runtimeAddr;
    if (!fn) return;
    fn(svc, arg);
}

#pragma mark - iOS 26 tab-bar hiding (runtime, no compile-time reference)

typedef void (*SetTabBarHiddenFn)(id, SEL, BOOL, BOOL);
typedef BOOL (*IsTabBarHiddenFn)(id, SEL);
typedef void (*SetTabBarMinimizeBehaviorFn)(id, SEL, NSInteger);
typedef NSInteger (*GetTabBarMinimizeBehaviorFn)(id, SEL);

/// Hide or show the native tab bar via the iOS 26 API, if present.
/// No-op on iOS < 26 (selector absent).
static void CodaSetTabBarHidden(UITabBarController *tabs, BOOL hidden) {
    SEL sel = NSSelectorFromString(@"setTabBarHidden:animated:");
    if (sel && [tabs respondsToSelector:sel]) {
        ((SetTabBarHiddenFn)objc_msgSend)(tabs, sel, hidden, NO);
    }
}

/// iOS 26 native tab-bar minimize behaviour (v7 — the scrollCollapse
/// mechanism). UITabBarMinimizeBehavior (NS_ENUM, Apple's headers):
/// Automatic = 0, Never = 1, OnScrollDown = 2, OnScrollUp = 3.
/// Same mechanism as the fork's .tabBarMinimizeBehavior(.onScrollDown):
/// the SYSTEM hides the tab bar on scroll down and restores it on
/// scroll up / at the top, with the accessory animating inline —
/// identical to yinfu 0.1.5-beta2 by construction. Invoked at runtime
/// via objc_msgSend after a respondsToSelector: check (the dylib is
/// built against an older SDK with no symbol); on iOS < 26 the
/// selector does not exist and the call is skipped.
static void CodaSetTabBarMinimizeBehavior(UITabBarController *tabs, NSInteger behavior) {
    SEL sel = NSSelectorFromString(@"setTabBarMinimizeBehavior:");
    if (sel && [tabs respondsToSelector:sel]) {
        ((SetTabBarMinimizeBehaviorFn)objc_msgSend)(tabs, sel, behavior);
    }
}

/// Read the current minimize behaviour (v8 — the maintain step
/// reads first so an already-correct value is never re-set).
/// Returns -1 when the getter does not exist (iOS < 26).
static NSInteger CodaGetTabBarMinimizeBehavior(UITabBarController *tabs) {
    SEL sel = NSSelectorFromString(@"tabBarMinimizeBehavior");
    if (sel && [tabs respondsToSelector:sel]) {
        return ((GetTabBarMinimizeBehaviorFn)objc_msgSend)(tabs, sel);
    }
    return -1;
}

static BOOL CodaIsTabBarHidden(UITabBarController *tabs) {
    SEL sel = NSSelectorFromString(@"isTabBarHidden");
    if (sel && [tabs respondsToSelector:sel]) {
        return ((IsTabBarHiddenFn)objc_msgSend)(tabs, sel);
    }
    return NO;
}

/// v1.26 (eighth pass, diagnostic only): shorten a class name for
/// log lines — Swift class names can be 100+ chars, which would
/// eat the whole 40-line viewer.
static NSString *CodaShortClassName(Class cls) {
    if (!cls) return @"-";
    NSString *name = NSStringFromClass(cls);
    if (name.length > 22) return [[name substringToIndex:19] stringByAppendingString:@"..."];
    return name;
}

#pragma mark - Passthrough container

/// A container that only claims touches landing on one of its subviews;
/// touches in the gaps pass through to the app underneath. Used for the
/// full-screen host and for the bar row, so the glass elements do not
/// swallow taps on the content behind them.
@interface CodaPassthroughView : UIView
@end

@implementation CodaPassthroughView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self) return nil;
    return hit;
}

@end

#pragma mark - Marquee label

/// A single-line label that scrolls horizontally (marquee) when its text
/// is too long for the available width, and stays still when it fits.
/// Mirrors the fork's MarqueeText: ~30pt/s, 1s pause at each end, restart
/// on text/width change. Never scrolls with Reduce Motion on.
@interface CodaMarqueeLabel : UIView

@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, assign) CGFloat availableWidth;

- (instancetype)initWithFont:(UIFont *)font textColor:(UIColor *)color;

@end

@implementation CodaMarqueeLabel {
    UILabel *_label;
    NSInteger _scrollGeneration;
    BOOL _scrolling;
}

- (instancetype)initWithFont:(UIFont *)font textColor:(UIColor *)color {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.clipsToBounds = YES;
    self.font = font;
    self.textColor = color;
    _label = [[UILabel alloc] init];
    _label.font = font;
    _label.textColor = color;
    _label.numberOfLines = 1;
    [self addSubview:_label];
    return self;
}

- (void)setText:(NSString *)text {
    if ([_text isEqualToString:text]) return;
    _text = [text copy];
    _label.text = _text;
    [self setNeedsLayout];
    [self restartScroll];
}

- (void)setFont:(UIFont *)font {
    _font = font;
    _label.font = font;
    [self setNeedsLayout];
    [self restartScroll];
}

- (void)setTextColor:(UIColor *)textColor {
    _textColor = textColor;
    _label.textColor = textColor;
}

- (void)setAvailableWidth:(CGFloat)availableWidth {
    if (fabs(_availableWidth - availableWidth) < 0.5) return;
    _availableWidth = availableWidth;
    [self setNeedsLayout];
    [self restartScroll];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    if (w > 0 && fabs(w - _availableWidth) > 0.5) {
        _availableWidth = w;
        [self restartScroll];
    }
    // Keep the label vertically centred; its x is driven by the scroll.
    CGSize size = [_label sizeThatFits:CGSizeMake(CGFLOAT_MAX, self.bounds.size.height)];
    CGRect f = _label.frame;
    f.origin.y = (self.bounds.size.height - size.height) / 2.0;
    f.size = size;
    if (!_scrolling) f.origin.x = 0;
    _label.frame = f;
}

- (CGFloat)textWidth {
    return [_label sizeThatFits:CGSizeMake(CGFLOAT_MAX, self.bounds.size.height)].width;
}

- (BOOL)needsScroll {
    if (UIAccessibilityIsReduceMotionEnabled()) return NO;
    return _availableWidth > 0 && [self textWidth] > _availableWidth + 1.0;
}

- (void)restartScroll {
    _scrollGeneration++;
    _scrolling = NO;
    _label.frame = CGRectMake(0, _label.frame.origin.y,
                              _label.frame.size.width, _label.frame.size.height);
    if (![self needsScroll]) return;
    _scrolling = YES;
    NSInteger generation = _scrollGeneration;
    [self scheduleScrollStep:generation];
}

/// Pause 1s, scroll to the end, pause 1s, scroll back, repeat.
- (void)scheduleScrollStep:(NSInteger)generation {
    if (generation != _scrollGeneration) return;
    CGFloat overflow = [self textWidth] - _availableWidth;
    if (overflow <= 0) { _scrolling = NO; return; }
    NSTimeInterval duration = MAX(2.0, overflow / kMarqueeSpeed);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || generation != strongSelf->_scrollGeneration) return;
        [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
            CGRect f = strongSelf->_label.frame;
            f.origin.x = -overflow;
            strongSelf->_label.frame = f;
        } completion:^(BOOL finished) {
            __strong typeof(weakSelf) s2 = weakSelf;
            if (!s2 || !finished || generation != s2->_scrollGeneration) return;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) s3 = weakSelf;
                if (!s3 || generation != s3->_scrollGeneration) return;
                [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
                    CGRect f = s3->_label.frame;
                    f.origin.x = 0;
                    s3->_label.frame = f;
                } completion:^(BOOL finished2) {
                    __strong typeof(weakSelf) s4 = weakSelf;
                    if (!s4 || !finished2 || generation != s4->_scrollGeneration) return;
                    [s4 scheduleScrollStep:generation];
                }];
            });
        }];
    });
}

- (void)removeFromSuperview {
    _scrollGeneration++;
    _scrolling = NO;
    [super removeFromSuperview];
}

@end

#pragma mark - Bar host view

/// Full-screen host. Its layoutSubviews keeps the row's bottom offset in
/// sync with the window safe area (rotation, etc.): the row's bottom edge
/// sits max(safeArea.bottom − 6, 8)pt above the physical screen bottom,
/// i.e. 28pt above the bottom on Face ID iPhones, like Apple Music's
/// collapsed bar. Touches outside the row pass through to the app.
@interface CodaBarHostView : CodaPassthroughView
@property (nonatomic, weak) UIView *barRow;
@property (nonatomic, strong) NSLayoutConstraint *barRowBottomConstraint;
@end

@implementation CodaBarHostView

- (void)layoutSubviews {
    [super layoutSubviews];
    UIWindow *window = self.window;
    if (!window || !self.barRowBottomConstraint) return;
    CGFloat safeBottom = window.safeAreaInsets.bottom;
    CGFloat gap = MAX(safeBottom + kBarBottomGap, kBarBottomMin);
    self.barRowBottomConstraint.constant = -gap;
}

@end

#pragma mark - CodaTweakManager

@interface CodaTweakManager : NSObject <UIGestureRecognizerDelegate>

@property (nonatomic, assign) BOOL enabled; // bundle ID matches (UI gate)
@property (nonatomic, assign) BOOL directPlaybackAvailable; // runtime-resolved PlayerService addresses available
@property (nonatomic, weak) UITabBarController *tabBarController;
@property (nonatomic, strong) CodaPassthroughView *barHost; // full-screen host
@property (nonatomic, strong) UIView *barRow;               // the 3-element row
@property (nonatomic, strong) NSLayoutConstraint *barRowBottomConstraint;
@property (nonatomic, weak) UIView *accessoryView;          // located mini-player accessory
// v16: last time the overlap-triggered full Safari re-apply ran
// (3s cooldown so a persistent locate failure cannot re-apply
// every heartbeat tick).
@property (nonatomic, strong) NSDate *lastSafariOverlapReapplyTime;
// v17: every bottom-chrome view the frame sweep hid (strong refs
// so a SwiftUI rebuild cannot drop a hidden view from the list
// before it is restored). Only views the sweep actually changed
// (alpha was != 0) are tracked, so restore never resurrects a
// view that was already invisible.
@property (nonatomic, strong) NSMutableArray<UIView *> *hiddenBottomViews;
// v1.26 (eighth pass, DIAGNOSTIC ONLY): ring log for the settings
// page viewer. diagLogLines caps at 120 lines; diagStartTime is
// the install time (timestamps are seconds since install).
// lastForegroundReturnTime is when the app last came to the
// foreground (CFAbsoluteTime); the heartbeat logs every tick for
// 10s after it, so one scroll test after a background return is
// fully visible in the log. lastDiag* are the last logged values
// (the heartbeat logs on change outside the FG window, so a
// healthy run stays quiet). lastScrollDump* bounds the scroll-time
// bottom dumps (ghosting evidence) to at most one per 3s and only
// when the offset moved >100pt since the last dump or the tab
// changed, so the ring is not flooded.
@property (nonatomic, strong) NSMutableArray<NSString *> *diagLogLines;
@property (nonatomic, assign) CFAbsoluteTime diagStartTime;
@property (nonatomic, assign) CFAbsoluteTime lastForegroundReturnTime;
@property (nonatomic, assign) BOOL foregroundObserverInstalled;
@property (nonatomic, assign) NSInteger lastDiagSelectedIndex;
@property (nonatomic, assign) NSInteger lastDiagGetter;
@property (nonatomic, assign) NSUInteger lastDiagTabsAddress;
@property (nonatomic, assign) NSUInteger lastDiagScrollAddress;
@property (nonatomic, assign) CGFloat lastDiagOffY;
@property (nonatomic, assign) CFAbsoluteTime lastScrollDumpTime;
@property (nonatomic, assign) CGFloat lastScrollDumpOffY;
@property (nonatomic, assign) BOOL scrollDumpOffYKnown;
@property (nonatomic, assign) NSInteger lastScrollDumpSel;
// v1.26 (ninth pass): native-platter minimize for scroll-collapse.
// After a background return the SwiftUI minimise wiring is dead
// (getter stays 2 but the two native platters never switch). The
// plugin switches the two native platters itself, by scroll
// direction, reusing the 1s heartbeat offset — no new timer, no
// setTabBarHidden, no tab switch, no appearance cycle. Armed on
// foreground return (platterWiringBroken), cleared when a tab tap
// restores the native wiring or when the native side moves the
// platters itself. Down-scroll accumulates (≥24pt → minimise);
// scrolling up mid-list does NOTHING (user: no up-8pt restore);
// back at the top (offY <= 0) → expand. platterSwitchUntil
// covers the 0.25s animation window so a heartbeat tick inside
// it never mistakes the transition for a native move.
@property (nonatomic, assign) BOOL platterWiringBroken;
@property (nonatomic, assign) CGFloat platterDownAccum;
@property (nonatomic, assign) CGFloat platterLastOffY;
@property (nonatomic, assign) BOOL platterLastOffYKnown;
@property (nonatomic, assign) NSInteger platterLastSelectedIndex;
@property (nonatomic, copy) NSString *platterLastSelectedStyle;
@property (nonatomic, assign) BOOL platterMinimizedByPlugin;
@property (nonatomic, assign) BOOL platterStateKnown;
@property (nonatomic, assign) CFAbsoluteTime platterSwitchUntil;
@property (nonatomic, assign) NSInteger platterSwitchGeneration;
@property (nonatomic, assign) BOOL platterNotFoundLogged;
// v1.26 (twelfth pass): frame shrink. The eleventh pass proved
// the platter hidden-states switch correctly (13:12 log: mini
// 48x48 hid=0, full 378x62 hid=1, "PLATTER switch to minimized
// offY=1690 (down)") but the UITabBar frame stays 420x83 — its
// own glass still spans the full width, so the bottom still
// looks like a full bar. Minimising must ALSO shrink the tab
// bar frame to the minimised capsule's rect (and the container
// wrapper with it); expanding restores the saved full frames.
// The system layout resets the frame, so the 1s heartbeat
// re-applies it while plugin-minimised — only when it drifted
// back to full width, never a blind write every tick.
// platterMiniTargetFrame is the capsule rect in tabs.view
// coords, captured while expanded (stable regardless of the
// tab bar's current frame); the tab bar / wrapper targets are
// derived from it. platterFrameReapplyStreak counts
// consecutive ticks that needed a re-apply; at 3 the frame is
// stuck (the system forces full width on every layout) and the
// fallback hides the tab bar's own background/glass layer
// instead, leaving only the 48x48 capsule visible.
@property (nonatomic, assign) CGRect platterTabBarFullFrame;
@property (nonatomic, assign) BOOL platterTabBarFullFrameKnown;
@property (nonatomic, assign) CGRect platterMiniFullFrame;
@property (nonatomic, assign) CGRect platterMiniTargetFrame;
@property (nonatomic, assign) BOOL platterMiniFrameKnown;
@property (nonatomic, assign) CGRect platterWrapperFullFrame;
@property (nonatomic, assign) BOOL platterWrapperFullFrameKnown;
@property (nonatomic, assign) BOOL platterWrapperClipsToBounds;
@property (nonatomic, assign) NSInteger platterFrameReapplyStreak;
@property (nonatomic, assign) BOOL platterTabBarBackgroundHidden;
// v1.26 (eleventh pass): scroll-view tracking. The first-match
// finder (mainScrollViewForSelectedTab) returns the FIRST
// vertically scrollable scroll view in DFS order — but the tab
// can hold several, and the first one is not necessarily the
// list the user scrolls (12:57 log: tracked 0x10c480000, offY
// frozen at -121 across two heartbeats while she scrolled, no
// PLATTER line, no SCROLL DUMP — the down accumulator never
// grew). So each heartbeat collects ALL vertically scrollable
// candidates and follows the one that is actually moving:
// trackedScrollView is the current pick (weak — a rebuild nils
// it), trackedScrollFrozenTicks counts consecutive ticks with
// the same offset, scrollCandidateLastOffY remembers every
// candidate's last offset so a moving one can be spotted.
// trackedScrollChanged + trackedScrollSwitchDelta let the
// platter driver re-baseline on a switch and credit the
// movement that proved the new view (otherwise the drag that
// revealed it would be lost to the re-baseline).
// fgScrollDumpDone makes the scroll dump fire once after a
// foreground return even when offY never moves, so the next
// screenshot shows which view the plugin is actually watching.
@property (nonatomic, weak) UIScrollView *trackedScrollView;
@property (nonatomic, assign) CGFloat trackedScrollLastOffY;
@property (nonatomic, assign) NSInteger trackedScrollFrozenTicks;
@property (nonatomic, assign) BOOL trackedScrollFrozenLogged;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *scrollCandidateLastOffY;
@property (nonatomic, assign) BOOL trackedScrollChanged;
@property (nonatomic, assign) CGFloat trackedScrollSwitchDelta;
@property (nonatomic, assign) BOOL fgScrollDumpDone;
@property (nonatomic, copy) NSString *currentStyle;
@property (nonatomic, strong) NSTimer *nowPlayingTimer;
@property (nonatomic, strong) NSTimer *installRetryTimer;
@property (nonatomic, assign) NSInteger installRetryCount;
@property (nonatomic, strong) NSTimer *settingsEntryTimer; // polls for the Settings page
// v23: TWO-finger long-press entry (a UILongPressGestureRecognizer
// with numberOfTouchesRequired = 2, ~0.6s). This is NOT the v9
// single-finger long-press (capsule / native tab bar) that the user
// asked to delete — that one stays deleted. Two fingers + hold opens
// the same "底栏样式" plugin settings page as the "x插件" entry.
// v24: one recogniser PER WINDOW (beta3 may show its UI in a
// non-key window — v7 already found beta3 presenting in its own
// window — so a key-window-only recogniser can miss every touch),
// all sharing one handler; pluginSettingsOpening guards against
// two of them firing for a single press.
@property (nonatomic, strong) NSMutableSet<UILongPressGestureRecognizer *> *twoFingerLongPresses;
@property (nonatomic, assign) BOOL pluginSettingsOpening;
// v9: the long-press style switchers are DELETED (capsule + native
// tab bar) at the user's request — entry is the Settings page
// "x插件" button and system Settings only. (v23 adds a TWO-finger
// long press on the key window as an additional entry — a different
// gesture from the deleted single-finger ones, see below.)

@property (nonatomic, weak) UIButton *homeButton;
@property (nonatomic, weak) UIButton *libraryButton;
@property (nonatomic, weak) UIVisualEffectView *middleCapsule;
@property (nonatomic, weak) UIView *miniContent;
@property (nonatomic, weak) UIImageView *coverView;
@property (nonatomic, weak) CodaMarqueeLabel *titleMarquee;
@property (nonatomic, weak) CodaMarqueeLabel *subtitleMarquee;
@property (nonatomic, weak) UIButton *playPauseButton;
@property (nonatomic, copy) NSString *lastTrackTitle;
// v10: last known interface orientation (portrait-only rule).
@property (nonatomic, assign) BOOL lastKnownPortrait;
@property (nonatomic, assign) BOOL orientationKnown;
// v11: the barHost's constraints against its window, stored so a
// window change can deactivate the old set before activating a new
// one (stale host<->window constraints are what broke the row's
// layout on cold start); and a flag so the Now Playing dismissal
// transition only runs once per dismissal.
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *barHostWindowConstraints;
@property (nonatomic, assign) BOOL dismissalTransitionInFlight;
@property (nonatomic, assign) BOOL swipeUpHapticFired;
@property (nonatomic, assign) BOOL slideNext; // pending slide direction: YES = next
@property (nonatomic, assign) BOOL slidePending;

+ (instancetype)sharedManager;
- (void)installIfNeeded;
- (void)applyCurrentStyle;
- (NSString *)readStyle;
- (void)setStyle:(NSString *)style;
// v1.26 (eighth pass, diagnostic only) forward declarations
// (defined below their callers).
- (void)diagLog:(NSString *)format, ...;
- (NSString *)diagLogText;
- (void)diagLogBottomZoneDump;
- (void)diagLogBottomZoneDumpInView:(UIView *)view topContainer:(UIView *)topContainer
    containerHeight:(CGFloat)containerHeight remaining:(NSInteger *)remaining
    logged:(NSInteger *)logged walked:(NSInteger *)walked;
- (void)diagLogAccessorySearchAcrossWindows;
- (void)diagLogScrollHeartbeat;
- (void)installForegroundObserver;
- (UIScrollView *)mainScrollViewForSelectedTab;
- (UIScrollView *)mainScrollViewInView:(UIView *)view remaining:(NSInteger *)remaining;
// v1.26 (eleventh pass): scroll-view candidate tracking.
- (NSArray<UIScrollView *> *)scrollViewCandidatesForSelectedTab;
- (void)collectScrollCandidatesInView:(UIView *)view remaining:(NSInteger *)remaining into:(NSMutableArray<UIScrollView *> *)out;
- (UIScrollView *)pickTrackedScrollViewFromCandidates:(NSArray<UIScrollView *> *)candidates;
- (UIScrollView *)trackedMainScrollViewWithCandidates:(NSArray<UIScrollView *> **)outCandidates;
- (void)updateScrollCandidateHistory:(NSArray<UIScrollView *> *)candidates;
- (void)diagLogScrollCandidates:(NSArray<UIScrollView *> *)candidates;
- (BOOL)refreshTabBarController;
- (void)scheduleNowPlayingVerify;
- (UIView *)diagLocateAccessoryByRelaxedGeometryInView:(UIView *)container;
- (UIView *)diagLocateAccessoryByRelaxedGeometryFromView:(UIView *)view topContainer:(UIView *)topContainer includeHidden:(BOOL)includeHidden;
- (BOOL)diagViewLooksLikeAccessoryRelaxedGeometry:(UIView *)view inContainer:(UIView *)container;
- (BOOL)diagSubtreeContainsTabBar:(UIView *)view;
- (CGRect)untransformedFrameOfView:(UIView *)view inContainer:(UIView *)container;
- (BOOL)subtreeContainsControlOrTapGesture:(UIView *)view;
// v1.26 (ninth pass): native-platter minimize for scroll-collapse.
- (void)updatePlatterMinimize;
- (void)applyPlatterStateMinimized:(BOOL)minimized offY:(CGFloat)offY reason:(NSString *)reason;
- (void)switchPlatters:(NSArray<UIView *> *)minis fulls:(NSArray<UIView *> *)fulls minimized:(BOOL)minimized offY:(CGFloat)offY reason:(NSString *)reason;
- (void)restorePlattersToExpanded;
- (void)findPlattersInView:(UIView *)view tabBarWidth:(CGFloat)tabBarWidth minimized:(NSMutableArray<UIView *> *)minimized full:(NSMutableArray<UIView *> *)full remaining:(NSInteger *)remaining;
// v1.26 (twelfth pass): frame shrink for the platter minimize.
- (UIView *)platterTabBarWrapperView;
- (void)savePlatterFullFramesWithMinis:(NSArray<UIView *> *)minis;
- (void)setPlatterFramesMinimized:(BOOL)minimized minis:(NSArray<UIView *> *)minis logPrefix:(NSString *)logPrefix;
- (void)maintainPlatterFrames;
- (BOOL)hideTabBarBackgroundView:(BOOL)hide;
- (BOOL)hideTabBarBackgroundInView:(UIView *)view hide:(BOOL)hide remaining:(NSInteger *)remaining;
- (NSString *)platterShortFrame:(CGRect)frame;

@end

#pragma mark - Plugin settings page ("x插件" second-level menu, v5)

/// The plugin's own settings page, opened from the "x插件" entry in
/// Coda's Settings page (pushed onto the Settings navigation stack).
/// It mirrors the fork's Settings > 杂项 > 底栏样式
/// section exactly: title "CodaTweak v1.26" (v1.26: this build
/// renames it from v1.25 so the installed version is visible), a segmented picker
/// 原始版本 / 滚动收缩 / Safari 风格, and the caption
/// "Safari 风格：竖屏底栏收成小胶囊，左推荐、右音乐库，中间上划进探索，左右滑动切歌".
/// The section header above the picker stays "底栏样式" — only the
/// page title was renamed.
/// Switching to Safari shows the same confirmation dialog as the
/// fork: title "Safari 风格底栏", message "向上滑动播放胶囊进入探索页",
/// buttons "确认开启" / "取消" (cancel keeps the previous style).
/// Switching between 原始版本 and 滚动收缩 applies immediately.
/// A dylib cannot insert a row into the app's SwiftUI settings list,
/// so this is a separate UIKit page — the closest "inside Coda's
/// Settings" entry point.
@interface CodaPluginSettingsViewController : UITableViewController
@property (nonatomic, strong) UISegmentedControl *styleSegmentedControl;
@end

@implementation CodaPluginSettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (!self) return nil;
    self.title = @"CodaTweak v1.26";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"CodaStyleCell"];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"CodaDiagCell"];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"CodaDiagClearCell"];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshSegmentedControl];
    // v1.26 (eighth pass): the log is current when the page opens.
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:1] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)refreshSegmentedControl {
    CodaTweakManager *manager = [CodaTweakManager sharedManager];
    NSString *current = [manager readStyle];
    NSInteger index = 2; // Safari default
    if ([current isEqualToString:kStyleOriginal]) index = 0;
    else if ([current isEqualToString:kStyleScrollCollapse]) index = 1;
    else index = 2;
    if (self.styleSegmentedControl) {
        self.styleSegmentedControl.selectedSegmentIndex = index;
    }
}

/// Dismiss the page when it was presented modally.
- (void)dismissSettingsPage {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"底栏样式" : @"诊断日志";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"Safari 风格：竖屏底栏收成小胶囊，左推荐、右音乐库，中间上划进探索，左右滑动切歌";
    }
    return @"切后台回来、点胶囊后，打开这里截图发给开发者。点下面一行清空日志。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CodaDiagCell" forIndexPath:indexPath];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UILabel *label = (UILabel *)[cell.contentView viewWithTag:9001];
            if (!label) {
                label = [[UILabel alloc] init];
                label.tag = 9001;
                label.numberOfLines = 0;
                label.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
                label.textColor = [UIColor secondaryLabelColor];
                label.translatesAutoresizingMaskIntoConstraints = NO;
                [cell.contentView addSubview:label];
                [NSLayoutConstraint activateConstraints:@[
                    [label.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
                    [label.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
                    [label.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8],
                    [label.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8],
                ]];
            }
            label.text = [[CodaTweakManager sharedManager] diagLogText];
            return cell;
        }
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CodaDiagClearCell" forIndexPath:indexPath];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.textLabel.text = @"清空诊断日志";
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.textLabel.textColor = [UIColor systemRedColor];
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CodaStyleCell" forIndexPath:indexPath];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (!self.styleSegmentedControl) {
        UISegmentedControl *seg = [[UISegmentedControl alloc]
            initWithItems:@[@"原始版本", @"滚动收缩", @"Safari 风格"]];
        seg.translatesAutoresizingMaskIntoConstraints = NO;
        [seg addTarget:self action:@selector(segmentedControlChanged:) forControlEvents:UIControlEventValueChanged];
        self.styleSegmentedControl = seg;
    }
    UISegmentedControl *seg = self.styleSegmentedControl;
    if (seg.superview != cell.contentView) {
        [cell.contentView addSubview:seg];
        [NSLayoutConstraint activateConstraints:@[
            [seg.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
            [seg.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
            [seg.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
            [seg.heightAnchor constraintEqualToConstant:32],
        ]];
    }
    [self refreshSegmentedControl];
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return 56;
    if (indexPath.row == 0) return UITableViewAutomaticDimension;
    return 44;
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 1 && indexPath.row == 0) return 300;
    return 56;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 1) {
        CodaTweakManager *manager = [CodaTweakManager sharedManager];
        [manager.diagLogLines removeAllObjects];
        [manager diagLog:@"LOG cleared by user"];
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:1] withRowAnimation:UITableViewRowAnimationNone];
    }
}

#pragma mark - Style change

- (void)segmentedControlChanged:(UISegmentedControl *)sender {
    NSArray<NSString *> *styles = @[kStyleOriginal, kStyleScrollCollapse, kStyleSafari];
    NSInteger index = sender.selectedSegmentIndex;
    if (index < 0 || index >= (NSInteger)styles.count) return;
    NSString *selected = styles[(NSUInteger)index];
    CodaTweakManager *manager = [CodaTweakManager sharedManager];
    NSString *current = [manager readStyle];
    if ([selected isEqualToString:kStyleSafari] && ![current isEqualToString:kStyleSafari]) {
        // Same confirmation as the fork: title "Safari 风格底栏",
        // message "向上滑动播放胶囊进入探索页", 确认开启 / 取消.
        // Cancel keeps the previous style (the segment reverts).
        __weak typeof(self) weakSelf = self;
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"Safari 风格底栏"
                                                message:@"向上滑动播放胶囊进入探索页"
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确认开启"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            [[CodaTweakManager sharedManager] setStyle:kStyleSafari];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                                  style:UIAlertActionStyleCancel
                                                handler:^(UIAlertAction *action) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            [strongSelf refreshSegmentedControl];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    } else {
        [manager setStyle:selected];
    }
}

@end

@implementation CodaTweakManager

+ (instancetype)sharedManager {
    static CodaTweakManager *manager = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[CodaTweakManager alloc] init];
        manager.currentStyle = kStyleSafari;
        manager.diagLogLines = [NSMutableArray array];
        manager.diagStartTime = CFAbsoluteTimeGetCurrent();
        manager.lastDiagSelectedIndex = -1;
        manager.lastDiagGetter = -99;
        manager.lastScrollDumpSel = -1;
        [manager installForegroundObserver];
    });
    return manager;
}

#pragma mark - Gates

/// UI gate: only the main executable name (v25). The UI uses public
/// APIs only, so it is safe in any Coda build — this is the v1 fix:
/// v1 also required the build version here, which made it completely
/// inert in 0.1.5. v25 changed the gate itself: v2–v24 gated on the
/// bundle ID, which broke when the user re-signed beta3 with a
/// different bundle ID (app.jasper5922.grapefruit6605). CFBundleExecutable
/// is read from Info.plist (fallback: the executable path's last
/// component) and is untouched by re-signing.
- (BOOL)checkTargetApp {
    NSBundle *main = [NSBundle mainBundle];
    NSString *execName = [main objectForInfoDictionaryKey:@"CFBundleExecutable"];
    if (!execName) execName = [[main executablePath] lastPathComponent];
    return [execName isEqualToString:kCodaExecutableName];
}

/// Direct-address playback: resolved at runtime from the running
/// binary's own symbol table, with the build-15 hard-coded addresses
/// as a fallback that is only usable when the build really is build 15.
/// There is no version gate here — if resolution fails, this is NO
/// and playback uses the accessibility fallback (the UI still works).
- (BOOL)checkDirectPlayback {
    return CodaResolvePlayerAddresses();
}

#pragma mark - Finding the tab bar controller

/// Recursive traversal copied from the fork's
/// NativeTabBarVisibility.tabBarController(in:).
+ (UITabBarController *)tabBarControllerIn:(UIViewController *)controller {
    if (!controller) return nil;
    if ([controller isKindOfClass:[UITabBarController class]]) {
        return (UITabBarController *)controller;
    }
    for (UIViewController *child in controller.childViewControllers) {
        UITabBarController *tabs = [self tabBarControllerIn:child];
        if (tabs) return tabs;
    }
    return nil;
}

- (UIWindow *)keyWindow {
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        if (window.isKeyWindow) return window;
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

- (UIWindow *)hostWindow {
    UIWindow *w = self.tabBarController.view.window;
    if (w) return w;
    return [self keyWindow];
}

#pragma mark - Install

/// Retries until the tab bar controller shows up. v1 only tried on
/// notifications plus one delayed call; if the app set up its root view
/// controller late, v1 could miss it entirely and never install.
- (void)startInstallRetryTimer {
    if (self.installRetryTimer) return;
    self.installRetryCount = 0;
    __weak typeof(self) weakSelf = self;
    self.installRetryTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                              repeats:YES
                                                                block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { [timer invalidate]; return; }
        strongSelf.installRetryCount++;
        [strongSelf installIfNeeded];
        if (strongSelf.tabBarController || strongSelf.installRetryCount >= 15) {
            [timer invalidate];
            strongSelf.installRetryTimer = nil;
        }
    }];
}

- (void)installIfNeeded {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self installIfNeeded]; });
        return;
    }
    if (!self.enabled) return;

    // (Re-)find the tab bar controller; it may appear after launch.
    UITabBarController *tabs = nil;
    UIWindow *key = [self keyWindow];
    if (key.rootViewController) {
        tabs = [[self class] tabBarControllerIn:key.rootViewController];
    }
    if (!tabs) return; // not ready yet; the retry timer / next activation retries
    self.tabBarController = tabs;

    // v23/v24: attach the two-finger long-press entry (one
    // recogniser per window, re-attached by the 1s timer too, so a
    // window change is recovered).
    [self ensureTwoFingerLongPress];
    [self applyCurrentStyle];
}

- (NSString *)readStyle {
    NSString *style = [[NSUserDefaults standardUserDefaults] stringForKey:kStyleDefaultsKey];
    if ([style isEqualToString:kStyleOriginal] ||
        [style isEqualToString:kStyleScrollCollapse] ||
        [style isEqualToString:kStyleSafari]) {
        return style;
    }
    return kStyleSafari; // default
}

/// Write a new bar style and apply it immediately. Ignores unknown
/// values so a corrupt default can never break the bar.
- (void)setStyle:(NSString *)style {
    if (![style isEqualToString:kStyleOriginal] &&
        ![style isEqualToString:kStyleScrollCollapse] &&
        ![style isEqualToString:kStyleSafari]) return;
    [[NSUserDefaults standardUserDefaults] setObject:style forKey:kStyleDefaultsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self applyCurrentStyle];
}

- (void)applyCurrentStyle {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self applyCurrentStyle]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;

    NSString *style = [self readStyle];
    self.currentStyle = style;

    // v10: PORTRAIT ONLY (the fork's "竖屏时这样改，横屏不变").
    // In landscape the plugin must not touch anything: no capsules,
    // no hidden tab bar, no minimize behaviour, no overlays — the
    // native tab bar and accessory are restored completely, exactly
    // as if the plugin were not installed. Minimize is set to Never
    // here (the original style's value) so a portrait scrollCollapse
    // .onScrollDown cannot leak into landscape; rotating back to
    // portrait re-applies the current style.
    BOOL portrait = [self isPortraitInterface];
    self.lastKnownPortrait = portrait;
    self.orientationKnown = YES;
    if (!portrait) {
        [self restoreStockBar];
        CodaSetTabBarMinimizeBehavior(self.tabBarController, 1); // Never
        return;
    }

    if ([style isEqualToString:kStyleSafari]) {
        // Safari: the fork sets .never for every non-scrollCollapse
        // style; the tab bar is hidden here anyway, so minimizing
        // must be off.
        CodaSetTabBarMinimizeBehavior(self.tabBarController, 1); // Never
        [self applySafariStyle];
    } else if ([style isEqualToString:kStyleScrollCollapse]) {
        // Stock bar (tab bar + accessory visible), then the SYSTEM
        // minimizes the tab bar on scroll down — the same mechanism
        // as the fork's .tabBarMinimizeBehavior(.onScrollDown).
        // No polling, no manual hiding: the plugin's own overlays
        // are gone, so what the user sees is 100% the native app,
        // with the system's own minimize animation.
        // v10: the v8 "歌手 · 专辑" subtitle overlay is DELETED at
        // the user's request — nothing is overlaid on the accessory
        // any more in this style.
        [self restoreStockBar];
        CodaSetTabBarMinimizeBehavior(self.tabBarController, 2); // OnScrollDown
    } else {
        // original: stock bar, tab bar always visible.
        [self restoreStockBar];
        CodaSetTabBarMinimizeBehavior(self.tabBarController, 1); // Never
    }
}

#pragma mark - Diagnostic log (v1.26, eighth pass — LOG ONLY, no behaviour change)

/// v1.26 (eighth pass): this whole section only RECORDS state, it
/// never changes it. The user asked for v1.25 + one diagnostic log
/// and nothing else, so there is no rewire, no appearance cycle, no
/// value-toggle ladder, no method enumeration, no tab replay, no
/// layout pass, no pending tap, no async retry and no Safari change
/// anywhere in this build. The log exists so the NEXT round can see,
/// after a background return, what the bottom of the screen actually
/// looks like while scrolling (the ghosting) and what the tab bar
/// controller / scroll view / getter are doing at the same moment.

/// Foreground-return timestamp for the heartbeat log. Only
/// WillEnterForeground is observed (one fire per return;
/// DidBecomeActive would double it). The handler only records the
/// time and logs one line — it does NOT rewire, re-assert or touch
/// anything. The timestamp exists so the heartbeat can log every
/// tick for 10s after a return, making one scroll test fully
/// visible in the log.
- (void)installForegroundObserver {
    if (self.foregroundObserverInstalled) return;
    self.foregroundObserverInstalled = YES;
    __weak typeof(self) weakSelf = self;
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillEnterForegroundNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.enabled) return;
        // Dedupe: the foreground notification can fire twice
        // within ~0.3s per return. Ignore a repeat within 1s so
        // the 10s heartbeat window is not restarted and the log
        // is not filled with duplicate windows.
        if (CFAbsoluteTimeGetCurrent() - strongSelf.lastForegroundReturnTime < 1.0) return;
        strongSelf.lastForegroundReturnTime = CFAbsoluteTimeGetCurrent();
        [strongSelf diagLog:@"FG notification received"];
        // v1.26 (ninth pass): arm the platter switch. After a
        // background return the SwiftUI minimise wiring is dead
        // (getter stays 2 but the platters never switch); the
        // plugin switches the two native platters itself until
        // a tab tap restores the native wiring. Tracking resets
        // so the next heartbeat re-baselines cleanly.
        strongSelf.platterWiringBroken = YES;
        strongSelf.platterLastOffYKnown = NO;
        strongSelf.platterDownAccum = 0;
        strongSelf.platterLastSelectedIndex = -1;
        strongSelf.platterStateKnown = NO;
        strongSelf.platterNotFoundLogged = NO;
        // v1.26 (twelfth pass): fresh frame-shrink streak for
        // this foreground return (the background state is gone
        // either way — a stuck-frame count must not carry over).
        strongSelf.platterFrameReapplyStreak = 0;
        // v1.26 (eleventh pass): reset the scroll-view tracker
        // too — a background return can rebuild the hierarchy,
        // so the next heartbeat re-picks the tracked view from
        // scratch instead of trusting a pre-return pointer, and
        // the forced scroll dump fires once for this return.
        strongSelf.trackedScrollView = nil;
        strongSelf.trackedScrollFrozenTicks = 0;
        strongSelf.trackedScrollFrozenLogged = NO;
        strongSelf.trackedScrollChanged = NO;
        strongSelf.trackedScrollSwitchDelta = 0;
        strongSelf.fgScrollDumpDone = NO;
        [strongSelf.scrollCandidateLastOffY removeAllObjects];
        if ([[strongSelf readStyle] isEqualToString:kStyleScrollCollapse]) {
            [strongSelf diagLog:@"PLATTER armed after FG"];
        }
    }];
}

/// Ring log: one line per event, timestamped in seconds since
/// install, capped at 120 lines (the settings viewer shows the
/// last 40). Main thread only; off-thread calls are dropped, never
/// dispatched, so logging can never change scheduling.
- (void)diagLog:(NSString *)format, ... {
    if (![NSThread isMainThread]) return;
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    if (!self.diagLogLines) self.diagLogLines = [NSMutableArray array];
    if (self.diagStartTime == 0) self.diagStartTime = CFAbsoluteTimeGetCurrent();
    NSTimeInterval t = CFAbsoluteTimeGetCurrent() - self.diagStartTime;
    [self.diagLogLines addObject:[NSString stringWithFormat:@"[+%05.1fs] %@", t, msg]];
    while (self.diagLogLines.count > 120) [self.diagLogLines removeObjectAtIndex:0];
}

/// Last 40 log lines for the settings-page viewer.
- (NSString *)diagLogText {
    NSArray<NSString *> *lines = self.diagLogLines ?: @[];
    if (lines.count == 0) return @"（暂无日志）";
    NSUInteger from = lines.count > 40 ? lines.count - 40 : 0;
    return [[lines subarrayWithRange:NSMakeRange(from, lines.count - from)] componentsJoinedByString:@"\n"];
}

/// The main VERTICAL scroll view of the currently selected tab —
/// the one UIKit's tabBarMinimizeBehavior tracks. Walks the
/// selected view controller's view subtree (bounded, 2000 nodes)
/// and returns the first UIScrollView that is actually scrollable
/// vertically (content taller than bounds by > 20pt), in a window,
/// with non-zero bounds. Horizontal shelves are excluded by the
/// same test. Returns nil when the tab has no vertical scroller
/// (or the hierarchy is not ready). Used ONLY to read the scroll
/// offset and track identity for the log — never to hide anything.
- (UIScrollView *)mainScrollViewForSelectedTab {
    UITabBarController *tabs = self.tabBarController;
    UIViewController *selected = tabs.selectedViewController;
    if (!selected || !selected.view) return nil;
    NSInteger remaining = 2000;
    return [self mainScrollViewInView:selected.view remaining:&remaining];
}

- (UIScrollView *)mainScrollViewInView:(UIView *)view remaining:(NSInteger *)remaining {
    if (!view || *remaining <= 0) return nil;
    for (UIView *sub in view.subviews) {
        if (*remaining <= 0) return nil;
        (*remaining)--;
        if ([sub isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)sub;
            if (sv.window && sv.bounds.size.width > 0 && sv.bounds.size.height > 0 &&
                sv.contentSize.height > sv.bounds.size.height + 20.0) {
                return sv;
            }
            // A horizontal shelf is still a scroll view, but it is
            // not the tracked one — do not descend into it either
            // (its cells are not the page's main scroller).
            continue;
        }
        UIScrollView *found = [self mainScrollViewInView:sub remaining:remaining];
        if (found) return found;
    }
    return nil;
}

/// v1.26 (eleventh pass): ALL vertically scrollable scroll views
/// of the currently selected tab. The old first-match finder
/// returns the first one in DFS order, which is not necessarily
/// the list the user scrolls — after a background return the
/// hierarchy can hold several (nested lists, rebuilt pages),
/// and the first one can sit frozen at the top while the real
/// list moves. Collect up to 12 candidates (bounded walk, 2000
/// nodes); the tracker below picks the one that is actually
/// moving. Unlike the old finder, this DOES descend into a
/// scroll view that fails the test — the main list can be nested
/// inside a non-scrollable container scroll view (the old
/// `continue` skipped that whole subtree and missed it).
/// Horizontal shelves are not descended into: their cells are
/// not the page's main scroller.
- (NSArray<UIScrollView *> *)scrollViewCandidatesForSelectedTab {
    UITabBarController *tabs = self.tabBarController;
    UIViewController *selected = tabs.selectedViewController;
    if (!selected || !selected.view) return @[];
    NSMutableArray<UIScrollView *> *out = [NSMutableArray array];
    NSInteger remaining = 2000;
    [self collectScrollCandidatesInView:selected.view remaining:&remaining into:out];
    return out;
}

- (void)collectScrollCandidatesInView:(UIView *)view remaining:(NSInteger *)remaining into:(NSMutableArray<UIScrollView *> *)out {
    if (!view || *remaining <= 0 || out.count >= 12) return;
    for (UIView *sub in view.subviews) {
        if (*remaining <= 0 || out.count >= 12) return;
        (*remaining)--;
        if ([sub isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)sub;
            BOOL vertical = (sv.window && sv.bounds.size.width > 0 && sv.bounds.size.height > 0 &&
                             sv.contentSize.height > sv.bounds.size.height + 20.0);
            if (vertical) [out addObject:sv];
            // A horizontal shelf (wide content, no vertical
            // overflow) is not descended into — its cells are
            // not the page's main scroller. Anything else is
            // descended into, so a main list nested inside a
            // non-scrollable container is still found.
            BOOL horizontalShelf = (sv.contentSize.width > sv.bounds.size.width + 20.0 &&
                                    sv.contentSize.height <= sv.bounds.size.height + 20.0);
            if (!horizontalShelf) {
                [self collectScrollCandidatesInView:sub remaining:remaining into:out];
            }
            continue;
        }
        [self collectScrollCandidatesInView:sub remaining:remaining into:out];
    }
}

/// Pick the tracked view from the candidates: the main list
/// spans the tab width, nested scrollers don't — so prefer a
/// full-width (≥80% of the tab bar width) candidate with the
/// largest content; fall back to the largest content overall.
- (UIScrollView *)pickTrackedScrollViewFromCandidates:(NSArray<UIScrollView *> *)candidates {
    CGFloat tabWidth = self.tabBarController.tabBar.bounds.size.width;
    UIScrollView *best = nil;
    CGFloat bestContent = -1;
    for (UIScrollView *sv in candidates) {
        if (tabWidth > 0 && sv.bounds.size.width < tabWidth * 0.8) continue;
        if (sv.contentSize.height > bestContent) { bestContent = sv.contentSize.height; best = sv; }
    }
    if (best) return best;
    for (UIScrollView *sv in candidates) {
        if (sv.contentSize.height > bestContent) { bestContent = sv.contentSize.height; best = sv; }
    }
    return best;
}

/// Per-heartbeat tracker (called from diagLogScrollHeartbeat,
/// before the platter driver runs in the same tick). Re-scans
/// the candidates every tick — never trusts a cached pointer:
/// if the tracked view is gone (deallocated / rebuilt / tab
/// changed) it re-picks and logs old -> new. If the tracked
/// offset is frozen for 3 ticks, it looks for another candidate
/// whose offset IS moving and switches to it, logging the
/// switch; the movement that proved the new view is kept in
/// trackedScrollSwitchDelta so the driver credits that drag
/// instead of losing it to the re-baseline. If nothing is
/// moving, it logs the freeze once per episode (never spams).
/// Returns the tracked view (nil when the tab has no vertical
/// scroller) and the candidate list via outCandidates.
- (UIScrollView *)trackedMainScrollViewWithCandidates:(NSArray<UIScrollView *> **)outCandidates {
    NSArray<UIScrollView *> *cands = [self scrollViewCandidatesForSelectedTab];
    if (outCandidates) *outCandidates = cands;
    self.trackedScrollChanged = NO;
    self.trackedScrollSwitchDelta = 0;
    UIScrollView *tracked = self.trackedScrollView;
    if (!tracked || ![cands containsObject:tracked]) {
        UIScrollView *pick = [self pickTrackedScrollViewFromCandidates:cands];
        if (pick != tracked) {
            [self diagLog:@"SCROLL track %p -> %p (%@)", tracked, pick,
                tracked ? @"rebuilt/gone" : @"first pick"];
            self.trackedScrollChanged = YES;
        }
        self.trackedScrollView = pick;
        self.trackedScrollLastOffY = pick ? pick.contentOffset.y : 0;
        self.trackedScrollFrozenTicks = 0;
        self.trackedScrollFrozenLogged = NO;
        tracked = pick;
    }
    if (!tracked) {
        // Keep the per-candidate history fresh even with no
        // tracked view, so a later pick can spot movement.
        [self updateScrollCandidateHistory:cands];
        return nil;
    }
    CGFloat offY = tracked.contentOffset.y;
    if (fabs(offY - self.trackedScrollLastOffY) > 0.5) {
        self.trackedScrollLastOffY = offY;
        self.trackedScrollFrozenTicks = 0;
        self.trackedScrollFrozenLogged = NO;
    } else {
        self.trackedScrollFrozenTicks++;
        if (self.trackedScrollFrozenTicks >= 3) {
            UIScrollView *moving = nil;
            CGFloat movingDelta = 0;
            for (UIScrollView *sv in cands) {
                if (sv == tracked) continue;
                NSNumber *prev = self.scrollCandidateLastOffY[@((NSUInteger)sv)];
                if (!prev) continue;
                CGFloat d = sv.contentOffset.y - prev.doubleValue;
                if (fabs(d) > 0.5) { moving = sv; movingDelta = d; break; }
            }
            if (moving) {
                [self diagLog:@"SCROLL switch to moving %p offY=%.0f (tracked %p frozen %ld ticks)",
                    moving, moving.contentOffset.y, tracked, (long)self.trackedScrollFrozenTicks];
                self.trackedScrollView = moving;
                self.trackedScrollLastOffY = moving.contentOffset.y;
                self.trackedScrollFrozenTicks = 0;
                self.trackedScrollFrozenLogged = NO;
                self.trackedScrollChanged = YES;
                self.trackedScrollSwitchDelta = movingDelta;
                tracked = moving;
            } else if (!self.trackedScrollFrozenLogged) {
                self.trackedScrollFrozenLogged = YES;
                [self diagLog:@"SCROLL tracked %p frozen offY=%.0f (%ld ticks, no moving candidate)",
                    tracked, offY, (long)self.trackedScrollFrozenTicks];
            }
        }
    }
    [self updateScrollCandidateHistory:cands];
    return tracked;
}

/// Remember every candidate's current offset, pruning entries
/// for views that left the hierarchy (keeps the dict small
/// across rebuilds). Read by the tracker above to spot which
/// candidate is actually moving.
- (void)updateScrollCandidateHistory:(NSArray<UIScrollView *> *)cands {
    if (!self.scrollCandidateLastOffY) self.scrollCandidateLastOffY = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *next = [NSMutableDictionary dictionary];
    for (UIScrollView *sv in cands) {
        next[@((NSUInteger)sv)] = @(sv.contentOffset.y);
    }
    self.scrollCandidateLastOffY = next;
}

/// Log the candidate list (max 5 lines) inside a scroll dump,
/// so the next screenshot shows every vertical scroller the
/// plugin can see — pointer, size, offset, content height.
/// This is the evidence that tells a wrong pick apart from a
/// missing list.
- (void)diagLogScrollCandidates:(NSArray<UIScrollView *> *)candidates {
    NSInteger shown = 0;
    for (UIScrollView *sv in candidates) {
        if (shown >= 5) break;
        [self diagLog:@"SCROLL cand %p %.0fx%.0f offY=%.0f contentH=%.0f%@",
            sv, sv.bounds.size.width, sv.bounds.size.height,
            sv.contentOffset.y, sv.contentSize.height,
            (sv == self.trackedScrollView) ? @" <= tracked" : @""];
        shown++;
    }
    if (candidates.count == 0) [self diagLog:@"SCROLL cand none"];
}

/// Re-find the tab bar controller from the key window and accept
/// it ONLY when its view is actually in a window. After a
/// background return SwiftUI can re-host the TabView, so the cached
/// reference may point at a detached instance. When no live
/// controller is found the old cache is kept; returns YES only
/// when self.tabBarController is a live, windowed controller.
/// Called from the diagnostic heartbeat and from the platter
/// minimize driver below — both only refresh the cache to a live
/// windowed controller (never clear it), so it cannot change
/// behaviour.
- (BOOL)refreshTabBarController {
    UIWindow *key = [self keyWindow];
    UITabBarController *tabs = nil;
    if (key.rootViewController) {
        tabs = [[self class] tabBarControllerIn:key.rootViewController];
    }
    if (tabs && tabs.view.window) {
        self.tabBarController = tabs;
        return YES;
    }
    return self.tabBarController && self.tabBarController.view.window;
}

/// Bottom-zone hierarchy dump, for a failed capsule tap AND for
/// the scroll-collapse ghosting. Walks tabs.view (bounded, 3000
/// nodes) and logs up to 30 views whose frame sits in the bottom
/// 130pt (the tab bar + accessory zone): class, size, y, hidden,
/// alpha, and whether the subtree holds something tappable. This
/// is the ground truth for the ghosting: it shows whether two
/// bottom bars are stacked (a minimised capsule AND the full tab
/// bar, or two tab bars), and where the three tab buttons actually
/// are while scrolling. Only called from the log paths (tap
/// failure, scroll dump), so a healthy run stays quiet.
- (void)diagLogBottomZoneDump {
    UITabBarController *tabs = self.tabBarController;
    UIView *container = tabs ? tabs.view : nil;
    if (!container || container.bounds.size.height <= 0) {
        [self diagLog:@"DUMP no container"];
        return;
    }
    CGFloat containerHeight = container.bounds.size.height;
    NSInteger remaining = 3000;
    NSInteger logged = 0;
    NSInteger walked = 0;
    [self diagLogBottomZoneDumpInView:container topContainer:container
        containerHeight:containerHeight remaining:&remaining
        logged:&logged walked:&walked];
    [self diagLog:@"DUMP done walked=%ld shown=%ld tabBarHidden=%d",
        (long)walked, (long)logged, (int)CodaIsTabBarHidden(tabs)];
    // The bottom-zone walk only covers tabs.view and caps at 30
    // shown — run the three locator tiers against every window so
    // the next log proves whether the accessory is truly absent
    // or just outside tabs.view.
    [self diagLogAccessorySearchAcrossWindows];
}

- (void)diagLogBottomZoneDumpInView:(UIView *)view topContainer:(UIView *)topContainer
    containerHeight:(CGFloat)containerHeight remaining:(NSInteger *)remaining
    logged:(NSInteger *)logged walked:(NSInteger *)walked {
    if (!view || *remaining <= 0 || *logged >= 30) return;
    for (UIView *sub in view.subviews) {
        if (*remaining <= 0 || *logged >= 30) return;
        (*remaining)--;
        (*walked)++;
        if ([sub isKindOfClass:[UIScrollView class]]) continue;
        CGRect frame = [self untransformedFrameOfView:sub inContainer:topContainer];
        CGFloat bottomGap = containerHeight - CGRectGetMaxY(frame);
        BOOL inZone = (bottomGap >= -1.0 && bottomGap <= 130.0 &&
                       frame.size.height >= 1.0);
        if (inZone) {
            BOOL tappable = [self subtreeContainsControlOrTapGesture:sub];
            [self diagLog:@"DUMP %@ (%.0fx%.0f @y=%.0f) hid=%d a=%.1f ctl=%d",
                NSStringFromClass([sub class]), frame.size.width, frame.size.height,
                CGRectGetMinY(frame), (int)sub.hidden, sub.alpha, (int)tappable];
            (*logged)++;
        }
        [self diagLogBottomZoneDumpInView:sub topContainer:topContainer
            containerHeight:containerHeight remaining:remaining
            logged:logged walked:walked];
    }
}

/// Whole-window accessory search, for a failed capsule tap. The
/// bottom-zone dump only walks tabs.view — the accessory could in
/// principle hide in another window. This runs all three locator
/// tiers (content → geometry → diagnostic relaxed) against EVERY
/// window and logs one compact line per window, so the next log
/// proves whether the accessory is truly absent or just sitting
/// outside tabs.view. Diagnostic only; never called from the tap
/// path itself.
- (void)diagLogAccessorySearchAcrossWindows {
    NSArray<UIWindow *> *windows = [UIApplication sharedApplication].windows;
    if (!windows.count) {
        [self diagLog:@"ACC search: no windows"];
        return;
    }
    NSInteger idx = 0;
    for (UIWindow *win in windows) {
        UIView *content = [self locateAccessoryInView:win];
        UIView *geom = content ? nil : [self locateAccessoryByGeometryInView:win];
        UIView *relaxed = (content || geom) ? nil : [self diagLocateAccessoryByRelaxedGeometryInView:win];
        [self diagLog:@"ACC search win%ld key=%d content=%@ geom=%@ relaxed=%@",
            (long)idx, (int)(win == [self keyWindow]),
            content ? [NSString stringWithFormat:@"%@ %.0fx%.0f @y=%.0f",
                       NSStringFromClass([content class]), content.bounds.size.width,
                       content.bounds.size.height, [content convertPoint:CGPointZero toView:win].y] : @"-",
            geom ? [NSString stringWithFormat:@"%@ %.0fx%.0f @y=%.0f",
                    NSStringFromClass([geom class]), geom.bounds.size.width,
                    geom.bounds.size.height, [geom convertPoint:CGPointZero toView:win].y] : @"-",
            relaxed ? [NSString stringWithFormat:@"%@ %.0fx%.0f @y=%.0f",
                       NSStringFromClass([relaxed class]), relaxed.bounds.size.width,
                       relaxed.bounds.size.height, [relaxed convertPoint:CGPointZero toView:win].y] : @"-"];
        idx++;
    }
}

/// Diagnostic-only relaxed-geometry accessory locator. Same
/// bottom-anchored / wide rules as the strict geometry tier, but
/// height 1–160pt instead of 30–80pt, so an empty collapsed bar
/// is still in range. It also rejects any view whose subtree
/// contains a UITabBar (a tall wrapper around both the accessory
/// and the tab bar is not the accessory). Used ONLY by
/// diagLogAccessorySearchAcrossWindows above — never by the tap
/// path, so it cannot change what a tap presses.
- (UIView *)diagLocateAccessoryByRelaxedGeometryInView:(UIView *)container {
    if (!container || container.bounds.size.height <= 0) return nil;
    UIView *found = [self diagLocateAccessoryByRelaxedGeometryFromView:container topContainer:container includeHidden:NO];
    if (found) return found;
    return [self diagLocateAccessoryByRelaxedGeometryFromView:container topContainer:container includeHidden:YES];
}

- (UIView *)diagLocateAccessoryByRelaxedGeometryFromView:(UIView *)view topContainer:(UIView *)topContainer includeHidden:(BOOL)includeHidden {
    for (UIView *sub in view.subviews) {
        if (!includeHidden && sub.hidden) continue;
        if ([sub isKindOfClass:[UITabBar class]]) continue;
        if ([sub isKindOfClass:[UIScrollView class]]) continue;
        if ([self diagViewLooksLikeAccessoryRelaxedGeometry:sub inContainer:topContainer] &&
            [self subtreeContainsControlOrTapGesture:sub] &&
            ![self diagSubtreeContainsTabBar:sub]) return sub;
        UIView *deeper = [self diagLocateAccessoryByRelaxedGeometryFromView:sub topContainer:topContainer includeHidden:includeHidden];
        if (deeper) return deeper;
    }
    return nil;
}

/// Relaxed geometry: bottom-anchored, ≥50% wide, height 1–160pt.
/// The 160pt ceiling matches the v17 bottom sweep; the 1pt floor
/// keeps a collapsed empty bar in range. A full-size content
/// container is excluded, and the tab bar itself is never a match.
- (BOOL)diagViewLooksLikeAccessoryRelaxedGeometry:(UIView *)view inContainer:(UIView *)container {
    if ([view isKindOfClass:[UITabBar class]]) return NO;
    if (fabs(view.bounds.size.width - container.bounds.size.width) < 1.0 &&
        fabs(view.bounds.size.height - container.bounds.size.height) < 1.0) return NO;
    CGRect frame = [self untransformedFrameOfView:view inContainer:container];
    CGFloat containerHeight = container.bounds.size.height;
    CGFloat bottomGap = containerHeight - CGRectGetMaxY(frame);
    if (bottomGap < -1.0 || bottomGap > 110.0) return NO;
    if (frame.size.height < 1.0 || frame.size.height > 160.0) return NO;
    if (frame.size.width < container.bounds.size.width * 0.5) return NO;
    return YES;
}

/// Read-only: does this subtree contain a UITabBar? Used only by
/// the diagnostic relaxed locator above, to reject tall wrappers
/// that contain both the accessory and the tab bar.
- (BOOL)diagSubtreeContainsTabBar:(UIView *)view {
    if (!view) return NO;
    if ([view isKindOfClass:[UITabBar class]]) return YES;
    for (UIView *sub in view.subviews) {
        if ([self diagSubtreeContainsTabBar:sub]) return YES;
    }
    return NO;
}

/// Heartbeat log for scroll-collapse (called from the 1s timer,
/// right after maintainScrollCollapse). It records the controller
/// pointer, getter, selected tab, main scroll view pointer,
/// scroll offset, and tab bar frame — the four fields that prove
/// whether scrolling collapses the bar. For 10s after a
/// foreground return it logs EVERY tick (a scroll test in that
/// window is then fully visible); afterwards it logs only on
/// change (controller / getter / tab / scroll view / offset moved
/// >20pt), so a healthy run stays quiet. It also logs the moment
/// the getter drops 2->1 (something rewrites it between rewires —
/// the plugin cannot hook UIKit's setter, so the evidence is
/// TIMING) and, while scrolling, a bottom-zone dump that catches
/// the ghosting (at most one dump per 3s, 1s within 10s after a
/// foreground return, only when the offset moved >100pt since the
/// last dump or the tab changed). This method only READS state —
/// the collapse itself is still the native minimise, exactly as
/// in v1.25 (the ninth pass switches the platters in
/// updatePlatterMinimize, a separate method below).
/// v1.26 (eleventh pass): the scroll view is picked by the
/// candidate tracker (trackedMainScrollViewWithCandidates), not
/// the old first-match finder — the tab can hold several
/// vertical scrollers and the first one is not necessarily the
/// list the user scrolls. Within 10s after a foreground return
/// the dump also fires once even when the offset never moves,
/// and the dump lists the candidates, so the next screenshot
/// shows which view the plugin is watching.
- (void)diagLogScrollHeartbeat {
    if (![NSThread isMainThread]) return;
    if (!self.enabled) return;
    if (![[self readStyle] isEqualToString:kStyleScrollCollapse]) return;
    if (![self isPortraitInterface]) return;
    if (![self refreshTabBarController]) {
        [self diagLog:@"HB NO live controller"];
        return;
    }
    UITabBarController *tabs = self.tabBarController;
    NSInteger getter = CodaGetTabBarMinimizeBehavior(tabs);
    NSInteger selected = tabs.selectedIndex;
    UIScrollView *scroll = nil;
    NSArray<UIScrollView *> *scrollCandidates = nil;
    // v1.26 (eleventh pass): the tracked view from the candidate
    // tracker — never the old first-match finder, which can
    // return a frozen view the user is not scrolling.
    scroll = [self trackedMainScrollViewWithCandidates:&scrollCandidates];
    NSUInteger scrollAddr = (NSUInteger)scroll;
    NSUInteger tabsAddr = (NSUInteger)tabs;
    CGRect tabBarFrame = tabs.tabBar.frame;
    BOOL tabBarHidden = CodaIsTabBarHidden(tabs);
    CGFloat offY = scroll.contentOffset.y;
    if (self.lastDiagGetter == 2 && getter == 1) {
        [self diagLog:@"HB getter RESET 2->1 sel=%ld offY=%.0f hid=%d tabBarY=%.0f tabBarH=%.0f",
            (long)selected, offY, (int)tabBarHidden,
            tabBarFrame.origin.y, tabBarFrame.size.height];
    }
    BOOL inFgWindow = (self.lastForegroundReturnTime > 0 &&
        (CFAbsoluteTimeGetCurrent() - self.lastForegroundReturnTime) <= 10.0);
    BOOL offYChanged = fabs(offY - self.lastDiagOffY) > 20.0;
    if (inFgWindow || tabsAddr != self.lastDiagTabsAddress || getter != self.lastDiagGetter ||
        selected != self.lastDiagSelectedIndex || scrollAddr != self.lastDiagScrollAddress || offYChanged) {
        [self diagLog:@"HB tabs=%p getter=%ld sel=%ld scroll=%p offY=%.0f tabBarY=%.0f tabBarH=%.0f hid=%d",
            tabs, (long)getter, (long)selected, scroll, offY,
            tabBarFrame.origin.y, tabBarFrame.size.height, (int)tabBarHidden];
        self.lastDiagTabsAddress = tabsAddr;
        self.lastDiagGetter = getter;
        self.lastDiagSelectedIndex = selected;
        self.lastDiagScrollAddress = scrollAddr;
        self.lastDiagOffY = offY;
    }
    // Scroll-time bottom dump (ghosting evidence). While the user
    // is scrolling in scroll-collapse mode, dump the bottom zone
    // so the log shows whether two bottom bars are stacked and
    // where the three tab buttons are. Bounded: only when the
    // offset moved >100pt since the last dump or the tab changed,
    // and at most one dump per 3s, so the ring is not flooded.
    // A tab change also dumps once — the before/after comparison
    // against the scroll dump is what proves the tap restores it.
    BOOL tabChanged = (selected != self.lastScrollDumpSel);
    BOOL offsetMoved = (!self.scrollDumpOffYKnown || fabs(offY - self.lastScrollDumpOffY) > 100.0);
    // v1.26 (ninth pass): within 10s after a foreground return
    // the cooldown is 1s (not 3s), so a fast scroll logs several
    // dumps and the ghosting moment is visible instead of
    // scrolling out of the 40-line window.
    // v1.26 (eleventh pass): within 10s after a foreground
    // return, dump ONCE even when the offset never moves — the
    // 12:57 log had no dump at all (offY frozen at -121), so the
    // next screenshot could not show which view the plugin was
    // watching. The candidate lines inside the dump are that
    // evidence.
    BOOL forceAfterFG = (inFgWindow && !self.fgScrollDumpDone);
    BOOL cooldownOk = (CFAbsoluteTimeGetCurrent() - self.lastScrollDumpTime) > (inFgWindow ? 1.0 : 3.0);
    if (scroll && (tabChanged || offsetMoved || forceAfterFG) && cooldownOk) {
        [self diagLog:@"SCROLL DUMP offY=%.0f sel=%ld (ghost check)", offY, (long)selected];
        [self diagLogScrollCandidates:scrollCandidates];
        [self diagLogBottomZoneDump];
        self.lastScrollDumpTime = CFAbsoluteTimeGetCurrent();
        self.lastScrollDumpOffY = offY;
        self.scrollDumpOffYKnown = YES;
        self.lastScrollDumpSel = selected;
        self.fgScrollDumpDone = YES;
    }
}

/// 0.35s later, log whether a capsule tap actually opened Now
/// Playing (and what is on top if it did not). The class names
/// tell a Now Playing sheet apart from any other modal. Runs
/// only after a trigger returned YES; a failed tap is already
/// logged with the bottom-zone dump.
- (void)scheduleNowPlayingVerify {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        UIViewController *top = [strongSelf topViewController];
        UITabBarController *tabs = strongSelf.tabBarController;
        UIViewController *presented = tabs.presentedViewController;
        [strongSelf diagLog:@"TAP verify nowPlaying=%d top=%@ presented=%@",
            (int)(presented != nil),
            top ? CodaShortClassName([top class]) : @"-",
            presented ? CodaShortClassName([presented class]) : @"-"];
    });
}

#pragma mark - scrollCollapse maintenance (v8)

/// Keep .onScrollDown in force while the style is scrollCollapse
/// (v8 — the "works only once" fix). The app's own SwiftUI
/// re-render can reset the tab bar controller's minimize behaviour
/// after the style was applied, so setting it once is not enough:
/// the 1s heartbeat and every page appearance re-run this check.
/// Read-then-set: the runtime getter is consulted first, so an
/// already-correct value is never re-set. Other styles are left
/// alone here — applyCurrentStyle sets .never when switching to
/// them, and nothing re-applies .onScrollDown behind its back.
- (void)maintainScrollCollapse {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self maintainScrollCollapse]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;
    if (![[self readStyle] isEqualToString:kStyleScrollCollapse]) return;
    // v10: portrait only — never re-assert .onScrollDown in landscape.
    if (![self isPortraitInterface]) return;
    NSInteger current = CodaGetTabBarMinimizeBehavior(self.tabBarController);
    if (current != 2) {
        CodaSetTabBarMinimizeBehavior(self.tabBarController, 2); // OnScrollDown
    }
}

#pragma mark - Native-platter minimize (v1.26, ninth pass)

/// v1.26 (ninth pass): after a background return the SwiftUI
/// minimise wiring is dead — getter stays 2 (.onScrollDown) but
/// the two native platters never switch (11:57 log: offY=1333,
/// tabBarY=829, tabBarH=83, hid=0; SCROLL DUMP shows the 48x48
/// minimised capsule HIDDEN and the 378x62 full tab bar VISIBLE).
/// The plugin switches the two native platters itself, by scroll
/// direction, reusing the 1s heartbeat offset — no new timer, no
/// setTabBarHidden, no tab switch, no appearance cycle. This is
/// NOT the forbidden setTabBarHidden simulation: that call hides
/// the WHOLE tab bar (including the mini player) and changes the
/// style; switching platters only toggles the two views the
/// system itself toggles when it minimises — the minimised
/// capsule IS the native minimise, the mini player is untouched,
/// nothing is drawn by the plugin. Armed on foreground return,
/// cleared when a tab tap restores the native wiring or when the
/// native side moves the platters itself.
/// Rules (user-corrected): down-scroll accumulates, ≥24pt →
/// minimise; back at the top (offY <= 0) → expand; scrolling up
/// mid-list does NOTHING (no up-8pt restore — user: not needed);
/// a tab tap restores natively (not our job).
/// v1.26 (twelfth pass): hidden-states alone are NOT enough —
/// the 13:12 log proved the switch fires and the platters are
/// right (mini hid=0, full hid=1) while the UITabBar frame stays
/// 420x83, so its own glass still spans the full width.
/// Minimising also shrinks the tab bar frame to the capsule
/// rect (and the container wrapper with it); expanding restores
/// the saved full frames. The heartbeat re-applies the frame
/// when the system layout resets it; if it will not stay shrunk
/// (3 consecutive re-applies) the fallback hides the tab bar's
/// own background layer instead. Still no setTabBarHidden.

/// Find the two native platters inside the tab bar: the small
/// minimised capsule (~48x48, < 25% of the tab bar width) and
/// the full tab bar (~378x62, > 50% of the tab bar width).
/// Relative widths, not absolute points, so it holds on any
/// device width. Class match is by suffix, and BOTH platter
/// class names must be accepted: the minimised capsule is
/// "UIKit._UITabBarPlatterView" (48x48) while the full tab bar
/// is "UIKit._UITabBarItemPlatterView" (378x62) — the capsule
/// lacks the "Item" in the middle, so a single
/// "_UITabBarItemPlatterView" suffix misses it entirely.
/// (12:41 log, v1.26 redo 9: "PLATTER not found min=0 full=1"
/// while the dump showed the 48x48 _UITabBarPlatterView right
/// there — that one-line miss was the whole bug.) The
/// ContentView/BadgeContainerView children end in "ContentView"
/// / "BadgeContainerView", so the two exact suffixes do not
/// match them. Bounded walk (500 nodes);
/// collects ALL matches into the arrays (ghosting can stack two
/// full bars).
- (void)findPlattersInView:(UIView *)view tabBarWidth:(CGFloat)tabBarWidth
                 minimized:(NSMutableArray<UIView *> *)minimized
                      full:(NSMutableArray<UIView *> *)full
                 remaining:(NSInteger *)remaining {
    if (!view || *remaining <= 0 || tabBarWidth <= 0) return;
    for (UIView *sub in view.subviews) {
        if (*remaining <= 0) return;
        (*remaining)--;
        NSString *subCls = NSStringFromClass([sub class]);
        if ([subCls hasSuffix:@"_UITabBarPlatterView"] ||
            [subCls hasSuffix:@"_UITabBarItemPlatterView"]) {
            CGFloat w = sub.bounds.size.width;
            if (w < tabBarWidth * 0.25) [minimized addObject:sub];
            else if (w > tabBarWidth * 0.5) [full addObject:sub];
        }
        [self findPlattersInView:sub tabBarWidth:tabBarWidth minimized:minimized full:full remaining:remaining];
    }
}

/// Put the native bar back to its expanded state (minimised
/// capsule hidden, full tab bar visible). Called from
/// restoreStockBar, so every style switch / rotation / re-apply
/// starts from a clean expanded bar. Only touches the two
/// platters; never calls setTabBarHidden. Resets the tracking
/// (offset baseline, down accumulator, state-known) so the next
/// heartbeat re-baselines instead of mistaking the restore for
/// a native move. Does NOT clear platterWiringBroken — switching
/// styles does not re-render the minimise wiring, so a return
/// to scroll-collapse after a background return is still broken
/// until a tab tap.
- (void)restorePlattersToExpanded {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar) return;
    NSMutableArray<UIView *> *minis = [NSMutableArray array];
    NSMutableArray<UIView *> *fulls = [NSMutableArray array];
    NSInteger remaining = 500;
    [self findPlattersInView:tabs.tabBar tabBarWidth:tabs.tabBar.bounds.size.width
                   minimized:minis full:fulls remaining:&remaining];
    BOOL changed = NO;
    for (UIView *v in minis) {
        if (!v.hidden) { v.hidden = YES; v.alpha = 1.0; changed = YES; }
    }
    for (UIView *v in fulls) {
        if (v.hidden || v.alpha < 1.0) { v.hidden = NO; v.alpha = 1.0; changed = YES; }
    }
    if (changed) [self diagLog:@"PLATTER restored expanded"];
    // v1.26 (twelfth pass): also restore the frames the shrink
    // changed (tab bar + wrapper + mini platter) and unhide the
    // background layer if the stuck-frame fallback hid it. No-op
    // when nothing was ever shrunk (full frames unknown).
    [self setPlatterFramesMinimized:NO minis:minis logPrefix:@"restore"];
    if (self.platterTabBarBackgroundHidden) [self hideTabBarBackgroundView:NO];
    self.platterFrameReapplyStreak = 0;
    // Neutralise any in-flight switch animation so its completion
    // cannot re-hide a platter after this restore.
    self.platterSwitchGeneration++;
    self.platterStateKnown = NO;
    self.platterLastOffYKnown = NO;
    self.platterDownAccum = 0;
}

/// Per-heartbeat driver (1s timer, right after
/// diagLogScrollHeartbeat). Only runs in scroll-collapse +
/// portrait while the wiring is known broken (armed on
/// foreground return). Tracks the scroll offset: down-scroll
/// accumulates (≥24pt → minimise); back at the top (offY <= 0)
/// → expand; scrolling up mid-list does nothing (user: no
/// up-8pt restore). A tab change means the native wiring is
/// back — stand down immediately.
- (void)updatePlatterMinimize {
    if (![NSThread isMainThread]) return;
    if (!self.enabled) return;
    if (![self refreshTabBarController]) return;
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar) return;
    NSString *style = [self readStyle];
    NSInteger selected = tabs.selectedIndex;
    // Track the selected tab in every style, so a tab tap in
    // another style is recorded — not mistaken for a wiring
    // restore when the user comes back to scroll-collapse. A
    // tab tap restores the native wiring (user-confirmed) only
    // when it happens while in scroll-collapse.
    if (self.platterLastSelectedIndex != -1 && selected != self.platterLastSelectedIndex &&
        [style isEqualToString:kStyleScrollCollapse] &&
        [self.platterLastSelectedStyle isEqualToString:kStyleScrollCollapse]) {
        self.platterWiringBroken = NO;
        self.platterStateKnown = NO;
        [self diagLog:@"PLATTER tab changed sel=%ld, native wiring back", (long)selected];
        // v1.26 (twelfth pass): yield the frames too — a tab tap
        // hands the bar back to the native side, so a
        // plugin-shrunk frame must not linger under the native
        // expanded platters.
        if (self.platterMinimizedByPlugin) {
            NSMutableArray<UIView *> *tabMinis = [NSMutableArray array];
            NSMutableArray<UIView *> *tabFulls = [NSMutableArray array];
            NSInteger tabRemaining = 500;
            [self findPlattersInView:tabs.tabBar tabBarWidth:tabs.tabBar.bounds.size.width
                           minimized:tabMinis full:tabFulls remaining:&tabRemaining];
            [self setPlatterFramesMinimized:NO minis:tabMinis logPrefix:@"tab"];
            if (self.platterTabBarBackgroundHidden) [self hideTabBarBackgroundView:NO];
            self.platterFrameReapplyStreak = 0;
            self.platterMinimizedByPlugin = NO;
        }
        self.platterLastSelectedIndex = selected;
        self.platterLastSelectedStyle = style;
        return;
    }
    self.platterLastSelectedIndex = selected;
    self.platterLastSelectedStyle = style;
    if (![style isEqualToString:kStyleScrollCollapse]) return;
    if (![self isPortraitInterface]) return;
    if (!self.platterWiringBroken) return;
    // v1.26 (eleventh pass): use the heartbeat's tracked view
    // (picked by the candidate tracker in the same tick) — never
    // the old first-match finder, which can return a frozen view
    // the user is not scrolling. If the tracker switched views
    // this tick, re-baseline AND credit the movement that proved
    // the new view, so the drag that revealed it still counts
    // toward the 24pt instead of being lost to the re-baseline.
    UIScrollView *scroll = self.trackedScrollView ?: [self mainScrollViewForSelectedTab];
    if (!scroll) return;
    CGFloat offY = scroll.contentOffset.y;
    if (self.trackedScrollChanged || !self.platterLastOffYKnown) {
        self.platterLastOffY = offY;
        self.platterLastOffYKnown = YES;
        self.trackedScrollChanged = NO;
        if (self.trackedScrollSwitchDelta > 0) {
            self.platterDownAccum += self.trackedScrollSwitchDelta;
            self.trackedScrollSwitchDelta = 0;
            if (self.platterDownAccum >= 24.0) {
                [self applyPlatterStateMinimized:YES offY:offY reason:@"down"];
            }
        }
        return; // baseline tick — record, don't switch yet
    }
    CGFloat delta = offY - self.platterLastOffY;
    self.platterLastOffY = offY;
    if (delta > 0) {
        self.platterDownAccum += delta;
        if (self.platterDownAccum >= 24.0) {
            [self applyPlatterStateMinimized:YES offY:offY reason:@"down"];
        }
    } else {
        // Direction changed or at rest: the down run is over.
        self.platterDownAccum = 0;
        // Back at the top → expand. Scrolling up mid-list does
        // nothing (user: no up-8pt restore).
        if (offY <= 0) {
            [self applyPlatterStateMinimized:NO offY:offY reason:@"top"];
        }
    }
}

/// Decide and apply one platter state. Reads the current
/// hidden states, stands down if the native side moved them
/// (the wiring is alive again), and crossfades to the desired
/// state otherwise. Both-visible is the ghosting state the user
/// reported — the native side is not keeping the platters
/// exclusive, so the desired state wins (no stand-down there).
- (void)applyPlatterStateMinimized:(BOOL)minimized offY:(CGFloat)offY reason:(NSString *)reason {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar) return;
    NSMutableArray<UIView *> *minis = [NSMutableArray array];
    NSMutableArray<UIView *> *fulls = [NSMutableArray array];
    NSInteger remaining = 500;
    [self findPlattersInView:tabs.tabBar tabBarWidth:tabs.tabBar.bounds.size.width
                   minimized:minis full:fulls remaining:&remaining];
    if (minis.count == 0 || fulls.count == 0) {
        if (!self.platterNotFoundLogged) {
            self.platterNotFoundLogged = YES;
            [self diagLog:@"PLATTER not found min=%lu full=%lu",
                (unsigned long)minis.count, (unsigned long)fulls.count];
        }
        return;
    }
    BOOL miniVisible = NO, fullVisible = NO;
    for (UIView *v in minis) if (!v.hidden) miniVisible = YES;
    for (UIView *v in fulls) if (!v.hidden) fullVisible = YES;
    if (!miniVisible && !fullVisible) return; // both hidden — leave it alone
    if (miniVisible && fullVisible) {
        // GHOSTING: both visible at once. The native side is not
        // keeping them exclusive, so force the desired state.
        [self switchPlatters:minis fulls:fulls minimized:minimized offY:offY reason:@"ghost"];
        return;
    }
    BOOL currentMinimized = miniVisible; // exactly one visible: mini visible → minimized
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (self.platterStateKnown && now >= self.platterSwitchUntil &&
        currentMinimized != self.platterMinimizedByPlugin) {
        // The native side moved the platters on its own — the
        // wiring is alive again; stand down and let it drive.
        self.platterWiringBroken = NO;
        self.platterStateKnown = NO;
        [self diagLog:@"PLATTER native moved, standing down"];
        // v1.26 (twelfth pass): align the frames with the state
        // the native side just chose, so a plugin-shrunk frame
        // does not linger under native-expanded platters (or
        // vice versa).
        [self setPlatterFramesMinimized:currentMinimized minis:minis logPrefix:@"native"];
        if (!currentMinimized && self.platterTabBarBackgroundHidden) [self hideTabBarBackgroundView:NO];
        self.platterFrameReapplyStreak = 0;
        self.platterMinimizedByPlugin = currentMinimized;
        return;
    }
    if (currentMinimized == minimized) {
        self.platterMinimizedByPlugin = minimized;
        self.platterStateKnown = YES;
        return; // already in the desired state
    }
    [self switchPlatters:minis fulls:fulls minimized:minimized offY:offY reason:reason];
}

/// Crossfade the two platters to the desired state (0.25s, the
/// native minimise animation length; BeginFromCurrentState so a
/// reversal mid-animation is smooth, AllowUserInteraction so
/// scrolling is never blocked). hidden flips only in the
/// completion, guarded by a generation counter so a stale
/// completion from an older switch cannot override a newer one.
/// platterSwitchUntil covers the 0.25s window so a heartbeat
/// tick inside it never mistakes the transition for a native move.
- (void)switchPlatters:(NSArray<UIView *> *)minis fulls:(NSArray<UIView *> *)fulls
             minimized:(BOOL)minimized offY:(CGFloat)offY reason:(NSString *)reason {
    self.platterSwitchGeneration++;
    NSInteger gen = self.platterSwitchGeneration;
    self.platterSwitchUntil = CFAbsoluteTimeGetCurrent() + 0.35;
    NSArray<UIView *> *show = minimized ? minis : fulls;
    NSArray<UIView *> *hide = minimized ? fulls : minis;
    for (UIView *v in show) { v.hidden = NO; v.alpha = 0.0; }
    [self diagLog:@"PLATTER switch to %@ offY=%.0f (%@)",
        minimized ? @"minimized" : @"expanded", offY, reason];
    self.platterMinimizedByPlugin = minimized;
    self.platterStateKnown = YES;
    // v1.26 (twelfth pass): shrink the tab bar frame to the
    // capsule too (hidden-states alone leave the 420x83 glass
    // spanning the full width — 13:12 log). Save the full frames
    // first (only when currently expanded), then change frames
    // inside the same 0.25s animation as the alpha crossfade.
    [self savePlatterFullFramesWithMinis:minis];
    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:0.25 delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        for (UIView *v in show) v.alpha = 1.0;
        for (UIView *v in hide) v.alpha = 0.0;
        [weakSelf setPlatterFramesMinimized:minimized minis:minis logPrefix:minimized ? @"->min" : @"->exp"];
    } completion:^(BOOL finished) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (gen != strongSelf.platterSwitchGeneration) return;
        for (UIView *v in hide) { v.hidden = YES; v.alpha = 1.0; }
        for (UIView *v in show) { v.alpha = 1.0; }
    }];
}

/// v1.26 (twelfth pass): frame shrink for the platter
/// minimize. Hidden-states alone leave the UITabBar frame at
/// 420x83 — its own glass still spans the full width (13:12
/// log) — so minimising also shrinks the tab bar frame to the
/// minimised capsule's rect, and the container wrapper with it.

/// Nearest ancestor of the tab bar whose class is the iOS 26
/// tab-bar container wrapper. Nil when the hierarchy has no
/// wrapper (then only the tab bar frame is shrunk).
- (UIView *)platterTabBarWrapperView {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar) return nil;
    UIView *v = tabs.tabBar.superview;
    while (v && v != tabs.view) {
        if ([NSStringFromClass([v class]) hasSuffix:@"TabBarContainerWrapperView"]) return v;
        v = v.superview;
    }
    return nil;
}

/// Save the full frames once, before the first shrink, so
/// expanding can restore exactly what was there. Only captures
/// while the bar is expanded (tab bar at full width); saving a
/// shrunk frame as "full" would corrupt the restore. Re-saves
/// when the width changed (rotation moved to a new width).
/// platterMiniTargetFrame is the capsule rect in tabs.view
/// coords — stable whatever the tab bar's current frame is, so
/// the minimise target never drifts if the system resets the
/// platter frame without resetting the tab bar frame.
- (void)savePlatterFullFramesWithMinis:(NSArray<UIView *> *)minis {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar || !tabs.tabBar.superview || !tabs.view) return;
    CGFloat fullW = tabs.tabBar.superview.bounds.size.width;
    if (tabs.tabBar.frame.size.width < fullW * 0.5) return;
    if (self.platterTabBarFullFrameKnown &&
        fabs(self.platterTabBarFullFrame.size.width - tabs.tabBar.frame.size.width) < 1.0) return;
    self.platterTabBarFullFrame = tabs.tabBar.frame;
    self.platterTabBarFullFrameKnown = YES;
    UIView *mini = nil;
    for (UIView *v in minis) { if (!v.hidden) { mini = v; break; } }
    if (!mini) mini = minis.firstObject;
    if (mini) {
        self.platterMiniFullFrame = mini.frame;
        self.platterMiniTargetFrame = [tabs.view convertRect:mini.frame fromView:tabs.tabBar];
        self.platterMiniFrameKnown = YES;
    }
    UIView *wrapper = [self platterTabBarWrapperView];
    if (wrapper) {
        self.platterWrapperFullFrame = wrapper.frame;
        self.platterWrapperClipsToBounds = wrapper.clipsToBounds;
        self.platterWrapperFullFrameKnown = YES;
    }
}

/// Set the tab bar / wrapper / minimised-platter frames for the
/// desired state. No animation here — the caller wraps it in
/// the 0.25s crossfade (switch) or calls it directly (restore /
/// heartbeat re-apply). Minimised: tab bar frame = the capsule
/// rect, mini platter frame = tab bar bounds (0,0,48,48),
/// wrapper frame = the same rect in tabs.view coords with
/// clipsToBounds off (the wrapper is a transparent container;
/// shrinking it must never clip the tab bar). Expanded: restore
/// the saved full frames. Logs one line when logPrefix is set
/// and a frame actually changed.
- (void)setPlatterFramesMinimized:(BOOL)minimized minis:(NSArray<UIView *> *)minis logPrefix:(NSString *)logPrefix {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar || !tabs.tabBar.superview || !tabs.view) return;
    UIView *mini = nil;
    for (UIView *v in minis) { if (!v.hidden) { mini = v; break; } }
    if (!mini) mini = minis.firstObject;
    UIView *wrapper = [self platterTabBarWrapperView];
    CGRect beforeTabBar = tabs.tabBar.frame;
    CGRect beforeWrapper = wrapper ? wrapper.frame : CGRectZero;
    if (minimized) {
        if (!mini) return;
        // Target capsule rect in tabs.view coords: the saved one
        // (captured while expanded), else the mini's current
        // rect — valid while the tab bar is full-width, which is
        // when the maintenance re-apply runs. Converting the
        // saved (21,7) natural mini frame from a shrunk tab bar
        // would double the offset, so never do that.
        CGRect targetInTabsView;
        if (self.platterMiniFrameKnown) {
            targetInTabsView = self.platterMiniTargetFrame;
        } else {
            targetInTabsView = [tabs.view convertRect:mini.frame fromView:tabs.tabBar];
        }
        if (targetInTabsView.size.width <= 0 || targetInTabsView.size.height <= 0) return;
        tabs.tabBar.frame = [tabs.tabBar.superview convertRect:targetInTabsView fromView:tabs.view];
        mini.frame = tabs.tabBar.bounds;
        if (wrapper) {
            wrapper.frame = [wrapper.superview convertRect:targetInTabsView fromView:tabs.view];
            wrapper.clipsToBounds = NO;
        }
    } else {
        if (self.platterTabBarFullFrameKnown) tabs.tabBar.frame = self.platterTabBarFullFrame;
        if (mini && self.platterMiniFrameKnown) mini.frame = self.platterMiniFullFrame;
        if (wrapper && self.platterWrapperFullFrameKnown) {
            wrapper.frame = self.platterWrapperFullFrame;
            wrapper.clipsToBounds = self.platterWrapperClipsToBounds;
        }
        // Expanding clears the stuck-frame fallback (background
        // back on) and the re-apply streak.
        if (self.platterTabBarBackgroundHidden) [self hideTabBarBackgroundView:NO];
        self.platterFrameReapplyStreak = 0;
    }
    if (logPrefix) {
        BOOL tabBarMoved = (beforeTabBar.origin.x != tabs.tabBar.frame.origin.x ||
                            beforeTabBar.origin.y != tabs.tabBar.frame.origin.y ||
                            beforeTabBar.size.width != tabs.tabBar.frame.size.width ||
                            beforeTabBar.size.height != tabs.tabBar.frame.size.height);
        BOOL wrapperMoved = wrapper && (beforeWrapper.origin.x != wrapper.frame.origin.x ||
                                        beforeWrapper.origin.y != wrapper.frame.origin.y ||
                                        beforeWrapper.size.width != wrapper.frame.size.width ||
                                        beforeWrapper.size.height != wrapper.frame.size.height);
        if (tabBarMoved || wrapperMoved) {
            [self diagLog:@"PLATTER frame %@ tabBar %@->%@ wrapper %@->%@",
                logPrefix,
                [self platterShortFrame:beforeTabBar], [self platterShortFrame:tabs.tabBar.frame],
                wrapper ? [self platterShortFrame:beforeWrapper] : @"-",
                wrapper ? [self platterShortFrame:wrapper.frame] : @"-"];
        }
    }
}

/// 1s heartbeat guard (timer, right after updatePlatterMinimize):
/// while the plugin holds the bar minimised, the system layout
/// can reset the tab bar frame to full width. Re-apply the
/// shrunk frame — only when it drifted back to full width,
/// never a blind write every tick. Skipped while a switch
/// animation is in flight, and once the background fallback is
/// in effect. After 3 consecutive re-applies the frame is stuck
/// (the system forces full width on every layout): hide the tab
/// bar's own background/glass layer instead, so only the 48x48
/// capsule shows, and log the actual frames so the next
/// screenshot shows where it stuck.
- (void)maintainPlatterFrames {
    if (![NSThread isMainThread]) return;
    if (!self.enabled) return;
    if (![[self readStyle] isEqualToString:kStyleScrollCollapse]) return;
    if (![self isPortraitInterface]) return;
    if (!self.platterMinimizedByPlugin || !self.platterStateKnown) return;
    if (!self.platterWiringBroken) return;
    if (CFAbsoluteTimeGetCurrent() < self.platterSwitchUntil) return;
    if (self.platterTabBarBackgroundHidden) return;
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar || !tabs.tabBar.superview) return;
    CGFloat fullW = tabs.tabBar.superview.bounds.size.width;
    if (tabs.tabBar.frame.size.width < fullW * 0.5) {
        if (self.platterFrameReapplyStreak > 0) self.platterFrameReapplyStreak = 0;
        return;
    }
    self.platterFrameReapplyStreak++;
    NSMutableArray<UIView *> *minis = [NSMutableArray array];
    NSMutableArray<UIView *> *fulls = [NSMutableArray array];
    NSInteger remaining = 500;
    [self findPlattersInView:tabs.tabBar tabBarWidth:tabs.tabBar.bounds.size.width
                   minimized:minis full:fulls remaining:&remaining];
    NSString *prefix = (self.platterFrameReapplyStreak <= 3)
        ? [NSString stringWithFormat:@"reapply streak=%ld", (long)self.platterFrameReapplyStreak] : nil;
    [self setPlatterFramesMinimized:YES minis:minis logPrefix:prefix];
    if (self.platterFrameReapplyStreak == 3) {
        UIView *wrapper = [self platterTabBarWrapperView];
        BOOL hidBg = [self hideTabBarBackgroundView:YES];
        if (hidBg) self.platterTabBarBackgroundHidden = YES;
        UIView *mini = minis.firstObject;
        [self diagLog:@"PLATTER frame stuck tabBar=%@ wrapper=%@ mini=%@ bg=%@",
            [self platterShortFrame:tabs.tabBar.frame],
            wrapper ? [self platterShortFrame:wrapper.frame] : @"-",
            mini ? [self platterShortFrame:mini.frame] : @"-",
            hidBg ? @"hidden" : @"notfound"];
    }
}

/// Hide / unhide the tab bar's own background/glass layer (the
/// full-width strip that stays visible even when the full
/// platter is hidden). Recursive bounded walk of the tab bar
/// subtree, skipping platter subtrees entirely — the capsule's
/// own glass lives in the platter and is never touched. Returns
/// whether a background view was found.
- (BOOL)hideTabBarBackgroundView:(BOOL)hide {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.tabBar) return NO;
    NSInteger remaining = 300;
    BOOL found = [self hideTabBarBackgroundInView:tabs.tabBar hide:hide remaining:&remaining];
    if (found) self.platterTabBarBackgroundHidden = hide;
    return found;
}

- (BOOL)hideTabBarBackgroundInView:(UIView *)view hide:(BOOL)hide remaining:(NSInteger *)remaining {
    if (!view || *remaining <= 0) return NO;
    BOOL found = NO;
    for (UIView *sub in view.subviews) {
        if (*remaining <= 0) break;
        (*remaining)--;
        NSString *cls = NSStringFromClass([sub class]);
        if ([cls hasSuffix:@"_UITabBarPlatterView"] ||
            [cls hasSuffix:@"_UITabBarItemPlatterView"]) continue;
        if ([cls rangeOfString:@"Background"].location != NSNotFound) {
            sub.hidden = hide;
            found = YES;
            continue;
        }
        if ([self hideTabBarBackgroundInView:sub hide:hide remaining:remaining]) found = YES;
    }
    return found;
}

/// Compact "(x,y,w,h)" for the PLATTER frame log lines.
- (NSString *)platterShortFrame:(CGRect)frame {
    return [NSString stringWithFormat:@"(%.0f,%.0f,%.0f,%.0f)",
        frame.origin.x, frame.origin.y, frame.size.width, frame.size.height];
}

#pragma mark - Orientation (v10: portrait only)

/// YES when the app's interface is portrait. The plugin only
/// modifies the bottom bar in portrait (the fork's "竖屏时这样改，
/// 横屏不变"). The host window's aspect ratio is the primary
/// signal — it tracks the interface orientation on iPhone
/// reliably, including during rotation — with statusBarOrientation
/// as a cross-check.
- (BOOL)isPortraitInterface {
    UIWindow *window = [self hostWindow] ?: [self keyWindow];
    if (window) {
        CGSize size = window.bounds.size;
        if (size.width > 0 && size.height > 0) {
            return size.height >= size.width;
        }
    }
    UIInterfaceOrientation o = [UIApplication sharedApplication].statusBarOrientation;
    if (o == UIInterfaceOrientationLandscapeLeft ||
        o == UIInterfaceOrientationLandscapeRight) return NO;
    return YES;
}

/// Called on every orientation notification and every 1s heartbeat:
/// if the portrait/landscape state actually changed, reset first
/// (applyCurrentStyle tears the plugin UI down and restores the
/// native bar) and then re-apply for the new orientation. This is
/// what makes a rotation clean in both directions — landscape
/// leaves nothing behind to overlap when the phone comes back to
/// portrait, and portrait re-builds the row fresh.
- (void)handleOrientationIfChanged {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self handleOrientationIfChanged]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;
    BOOL portrait = [self isPortraitInterface];
    if (self.orientationKnown && portrait == self.lastKnownPortrait) return;
    self.lastKnownPortrait = portrait;
    self.orientationKnown = YES;
    [self applyCurrentStyle];
}

/// Orientation notifications land here; the actual work is in
/// handleOrientationIfChanged (which no-ops when nothing changed,
/// so face-up / face-down device rotations are free).
- (void)orientationDidChange:(NSNotification *)note {
    (void)note;
    [self handleOrientationIfChanged];
}

#pragma mark - Bar maintenance guards (v10)

/// Tear down the plugin's own bar row completely: remove the
/// full-screen host (and with it the three capsules), clear the
/// references and stop the Now Playing timer. Used by
/// restoreStockBar and by the heartbeat guard below.
- (void)removePluginBar {
    // v17: restore everything the bottom-region sweep hid (the
    // funnel every leave-Safari path goes through; restoreStockBar
    // calls this too, and setting alpha 1 twice is idempotent).
    [self restoreHiddenBottomViews];
    // v11: drop the stored host<->window constraints with the host,
    // so a later rebuild never re-activates a set bound to the old
    // window.
    if (self.barHostWindowConstraints) {
        [NSLayoutConstraint deactivateConstraints:self.barHostWindowConstraints];
        self.barHostWindowConstraints = nil;
    }
    [self.barHost removeFromSuperview];
    self.barHost = nil;
    self.barRow = nil;
    [self stopNowPlayingTimer];
}

/// Safari guard (1s heartbeat + every page appearance): while the
/// style is Safari in portrait, the native tab bar must stay hidden
/// and the accessory must stay alpha 0 — the app's own SwiftUI
/// re-render can un-hide the tab bar behind the plugin's back,
/// which is how the capsule and the native tab bar ended up
/// on screen together (v9 screenshots). If the row itself went
/// missing, rebuild it. refreshBarVisibility at the end keeps the
/// bar's z-order right (below any modal that is up, above the tab
/// bar otherwise); the bar itself is never hidden any more (v11),
/// so it is already there underneath when a modal dismisses.
- (void)maintainSafariBar {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self maintainSafariBar]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;
    if (![[self readStyle] isEqualToString:kStyleSafari]) return;
    if (![self isPortraitInterface]) return;
    UITabBarController *tabs = self.tabBarController;
    // v11: hide the tab bar UNCONDITIONALLY here. The old code only
    // set it when CodaIsTabBarHidden said NO, but that getter can
    // report YES while SwiftUI has re-rendered the bar back in, so
    // the bar stayed visible under the capsules. Setting hidden on
    // an already-hidden bar is a visual no-op.
    CodaSetTabBarHidden(tabs, YES);
    // v11: retry the accessory hide when it was never located.
    // On cold start hideAccessory runs before SwiftUI has rendered
    // the accessory, so accessoryView is nil — and the old guard
    // (accessoryView && alpha != 0) skipped the hide forever after
    // that. The accessory then appeared at alpha 1 right behind
    // the frosted capsule, and its title bled through as the ghost
    // "Re...scences" in the v10 screenshot. Retrying here (1s
    // heartbeat + every page appearance) hides it the moment it
    // renders.
    // v15: the guard also re-hides when the cached view is
    // DETACHED from the window. SwiftUI can rebuild the accessory
    // and keep the old view alive (the weak ref stays non-nil)
    // but off-window; the old `!accessoryView` test then skipped
    // the re-search forever and the new accessory sat at alpha 1
    // behind the capsules — that is the v10→v14 overlap. The
    // .window test is the same one hideAccessory already uses.
    if (!self.accessoryView || !self.accessoryView.window) {
        [self hideAccessory];
    } else if (self.accessoryView.alpha != 0) {
        self.accessoryView.alpha = 0;
    }
    if (!self.barHost) [self showBarRow];
    [self refreshBarVisibility];
    // v16: cold-start overlap — the steps above are piecemeal and
    // cannot recover when the cached accessoryView points at a
    // stale twin (in a window, so the v15 guard skips the
    // re-search) while the accessory actually on screen sits at
    // alpha 1. Rotation fixes it because restoreStockBar clears
    // the cache unconditionally and the portrait re-apply does a
    // fresh locate. Do the same here — but ONLY when overlap is
    // actually still visible after the maintain steps above, so
    // a healthy bar is never touched: clear the possibly-poisoned
    // cache (exactly what rotation gets from restoreStockBar)
    // and run the FULL Safari apply (hide tab bar + fresh
    // hideAccessory + showBarRow). 3s cooldown so a persistent
    // locate failure cannot re-apply on every heartbeat tick;
    // once the re-apply fixes it, the next tick sees no overlap
    // and does nothing.
    BOOL overlapStillVisible = [self tabBarLooksVisible:tabs] ||
        [self hasVisibleAccessoryInView:tabs.view topContainer:tabs.view];
    if (overlapStillVisible) {
        NSDate *now = [NSDate date];
        if (!self.lastSafariOverlapReapplyTime ||
            [now timeIntervalSinceDate:self.lastSafariOverlapReapplyTime] >= 3.0) {
            self.lastSafariOverlapReapplyTime = now;
            self.accessoryView = nil;
            [self applySafariStyle];
        }
    }
    // v17: bottom-region frame sweep (see the v17 header note).
    // The matcher above can miss the accessory; the sweep does
    // not need to recognise it — it hides, by frame alone, every
    // bottom-anchored short wide view under tabs.view. Runs last,
    // so it catches whatever the matcher-based steps missed.
    [self hideBottomChromeViews];
}

/// Leak guard (1s heartbeat + every page appearance): in any style
/// other than Safari — or in landscape — no plugin bar row may
/// exist. If one is on screen anyway (a row that survived a style
/// switch or a rotation), tear it down now instead of leaving it
/// overlapping the native tab bar.
- (void)removeLeakedPluginBarIfNeeded {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self removeLeakedPluginBarIfNeeded]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;
    if (!self.barHost) return;
    if (![[self readStyle] isEqualToString:kStyleSafari] || ![self isPortraitInterface]) {
        [self removePluginBar];
    }
}

#pragma mark - Stock bar restore (original / scrollCollapse)

- (void)restoreStockBar {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;

    // Show the native tab bar again (no-op where the API is absent).
    CodaSetTabBarHidden(tabs, NO);
    // Move the accessory back on-screen AND visible again (Safari
    // sets alpha 0; the transform is identity since v7).
    if (self.accessoryView) {
        self.accessoryView.transform = CGAffineTransformIdentity;
        self.accessoryView.alpha = 1.0;
        self.accessoryView = nil;
    }
    // v17: restore everything the bottom-region sweep hid.
    [self restoreHiddenBottomViews];
    // Remove our overlays (v10: the whole bar row, nothing left).
    // (The v8 scrollCollapse subtitle overlay is deleted entirely,
    // so there is no subtitle label to tear down here any more.)
    [self removePluginBar];
    // v1.26 (ninth pass): put the native platters back to expanded
    // (minimised capsule hidden, full tab bar visible), so every
    // style switch / rotation starts from a clean expanded bar.
    // Only touches the two platters; never calls setTabBarHidden.
    [self restorePlattersToExpanded];
}

#pragma mark - Safari style

- (void)applySafariStyle {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;

    // 1. Hide the native tab bar (iOS 26 public API, runtime lookup).
    if (!CodaIsTabBarHidden(tabs)) CodaSetTabBarHidden(tabs, YES);

    // 2. Hide the mini-player bottom accessory.
    [self hideAccessory];

    // 3. Show our three elements.
    [self showBarRow];

    // 4. Keep the Now Playing display fresh.
    [self startNowPlayingTimer];
    [self refreshNowPlaying];
}

/// Locate the mini-player bottom accessory inside tabBarController.view
/// and hide it IN PLACE with alpha 0 (v7 — never translate it
/// off-screen). The accessory stays exactly where it is: invisible,
/// but its frame and subviews are untouched, so its track-name
/// button is still on screen and can be hit-tested (the plugin's
/// own frame walk in openNowPlayingViaHitTest ignores alpha;
/// UIKit's hitTest would not). There is deliberately NO frosted
/// mask any more (v3): the fork hides the tab bar and simply does
/// not render the accessory, and the plugin mirrors that — hide
/// the tab bar + alpha 0 the accessory. A mask would only ever
/// show up as a grey strip under the capsules (the v2 bug), so if
/// the accessory cannot be located we do nothing and rely on the
/// tab-bar hiding.
- (void)hideAccessory {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;
    UIView *container = tabs.view;
    if (!container) return;

    // Re-use the already-located accessory instead of re-searching
    // (hideAccessory re-runs on every DidBecomeActive /
    // window-visible notification).
    UIView *already = self.accessoryView;
    if (already && already.window) {
        already.alpha = 0;
        return;
    }
    self.accessoryView = nil;

    UIView *found = [self locateAccessoryInView:container];
    if (found) {
        self.accessoryView = found;
        found.alpha = 0;
    }
    // If it cannot be located, do nothing: no mask. The tab bar is
    // already hidden above, and the accessory's chrome goes with it.
}

/// Recursive locate: walk the whole subtree of the tab bar
/// controller's view (the accessory may sit inside a wrapper, or
/// inside the tab bar itself). Geometry is checked against the
/// untransformed frame in container coordinates, so an accessory
/// that was already moved off-screen is still recognised.
/// v8: two passes — first skipping hidden views (the normal case),
/// then including them. The accessory — or an ancestor — can be
/// hidden while the tab bar is hidden, and a hidden accessory is
/// still the accessory: the reveal route unhides it before
/// hit-testing.
- (UIView *)locateAccessoryInView:(UIView *)container {
    if (!container || container.bounds.size.height <= 0) return nil;
    UIView *found = [self locateAccessoryFromView:container topContainer:container includeHidden:NO];
    if (found) return found;
    return [self locateAccessoryFromView:container topContainer:container includeHidden:YES];
}

- (UIView *)locateAccessoryFromView:(UIView *)view topContainer:(UIView *)topContainer includeHidden:(BOOL)includeHidden {
    for (UIView *sub in view.subviews) {
        if (!includeHidden && sub.hidden) continue;
        // v9: NEVER descend into the tab bar. Its background view
        // matches the accessory's geometry (bottom-anchored,
        // ~50pt tall, full width) and used to be returned instead
        // of the real accessory — which put the scrollCollapse
        // subtitle over the tab bar's 探索 item (v8 bug).
        if ([sub isKindOfClass:[UITabBar class]]) continue;
        if ([self viewLooksLikeAccessory:sub inContainer:topContainer]) return sub;
        UIView *deeper = [self locateAccessoryFromView:sub topContainer:topContainer includeHidden:includeHidden];
        if (deeper) return deeper;
    }
    return nil;
}

/// A view's untransformed frame in container coordinates. `center`
/// is transform-independent, so this still matches a view that was
/// already moved off-screen by a transform (the v2 re-search bug).
- (CGRect)untransformedFrameOfView:(UIView *)view inContainer:(UIView *)container {
    UIView *superview = view.superview;
    if (!superview) return view.frame;
    CGPoint centerInContainer = [superview convertPoint:view.center toView:container];
    return CGRectMake(centerInContainer.x - view.bounds.size.width / 2.0,
                      centerInContainer.y - view.bounds.size.height / 2.0,
                      view.bounds.size.width,
                      view.bounds.size.height);
}

- (BOOL)viewLooksLikeAccessory:(UIView *)view inContainer:(UIView *)container {
    if (![self viewLooksLikeAccessoryGeometry:view inContainer:container]) return NO;
    // v9: a geometry match must also have mini-player CONTENT in
    // its subtree — cover art (UIImageView) or a text label. The
    // mini player always has both; a tab-bar background view,
    // a toolbar or a banner has neither. This is what keeps the
    // finder from returning a bare chrome view.
    NSInteger budget = 300;
    if (![self subtreeContainsImageOrLabel:view remaining:&budget]) return NO;
    // Prefer SwiftUI hosting views, but accept any view matching geometry.
    return YES;
}

/// Geometry half of viewLooksLikeAccessory, without the content
/// check. (v18: the tap-to-open geometry fallback uses this —
/// on cold start the accessory is an empty bar with no cover or
/// title, so the content check fails, but its geometry is still
/// the mini-player's geometry.)
- (BOOL)viewLooksLikeAccessoryGeometry:(UIView *)view inContainer:(UIView *)container {
    if ([view isKindOfClass:[UITabBar class]]) return NO;
    // Skip the full-size content container.
    if (fabs(view.bounds.size.width - container.bounds.size.width) < 1.0 &&
        fabs(view.bounds.size.height - container.bounds.size.height) < 1.0) return NO;
    CGRect frame = [self untransformedFrameOfView:view inContainer:container];
    CGFloat containerHeight = container.bounds.size.height;
    // Bottom-anchored: its bottom edge is near the container bottom
    // (within the tab bar + accessory zone, ~130pt).
    CGFloat bottomGap = containerHeight - CGRectGetMaxY(frame);
    if (bottomGap < -1.0 || bottomGap > 130.0) return NO;
    // Mini-player height is roughly 40–70pt (v8: widened to 30–80
    // so a minimized or differently-sized accessory is still found).
    if (frame.size.height < 30.0 || frame.size.height > 80.0) return NO;
    if (frame.size.width < container.bounds.size.width * 0.5) return NO;
    return YES;
}

/// Bounded subtree search for mini-player content: a cover-art
/// image view (>= 20pt wide) or a text label. Used by the
/// accessory finder so a bare background/toolbar view can never
/// be mistaken for the mini player.
- (BOOL)subtreeContainsImageOrLabel:(UIView *)view remaining:(NSInteger *)remaining {
    if (!view || *remaining <= 0) return NO;
    (*remaining)--;
    if ([view isKindOfClass:[UIImageView class]] && view.bounds.size.width >= 20.0) return YES;
    if ([view isKindOfClass:[UILabel class]] && ((UILabel *)view).text.length > 1) return YES;
    for (UIView *sub in view.subviews) {
        if ([self subtreeContainsImageOrLabel:sub remaining:remaining]) return YES;
    }
    return NO;
}

/// v18: geometry-only accessory locate, for the tap-to-open reveal
/// route on cold start with nothing playing. The content-check
/// locator (locateAccessoryInView) needs cover art or a title label
/// in the accessory's subtree; on cold start the accessory is an
/// empty bar — no cover, no title — so the content check fails and
/// every tap route dies (they all go through locateAccessoryInView
/// / ensureAccessoryView). This fallback matches geometry only
/// (same rules as viewLooksLikeAccessoryGeometry, same UITabBar-
/// subtree skip so the tab-bar background can never be returned),
/// plus one safety check that needs no content: the view must
/// contain a UIControl or a UITapGestureRecognizer somewhere in
/// its subtree — the accessory's track area is tappable in the
/// official app (that is what the tap has to trigger), while a
/// bare background/toolbar/chrome view has neither. Two passes
/// like the main locator (visible first, then including hidden —
/// the accessory is alpha 0 in Safari mode). Used ONLY in the
/// reveal route, never in playback control: a wrong view there
/// would press the wrong button.
- (UIView *)locateAccessoryByGeometryInView:(UIView *)container {
    if (!container || container.bounds.size.height <= 0) return nil;
    UIView *found = [self locateAccessoryByGeometryFromView:container topContainer:container includeHidden:NO];
    if (found) return found;
    return [self locateAccessoryByGeometryFromView:container topContainer:container includeHidden:YES];
}

- (UIView *)locateAccessoryByGeometryFromView:(UIView *)view topContainer:(UIView *)topContainer includeHidden:(BOOL)includeHidden {
    for (UIView *sub in view.subviews) {
        if (!includeHidden && sub.hidden) continue;
        // Same skip as the main locator: never descend into the
        // tab bar — its background matches the geometry.
        if ([sub isKindOfClass:[UITabBar class]]) continue;
        if ([self viewLooksLikeAccessoryGeometry:sub inContainer:topContainer] &&
            [self subtreeContainsControlOrTapGesture:sub]) return sub;
        UIView *deeper = [self locateAccessoryByGeometryFromView:sub topContainer:topContainer includeHidden:includeHidden];
        if (deeper) return deeper;
    }
    return nil;
}

/// Bounded subtree search for something tappable: a UIControl or a
/// UITapGestureRecognizer. The accessory's track area is tappable
/// (that is what the reveal route has to trigger); a bare
/// background/toolbar view has neither, so this keeps the
/// geometry-only fallback from returning chrome. No content
/// (cover/title) is needed — an empty accessory on cold start is
/// still tappable.
- (BOOL)subtreeContainsControlOrTapGesture:(UIView *)view {
    if (!view) return NO;
    NSInteger budget = 300;
    return [self subtreeContainsControlOrTapGesture:view remaining:&budget];
}

- (BOOL)subtreeContainsControlOrTapGesture:(UIView *)view remaining:(NSInteger *)remaining {
    if (!view || *remaining <= 0) return NO;
    (*remaining)--;
    if ([view isKindOfClass:[UIControl class]]) return YES;
    for (UIGestureRecognizer *gr in view.gestureRecognizers) {
        if ([gr isKindOfClass:[UITapGestureRecognizer class]] && gr.enabled) return YES;
    }
    for (UIView *sub in view.subviews) {
        if ([self subtreeContainsControlOrTapGesture:sub remaining:remaining]) return YES;
    }
    return NO;
}

/// v16: is there still a VISIBLE accessory-like view under
/// tabs.view? Detection for the cold-start overlap — the cached
/// accessoryView can point at a stale twin that is in a window
/// but is not the view on screen, so hideAccessory's cache check
/// never re-searches and the accessory actually on screen stays
/// at alpha 1. A scan for ANY visible accessory catches that
/// case. Same subtree and match as the locator (tabs.view only —
/// never the host window, the plugin's own barHost lives there;
/// never descend into the UITabBar subtree), but it only counts
/// a view that is effectively visible: alpha > 0, not hidden, in
/// a window, with no alpha-0 / hidden ancestor up to the
/// container. A hidden subtree is skipped entirely — nothing in
/// it can overlap.
- (BOOL)hasVisibleAccessoryInView:(UIView *)view topContainer:(UIView *)topContainer {
    for (UIView *sub in view.subviews) {
        if (sub.hidden) continue;
        if ([sub isKindOfClass:[UITabBar class]]) continue;
        if (sub.window && sub.alpha > 0 &&
            [self viewLooksLikeAccessory:sub inContainer:topContainer]) {
            BOOL effectivelyVisible = YES;
            for (UIView *ancestor = sub.superview;
                 ancestor && ancestor != topContainer;
                 ancestor = ancestor.superview) {
                if (ancestor.hidden || ancestor.alpha <= 0) {
                    effectivelyVisible = NO;
                    break;
                }
            }
            if (effectivelyVisible) return YES;
        }
        if ([self hasVisibleAccessoryInView:sub topContainer:topContainer]) return YES;
    }
    return NO;
}

/// v16: does the native tab bar still look visible? The
/// isTabBarHidden getter can lie after a SwiftUI re-render
/// (v11), so check the tab bar view itself too: in a window,
/// not hidden, alpha > 0, frame on screen.
- (BOOL)tabBarLooksVisible:(UITabBarController *)tabs {
    if (!CodaIsTabBarHidden(tabs)) return YES;
    UITabBar *bar = tabs.tabBar;
    if (!bar || !bar.window || bar.hidden || bar.alpha <= 0) return NO;
    UIWindow *window = bar.window;
    CGRect frameInWindow = [bar.superview convertRect:bar.frame toView:window];
    if (!CGRectIntersectsRect(frameInWindow, window.bounds)) return NO;
    return YES;
}

#pragma mark - Bottom-region frame sweep (v17)

/// v17: hide the native bottom chrome by FRAME, not by
/// recognition. The v9–v16 chain depends on the matcher
/// (viewLooksLikeAccessory) first recognising the accessory;
/// on cold start it can miss it (inside the skipped UITabBar
/// subtree, no cover/title loaded yet so the content check
/// fails, geometry outside the 30–80pt rules, or the stale
/// twin), and then the v16 detection — same matcher — misses
/// it too, so nothing ever re-hides it. This sweep does not
/// recognise anything: in Safari portrait it walks tabs.view
/// and hides, by frame alone, every bottom-anchored, short,
/// wide view — the tab bar, the accessory, or a wrapper
/// holding them. Only alpha 0 (never translate, never
/// removeFromSuperview). Called at the end of maintainSafariBar
/// (1s heartbeat + every page appearance), so a SwiftUI
/// rebuild is hidden again within one tick without needing to
/// be recognised. The matcher-based hideAccessory stays as
/// the locate path for the tap-to-open reveal route and the
/// accessibility playback controls; the sweep owns the visuals.
- (void)hideBottomChromeViews {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self hideBottomChromeViews]; });
        return;
    }
    UITabBarController *tabs = self.tabBarController;
    UIView *container = tabs ? tabs.view : nil;
    if (!container || container.bounds.size.height <= 0) return;
    if (!self.hiddenBottomViews) self.hiddenBottomViews = [NSMutableArray array];
    // 3000-node budget: a SwiftUI hierarchy is deep, and the
    // walk must never stall the main thread. The top level is
    // screened first (the worker hides matching children before
    // recursing), so the tab bar / accessory host are caught
    // even if the budget runs out inside the page content.
    NSInteger remaining = 3000;
    [self hideBottomChromeInView:container topContainer:container remaining:&remaining];
}

/// Recursive worker: at each level, first hide every matching
/// direct child, then recurse into the children that did not
/// match. Chrome is hidden with its whole subtree (no need to
/// descend into it); page content lives inside UIScrollViews,
/// which are never descended into and never hidden, so a list
/// cell sitting at the bottom of the screen is never touched.
- (void)hideBottomChromeInView:(UIView *)view topContainer:(UIView *)topContainer remaining:(NSInteger *)remaining {
    if (!view || *remaining <= 0) return;
    NSMutableArray<UIView *> *toDescend = nil;
    for (UIView *sub in view.subviews) {
        if (*remaining <= 0) break;
        (*remaining)--;
        // Never touch the plugin's own host (it lives in the
        // host window, not tabs.view — guard by pointer anyway).
        if (sub == self.barHost) continue;
        // Never descend into scroll views: page content.
        if ([sub isKindOfClass:[UIScrollView class]]) continue;
        if ([self isBottomChrome:sub inContainer:topContainer]) {
            // Only track views whose alpha actually changes, so
            // restore never resurrects a view that was already
            // invisible before the sweep saw it.
            if (sub.alpha != 0) {
                if (![self.hiddenBottomViews containsObject:sub]) {
                    [self.hiddenBottomViews addObject:sub];
                }
                sub.alpha = 0;
            }
            continue; // hidden with its subtree — do not descend
        }
        if (!toDescend) toDescend = [NSMutableArray array];
        [toDescend addObject:sub];
    }
    for (UIView *sub in toDescend) {
        if (*remaining <= 0) return;
        [self hideBottomChromeInView:sub topContainer:topContainer remaining:remaining];
    }
}

/// Frame-only chrome test, in container coordinates
/// (transform-independent, same helper as the locator): the
/// view's bottom edge sits near the container bottom (within
/// the tab bar + accessory zone, ~110pt), it is short enough
/// to be a bar rather than a content panel (≤ 160pt), and wide
/// enough to be chrome rather than a floating button (≥ 50% of
/// the container width). No content check, no class check, no
/// tab-bar-subtree skip — the tab bar itself IS bottom chrome
/// and is hidden here, which also hides anything nested inside
/// it (that is the point: the v9–v16 locator skipped the tab
/// bar subtree entirely and could never reach an accessory
/// nested there).
- (BOOL)isBottomChrome:(UIView *)view inContainer:(UIView *)container {
    if (!view || view == self.barHost) return NO;
    if ([view isKindOfClass:[UIScrollView class]]) return NO;
    CGRect frame = [self untransformedFrameOfView:view inContainer:container];
    CGFloat containerHeight = container.bounds.size.height;
    CGFloat bottomGap = containerHeight - CGRectGetMaxY(frame);
    if (bottomGap < -1.0 || bottomGap > 110.0) return NO;
    if (frame.size.height < 1.0 || frame.size.height > 160.0) return NO;
    if (frame.size.width < container.bounds.size.width * 0.5) return NO;
    return YES;
}

/// v17: restore every view the bottom-region sweep hid. Called
/// from restoreStockBar AND from removePluginBar (the funnel
/// every leave-Safari path goes through: style switch,
/// landscape, leaked-bar teardown) — setting alpha 1 twice is
/// idempotent, and the second call finds an empty list. Only
/// alpha is restored: the sweep only ever changed alpha, and
/// only views whose alpha actually changed are in the list.
- (void)restoreHiddenBottomViews {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self restoreHiddenBottomViews]; });
        return;
    }
    if (!self.hiddenBottomViews.count) return;
    for (UIView *v in self.hiddenBottomViews) {
        v.alpha = 1.0;
    }
    [self.hiddenBottomViews removeAllObjects];
}

#pragma mark - Bar row (three separate elements, beta2 design)

- (void)showBarRow {
    UIWindow *window = [self hostWindow];
    if (!window) return;
    if (!self.barHost) {
        CodaBarHostView *host = [[CodaBarHostView alloc] init];
        host.translatesAutoresizingMaskIntoConstraints = NO;
        self.barHost = host;

        UIView *row = [[CodaPassthroughView alloc] init];
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [host addSubview:row];
        self.barRow = row;
        host.barRow = row;

        // Left: round 推荐 button. Middle: player capsule. Right: round 音乐库.
        // Icons come from the running app's own tab bar (v4: Coda's
        // original icons); the SF Symbol names are only a fallback.
        UIView *home = [self circleButtonWithImage:[self tabBarItemImageAtIndex:0]
                                      fallbackName:@"house"
                                            action:@selector(homeButtonTapped:)];
        self.homeButton = (UIButton *)[home viewWithTag:1001];
        UIView *middle = [self buildMiddleCapsule];
        UIView *library = [self circleButtonWithImage:[self tabBarItemImageAtIndex:2]
                                         fallbackName:@"square.stack"
                                               action:@selector(libraryButtonTapped:)];
        self.libraryButton = (UIButton *)[library viewWithTag:1001];

        [row addSubview:home];
        [row addSubview:middle];
        [row addSubview:library];

        self.barRowBottomConstraint = [row.bottomAnchor constraintEqualToAnchor:host.bottomAnchor constant:-8];
        host.barRowBottomConstraint = self.barRowBottomConstraint;
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:kBarHorizontalMargin],
            [row.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-kBarHorizontalMargin],
            self.barRowBottomConstraint,
            [row.heightAnchor constraintEqualToConstant:kBarHeight],

            [home.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
            [home.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [home.widthAnchor constraintEqualToConstant:kSideButtonDiameter],
            [home.heightAnchor constraintEqualToConstant:kSideButtonDiameter],

            [middle.leadingAnchor constraintEqualToAnchor:home.trailingAnchor constant:kBarElementGap],
            [middle.trailingAnchor constraintEqualToAnchor:library.leadingAnchor constant:-kBarElementGap],
            [middle.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [middle.heightAnchor constraintEqualToConstant:kBarHeight],

            [library.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [library.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [library.widthAnchor constraintEqualToConstant:kSideButtonDiameter],
            [library.heightAnchor constraintEqualToConstant:kSideButtonDiameter],
        ]];
    }
    // v11: single-entry build. If the host is already installed in
    // THIS window, there is nothing to build — just refresh. The old
    // code fell through to the re-attach branch on every call, and
    // every call created and activated a FRESH set of host<->window
    // constraints; a cold-start window change could leave two sets
    // live at once and break the row's layout (side buttons pressed
    // onto the capsule, v10 screenshot).
    if (self.barHost && self.barHost.superview == window) {
        [self refreshTabButtons];
        [self refreshBarVisibility];
        return;
    }
    if (self.barHost.superview != window) {
        // Drop the previous host<->window set before attaching to
        // (possibly) a new window — stale constraints bound to the
        // old window must never survive a move.
        if (self.barHostWindowConstraints) {
            [NSLayoutConstraint deactivateConstraints:self.barHostWindowConstraints];
            self.barHostWindowConstraints = nil;
        }
        // Defense: a stale CodaBarHostView from an earlier install
        // path must never share the window with the new one. There
        // is only one manager and one host by construction, so any
        // other host view here is a leak — remove it.
        for (UIView *v in [window.subviews copy]) {
            if ([v isKindOfClass:[CodaBarHostView class]] && v != self.barHost) {
                [v removeFromSuperview];
            }
        }
        [window addSubview:self.barHost];
        self.barHostWindowConstraints = @[
            [self.barHost.leadingAnchor constraintEqualToAnchor:window.leadingAnchor],
            [self.barHost.trailingAnchor constraintEqualToAnchor:window.trailingAnchor],
            [self.barHost.topAnchor constraintEqualToAnchor:window.topAnchor],
            [self.barHost.bottomAnchor constraintEqualToAnchor:window.bottomAnchor],
        ];
        [NSLayoutConstraint activateConstraints:self.barHostWindowConstraints];
        [self.barHost setNeedsLayout];
        [self.barHost layoutIfNeeded];
    }
    [self refreshTabButtons];
    [self refreshBarVisibility];
}

/// The real tab-bar item image for a tab (index 0 = 推荐, 2 = 音乐库),
/// read from the running app's own UITabBar — this is Coda's original
/// icon. The 音乐库 glyph is a custom-drawn icon (the fork's
/// NavigationSymbol.library = "coda.library.stack", drawn by
/// LibraryStackIcon), NOT an SF Symbol, so systemImageNamed: can never
/// return it; guessing "square.stack" is visibly wrong. Reading the
/// tab bar's own image makes the icons Coda's originals by construction.
- (UIImage *)tabBarItemImageAtIndex:(NSInteger)index {
    UITabBarController *tabs = self.tabBarController;
    NSArray<UITabBarItem *> *items = tabs.tabBar.items;
    if (!items || index < 0 || index >= (NSInteger)items.count) return nil;
    return items[(NSUInteger)index].image;
}

/// A round glass button (49pt, icon only, no label), like Apple Music's
/// collapsed bar. `image` is the app's own tab-bar item image when
/// available (v4, see tabBarItemImageAtIndex:); the SF Symbol fallback
/// is only used when the tab bar has no image yet.
- (UIView *)circleButtonWithImage:(UIImage *)image
                     fallbackName:(NSString *)fallbackName
                           action:(SEL)action {
    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;

    UIVisualEffectView *glass =
        [[UIVisualEffectView alloc] initWithEffect:CodaGlassEffect()];
    glass.translatesAutoresizingMaskIntoConstraints = NO;
    glass.layer.cornerRadius = kSideButtonDiameter / 2.0;
    glass.layer.masksToBounds = YES;
    glass.layer.borderWidth = 0.5;
    glass.layer.borderColor = [UIColor separatorColor].CGColor;
    glass.userInteractionEnabled = NO;
    [container addSubview:glass];
    [NSLayoutConstraint activateConstraints:@[
        [glass.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [glass.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [glass.topAnchor constraintEqualToAnchor:container.topAnchor],
        [glass.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
    ]];

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.tag = 1001;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    if (image) {
        // The tab-bar image is already the right artwork (and size);
        // do NOT apply an SF Symbol configuration to it.
        [button setImage:image forState:UIControlStateNormal];
    } else {
        UIImage *fallback = fallbackName ? [UIImage systemImageNamed:fallbackName] : nil;
        UIImageSymbolConfiguration *config =
            [UIImageSymbolConfiguration configurationWithPointSize:kSideButtonIconSize
                                                            weight:UIImageSymbolWeightSemibold];
        [button setImage:[fallback imageByApplyingSymbolConfiguration:config]
                forState:UIControlStateNormal];
    }
    button.tintColor = [UIColor secondaryLabelColor];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [container addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [button.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [button.topAnchor constraintEqualToAnchor:container.topAnchor],
        [button.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
    ]];
    return container;
}

/// Middle player capsule: cover + title marquee + artist/album marquee
/// + play/pause. Gestures: pan (swipe up / left / right / tap).
- (UIView *)buildMiddleCapsule {
    UIVisualEffectView *capsule =
        [[UIVisualEffectView alloc] initWithEffect:CodaGlassEffect()];
    capsule.translatesAutoresizingMaskIntoConstraints = NO;
    capsule.layer.cornerRadius = kBarHeight / 2.0;
    capsule.layer.masksToBounds = YES;
    capsule.layer.borderWidth = 0.5;
    capsule.layer.borderColor = [UIColor separatorColor].CGColor;
    self.middleCapsule = capsule;

    UIView *content = [[UIView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [capsule.contentView addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:capsule.contentView.leadingAnchor constant:8],
        [content.trailingAnchor constraintEqualToAnchor:capsule.contentView.trailingAnchor constant:-8],
        [content.topAnchor constraintEqualToAnchor:capsule.contentView.topAnchor constant:3],
        [content.bottomAnchor constraintEqualToAnchor:capsule.contentView.bottomAnchor constant:-3],
    ]];
    self.miniContent = content;

    UIImageView *cover = [[UIImageView alloc] init];
    cover.translatesAutoresizingMaskIntoConstraints = NO;
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;
    cover.layer.cornerRadius = 6;
    cover.backgroundColor = [UIColor tertiarySystemFillColor];
    self.coverView = cover;
    [content addSubview:cover];

    CodaMarqueeLabel *title = [[CodaMarqueeLabel alloc]
        initWithFont:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]
           textColor:[UIColor labelColor]];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"未在播放";
    self.titleMarquee = title;

    CodaMarqueeLabel *subtitle = [[CodaMarqueeLabel alloc]
        initWithFont:[UIFont systemFontOfSize:11 weight:UIFontWeightRegular]
           textColor:[UIColor secondaryLabelColor]];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = @"Coda";
    self.subtitleMarquee = subtitle;

    UIView *texts = [[UIView alloc] init];
    texts.translatesAutoresizingMaskIntoConstraints = NO;
    [texts addSubview:title];
    [texts addSubview:subtitle];
    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:texts.leadingAnchor],
        [title.trailingAnchor constraintEqualToAnchor:texts.trailingAnchor],
        [title.topAnchor constraintEqualToAnchor:texts.topAnchor],
        [subtitle.leadingAnchor constraintEqualToAnchor:texts.leadingAnchor],
        [subtitle.trailingAnchor constraintEqualToAnchor:texts.trailingAnchor],
        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:1],
        [subtitle.bottomAnchor constraintEqualToAnchor:texts.bottomAnchor],
        [title.heightAnchor constraintEqualToConstant:19],
        [subtitle.heightAnchor constraintEqualToConstant:14],
    ]];
    [content addSubview:texts];

    UIButton *playPause = [UIButton buttonWithType:UIButtonTypeSystem];
    playPause.translatesAutoresizingMaskIntoConstraints = NO;
    [playPause setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    playPause.tintColor = [UIColor labelColor];
    [playPause addTarget:self action:@selector(playPauseTapped:) forControlEvents:UIControlEventTouchUpInside];
    [playPause setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    self.playPauseButton = playPause;
    [content addSubview:playPause];

    [NSLayoutConstraint activateConstraints:@[
        [cover.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [cover.centerYAnchor constraintEqualToAnchor:content.centerYAnchor],
        [cover.widthAnchor constraintEqualToConstant:kCoverSize],
        [cover.heightAnchor constraintEqualToConstant:kCoverSize],

        [texts.leadingAnchor constraintEqualToAnchor:cover.trailingAnchor constant:8],
        [texts.trailingAnchor constraintEqualToAnchor:playPause.leadingAnchor constant:-8],
        [texts.centerYAnchor constraintEqualToAnchor:content.centerYAnchor],

        [playPause.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [playPause.centerYAnchor constraintEqualToAnchor:content.centerYAnchor],
        [playPause.widthAnchor constraintEqualToConstant:36],
        [playPause.heightAnchor constraintEqualToConstant:36],
    ]];

    // Continuous drag: swipe up (haptic at threshold, commit on release),
    // horizontal swipe (track change), tap (open Now Playing).
    UIPanGestureRecognizer *pan =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleCapsulePan:)];
    pan.delegate = self;
    [capsule addGestureRecognizer:pan];

    // Tap: open Now Playing. A DEDICATED tap recognizer (v9) — the
    // pan's Ended branch used to infer a tap from "moved < 10pt",
    // but a UIPanGestureRecognizer never begins on a tap that
    // barely moves, so a real tap never reached openNowPlaying at
    // all (v5–v8 all fixed the code AFTER the tap, while the tap
    // itself never fired). The tap requires the pan to fail, so a
    // drag still goes to the pan and a tap fires on lift.
    // v9: the capsule long-press (style switcher) is DELETED at the
    // user's request, so there is no long-press left on the capsule.
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleCapsuleTap:)];
    tap.delegate = self;
    [tap requireGestureRecognizerToFail:pan];
    [capsule addGestureRecognizer:tap];

    return capsule;
}

/// Tap the middle capsule: open Now Playing. The tap point (window
/// coordinates) is threaded through so the reveal route can
/// hit-test the real native UI at the place the user touched.
- (void)handleCapsuleTap:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateEnded) return;
    UIView *capsule = self.middleCapsule;
    if (!capsule || !capsule.window) return;
    CGPoint pointInWindow = [tap locationInView:capsule.window];
    // v1.26 (eighth pass, diagnostic only): ONE log line per tap.
    // The outcome is logged by openNowPlayingAtPoint below, and
    // the verify line 0.35s later says whether Now Playing
    // actually opened. The tap path itself is untouched (v1.25).
    [self diagLog:@"TAP capsule fired at (%.0f,%.0f) style=%@ acc=%p",
        pointInWindow.x, pointInWindow.y, [self readStyle], self.accessoryView];
    [self openNowPlayingAtPoint:pointInWindow];
}

/// Open the plugin settings page (the "x插件" second-level menu) as
/// a modal sheet in its own navigation controller. Used as the
/// fallback when there is no Settings navigation stack to push onto
/// (pushPluginSettingsFromSettingsVC) and by the Settings entry
/// button when the Settings page cannot be found. The page has a
/// Done button (see CodaPluginSettingsViewController).
- (void)presentPluginSettingsModally {
    CodaPluginSettingsViewController *vc = [[CodaPluginSettingsViewController alloc] init];
    vc.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:vc
                                                      action:@selector(dismissSettingsPage)];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    UIViewController *top = [self topViewController];
    if (top) [top presentViewController:nav animated:YES completion:nil];
}

/// Push the plugin settings page onto the Settings page's navigation
/// stack (the "x插件" nav-bar button). Falls back to the modal
/// presentation when no navigation controller is available.
- (void)pushPluginSettingsFromSettingsVC:(UIViewController *)settingsVC {
    CodaPluginSettingsViewController *vc = [[CodaPluginSettingsViewController alloc] init];
    if (settingsVC.navigationController) {
        [settingsVC.navigationController pushViewController:vc animated:YES];
    } else {
        [self presentPluginSettingsModally];
    }
}

/// Topmost view controller in the key window, for presenting the picker.
/// Topmost view controller, for presenting the picker.
/// v24: searches ALL windows, preferring the key window — beta3
/// may present its UI in a non-key window (v7 already found beta3
/// presenting in its own window), so a key-window-only walk can
/// return a controller that is not in the window hierarchy and the
/// modal presentation silently does nothing.
- (UIViewController *)topViewController {
    UIWindow *key = [self keyWindow];
    UIViewController *fallback = nil;
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        UIViewController *vc = window.rootViewController;
        if (!vc) continue;
        while (vc.presentedViewController) vc = vc.presentedViewController;
        if (window == key) return vc;
        if (!fallback) fallback = vc;
    }
    return fallback;
}

#pragma mark - Settings-page entry (v3 nav-bar button, v7 detection)

/// Find the app's Settings page by recursively searching the view
/// controller hierarchy (presented + children). v3 only followed
/// presented/nav/tab, so it never reached the Settings page: the
/// Settings sheet's root is a UIHostingController wrapping a
/// NavigationStack, and the real Settings view lives in an INNER
/// UIHostingController inside that NavigationStack's own
/// UINavigationController (a CHILD of the sheet root), which the old
/// walker never descended into — so the button was never added at all.
/// v4 descends into children too. v7 searches ALL windows, not just
/// the key window (beta3 may present Settings in its own window).
- (UIViewController *)findSettingsViewController {
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        if (!window.rootViewController) continue;
        UIViewController *found =
            [self findSettingsViewControllerIn:window.rootViewController depth:0];
        if (found) return found;
    }
    return nil;
}

- (UIViewController *)findSettingsViewControllerIn:(UIViewController *)vc depth:(NSInteger)depth {
    if (!vc || depth > 10) return nil;
    if ([self isSettingsPageViewController:vc]) return vc;
    if (vc.presentedViewController) {
        UIViewController *found = [self findSettingsViewControllerIn:vc.presentedViewController depth:depth + 1];
        if (found) return found;
    }
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *found = [self findSettingsViewControllerIn:child depth:depth + 1];
        if (found) return found;
    }
    return nil;
}

/// Is this the app's Settings page? Accept any of several signals —
/// v3 required an exact navigationItem.title == "设置" AND a
/// HostingController class, which was too strict (the sheet root's
/// navigationItem.title is nil, so it never matched). A title
/// containing "设置" is enough; the three tabs are 推荐/探索/音乐库,
/// so nothing else in the app matches.
/// v6: beta3's Settings page is not found by title at all, so the
/// page's own rows are also accepted — a visible view containing
/// "杂项" or "关于" (settings rows that only exist on the Settings
/// page). The content search is bounded and only runs when the
/// title checks fail, so the poll cannot stall.
/// v7: beta3 STILL not found. Signals widened again — the row
/// vocabulary is now 账号 / 通用 / 退出登录 / 清除缓存 / 隐私 /
/// 检查更新 / 音乐账号 / 自动混音 / 自定义源 / 存储空间 / 同步设置 /
/// 开源 (labels + button titles + accessibility labels, budget
/// 5000), and a pushed list page (back button +
/// UITableView/UICollectionView) whose content is settings items
/// is also accepted. The back-button + list requirement is the
/// guard against false positives: 推荐/探索/音乐库 are root tabs
/// with no back button, so they can never match, and a
/// playlist/album page has no settings rows.
/// v15: beta3's Settings shape is now KNOWN (binary analysed:
/// SettingsView type identical to beta1, same file hash; only
/// AutoMix/RunLog sections added, form longer). The miss was not a
/// type change — it was dead keywords ("杂项"/"关于"/"版本号" occur
/// 0 times in both binaries) plus the 1000-node budget running out
/// on beta3's longer form. Keywords corrected (see
/// viewTextMatchesSettingsRow) and budget raised to 5000.
- (BOOL)isSettingsPageViewController:(UIViewController *)vc {
    if (!vc) return NO;
    NSString *navTitle = vc.navigationItem.title;
    if (navTitle && [navTitle containsString:@"设置"]) return YES;
    NSString *title = vc.title;
    if (title && [title containsString:@"设置"]) return YES;
    NSString *barTitle = vc.navigationController.navigationBar.topItem.title;
    if (barTitle && [barTitle containsString:@"设置"]) return YES;
    UIView *view = vc.view;
    if (view && view.window) {
        NSUInteger remaining = 5000;
        if ([self viewHierarchyContainsSettingsRow:view remaining:&remaining]) return YES;
        if ([self isPushedSettingsListPage:vc]) return YES;
    }
    return NO;
}

/// A pushed list page (has a back button, shows a table/collection)
/// whose content is settings items. Catches a Settings page whose
/// title does not say "设置" (beta3). The back button is the guard:
/// the three tabs are root pages with no back button, so they can
/// never match this signal.
- (BOOL)isPushedSettingsListPage:(UIViewController *)vc {
    UINavigationController *nav = vc.navigationController;
    if (!nav || nav.viewControllers.count < 2) return NO;
    if (nav.topViewController != vc) return NO;
    UIView *view = vc.view;
    if (!view || !view.window) return NO;
    if (![self viewHierarchyContainsList:view]) return NO;
    NSUInteger remaining = 5000;
    return [self viewHierarchyContainsSettingsRow:view remaining:&remaining];
}

/// Bounded search for a UITableView / UICollectionView in a subtree.
- (BOOL)viewHierarchyContainsList:(UIView *)view {
    if (!view) return NO;
    if ([view isKindOfClass:[UITableView class]] ||
        [view isKindOfClass:[UICollectionView class]]) return YES;
    for (UIView *sub in view.subviews) {
        if ([self viewHierarchyContainsList:sub]) return YES;
    }
    return NO;
}

/// Bounded search for a settings-row label in a view subtree.
/// Only the Settings page has these rows. Checks UILabel text,
/// UIButton titles AND accessibility labels (SwiftUI rows often
/// expose their text only through accessibility).
- (BOOL)viewHierarchyContainsSettingsRow:(UIView *)view remaining:(NSUInteger *)remaining {
    if (!view || *remaining == 0) return NO;
    (*remaining)--;
    if ([self viewTextMatchesSettingsRow:view]) return YES;
    for (UIView *sub in view.subviews) {
        if ([self viewHierarchyContainsSettingsRow:sub remaining:remaining]) return YES;
        if (*remaining == 0) return NO;
    }
    return NO;
}

/// Does this single view carry a settings-only row label?
/// v15: keywords corrected against BOTH binaries' raw strings.
/// "杂项" / "关于" / "版本号" occur 0 times in beta1 AND beta3 —
/// they are dead keywords that can never match, and were the
/// reason the v12/v13/v14 entry never appeared on beta3. The live
/// vocabulary (present in both binaries): 账号 / 通用 / 退出登录 /
/// 清除缓存 / 隐私 / 检查更新 / 音乐账号 / 自动混音 / 自定义源 /
/// 存储空间 / 同步设置 / 开源.
- (BOOL)viewTextMatchesSettingsRow:(UIView *)view {
    static NSArray<NSString *> *keywords = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keywords = @[@"账号", @"通用", @"退出登录", @"清除缓存", @"隐私",
                     @"检查更新", @"音乐账号", @"自动混音", @"自定义源",
                     @"存储空间", @"同步设置", @"开源"];
    });
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)view).text;
        if (t.length > 0) [texts addObject:t];
    }
    if ([view isKindOfClass:[UIButton class]]) {
        NSString *t = [((UIButton *)view) titleForState:UIControlStateNormal];
        if (t.length > 0) [texts addObject:t];
    }
    NSString *ax = view.accessibilityLabel;
    if (ax.length > 0) [texts addObject:ax];
    for (NSString *t in texts) {
        for (NSString *keyword in keywords) {
            if ([t containsString:keyword]) return YES;
        }
    }
    return NO;
}

/// Poll (1s) for the Settings page and make sure it carries an
/// "x插件" entry. A dylib cannot insert a row into the app's SwiftUI settings
/// list, so the nav-bar button is the closest "inside Coda's Settings"
/// entry point. The button is added to the LEFT side (the right side
/// already holds the sheet's "完成" button); existing items are never
/// clobbered, and if SwiftUI resets the nav item on a re-render the
/// next poll re-adds it. Runs in any bar style, so the user can switch
/// styles from Settings even when the bar is currently in the original
/// style — this is the main way back after switching to original.
/// v7: this poll is only the BACKUP. The main trigger is the
/// viewDidAppear swizzle (see CodaTweakInit): every page appearance
/// re-runs this check immediately, so the button appears the moment
/// the Settings page opens instead of up to 1s later. There is NO
/// floating pill any more (v7 — the user does not want one).
- (void)startSettingsEntryTimer {
    if (self.settingsEntryTimer) return;
    __weak typeof(self) weakSelf = self;
    self.settingsEntryTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                              repeats:YES
                                                                block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { [timer invalidate]; return; }
        [strongSelf refreshSettingsEntryButton];
        // v23: keep the two-finger long-press entry attached to
        // the current key window (recovers a window change).
        [strongSelf ensureTwoFingerLongPress];
        // v8 heartbeat: keep .onScrollDown in force while the style
        // is scrollCollapse (the app's re-render can reset it).
        [strongSelf maintainScrollCollapse];
        // v1.26 (eighth pass, diagnostic only): heartbeat log for
        // scroll-collapse (offset + getter + tab bar hidden +
        // frame, plus a bottom-zone dump while scrolling to catch
        // the ghosting). Read-only; the collapse itself is still
        // the native minimise, exactly as in v1.25.
        [strongSelf diagLogScrollHeartbeat];
        // v1.26 (ninth pass): native-platter minimize for
        // scroll-collapse. After a background return the SwiftUI
        // wiring is dead; switch the two native platters by
        // scroll direction (1s heartbeat offset — no new timer,
        // no setTabBarHidden, no tab switch).
        [strongSelf updatePlatterMinimize];
        // v1.26 (twelfth pass): keep the shrunk tab bar frame in
        // force while plugin-minimised — the system layout can
        // reset it to full width; re-apply only when it drifted.
        [strongSelf maintainPlatterFrames];
        // v10 heartbeat guards: orientation change (rotation),
        // the Safari bar staying in force, and a leaked bar row
        // in a non-Safari style being torn down.
        [strongSelf handleOrientationIfChanged];
        [strongSelf maintainSafariBar];
        [strongSelf removeLeakedPluginBarIfNeeded];
    }];
    // v1.26 (eleventh pass): this 1s timer must ALSO fire while
    // the user is dragging. scheduledTimer puts it in the DEFAULT
    // mode only, so during a drag (the run loop is in tracking
    // mode) neither the heartbeat nor the platter driver runs —
    // the plugin never sees the scroll at all. This file's own
    // v6 note diagnosed the same failure for the old 0.1s timer
    // ("never fired while the user was dragging ... a slow drag
    // never hid the tab bar"); the CommonModes change was lost
    // in a later revert to v1.25. Same timer, same 1s interval —
    // it just also fires in tracking mode.
    [[NSRunLoop mainRunLoop] addTimer:self.settingsEntryTimer forMode:NSRunLoopCommonModes];
}

/// v15 nav-bar fallback (see refreshSettingsEntryButton): the
/// controller path is the main entry, but on beta3 the Settings
/// page's NavigationStack can be hosted in a way the controller
/// walk misses, so this works from the VISIBLE navigation bar.
/// v13 had the same idea but set topItem.leftBarButtonItems,
/// which SwiftUI rebuilds from the view's toolbar state and can
/// wipe. v15 instead adds a UIButton "x插件" as a DIRECT SUBVIEW
/// of the nav bar (tag 9001, top-left): a subview of the bar is
/// not touched by SwiftUI's nav-item rebuilds. The button is
/// only added when the bar has no back button (a pushed page's
/// back chevron must never be covered — the controller path
/// handles pushed pages) and its topItem does not already carry
/// an "x插件" nav item. It is removed when the Settings page
/// closes or when the user navigates to a sub-page (back button
/// appears), so it never lingers on other pages.
- (UINavigationBar *)findSettingsNavBar {
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        if (!window.rootViewController) continue;
        UINavigationBar *bar = [self findNavigationBarWithSettingsTitleInView:window];
        if (bar) return bar;
    }
    // Title match failed: content match. Find a window whose
    // hierarchy contains settings rows (searched frontmost-first,
    // so a presented Settings sheet is found within budget) and
    // use its frontmost visible nav bar.
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        if (!window.rootViewController) continue;
        NSUInteger remaining = 5000;
        if (![self windowHierarchyContainsSettingsRow:window remaining:&remaining]) continue;
        UINavigationBar *bar = [self frontmostVisibleNavBarInView:window];
        if (bar) return bar;
    }
    return nil;
}

/// Recursive: find a visible UINavigationBar whose title says
/// "设置" (topItem.title, or a UILabel inside the bar showing
/// "设置" — SwiftUI's large-title label lives in the bar).
/// Bounded (5000 nodes) so the 1s poll cannot stall.
- (UINavigationBar *)findNavigationBarWithSettingsTitleInView:(UIView *)view {
    NSUInteger remaining = 5000;
    return [self findNavigationBarWithSettingsTitleInView:view remaining:&remaining];
}

- (UINavigationBar *)findNavigationBarWithSettingsTitleInView:(UIView *)view remaining:(NSUInteger *)remaining {
    if (!view || *remaining == 0) return nil;
    (*remaining)--;
    if ([view isKindOfClass:[UINavigationBar class]]) {
        UINavigationBar *bar = (UINavigationBar *)view;
        if (bar.window && !bar.hidden && bar.alpha > 0.01 &&
            [self navigationBarShowsSettingsTitle:bar]) return bar;
    }
    for (UIView *sub in view.subviews) {
        UINavigationBar *found = [self findNavigationBarWithSettingsTitleInView:sub remaining:remaining];
        if (found) return found;
        if (*remaining == 0) return nil;
    }
    return nil;
}

/// Does this nav bar show "设置"? topItem.title, or a UILabel
/// inside the bar with text "设置" (SwiftUI renders the title
/// as a label in the bar).
- (BOOL)navigationBarShowsSettingsTitle:(UINavigationBar *)bar {
    NSString *title = bar.topItem.title;
    if (title && [title containsString:@"设置"]) return YES;
    NSUInteger remaining = 500;
    return [self viewSubtreeHasSettingsTitleLabel:bar remaining:&remaining];
}

- (BOOL)viewSubtreeHasSettingsTitleLabel:(UIView *)view remaining:(NSUInteger *)remaining {
    if (!view || *remaining == 0) return NO;
    (*remaining)--;
    if ([view isKindOfClass:[UILabel class]] &&
        [((UILabel *)view).text containsString:@"设置"]) return YES;
    for (UIView *sub in view.subviews) {
        if ([self viewSubtreeHasSettingsTitleLabel:sub remaining:remaining]) return YES;
        if (*remaining == 0) return NO;
    }
    return NO;
}

/// The frontmost visible UINavigationBar in a subtree (last one
/// found in depth-first order = topmost in z-order). Bounded.
- (UINavigationBar *)frontmostVisibleNavBarInView:(UIView *)view {
    NSUInteger remaining = 5000;
    return [self frontmostVisibleNavBarInView:view remaining:&remaining];
}

- (UINavigationBar *)frontmostVisibleNavBarInView:(UIView *)view remaining:(NSUInteger *)remaining {
    if (!view || *remaining == 0) return nil;
    (*remaining)--;
    UINavigationBar *found = nil;
    if ([view isKindOfClass:[UINavigationBar class]]) {
        UINavigationBar *bar = (UINavigationBar *)view;
        if (bar.window && !bar.hidden && bar.alpha > 0.01) found = bar;
    }
    for (UIView *sub in view.subviews) {
        UINavigationBar *deeper = [self frontmostVisibleNavBarInView:sub remaining:remaining];
        if (deeper) found = deeper;
        if (*remaining == 0) return found;
    }
    return found;
}

/// Bounded search for a settings-row label, walking subviews in
/// REVERSE order (frontmost first). Used for the window-level
/// content match: a presented Settings sheet sits on top, so its
/// rows are found within the budget instead of the walk running
/// out on the tabs' content underneath.
- (BOOL)windowHierarchyContainsSettingsRow:(UIView *)view remaining:(NSUInteger *)remaining {
    if (!view || *remaining == 0) return NO;
    (*remaining)--;
    if ([self viewTextMatchesSettingsRow:view]) return YES;
    NSArray<UIView *> *subs = view.subviews;
    for (NSInteger i = (NSInteger)subs.count - 1; i >= 0; i--) {
        if ([self windowHierarchyContainsSettingsRow:subs[(NSUInteger)i] remaining:remaining]) return YES;
        if (*remaining == 0) return NO;
    }
    return NO;
}

/// Add the "x插件" UIButton as a direct subview of the nav bar
/// (tag 9001, top-left). Returns YES if added or already there,
/// NO when the bar must not carry it (back button present, or
/// the controller path already added a nav-item entry).
- (BOOL)addSettingsEntrySubviewButtonToNavBar:(UINavigationBar *)bar {
    if (!bar) return NO;
    // Already there (added by an earlier poll)?
    for (UIView *sub in bar.subviews) {
        if (sub.tag == 9001) return YES;
    }
    // A back button would be covered by a top-left subview —
    // never add on a pushed page (the controller path handles
    // those).
    if (bar.backItem) return NO;
    // The controller path already added a nav-item button —
    // don't add a second entry.
    for (UIBarButtonItem *item in bar.topItem.leftBarButtonItems) {
        if ([item.title isEqualToString:@"x插件"]) return YES;
    }
    UIButton *entry = [UIButton buttonWithType:UIButtonTypeSystem];
    entry.tag = 9001;
    [entry setTitle:@"x插件" forState:UIControlStateNormal];
    entry.titleLabel.font = [UIFont systemFontOfSize:17];
    [entry addTarget:self action:@selector(settingsEntrySubviewButtonTapped:)
        forControlEvents:UIControlEventTouchUpInside];
    [entry sizeToFit];
    CGRect f = entry.frame;
    CGFloat barH = MIN(bar.bounds.size.height, 44.0);
    f.origin.x = 12;
    f.origin.y = (barH - f.size.height) / 2.0;
    if (f.origin.y < 0) f.origin.y = 0;
    f.size.width += 12;
    entry.frame = f;
    entry.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;
    [bar addSubview:entry];
    return YES;
}

/// Remove any "x插件" subview button (tag 9001) from every nav bar
/// in every window. Called when no Settings page is open, so the
/// button never lingers on another page.
- (void)removeStraySettingsEntryButtons {
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        [self removeSettingsEntrySubviewButtonsInView:window];
    }
}

- (void)removeSettingsEntrySubviewButtonsInView:(UIView *)view {
    if (!view) return;
    if ([view isKindOfClass:[UINavigationBar class]]) {
        for (UIView *sub in [view.subviews copy]) {
            if (sub.tag == 9001) [sub removeFromSuperview];
        }
    }
    for (UIView *sub in view.subviews) {
        [self removeSettingsEntrySubviewButtonsInView:sub];
    }
}

- (void)settingsEntrySubviewButtonTapped:(UIButton *)sender {
    UIViewController *settingsVC = [self findSettingsViewController];
    if (settingsVC) {
        [self pushPluginSettingsFromSettingsVC:settingsVC];
    } else {
        [self presentPluginSettingsModally];
    }
}

#pragma mark - Two-finger long-press entry (v23)

/// Attach the two-finger long-press entry to EVERY window (one
/// recogniser per window — a recogniser can only be attached to one
/// view). v23 attached it to the key window only; on beta3 that
/// misses every touch when the UI lives in a non-key window (v7
/// already found beta3 presenting in its own window), which is why
/// the entry worked on beta1 and did nothing on beta3. All
/// instances share one handler; the in-flight guard in the handler
/// stops two of them firing for a single press. Re-synced by
/// installIfNeeded and by the 1s timer tick, so a window change is
/// recovered within a second. Cheap: windows that already have one
/// of our recognisers are skipped by pointer comparison.
/// v24: each recogniser gets delegate = self so the scroll view's
/// pan recognizer cannot kill it (see
/// shouldRecognizeSimultaneouslyWithGestureRecognizer: below) —
/// on beta3's rebuilt main pages the pan begins on unavoidable
/// finger drift during the 0.6s hold, and with no delegate UIKit's
/// default (no simultaneous recognition) forces the long-press to
/// fail before it ever fires.
- (void)ensureTwoFingerLongPress {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self ensureTwoFingerLongPress]; });
        return;
    }
    if (!self.enabled) return;
    if (!self.twoFingerLongPresses) self.twoFingerLongPresses = [NSMutableSet set];
    NSArray<UIWindow *> *windows = [UIApplication sharedApplication].windows;
    // Prune recognisers whose window is gone.
    NSMutableSet *dead = [NSMutableSet set];
    for (UILongPressGestureRecognizer *gr in self.twoFingerLongPresses) {
        if (!gr.view || ![windows containsObject:gr.view]) [dead addObject:gr];
    }
    [self.twoFingerLongPresses minusSet:dead];
    // One recogniser per live window that doesn't have one yet.
    for (UIWindow *window in windows) {
        if (!window) continue;
        BOOL has = NO;
        for (UILongPressGestureRecognizer *gr in self.twoFingerLongPresses) {
            if (gr.view == window) { has = YES; break; }
        }
        if (has) continue;
        UILongPressGestureRecognizer *gr = [[UILongPressGestureRecognizer alloc]
              initWithTarget:self action:@selector(handleTwoFingerLongPress:)];
        // TWO fingers (this is what makes it different from the
        // deleted v9 single-finger long-press on the capsule /
        // native tab bar), held ~0.6s. Single-touch gestures
        // (capsule tap / swipe-up / swipe left-right) can never
        // trigger it, and it can never fire from a normal tap.
        gr.numberOfTouchesRequired = 2;
        gr.minimumPressDuration = 0.6;
        // Do not steal touches: a two-finger hold must never
        // cancel a scroll or drag in the app underneath.
        gr.cancelsTouchesInView = NO;
        gr.delegate = self;
        [window addGestureRecognizer:gr];
        [self.twoFingerLongPresses addObject:gr];
    }
}

/// Two-finger long press fired — open the plugin settings page,
/// exactly as the "x插件" entry button does (same page, same
/// push-or-modal logic). Fires once, on Began only; a long
/// press that is still held does not re-open. Does nothing when
/// the plugin settings page is already open, so holding two
/// fingers down on top of it cannot stack a second copy.
- (void)handleTwoFingerLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    if (!self.enabled) return;
    // v24: one press can fire two recognisers (one per window) in
    // the same run-loop turn — the second must not open a second
    // copy. The flag is cleared 1s later; by then the presented
    // page itself makes the guards below return.
    if (self.pluginSettingsOpening) return;
    UIViewController *top = [self topViewController];
    if ([top isKindOfClass:[CodaPluginSettingsViewController class]]) return;
    UIViewController *navTop = top.navigationController.topViewController;
    if ([navTop isKindOfClass:[CodaPluginSettingsViewController class]]) return;
    // v24: the modal presentation wraps the page in a
    // UINavigationController, so topViewController returns that nav
    // controller (not the page itself) — check inside it too.
    if ([top isKindOfClass:[UINavigationController class]] &&
        [[(UINavigationController *)top topViewController] isKindOfClass:[CodaPluginSettingsViewController class]]) return;
    self.pluginSettingsOpening = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        weakSelf.pluginSettingsOpening = NO;
    });
    UIViewController *settingsVC = [self findSettingsViewController];
    if (settingsVC) {
        [self pushPluginSettingsFromSettingsVC:settingsVC];
    } else {
        [self presentPluginSettingsModally];
    }
}

/// Add the "x插件" button to the LEFT of the Settings page's nav
/// bar (v7: the ONLY in-app entry — no floating pill, no persistent
/// pill). Adds it once per page; re-adds it if SwiftUI resets the
/// nav item on a re-render. Does nothing when the Settings page is
/// not open.
/// v15: the controller path below is unchanged (beta1's working
/// entry). NEW: if it finds no Settings controller, the nav-bar
/// fallback runs UNCONDITIONALLY — find the visible Settings nav
/// bar (title match, then content match) and add the entry as a
/// direct subview button (tag 9001), because v13's
/// leftBarButtonItems fallback was wiped by SwiftUI's nav-item
/// rebuilds. If no Settings bar is found at all, any stray
/// subview buttons are removed, so the entry never lingers on
/// another page. Runs in any bar style, so the user can switch
/// styles from Settings even when the bar is currently in the
/// original style — this is the main way back after switching
/// to original.
- (void)refreshSettingsEntryButton {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshSettingsEntryButton]; });
        return;
    }
    if (!self.enabled) return;

    UIViewController *settingsVC = [self findSettingsViewController];
    if (settingsVC) {
        UINavigationItem *navItem = settingsVC.navigationItem;
        BOOL hasButton = NO;
        for (UIBarButtonItem *item in navItem.leftBarButtonItems) {
            if ([item.title isEqualToString:@"x插件"]) { hasButton = YES; break; }
        }
        if (!hasButton) {
            UIBarButtonItem *entry =
                [[UIBarButtonItem alloc] initWithTitle:@"x插件"
                                                 style:UIBarButtonItemStylePlain
                                                target:self
                                                action:@selector(settingsEntryButtonTapped:)];
            NSMutableArray<UIBarButtonItem *> *left =
                [navItem.leftBarButtonItems mutableCopy] ?: [NSMutableArray array];
            [left addObject:entry];
            navItem.leftBarButtonItems = left;
        }
        // The controller-path entry is in place; a subview button
        // on the same bar would duplicate it.
        UINavigationBar *bar = settingsVC.navigationController.navigationBar;
        if (bar) {
            for (UIView *sub in [bar.subviews copy]) {
                if (sub.tag == 9001) [sub removeFromSuperview];
            }
        }
        return;
    }

    // No Settings controller found — nav-bar fallback (v15).
    UINavigationBar *bar = [self findSettingsNavBar];
    if (!bar) {
        [self removeStraySettingsEntryButtons];
        return;
    }
    // A back button means a pushed sub-page (the button would
    // cover the back chevron) — remove any entry and don't add.
    if (bar.backItem) {
        for (UIView *sub in [bar.subviews copy]) {
            if (sub.tag == 9001) [sub removeFromSuperview];
        }
        return;
    }
    [self addSettingsEntrySubviewButtonToNavBar:bar];
}



- (void)settingsEntryButtonTapped:(UIBarButtonItem *)sender {
    UIViewController *settingsVC = [self findSettingsViewController];
    if (settingsVC) {
        [self pushPluginSettingsFromSettingsVC:settingsVC];
    } else {
        [self presentPluginSettingsModally];
    }
}

#pragma mark - Gesture delegate

/// The pan must not steal touches that start on the play/pause button.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    // v24: the play/pause exclusion is only for the capsule's own
    // pan/tap — never starve the two-finger entry of a touch (a
    // finger landing on the play/pause button must still count
    // towards the two fingers).
    if ([gestureRecognizer isKindOfClass:[UILongPressGestureRecognizer class]] &&
        [(UILongPressGestureRecognizer *)gestureRecognizer numberOfTouchesRequired] == 2) return YES;
    if ([touch.view isDescendantOfView:self.playPauseButton]) return NO;
    return YES;
}

/// v24: the two-finger long-press must survive other recognisers
/// beginning first. On beta3's rebuilt main pages the scroll view's
/// pan recognizer begins on unavoidable finger drift during the
/// 0.6s hold; with no delegate UIKit's default (no simultaneous
/// recognition) forces the long-press to fail before it ever fires
/// — which is why the entry worked on beta1 and did nothing on
/// beta3. Returning YES here lets it fire anyway. This only ever
/// applies to the two-finger entry (its numberOfTouchesRequired
/// identifies it); the capsule pan/tap keep the default NO.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    if ([gestureRecognizer isKindOfClass:[UILongPressGestureRecognizer class]] &&
        [(UILongPressGestureRecognizer *)gestureRecognizer numberOfTouchesRequired] == 2) return YES;
    return NO;
}

#pragma mark - Capsule gestures and actions

/// Continuous drag on the middle capsule, mirroring the fork's
/// expandGesture: haptic the moment an upward drag crosses 28pt (once
/// per drag, re-armed if the finger slides back), lift follows the
/// finger (0.35x, max 20pt), commit on release only if still past the
/// threshold. Horizontal flick: next/previous with a slide transition.
/// v9: taps are NOT handled here any more — the dedicated
/// UITapGestureRecognizer (handleCapsuleTap:) owns them, because a
/// pan never begins on a tap that barely moves.
- (void)handleCapsulePan:(UIPanGestureRecognizer *)pan {
    UIView *capsule = self.middleCapsule;
    if (!capsule) return;
    CGPoint translation = [pan translationInView:capsule];
    CGPoint velocity = [pan velocityInView:capsule];

    switch (pan.state) {
        case UIGestureRecognizerStateChanged: {
            CGFloat horizontal = translation.x;
            CGFloat vertical = translation.y;
            BOOL isHorizontal = fabs(horizontal) > fabs(vertical);
            if (!isHorizontal && vertical < 0) {
                // Upward drag: haptic at the commit threshold.
                if (vertical < -kSwipeCommitDistance && !self.swipeUpHapticFired) {
                    UIImpactFeedbackGenerator *gen =
                        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
                    [gen prepare];
                    [gen impactOccurred];
                    self.swipeUpHapticFired = YES;
                } else if (vertical > -kSwipeCommitDistance) {
                    self.swipeUpHapticFired = NO;
                }
                // Damped lift, capped.
                CGFloat lift = MAX(vertical * kDragLiftFactor, -kDragLiftMax);
                self.barRow.transform = CGAffineTransformMakeTranslation(0, lift);
            } else if (isHorizontal) {
                // A drag that turns horizontal is not a swipe-up: drop lift.
                self.barRow.transform = CGAffineTransformIdentity;
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat horizontal = translation.x;
            CGFloat vertical = translation.y;
            // Spring the row back to rest (also on commit; the tab change
            // makes the offset invisible there).
            [UIView animateWithDuration:0.35 delay:0
                 usingSpringWithDamping:0.82 initialSpringVelocity:0
                                options:0 animations:^{
                self.barRow.transform = CGAffineTransformIdentity;
            } completion:nil];
            self.swipeUpHapticFired = NO;

            if (pan.state == UIGestureRecognizerStateCancelled) return;

            // Predicted end, like the fork's predictedEndTranslation.
            CGFloat predictedX = horizontal + velocity.x * 0.2;
            CGFloat predictedY = vertical + velocity.y * 0.2;

            // Mostly-horizontal swipe: change track.
            if (fabs(horizontal) > fabs(vertical)) {
                if (horizontal < -kSwipeCommitDistance || predictedX < -kSwipePredictedDistance) {
                    [self swipeTrackLeft:YES];
                    return;
                }
                if (horizontal > kSwipeCommitDistance || predictedX > kSwipePredictedDistance) {
                    [self swipeTrackLeft:NO];
                    return;
                }
                // Small horizontal move: not a swipe — the dedicated
                // tap recognizer owns it (v9: the pan no longer
                // infers a tap from "moved < 10pt", because a pan
                // never begins on a tap that barely moves).
            } else {
                // Swipe up: commit only if still past the threshold when
                // the finger lifts; sliding back cancels the entry.
                if (vertical < -kSwipeCommitDistance || predictedY < -kSwipePredictedDistance) {
                    [self swipeUpToExplore];
                    return;
                }
            }
            break;
        }
        default:
            break;
    }
}

- (void)swipeUpToExplore {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || tabs.selectedIndex == 1) return;
    tabs.selectedIndex = 1;
    [self refreshTabButtons];
}

/// Left swipe = next track, right swipe = previous (same as the fork).
- (void)swipeTrackLeft:(BOOL)left {
    UIImpactFeedbackGenerator *gen =
        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [gen prepare];
    [gen impactOccurred];
    // Remember the direction so the next track change slides that way.
    self.slideNext = left;
    self.slidePending = YES;
    [self performPlayerAction:left ? 2 : 1];
}

- (void)homeButtonTapped:(id)sender {
    [self selectTab:0];
}

- (void)libraryButtonTapped:(id)sender {
    [self selectTab:2];
}

- (void)selectTab:(NSInteger)index {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;
    if (tabs.selectedIndex == index) {
        // Reselect: pop to root, like the fork's popToRoot.
        UIViewController *vc = tabs.selectedViewController;
        if ([vc isKindOfClass:[UINavigationController class]]) {
            [(UINavigationController *)vc popToRootViewControllerAnimated:YES];
        }
    } else {
        tabs.selectedIndex = index;
    }
    [self refreshTabButtons];
}

- (void)playPauseTapped:(id)sender {
    [self performPlayerAction:0]; // toggle play/pause
}

/// action: 0 = toggle play/pause, 1 = previous, 2 = next.
/// Main thread only (PlayerService is @MainActor).
/// Playback control (v5 order): accessibility FIRST, direct-address
/// SECOND, nothing THIRD. The v4 order tried the direct address
/// first; if that address was wrong (a shape-matched symbol that
/// turned out to be data), the call crashed before the safe fallback
/// ever ran. Accessibility activates the real mini-player buttons —
/// pure public API, no address — so it can never crash on a wrong
/// address. The direct path only runs when its addresses have been
/// validated (see CodaResolvePlayerAddresses) and the singleton is
/// non-nil; if either fails, nothing is called.
- (void)performPlayerAction:(NSInteger)action {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self performPlayerAction:action]; });
        return;
    }
    BOOL done = [self activateAccessoryButtonForAction:action];
    if (!done && CodaResolvePlayerAddresses()) {
        id svc = CodaPlayerServiceInstance();
        if (svc) {
            if (action == 0) {
                CodaPlayerCallVoid(gPlayerToggleAddr, svc);
            } else if (action == 1) {
                CodaPlayerCallVoid(gPlayerPreviousAddr, svc);
            } else {
                CodaPlayerCallBool(gPlayerAdvanceNextAddr, svc, YES);
            }
            done = YES;
        }
    }
    // If neither route worked, do nothing — never call an unverified
    // address. Let Now Playing info catch up, then refresh the display.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [self refreshNowPlaying]; });
}

/// Open Now Playing (tap on the middle capsule). The fork flips
/// PlayerService.showNowPlaying, a Swift property with no ObjC-visible
/// setter — and the binary has no setter symbol for it (it was
/// inlined; only the getter $s...showNowPlayingSbvg exists), so the
/// dylib cannot call it directly. Instead, v7 triggers the app's OWN
/// track-summary control, four routes in order, each verified before
/// it acts — so a tap opens Now Playing whenever the accessory is
/// there, and never crashes:
///  0. reveal and trigger (main route, v8): briefly restore the
///     native UI in place (unhide the tab bar, accessory alpha 1,
///     capsule hidden), locate the accessory FRESH, hit-test it
///     with UIKit's real hitTest, press the UIControl / fire the
///     tap gesture / activate the widest button, and restore
///     everything synchronously in the same run-loop turn (no
///     redraw in between, so the tab bar never visibly flashes).
///     This route does not depend on the accessory having been
///     found earlier.
///  1. hit-test (v7): the accessory is kept IN PLACE in Safari
///     mode (alpha 0, never translated off-screen), so its
///     track-name button is still on screen; the tap point is
///     hit-tested in accessory coordinates with the plugin's own
///     frame walk (manualHitTestInView: — UIKit's hitTest returns
///     nil for alpha < 0.01). The UIControl found there is pressed
///     — the app's own trackSummaryTapped path. No string matching,
///     no address call.
///  2. tap gesture: fire a UITapGestureRecognizer on the accessory
///     (if the track area is an onTapGesture, not a Button), through
///     its target-action under @try/@catch — a private-layout
///     mismatch is swallowed, never a crash.
///  3. accessibility, positional: the widest button in the accessory
///     is the track summary (cover + title span most of the width;
///     transport buttons are ~36pt) — activate it.
///  4. accessibility, hint/label: the v5 match (hint "打开正在播放"
///     or label == track title).
/// v5 only had route 4, and the official app's hint/label did not
/// match it, so the tap did nothing. v6's route 1 hit-tested an
/// accessory that had been translated 2000pt off-screen, so UIKit's
/// hitTest never landed on it. v7's route 1 keeps the accessory in
/// place and walks frames itself, so it can actually reach the
/// button — but it still depends on ensureAccessoryView having
/// located the accessory, and on the track area containing a
/// UIControl. v8's route 0 removes both dependencies by revealing
/// the native UI first.
///  v9 (self-check — see the v9 header note): the tap was never
///  DETECTED, so all of the above was moot. The capsule now has a
///  dedicated UITapGestureRecognizer (handleCapsuleTap:) that calls
///  openNowPlayingAtPoint: with the tap's window point. Route 0
///  below is reworked to hit-test the WINDOW at the accessory's
///  track-summary point (converted to window coordinates) with
///  UIKit's real hitTest — the real front-to-back order — instead
///  of hit-testing the accessory's own subtree. The older routes
///  remain as fallbacks.
- (void)openNowPlayingAtPoint:(CGPoint)pointInWindow {
    // v1.26 (eighth pass, diagnostic only): the routes and their
    // order are v1.25 exactly — only the outcome is logged (which
    // route fired, or all routes failed + bottom-zone dump), plus
    // a 0.35s verify line saying whether Now Playing opened.
    NSString *route = nil;
    if ([self openNowPlayingViaRevealAtPoint:pointInWindow]) route = @"reveal";
    else if ([self openNowPlayingViaHitTest]) route = @"route1";
    else if ([self openNowPlayingViaTapGesture]) route = @"route2";
    else if ([self openNowPlayingViaWidestAccessoryButton]) route = @"route3";
    else {
        id target = [self findNowPlayingTrackElement];
        if (target && [target respondsToSelector:@selector(accessibilityActivate)]) {
            [target accessibilityActivate];
            route = @"route4";
        }
    }
    if (route) {
        [self diagLog:@"TAP OK via %@", route];
        [self scheduleNowPlayingVerify];
    } else {
        [self diagLog:@"TAP all routes FAILED"];
        [self diagLogBottomZoneDump];
    }
}

/// The located accessory, re-locating it if it was never found (the
/// accessory may appear after Safari style was first applied, and in
/// original/scrollCollapse hideAccessory never ran, so accessoryView
/// can be nil even though the accessory is on screen).
- (UIView *)ensureAccessoryView {
    UIView *acc = self.accessoryView;
    if (acc && acc.window) return acc;
    UITabBarController *tabs = self.tabBarController;
    if (!tabs || !tabs.view) return nil;
    UIView *found = [self locateAccessoryInView:tabs.view];
    if (found) self.accessoryView = found;
    return found;
}

/// Manual hit-test that ignores alpha (v7): UIKit's hitTest returns
/// nil for alpha < 0.01, and the accessory is alpha 0 in Safari mode,
/// so the plugin walks the subtree by frames itself. Skips hidden
/// views; ignores alpha and userInteractionEnabled (SwiftUI
/// containers often have interaction disabled while the real button
/// inside has it enabled). Returns the deepest view containing the
/// point, or nil. `point` is in `view`'s own coordinate space.
- (UIView *)manualHitTestInView:(UIView *)view point:(CGPoint)point {
    if (!view) return nil;
    // Front-to-back: the last subview is frontmost.
    NSArray<UIView *> *subs = view.subviews;
    for (NSInteger i = (NSInteger)subs.count - 1; i >= 0; i--) {
        UIView *sub = subs[(NSUInteger)i];
        if (sub.hidden) continue;
        CGPoint p = [view convertPoint:point toView:sub];
        if (CGRectContainsPoint(sub.bounds, p)) {
            UIView *deeper = [self manualHitTestInView:sub point:p];
            return deeper ?: sub;
        }
    }
    return nil;
}

/// Route 0 (v9, main route): REVEAL AND WINDOW HIT-TEST. On tap it
/// briefly restores the native UI in place (unhides the tab bar,
/// sets the accessory alpha back to 1, hides the plugin's own
/// capsule), forces layout, then locates the accessory FRESH and
/// hit-tests the WINDOW at the accessory's track-summary point
/// with UIKit's real hitTest (which works now that alpha is 1 and
/// the capsule is out of the way), presses the UIControl / fires
/// the tap gesture / activates the widest button, and restores
/// everything synchronously in the same run-loop turn — no redraw
/// happens in between, so the tab bar never visibly flashes.
/// Hit-testing the WINDOW (not the accessory's own subtree) is
/// the v9 change: it respects the real front-to-back order, so
/// the hit lands on the app's own track button even when the
/// accessory's subtree walk would miss it. The point used is the
/// user's own tap point when it falls inside the accessory,
/// otherwise the accessory's 25%-width track-summary point. If
/// the trigger opens Now Playing, the sheet covers the restored
/// UI (v11: the capsule is never hidden, it just sits underneath
/// the sheet, and the dismissal transition shrinks it back).
/// Every path restores the plugin's UI, success or failure,
/// so a failed attempt leaves Safari mode exactly as it was.
- (BOOL)openNowPlayingViaRevealAtPoint:(CGPoint)pointInWindow {
    UITabBarController *tabs = self.tabBarController;
    UIWindow *window = tabs.view.window;
    if (!tabs || !tabs.view || !window) return NO;

    // Save the plugin's UI state so every path can restore it.
    BOOL tabBarWasHidden = CodaIsTabBarHidden(tabs);
    CGFloat accessoryAlpha = self.accessoryView ? self.accessoryView.alpha : -1;
    BOOL accessoryWasHidden = self.accessoryView ? self.accessoryView.hidden : NO;
    BOOL capsuleWasHidden = self.barHost ? self.barHost.hidden : NO;

    // Reveal: unhide the tab bar (the accessory may only exist in
    // the hierarchy while the tab bar is shown), make the
    // accessory visible, and get the plugin's capsule out of the
    // hit-test path.
    CodaSetTabBarHidden(tabs, NO);
    if (self.accessoryView) {
        self.accessoryView.hidden = NO;
        self.accessoryView.alpha = 1.0;
    }
    if (self.barHost) self.barHost.hidden = YES;
    [tabs.view layoutIfNeeded];

    // Locate the accessory FRESH (it may have re-appeared with the
    // tab bar) and hit-test the WINDOW at its track-summary point.
    BOOL triggered = NO;
    UIView *accessory = [self locateAccessoryInView:tabs.view];
    if (!accessory) {
        // v18: cold start, nothing has played yet — the accessory
        // is an empty bar (no cover, no title), so the content
        // check above fails. Fall back to geometry + tappability
        // only; the track area is still tappable even with no
        // content, and that is what the tap has to trigger.
        accessory = [self locateAccessoryByGeometryInView:tabs.view];
    }
    if (accessory) {
        self.accessoryView = accessory;
        accessory.hidden = NO;
        accessory.alpha = 1.0;
        CGFloat w = accessory.bounds.size.width;
        CGFloat h = accessory.bounds.size.height;
        if (w > 0 && h > 0) {
            // The user's own tap point when it falls inside the
            // accessory; otherwise the 25%-width track-summary
            // point (the capsule sits lower than the accessory
            // once the tab bar is back, so the tap point is
            // usually outside it — the 25% point is the safe one).
            CGPoint trackPoint = [accessory convertPoint:CGPointMake(w * 0.25, h * 0.5) toView:window];
            CGPoint tapInAccessory = [window convertPoint:pointInWindow toView:accessory];
            if (tapInAccessory.x > 0 && tapInAccessory.x < w * 0.7 &&
                tapInAccessory.y > 0 && tapInAccessory.y < h) {
                trackPoint = pointInWindow;
            }
            UIView *hit = [window hitTest:trackPoint withEvent:nil];
            // Walk up to the nearest UIControl and press it.
            UIView *v = hit;
            while (v && v != window) {
                if ([v isKindOfClass:[UIControl class]]) {
                    UIControl *control = (UIControl *)v;
                    if (control.enabled) {
                        [control sendActionsForControlEvents:UIControlEventTouchUpInside];
                        triggered = YES;
                    }
                    break;
                }
                v = v.superview;
            }
            if (!triggered) triggered = [self fireTapGestureInView:accessory];
            if (!triggered) triggered = [self openNowPlayingViaWidestAccessoryButton];
        }
    }

    // Restore synchronously, before the next redraw: the tab bar
    // never visibly flashes, and Safari mode is exactly as it was.
    // (If Now Playing opened, the sheet covers the restored UI
    // anyway — v11: the capsule stays underneath it, never hidden,
    // and the dismissal transition shrinks it back.)
    if (tabBarWasHidden) CodaSetTabBarHidden(tabs, YES);
    if (self.accessoryView) {
        self.accessoryView.hidden = accessoryWasHidden;
        if (accessoryAlpha >= 0) {
            self.accessoryView.alpha = accessoryAlpha;
        } else {
            // v18: the accessory was unknown before this reveal
            // (cold start, never located — no saved alpha to put
            // back). This route only runs from the Safari capsule
            // tap, so Safari mode is in force: put the accessory
            // back to alpha 0 instead of leaving it at alpha 1
            // until the next heartbeat sweep hides it again.
            self.accessoryView.alpha = 0;
        }
    }
    if (self.barHost) self.barHost.hidden = capsuleWasHidden;
    return triggered;
}

/// Route 1: hit-test the accessory's track-summary area and press the
/// UIControl the app itself put there. The track summary (cover +
/// title) occupies the left ~2/3 of the accessory; the transport
/// buttons are on the right, so hit-test at 25% width to land on the
/// track summary, not a transport button. v7: the accessory is kept
/// IN PLACE (alpha 0, never translated), so its geometry is the
/// on-screen geometry, and the hit-test is the plugin's own frame
/// walk (manualHitTestInView:) because UIKit's hitTest returns nil
/// for alpha < 0.01.
- (BOOL)openNowPlayingViaHitTest {
    UIView *accessory = [self ensureAccessoryView];
    if (!accessory) return NO;
    CGFloat w = accessory.bounds.size.width;
    CGFloat h = accessory.bounds.size.height;
    if (w <= 0 || h <= 0) return NO;
    CGPoint point = CGPointMake(w * 0.25, h * 0.5);
    UIView *hit = [self manualHitTestInView:accessory point:point];
    if (!hit) return NO;
    UIView *v = hit;
    while (v && v != accessory.superview) {
        if ([v isKindOfClass:[UIControl class]]) {
            UIControl *control = (UIControl *)v;
            if (!control.enabled) return NO;
            [control sendActionsForControlEvents:UIControlEventTouchUpInside];
            return YES;
        }
        v = v.superview;
    }
    return NO;
}

/// Route 2: fire a UITapGestureRecognizer on the accessory (the
/// track area may be an onTapGesture instead of a Button). Walks the
/// accessory subtree only. Firing goes through the recognizer's own
/// target-action via KVC; the private layout is guarded by
/// @try/@catch, so a mismatch is swallowed, never a crash.
- (BOOL)openNowPlayingViaTapGesture {
    UIView *accessory = [self ensureAccessoryView];
    if (!accessory) return NO;
    return [self fireTapGestureInView:accessory];
}

- (BOOL)fireTapGestureInView:(UIView *)view {
    if (!view) return NO;
    for (UIGestureRecognizer *gr in view.gestureRecognizers) {
        if ([gr isKindOfClass:[UITapGestureRecognizer class]] && gr.enabled) {
            if ([self fireGestureRecognizer:gr]) return YES;
        }
    }
    for (UIView *sub in view.subviews) {
        if ([self fireTapGestureInView:sub]) return YES;
    }
    return NO;
}

- (BOOL)fireGestureRecognizer:(UIGestureRecognizer *)gr {
    @try {
        NSArray *targets = [gr valueForKey:@"targets"];
        if (![targets isKindOfClass:[NSArray class]]) return NO;
        for (id t in targets) {
            id target = [t valueForKey:@"target"];
            NSValue *actionValue = [t valueForKey:@"action"];
            SEL action = NULL;
            if ([actionValue isKindOfClass:[NSValue class]]) {
                action = (SEL)[actionValue pointerValue];
            }
            if (target && action && [target respondsToSelector:action]) {
                ((void (*)(id, SEL, id))objc_msgSend)(target, action, gr);
                return YES;
            }
        }
    } @catch (NSException *e) {
        // Private UIGestureRecognizerTarget layout differs; ignore.
    }
    return NO;
}

/// Route 3: accessibility, positional. The track summary (cover +
/// title) is far wider than any transport button (~36pt), so the
/// widest button in the accessory is the track summary. Requires
/// the widest to be clearly wider than the runner-up, so a
/// 3-button accessory (prev/play/next only) never misfires.
- (BOOL)openNowPlayingViaWidestAccessoryButton {
    NSArray<id> *buttons = [self accessoryButtonsSorted];
    if (buttons.count < 2) return NO;
    id widest = nil;
    CGFloat widestWidth = 0;
    CGFloat secondWidth = 0;
    for (id b in buttons) {
        CGRect f = [self accessibilityFrameOf:b];
        CGFloat w = CGRectGetWidth(f);
        if (w > widestWidth) { secondWidth = widestWidth; widestWidth = w; widest = b; }
        else if (w > secondWidth) { secondWidth = w; }
    }
    if (widest && widestWidth > 60.0 && widestWidth > secondWidth * 1.5) {
        if ([widest respondsToSelector:@selector(accessibilityActivate)]) {
            return [widest accessibilityActivate];
        }
    }
    return NO;
}

/// Find the original mini player's track-summary accessibility element
/// inside the accessory subtree ONLY (never the whole tab-bar view):
/// prefer an element whose hint contains "打开正在播放" or "正在播放",
/// else a button whose label matches the current track title.
/// Returns nil when nothing matches — the caller then does nothing.
- (id)findNowPlayingTrackElement {
    UIView *accessory = self.accessoryView;
    if (!accessory) return nil;
    NSString *title = self.lastTrackTitle;
    NSArray<id> *elements = [self accessoryElements];
    for (id el in elements) {
        NSString *hint = nil;
        if ([el respondsToSelector:@selector(accessibilityHint)]) hint = [el accessibilityHint];
        if (hint && ([hint containsString:@"打开正在播放"] || [hint containsString:@"正在播放"])) return el;
    }
    if (title.length > 0) {
        for (id el in elements) {
            NSString *label = nil;
            if ([el respondsToSelector:@selector(accessibilityLabel)]) label = [el accessibilityLabel];
            if (label && [label containsString:title]) return el;
        }
    }
    return nil;
}

#pragma mark - Accessibility fallback (bounded, accessory-only, v5)

/// Maximum number of views/accessibility elements visited in one
/// traversal of the mini-player accessory subtree. The SwiftUI
/// hosting hierarchy can be deep and dense; the v4 unbounded
/// recursive walk of the whole tab-bar view blew up because a
/// subview is often ALSO exposed as an accessibility element, so
/// the same subtrees were re-walked again and again (the old
/// containsObject: check only de-duplicated the output array, it
/// never stopped the re-traversal). The budget makes every
/// traversal provably finite.
static const NSUInteger kAccessibilityVisitBudget = 2000;

/// Bounded depth-first collection of every distinct accessibility
/// element in a subtree. Visits each view and each accessibility
/// element at most once (visited set keyed by pointer), stops at
/// the budget, and recurses into BOTH subviews and
/// accessibilityElements (a SwiftUI hosting view exposes its
/// children as accessibility elements, not as subviews).
static void collectAccessibleElementsInView(UIView *view,
                                            NSMutableArray<id> *out,
                                            NSMutableSet<NSValue *> *visited,
                                            NSUInteger *remaining) {
    if (!view || *remaining == 0) return;
    NSValue *viewKey = [NSValue valueWithNonretainedObject:view];
    if ([visited containsObject:viewKey]) return;
    [visited addObject:viewKey];
    (*remaining)--;

    if (view.isAccessibilityElement) {
        [out addObject:view];
    }
    NSArray *elements = view.accessibilityElements;
    if (elements) {
        for (id element in elements) {
            if (*remaining == 0) return;
            if (![element isKindOfClass:[NSObject class]]) continue;
            NSValue *elemKey = [NSValue valueWithNonretainedObject:element];
            if ([visited containsObject:elemKey]) continue;
            [visited addObject:elemKey];
            (*remaining)--;
            [out addObject:element];
            if ([element isKindOfClass:[UIView class]]) {
                collectAccessibleElementsInView((UIView *)element, out, visited, remaining);
            }
        }
    }
    for (UIView *subview in view.subviews) {
        if (*remaining == 0) return;
        collectAccessibleElementsInView(subview, out, visited, remaining);
    }
}

/// All distinct accessibility elements inside the mini-player
/// accessory subtree, in traversal order. Returns an empty array
/// when the accessory cannot be located. Never walks the whole
/// tab-bar view.
- (NSArray<id> *)accessoryElements {
    UIView *accessory = self.accessoryView;
    if (!accessory) return @[];
    NSMutableArray<id> *found = [NSMutableArray array];
    NSMutableSet<NSValue *> *visited = [NSMutableSet set];
    NSUInteger remaining = kAccessibilityVisitBudget;
    collectAccessibleElementsInView(accessory, found, visited, &remaining);
    return [found copy];
}

/// All accessibility buttons inside the accessory subtree, sorted
/// left to right by screen position.
- (NSArray<id> *)accessoryButtonsSorted {
    NSArray<id> *elements = [self accessoryElements];
    NSMutableArray<id> *buttons = [NSMutableArray array];
    for (id el in elements) {
        if ([el respondsToSelector:@selector(accessibilityTraits)] &&
            ([el accessibilityTraits] & UIAccessibilityTraitButton) != 0) {
            [buttons addObject:el];
        }
    }
    [buttons sortUsingComparator:^NSComparisonResult(id a, id b) {
        CGRect fa = [self accessibilityFrameOf:a];
        CGRect fb = [self accessibilityFrameOf:b];
        CGFloat ca = CGRectGetMidX(fa);
        CGFloat cb = CGRectGetMidX(fb);
        if (ca < cb) return NSOrderedAscending;
        if (ca > cb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    return [buttons copy];
}

/// Activate the accessory button for a playback action (0 toggle,
/// 1 previous, 2 next). Label matching is preferred; the positional
/// mapping (prev / play / next) is used only when exactly 3 buttons
/// are present. Returns YES if a button was activated, NO otherwise
/// (the caller then tries the direct path, or does nothing).
- (BOOL)activateAccessoryButtonForAction:(NSInteger)action {
    NSArray<id> *buttons = [self accessoryButtonsSorted];
    if (buttons.count == 0) return NO;
    NSArray<NSString *> *keywords = nil;
    if (action == 1) keywords = @[@"上一首", @"上一曲", @"Previous"];
    else if (action == 2) keywords = @[@"下一首", @"下一曲", @"Next"];
    else keywords = @[@"播放", @"暂停", @"Play", @"Pause"];
    for (id button in buttons) {
        NSString *label = nil;
        if ([button respondsToSelector:@selector(accessibilityLabel)]) label = [button accessibilityLabel];
        if (!label) continue;
        for (NSString *keyword in keywords) {
            if ([label containsString:keyword]) {
                if ([button respondsToSelector:@selector(accessibilityActivate)]) {
                    return [button accessibilityActivate];
                }
                return NO;
            }
        }
    }
    // No label matched: only trust the positional mapping when the
    // accessory has exactly the three expected buttons.
    if (buttons.count == 3) {
        NSInteger index = (action == 1) ? 0 : (action == 0) ? 1 : 2;
        id target = buttons[(NSUInteger)index];
        if ([target respondsToSelector:@selector(accessibilityActivate)]) {
            return [target accessibilityActivate];
        }
    }
    return NO;
}

- (CGRect)accessibilityFrameOf:(id)element {
    if ([element isKindOfClass:[UIView class]]) {
        UIView *view = (UIView *)element;
        UIWindow *window = view.window ?: [self keyWindow];
        if (window) return [view convertRect:view.bounds toView:window];
        return view.frame;
    }
    if ([element respondsToSelector:@selector(accessibilityFrame)]) {
        return [element accessibilityFrame];
    }
    return CGRectZero;
}

#pragma mark - Tab button highlight

- (void)refreshTabButtons {
    UITabBarController *tabs = self.tabBarController;
    if (!tabs) return;
    NSInteger selected = tabs.selectedIndex;
    UIColor *accent = [self accentColor];
    self.homeButton.tintColor =
        (selected == 0) ? accent : [UIColor secondaryLabelColor];
    self.libraryButton.tintColor =
        (selected == 2) ? accent : [UIColor secondaryLabelColor];
    // Icons: keep them in sync with the app's own tab bar (v4). The
    // tab-bar items may not have existed when the row was first built,
    // so re-read them here; only swap when the image actually changed.
    UIImage *homeImage = [self tabBarItemImageAtIndex:0];
    if (homeImage && self.homeButton.currentImage != homeImage) {
        [self.homeButton setImage:homeImage forState:UIControlStateNormal];
    }
    UIImage *libraryImage = [self tabBarItemImageAtIndex:2];
    if (libraryImage && self.libraryButton.currentImage != libraryImage) {
        [self.libraryButton setImage:libraryImage forState:UIControlStateNormal];
    }
}

- (UIColor *)accentColor {
    UIWindow *window = [self hostWindow];
    UIColor *tint = window.tintColor;
    if (tint) return tint;
    return [UIColor systemBlueColor];
}

#pragma mark - Now Playing display

- (void)startNowPlayingTimer {
    [self stopNowPlayingTimer];
    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                      target:self
                                                    selector:@selector(refreshNowPlaying)
                                                    userInfo:nil
                                                     repeats:YES];
    self.nowPlayingTimer = timer;
}

- (void)stopNowPlayingTimer {
    [self.nowPlayingTimer invalidate];
    self.nowPlayingTimer = nil;
}

- (void)refreshNowPlaying {
    if (!self.barHost) return;
    NSDictionary *info = [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo;
    NSString *title = info[MPMediaItemPropertyTitle];
    if (title.length == 0) title = @"未在播放";
    NSString *artist = info[MPMediaItemPropertyArtist];
    NSString *album = info[MPMediaItemPropertyAlbumTitle];
    NSString *subtitle = [self subtitleForArtist:artist album:album];

    BOOL trackChanged = ![title isEqualToString:self.lastTrackTitle ?: @""];
    BOOL slide = trackChanged && self.slidePending;
    BOOL slideLeft = self.slideNext;
    self.slidePending = NO;
    self.lastTrackTitle = title;

    void (^applyText)(void) = ^{
        self.titleMarquee.text = title;
        self.subtitleMarquee.text = subtitle;
    };

    if (slide) {
        // Apple Music-style slide: old content slides out one way, new
        // content slides in from the other. Snapshot the old content.
        UIView *content = self.miniContent;
        UIView *snap = [content snapshotViewAfterScreenUpdates:NO];
        if (snap) {
            snap.frame = content.frame;
            [content.superview addSubview:snap];
            applyText();
            CGFloat w = content.bounds.size.width;
            CGFloat dir = slideLeft ? 1.0 : -1.0; // next: new comes from the right
            content.transform = CGAffineTransformMakeTranslation(dir * w, 0);
            content.alpha = 0;
            [UIView animateWithDuration:0.3 delay:0
                                options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                snap.transform = CGAffineTransformMakeTranslation(-dir * w, 0);
                snap.alpha = 0;
                content.transform = CGAffineTransformIdentity;
                content.alpha = 1;
            } completion:^(BOOL finished) {
                [snap removeFromSuperview];
            }];
        } else {
            applyText();
        }
    } else if (trackChanged) {
        // Non-swipe track change: a plain crossfade.
        applyText();
        self.miniContent.alpha = 0;
        [UIView animateWithDuration:0.2 animations:^{
            self.miniContent.alpha = 1;
        }];
    } else {
        applyText();
    }

    MPMediaItemArtwork *artwork = info[MPMediaItemPropertyArtwork];
    if (artwork) {
        UIImage *image = [artwork imageWithSize:CGSizeMake(60, 60)];
        if (image) self.coverView.image = image;
    } else {
        self.coverView.image = nil;
    }
    NSNumber *rate = info[MPNowPlayingInfoPropertyPlaybackRate];
    BOOL ratePlaying = rate && [rate doubleValue] > 0.0;
    // v19: stale-rate guard (see gCodaSeenRealPlayback above).
    // The info-center rate can be 1.0 with a title left over from
    // the previous session even though nothing is playing in this
    // one — trusting it alone flips the capsule to "playing" on
    // cold start. Only trust rate > 0 once this process has seen
    // REAL playback: the track changed, or the elapsed time
    // advanced between two refreshes. A stale rate has a frozen
    // elapsed time and an unchanged title, so it can never pass.
    // (v18 tried reading PlayerService.isPlaying by calling its
    // Swift getter address — that getter is a key-path thunk that
    // takes its object from x20, not x0, so the call crashed the
    // app on launch. Deleted; never call a Swift getter address
    // for the icon again.)
    NSString *rawTitle = info[MPMediaItemPropertyTitle];
    BOOL hasRealTitle = rawTitle.length > 0;
    BOOL playing = NO;
    if (ratePlaying && hasRealTitle) {
        BOOL titleChanged = gCodaLastRawTitle != nil && ![rawTitle isEqualToString:gCodaLastRawTitle];
        NSNumber *elapsedNum = info[MPNowPlayingInfoPropertyElapsedPlaybackTime];
        BOOL elapsedAdvanced = NO;
        if (elapsedNum) {
            double elapsed = [elapsedNum doubleValue];
            if (gCodaLastElapsed >= 0 && elapsed > gCodaLastElapsed) elapsedAdvanced = YES;
            gCodaLastElapsed = elapsed;
        }
        if (titleChanged || elapsedAdvanced) gCodaSeenRealPlayback = YES;
        playing = gCodaSeenRealPlayback;
        // Only track the title while rate > 0: a title change that
        // happens while paused must still count as "changed" when
        // the user presses play afterwards.
        gCodaLastRawTitle = [rawTitle copy];
    }
    NSString *symbol = playing ? @"pause.fill" : @"play.fill";
    [self.playPauseButton setImage:[UIImage systemImageNamed:symbol]
                          forState:UIControlStateNormal];
    [self refreshTabButtons];
    [self refreshBarVisibility];
}

- (NSString *)subtitleForArtist:(NSString *)artist album:(NSString *)album {
    BOOL hasArtist = artist.length > 0;
    BOOL hasAlbum = album.length > 0;
    if (hasArtist && hasAlbum) return [NSString stringWithFormat:@"%@ · %@", artist, album];
    if (hasArtist) return artist;
    if (hasAlbum) return album;
    return @"Coda";
}

/// Bar visibility (v11 — rewritten). The bar is NEVER hidden any
/// more: while a modal (e.g. Now Playing) is up, the modal's own
/// view covers the bar, so the bar is invisible in practice — and
/// when the modal dismisses, the bar is already there underneath,
/// so it appears the instant the sheet starts sliding away instead
/// of waiting for a timer tick or a viewDidAppear callback (the v10
/// "comes back late" bug). Hiding it was also what made a
/// shrink-back transition impossible: there was nothing to animate.
/// What this method manages now is Z-ORDER only: while a modal is
/// up the host must sit BELOW the topmost presented view, so it
/// never floats above the sheet; when no modal is up the host must
/// sit above the tab bar's own view. Both checks are no-ops when
/// the order is already right.
- (void)refreshBarVisibility {
    if (!self.barHost) return;
    UIWindow *window = [self hostWindow];
    if (!window || self.barHost.superview != window) return;
    self.barHost.hidden = NO;
    UIViewController *top = [self topmostPresentedViewControllerInWindow:window];
    UIView *topView = top ? top.view : nil;
    if (topView && topView.superview == window) {
        NSUInteger hostIdx = [window.subviews indexOfObject:self.barHost];
        NSUInteger topIdx = [window.subviews indexOfObject:topView];
        if (hostIdx != NSNotFound && topIdx != NSNotFound && hostIdx > topIdx) {
            [window insertSubview:self.barHost belowSubview:topView];
        }
    } else {
        UIView *tabsView = self.tabBarController.view;
        if (tabsView && tabsView.superview == window) {
            NSUInteger hostIdx = [window.subviews indexOfObject:self.barHost];
            NSUInteger tabsIdx = [window.subviews indexOfObject:tabsView];
            if (hostIdx != NSNotFound && tabsIdx != NSNotFound && hostIdx < tabsIdx) {
                [window bringSubviewToFront:self.barHost];
            }
        }
    }
}

/// The topmost presented view controller in this window, or nil when
/// no modal is up. (rootViewController is the tab bar controller in
/// Coda, so the chain covers sheets presented from the tabs.)
- (UIViewController *)topmostPresentedViewControllerInWindow:(UIWindow *)window {
    UIViewController *vc = window.rootViewController ?: self.tabBarController;
    if (!vc || !vc.presentedViewController) return nil;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

/// Now Playing dismissal shrink-back (v11). Called from the
/// viewWillAppear swizzle: when a modal is being dismissed, the
/// presenting VC's viewWillAppear fires at the START of the
/// dismissal, with a transitionCoordinator. The bar row starts
/// slightly shrunk + faded and animates back to full size
/// alongside the dismissal, so it reads as "the player shrinks
/// back into the bottom bar" — the native Apple Music feel. This
/// only runs when a modal is actually being dismissed: at
/// viewWillAppear time the presenting VC still has a
/// presentedViewController, while pushes and first appearances
/// have none, so they never trigger it. No-op outside Safari
/// portrait, and deduped by dismissalTransitionInFlight (several
/// VCs' viewWillAppear can fire for one dismissal).
- (void)nowPlayingDismissalWillBeginFromViewController:(UIViewController *)vc {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self nowPlayingDismissalWillBeginFromViewController:vc]; });
        return;
    }
    if (!self.enabled || !self.tabBarController) return;
    if (![[self readStyle] isEqualToString:kStyleSafari]) return;
    if (![self isPortraitInterface]) return;
    if (!self.barHost || !self.barRow) return;
    if (self.dismissalTransitionInFlight) return;
    if (!vc.presentedViewController) return;
    self.dismissalTransitionInFlight = YES;
    // Start slightly shrunk + faded. The sheet still covers the bar
    // at this point, so nothing pops visibly — it is revealed as the
    // sheet slides away, growing back to full size.
    self.barRow.transform = CGAffineTransformMakeScale(0.92, 0.92);
    self.barRow.alpha = 0.55;
    void (^restore)(void) = ^{
        self.barRow.transform = CGAffineTransformIdentity;
        self.barRow.alpha = 1.0;
    };
    id<UIViewControllerTransitionCoordinator> coordinator = vc.transitionCoordinator;
    if (coordinator) {
        // Tracks the dismissal progress, including an interactive
        // swipe-down drag; if the user cancels the dismissal the
        // system reverses the alongside animation for us.
        [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            restore();
        } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            restore();
            self.dismissalTransitionInFlight = NO;
        }];
    } else {
        [UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            restore();
        } completion:^(BOOL finished) {
            restore();
            self.dismissalTransitionInFlight = NO;
        }];
    }
}

#pragma mark - Notifications

- (void)defaultsDidChange:(NSNotification *)note {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self defaultsDidChange:note]; });
        return;
    }
    [self applyCurrentStyle];
}

@end

#pragma mark - Page-appearance trigger (v7)

/// UIViewController category: after ANY page appears, re-check the
/// Settings entry. This is the v7 MAIN trigger for the Settings
/// detection — the 1s poll is only a backup. The swizzle is installed
/// once in CodaTweakInit; the replacement calls the original
/// implementation first, then the (cheap, bounded) check, so the
/// "x插件" button appears the moment the Settings page opens
/// instead of up to 1s later — and it fires for pages in ANY
/// window, not just the key window's hierarchy.
@interface UIViewController (CodaTweakAppear)
- (void)codaTweak_viewDidAppear:(BOOL)animated;
- (void)codaTweak_viewWillAppear:(BOOL)animated;
@end

@implementation UIViewController (CodaTweakAppear)

- (void)codaTweak_viewDidAppear:(BOOL)animated {
    // After the exchange, this selector holds the ORIGINAL
    // implementation — this call is NOT recursion at runtime.
    [self codaTweak_viewDidAppear:animated];
    [[CodaTweakManager sharedManager] refreshSettingsEntryButton];
    // v8: every page appearance also re-asserts scrollCollapse
    // (the new page's render can reset the minimize behaviour).
    [[CodaTweakManager sharedManager] maintainScrollCollapse];
    // v10: the moment a page appears — including the page under a
    // just-dismissed Now Playing sheet — the Safari bar's z-order
    // is fixed (v11: the bar is never hidden any more, it is
    // already underneath the sheet when it dismisses).
    // Also re-assert orientation / Safari state / leaked-row cleanup.
    [[CodaTweakManager sharedManager] refreshBarVisibility];
    [[CodaTweakManager sharedManager] handleOrientationIfChanged];
    [[CodaTweakManager sharedManager] maintainSafariBar];
    [[CodaTweakManager sharedManager] removeLeakedPluginBarIfNeeded];
}

/// v11: viewWillAppear swizzle — the dismissal-transition trigger.
/// viewWillAppear fires at the START of a dismissal (unlike
/// viewDidAppear, which fires after the animation is done), with a
/// transitionCoordinator, so the bar row can animate back
/// alongside the sheet sliding away. The manager method itself
/// decides whether a modal is actually being dismissed.
- (void)codaTweak_viewWillAppear:(BOOL)animated {
    // After the exchange, this selector holds the ORIGINAL
    // implementation — this call is NOT recursion at runtime.
    [self codaTweak_viewWillAppear:animated];
    [[CodaTweakManager sharedManager] nowPlayingDismissalWillBeginFromViewController:self];
}

@end

/// Exchange UIViewController.viewDidAppear: with the category method
/// above (once). Standard method_exchangeImplementations: after the
/// exchange, viewDidAppear: runs the category method (which calls the
/// original via codaTweak_viewDidAppear:), and codaTweak_viewDidAppear:
/// runs the original. The check is main-thread only (viewDidAppear
/// is always main) and bounded, so it cannot stall a transition.
static void CodaInstallViewDidAppearSwizzle(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class cls = [UIViewController class];
        Method orig = class_getInstanceMethod(cls, @selector(viewDidAppear:));
        Method replacement = class_getInstanceMethod(cls, @selector(codaTweak_viewDidAppear:));
        if (orig && replacement) {
            method_exchangeImplementations(orig, replacement);
        }
    });
}

/// v11: same exchange for viewWillAppear: — the dismissal-transition
/// trigger (see codaTweak_viewWillAppear: above). Installed once,
/// next to the viewDidAppear swizzle.
static void CodaInstallViewWillAppearSwizzle(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class cls = [UIViewController class];
        Method orig = class_getInstanceMethod(cls, @selector(viewWillAppear:));
        Method replacement = class_getInstanceMethod(cls, @selector(codaTweak_viewWillAppear:));
        if (orig && replacement) {
            method_exchangeImplementations(orig, replacement);
        }
    });
}

#pragma mark - Constructor (entry point)

__attribute__((constructor)) static void CodaTweakInit(void) {
    @autoreleasepool {
        CodaTweakManager *manager = [CodaTweakManager sharedManager];
        // UI gate: executable name only (v25 — the bundle-ID gate is gone).
        // Playback addresses are resolved at runtime from the running
        // binary's own symbol table, so the bar still appears (and
        // playback still works) in builds other than build 15.
        if (![manager checkTargetApp]) return;
        manager.enabled = YES;
        manager.directPlaybackAvailable = [manager checkDirectPlayback];

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        // Install (or re-install) once the app is up and the window exists.
        [center addObserver:manager
                   selector:@selector(installIfNeeded)
                       name:UIApplicationDidBecomeActiveNotification
                     object:nil];
        [center addObserver:manager
                   selector:@selector(installIfNeeded)
                       name:UIWindowDidBecomeVisibleNotification
                     object:nil];
        // Live style switching from Settings.bundle / the fork's settings.
        [center addObserver:manager
                   selector:@selector(defaultsDidChange:)
                       name:NSUserDefaultsDidChangeNotification
                     object:nil];

        // v10: rotation — reset first, then re-apply for the new
        // orientation (portrait: current style; landscape: native
        // bar only). The handler no-ops when the portrait state
        // did not actually change, so face-up / face-down device
        // rotations are free. The 1s heartbeat is the backup if a
        // notification is missed.
        [center addObserver:manager
                   selector:@selector(orientationDidChange:)
                       name:UIApplicationDidChangeStatusBarOrientationNotification
                     object:nil];
        [center addObserver:manager
                   selector:@selector(orientationDidChange:)
                       name:UIDeviceOrientationDidChangeNotification
                     object:nil];
        [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];

        // Install on the main queue, and keep retrying briefly in case
        // the app sets up its root view controller late (v1 fix).
        dispatch_async(dispatch_get_main_queue(), ^{
            // v7: check the Settings entry on EVERY page appearance,
            // not just on the 1s poll (beta3's Settings page must be
            // caught the moment it opens).
            CodaInstallViewDidAppearSwizzle();
            // v11: viewWillAppear swizzle — the Now Playing
            // dismissal shrink-back transition trigger.
            CodaInstallViewWillAppearSwizzle();
            [manager startInstallRetryTimer];
            [manager installIfNeeded];
            // Poll for the Settings page so its nav bar gets the
            // "x插件" entry button (v3) — backup to the swizzle.
            [manager startSettingsEntryTimer];
        });
    }
}

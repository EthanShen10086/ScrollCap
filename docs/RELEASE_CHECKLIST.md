# ScrollCap — TestFlight & App Store 提交清单

> 适用于 iOS / iPadOS / macOS 版本。提交前逐项勾选；标记 **需人工确认** 的项目必须在 Xcode / App Store Connect 中实际验证。

## 1. 工程与构建

- [ ] 使用 Xcode 16+ 打开 `ScrollCap.xcodeproj`（如修改过 `project.yml`，先运行 `xcodegen generate`）。
- [ ] `ScrollCap-iOS` 与 `ScrollCap-macOS` 两个 scheme 在 Debug / Release 下均能无错误、无新增警告地构建。**需人工确认**
- [ ] **不要**在 App Store / TestFlight 构建中定义 `ENABLE_EXTERNAL_PAYMENTS`。该编译开关默认关闭，关闭时付费页只展示 Apple StoreKit 内购。
- [ ] 版本号 `MARKETING_VERSION` 与构建号 `CURRENT_PROJECT_VERSION` 已递增。
- [ ] 运行 SwiftLint（`swiftlint lint --strict`）与 SwiftFormat（`swiftformat --lint .`）。
- [ ] 运行包测试：`cd Packages/SharedModels && swift test` 等。

## 2. 支付合规（App Store 审核指南 3.1.1 / 3.1.2）

- [ ] 付费页仅显示 Apple 内购商品（StoreKit 2）、**恢复购买**、**使用条款** 与 **隐私政策** 链接。**需人工确认**
- [ ] 付费页不出现 Apple Pay、Stripe、微信支付、支付宝、PayPal 等第三方支付入口，也不出现跳转到外部购买的按钮或文案。**需人工确认**
- [ ] `scrollcap://payment` 深链在默认构建中不触发任何第三方支付回调处理。
- [ ] App Store Connect 中已创建并提交内购商品：`scrollcap_pro_lifetime`（非消耗型）、`scrollcap_pro_monthly` 及订阅组内其他订阅，且状态为“准备提交”并随版本一起提交审核。**需人工确认**
- [ ] 使用 Sandbox 账户完整测试：购买、取消购买、恢复购买、订阅过期/续订、家庭共享（如开启）。**需人工确认**
- [ ] 订阅商品在 App Store 描述或应用内展示订阅名称、时长、价格及自动续订说明。

## 3. 元数据与链接

- [ ] 将 `docs/` 目录发布为可公开访问的网页（例如 GitHub Pages：Settings › Pages › 从 `master` 分支的 `/docs` 目录发布），或部署到自有域名。**需人工确认**
- [ ] App Store Connect “隐私政策 URL” 指向已发布的 `docs/privacy.html`。
- [ ] App Store Connect “支持 URL” 指向已发布的 `docs/support.html`。
- [ ] 若启用了 GitHub Pages 或自有域名，更新 `App/Shared/Store/PaywallView.swift` 中 `LegalLinks.privacyPolicy` / `LegalLinks.support`，以及设置页链接。当前默认指向仓库 `docs/` 的 GitHub 页面。
- [ ] 准备中英文 App 名称、副标题、描述、关键词、宣传文本；截图覆盖 6.9"/6.5" iPhone、13" iPad 与 Mac。
- [ ] 审核备注中说明屏幕录制 / 直播扩展的用途，并提供审核测试说明（无需账户登录）。

## 4. 隐私

- [ ] App Store Connect “App 隐私”问卷与 `PrivacyInfo.xcprivacy` 一致（当前声明不收集数据、不追踪）。如后续接入分析或崩溃上报服务，需同步更新。
- [ ] 隐私政策内容与实际行为一致：截图、OCR 文字、标题、备注、标签本地存储；OCR 在设备本地完成；iCloud 同步为可选 Pro 功能，数据存于用户自己的 iCloud。
- [ ] 检查权限用途说明（屏幕录制、照片等）文案清晰且已本地化。

## 5. 功能回归（需人工确认）

- [ ] iOS：通过直播扩展完成一次滚动截图，结果出现在历史中。
- [ ] macOS：通过菜单栏或 ⇧⌘6 完成一次区域滚动截图。
- [ ] 历史记录：退出并重新打开 App 后，历史截图仍然存在（本次新增本地持久化）。
- [ ] 搜索：按标题、OCR 文字、备注、标签、日期搜索均能命中；无结果时显示空状态。
- [ ] 标签：添加、删除标签；多个标签同时筛选；重启后标签保留。
- [ ] 旧版本数据：覆盖安装旧版本后，历史清单可正常读取（旧记录无标签字段时默认为空）。
- [ ] 删除截图后，重启 App 不会再次出现。
- [ ] 深色模式、动态字体、VoiceOver、长者模式、未成年人模式（隐藏购买入口）显示正常。
- [ ] iCloud 同步开关与状态显示正常（Pro）。

## 6. TestFlight

- [ ] Archive 并上传到 App Store Connect（iOS 与 macOS 分别处理）。
- [ ] 通过出口合规问答（如仅使用系统 HTTPS，可声明豁免）。
- [ ] 添加内部测试员；外部测试需先通过 Beta 审核。
- [ ] 收集测试反馈并修复阻断问题后再提交正式审核。

## 7. 提交审核

- [ ] 选择正确的构建版本，关联内购商品。
- [ ] 填写审核联系人信息与备注。
- [ ] 确认发布方式（手动 / 自动 / 分阶段发布）。
- [ ] 提交审核。

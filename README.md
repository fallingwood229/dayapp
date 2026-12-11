# DayApp（暂名）— 日程 + 拍照记饮食

## 当前阶段：冒烟测试（第 0 步）

目标只有一个：**证明 AlarmKit 能在免费自签的 App 里跑起来**。
通了再写正式功能，不通就别浪费时间写别的。

## 流程

1. 我改代码（都在 D:\dayapp）
2. `scripts\publish.ps1` 用 GitHub API 把代码传到一个公开仓库（不用装 git）
3. GitHub Actions 的 macos-26 runner 用 Xcode 26.6 编出**未签名** ipa
4. 你把 ipa 拖进 Sideloadly，用自己的 Apple ID 签，插线装进 iPhone 17
5. 打开 App → ①请求权限 → ②10 秒后响 → 锁屏/静音看它响不响

## 已知事实（2026-12-12 核实）

- `macos-26` runner 默认 Xcode 26.6，带 iOS 26.0/26.1/26.2/26.4/26.5 SDK
- AlarmKit **不需要特殊 entitlement**（参考实现的 .entitlements 是空 `<dict/>`）
- `Info.plist` 必须有 `NSAlarmKitUsageDescription`
- 未签名 ipa 由 Sideloadly 本地签名，免费 Apple ID 证书 7 天过期

## 文件

- `project.yml` — xcodegen 工程描述（不手写 .xcodeproj，避免几百行 pbxproj 出错）
- `Sources/SmokeView.swift` — 冒烟测试界面 + AlarmKit 调度
- `.github/workflows/build.yml` — 云端构建
- `scripts/publish.ps1` — 上传 + 触发 + 取产物

## 需要你准备

- GitHub 账号 + 一个 Personal Access Token（勾 `repo` 和 `workflow`）
- Windows 上装 Sideloadly（sideloadly.io）和「Apple 设备」App（微软商店，给 Sideloadly 提供 USB 通讯）
- Apple ID 开好双重认证

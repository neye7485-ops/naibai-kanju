# 念白看剧 iOS 版（无 AI 功能）

iPhone 专用原生 App，SwiftUI + AVPlayer，和桌面版 v1.2 的搜索/聚合逻辑保持一致，**不包含任何 AI/本地模型**，安装包很小。

## 功能

- **搜索**：并发请求所有启用的苹果 CMS 采集源，**边搜边加载**——每到一个源立刻合并刷新海报墙，最慢的源不拖住页面；支持中途「停止」，保留已到结果。
- **同剧聚合**：同一部剧的不同季/版本（如 庆余年 / 庆余年第一季 / 庆余年第2季 / 庆余年特别版）合并成一张卡；详情页顶部「季/版本」标签切换，各季独立选集和线路。`庆余年1` 这类写法只在同批有显式分季时并入，不会误并电影续集。
- **线路下拉按画质+速度排序**：`0.3s · 高清 · 46集 · 巨量资源·jlm3u8`，高清 m3u8 直链优先 → 源响应速度（最近搜索/测速结果，本地记住）→ 集数。详情页和播放器里都能直接换源。
- **播放**：AVPlayer 内嵌，`preferredForwardBufferDuration = 45s` 提前缓冲；拖动用关键帧容差（松手即跳到最近关键帧，不等精确解码）；缓冲时显示「缓冲中…」；支持进度条、选集菜单、上下集、换源、0.75x~2x 倍速、自动下一集。
- **收藏 / 历史**：本地保存（UserDefaults），历史按集记录进度，点「继续」从上次位置续播；支持清空。
- **片源管理**：增删采集源、勾选启用、一键测速全部启用源并把速度记下来用于排序。

## 目录

```
ios/
├─ project.yml                      XcodeGen 工程描述（生成 NaibaiKanju.xcodeproj）
├─ .github/workflows/build-ipa.yml  GitHub Actions 一键出未签名 IPA
└─ NaibaiKanju/
   ├─ NaibaiApp.swift               入口
   ├─ Models.swift                  数据结构 + 片名解析/同剧聚合/线路排序
   ├─ AppStore.swift                收藏/历史/片源/倍速本地存储
   ├─ SearchViewModel.swift         并发搜索 + 边搜边加载 + 测速记录
   ├─ RootView.swift                底部四页 + 搜索页
   ├─ DetailView.swift              详情：季/版本切换、线路排序下拉、选集
   ├─ PlayerView.swift              AVPlayer 播放器与缓冲/秒拖逻辑
   ├─ LibraryViews.swift            收藏页、历史页
   └─ SourcesView.swift             片源管理页
```

## 怎么装到 iPhone

> 重要说明：本项目在 Windows 上编写，本机没有 Xcode / iOS SDK，**没有在本机编译和签名**。下面两种方式任选其一；工程源码已写完整，按标准 XcodeGen 工程组织。

### 方式 A：没有 Mac（推荐，全程在 Windows/网页完成）

1. 在 GitHub 新建一个仓库，把 `ios/` 目录里的**全部内容**（包含隐藏的 `.github` 文件夹）上传到仓库根目录。
2. 打开仓库的 **Actions → build-ipa → Run workflow**，等约 3~5 分钟。
3. 在本次运行的 Artifacts 里下载 `NaibaiKanju-unsigned-ipa`，解压得到 `NaibaiKanju-unsigned.ipa`。
4. Windows 上安装 [Sideloadly](https://sideloadly.io/)（或 AltStore），用数据线连 iPhone，把 IPA 拖进 Sideloadly，输入自己的 Apple ID 和密码自签安装（手机需信任开发者证书：设置 → 通用 → VPN与设备管理）。
   - 免费 Apple ID 签名 7 天过期，过期后重新用 Sideloadly 签一次即可；有付费开发者账号签一次可用一年。
   - 首次安装需在 iPhone「设置 → 隐私与安全性 → 开发者模式」打开开发者模式并重启（iOS 16+）。

### 方式 B：有 Mac + Xcode

```bash
brew install xcodegen
cd ios
xcodegen generate
open NaibaiKanju.xcodeproj
```
Xcode 里选中 `NaibaiKanju` target → Signing & Capabilities 选择自己的 Team（可改 Bundle Identifier，如 `com.你的名字.kanju`）→ 连接 iPhone 运行即可。

## 已知限制

- iOS 的 AVPlayer 不能像桌面 mpv 那样控制磁盘缓存和回看缓冲，也不能设 `--hr-seek=no` 之类参数；这里的秒开/秒拖靠「提前缓冲 45 秒 + 关键帧容差 seek + 缓冲提示」实现。拖回已缓冲区间基本瞬时；拖到未缓冲区间要等 1~2 秒分片下载（取决于源站速度），属 iOS 播放器与源站限制。
- 采集源接口都是 http/https，App Transport Security 已放开任意加载（`NSAllowsArbitraryLoads`）。
- 源站 m3u8 可能失效/带鉴权，播放失败时在播放器右上角「换源」切其他线路。
- 工程未在本机编译验证（Windows 无 Swift 工具链）；若构建报错，优先检查 XcodeGen 生成后 Info.plist 的 ATS 配置和 Swift 版本。

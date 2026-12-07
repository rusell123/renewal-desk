# 续期台 · Renewal Desk

续期台是一个用 SwiftUI 编写的 macOS 应用，集中查看订阅到期日和剩余天数。

- **eSIM 与 VPN** · 首页按到期日排列，临近到期和已过期的订阅会标红。默认提前 7 天，可在应用内调整。
- **订阅资料** · 可选填手机号、备注和续费规则。续费后可手动更新到期日。
- **AI API 用量** · 手动记录每项服务的输入和输出 token，按月汇总。
- **银行卡记录** · 用昵称区分卡片，手动登记已完成的转账和日期。

## 在 Mac 上构建

需要 macOS 13 或更新版本，以及包含 macOS 14 SDK 或更新版本的 Xcode 或 Xcode Command Line Tools。

```sh
zsh build.sh
```

脚本运行内置测试，并在 `build/` 下生成支持 Apple Silicon 和 Intel 的应用及 ZIP。解压后打开 `续期台 1.3.app`。

## 数据存放位置

应用把数据保存在本机的 `~/Library/Application Support/RenewalDesk/`。同一台 Mac 上的新版会直接读取已有记录。

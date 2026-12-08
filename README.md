# HeadphoneBridge

让 3.5mm 线控耳机的中键代替键盘上的 Fn 键：在飞书里**按一下中键开始语音输入，再按一下结束**，文字直接出现在输入框里。飞书本身不需要任何改动。

![状态页](docs/screenshot-status.png)

## 为什么需要它

飞书 Mac 端支持「长按 Fn 键语音输入」，但手得离开耳机去找键盘左下角的小地球键。HeadphoneBridge 把这个动作搬到耳机线控上：说话时不用碰电脑。

它只做两件事：**读耳机的按键状态**（HID 设备直读），**向系统发送 Fn 按键**。不修改飞书，不拦截键盘、触控板或鼠标事件，不联网。

![原理](docs/screenshot-about.png)

## 怎么用

1. 点一下飞书的输入框
2. 按一下耳机中键，说话（菜单栏图标变成声波）
3. 再按一下中键，文字上屏

开始和结束各会让系统触发一次播放/暂停；录音中切出飞书或超过 60 秒会自动结束。

## 三种触发模式

| 模式 | 交互 | 适用 |
|---|---|---|
| **点按模式**（默认） | 按一下开始，再按一下结束 | 线控的麦克风和中键共用一根线，**按住时麦克风会被短路**，所以"按住说话"在这类线控上录不到声音 |
| 阈值模式 | 按住 ≥ 阈值才触发，松开结束；短按保留系统的播放/暂停 | 麦克风不受按键影响的耳机（如 USB 会议耳机） |
| 立即模式（实验） | 按下即触发 | 同上，更跟手但未充分验证 |

阈值、Fn 最短保持时长、生效应用等都在「高级设置」里，改动即保存。

## 安装（从源码构建）

需要 macOS 13+ 与 Xcode Command Line Tools（`xcrun swiftc`）。在 macOS 15.6.1 上验证。

```bash
git clone https://github.com/isVackiee/HeadphoneBridge.git
cd HeadphoneBridge
./build.sh --install      # 编译、签名、安装到 /Applications 并启动
```

首次启动需要到 **系统设置 → 隐私与安全性 → 辅助功能** 里打开 HeadphoneBridge（发送 Fn 键所必需，只需一次）。

> 默认是 ad-hoc 签名，每次重新编译后需要重新勾选一次授权。想免掉这一步，可设置 `HB_SIGN_KEYCHAIN_DIR` 指向一个包含自签名代码签名证书的钥匙串目录，`build.sh` 会自动用它签名（见脚本头部说明）。

不想编译的话，直接把 `/Applications/HeadphoneBridge.app` 从一台已安装的机器拷过来也能用。

## 权限与隐私

- **辅助功能（必需）**：向系统发送 Fn 键事件
- **登录项（可选）**：开机自动启动
- **不会申请**：麦克风（录音由飞书完成）、屏幕录制、输入监控、网络访问
- 日志只写在本机 `~/Library/Logs/HeadphoneBridge.log`，超过 1MB 自动轮转

## 已知限制

- 目前只验证了 Apple 规范的 3.5mm 线控（系统里显示为 `Headset`，Transport = Audio）；蓝牙耳机尚未验证
- 飞书的部分窗口运行在 `com.electron.lark.helper` 子进程里，目标应用按 Bundle ID 前缀匹配
- 如果飞书升级后改变了 Fn 键的检测方式，可能需要更新本工具

## 目录结构

```
Sources/          Swift 源码（菜单栏应用，无第三方依赖）
  HeadsetHID.swift   HID 直读，唯一的输入来源
  BridgeEngine.swift 状态机：中键 → 模拟 Fn
  FnPoster.swift     唯一的输出：Fn 按下/松开
  MainWindow.swift   主窗口（状态 / 使用说明）
  StatusMenu.swift   菜单栏图标与菜单
  AppSettings.swift  设置持久化
  Logger.swift       异步日志
Resources/        Info.plist、Logo、AppIcon.icns（由 tools/make_icon.sh 生成）
tools/            图标生成脚本
build.sh          编译 / 签名 / 安装
```

## 许可证

[MIT](LICENSE)

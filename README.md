<div align="center">

<img src="Resources/AppIcon.png" width="96" height="96" alt="MIC App Icon" />

# MIC

面向 macOS 的小米蓝牙语音遥控器（RC003）按键映射与无线麦克风工具。

<sub>macOS 27 · Apple Silicon · Swift / CoreBluetooth / CoreAudio · 仅需 Command Line Tools</sub>

</div>

---

## 概览

MIC 常驻于 macOS 菜单栏，将小米蓝牙语音遥控器 2 Pro（`RC003`，`0x2717:0x32B8`）的 13 颗物理按键与内置麦克风直接接入系统。

- **全键映射**：通过 `IOHIDManager`、`hidutil` 与 `CGEvent` 独立接管全部 13 颗按键，支持自定义单按与双击动作（快捷键录制、`Fn`、右键、系统功能、媒体控制）。
- **无边框悬浮界面**：点击菜单栏图标直接呼出无边框遥控器与液态玻璃浮层，点击任意按键平滑放大特写并调整映射；点击机身可拖拽位置，点击外部自动隐藏。
- **内置无线麦克风**：通过单条 BLE 链路同时读取标准电量服务（`180F`）与 ATVV 语音服务（`AB5E0001`），本地实时解码 16 kHz IMA-ADPCM 音频并经独立 CoreAudio HAL 驱动（`MIC 遥控器`）输出为系统麦克风。
- **独立免 Xcode 构建**：全部源码使用系统自带 Command Line Tools（`swiftc` 与 `clang`）编译，零第三方 Swift 包依赖。

---

## 系统要求

| 项目 | 要求 |
| --- | --- |
| 操作系统 | macOS 27 及以上（Apple Silicon） |
| 硬件设备 | 小米蓝牙语音遥控器 2 Pro（型号 `RC003`，VID `0x2717` / PID `0x32B8`） |
| 编译环境 | macOS Command Line Tools（`xcode-select --install`） |
| 系统权限 | 输入监控、设备控制和数据访问（辅助功能）、蓝牙 |

---

## 构建与安装

### 1. 编译并安装主程序

```zsh
./build.sh
```

脚本会在临时目录完成编译与本地签名，并安装至 `/Applications/MIC.app`（同时将虚拟麦克风驱动打包至应用资源内）。

### 2. 安装虚拟麦克风驱动（启用遥控器收音）

```zsh
sudo ./Driver/install-driver.sh
```

该步骤会将 `MICAudio.driver` 安装到 `/Library/Audio/Plug-Ins/HAL/` 并重启 `coreaudiod`。驱动对外呈现为 USB 传输类型的双声道设备 **`MIC 遥控器`**（UID `MICAudio2ch_UID`），可被系统听写、豆包输入法、微信输入法及其他音频软件直接识别。

### 3. 首次使用

1. 在 macOS 系统蓝牙中配对并连接小米蓝牙语音遥控器。
2. 启动 `/Applications/MIC.app`，根据面板提示开启「输入监控」「设备控制和数据访问」与「蓝牙」权限。
3. 点击底部 `⋯` 菜单中的 **设为系统麦克风**（或在目标语音输入软件中将麦克风选择为 **MIC 遥控器**）。
4. 按住遥控器语音键即可直接收音，松开结束（RC003 硬件单次连续收音上限约 60 秒）。

---

## 默认按键映射

| 按键 | 单按 | 双击 |
| --- | --- | --- |
| 电源 | `Esc` | — |
| 语音 | `Fn`（同时开启遥控器收音） | — |
| 上 | `↑` | `⌘A` |
| 下 | `↓` | — |
| 左 | `←` | 上一曲 |
| 右 | `→` | — |
| 确认 | `Return` | — |
| 返回 | `Delete` | — |
| 主页 | 显示桌面 | — |
| 菜单 | 右键（菜单键） | — |
| 音量 + | `⌘C` | — |
| 音量 - | `⌘V` | — |
| TV | `⌘W` | — |

---

## 配置与细节

配置文件位于：

```text
~/Library/Application Support/MIC/config.json
```

- **双击判定窗口**：`timing.doubleClickMs` 默认 `250` 毫秒（有效范围 `80–1000`）。当某颗按键配置了双击动作时，单按会在该窗口结束后触发；未配置双击时单按立即响应。
- **配置热重载与写保护**：支持外部编辑自动重载；若配置文件损坏或版本高于当前程序，自动进入写保护状态，避免普通修改覆盖原文件。
- **麦克风开关**：可通过底部 `⋯` 菜单随时关闭遥控器麦克风（`voiceMicEnabled`），不影响按键映射与电量读取。

---

## 目录结构

```text
MIC/
├── Sources/
│   ├── App.swift                # 应用生命周期、状态栏与无边框悬浮窗调度
│   ├── Model.swift              # 配置模型、热重载与持久化状态
│   ├── HIDRemote.swift          # IOHIDManager 按键监听与差分去重
│   ├── KeyMapper.swift          # hidutil 底层键码屏蔽与 Fn 重映射
│   ├── Gesture.swift            # 单击 / 双击手势状态机
│   ├── Injector.swift           # CGEvent 快捷键、右键、系统与媒体事件注入
│   ├── RemoteBLEBridge.swift    # 统一 BLE 串行桥（电量 + ATVV 协议 + IMA-ADPCM 解码）
│   ├── VoiceAudioBridge.swift   # CoreAudio AudioQueue 低延迟回环与尾音排空
│   ├── RemoteLayout.swift       # 整机布局与 3×3 逆透视单应矩阵
│   ├── RemoteVisualView.swift   # 遥控器矢量渲染与 AppKit 原生拖拽/命中层
│   ├── KeyEditorPopover.swift   # 液态玻璃按键映射浮层
│   ├── ShortcutRecorder.swift   # 本地快捷键录制器
│   ├── SettingsView.swift       # 主视图、底部 Dock 与权限清单
│   └── StatusBarIcon.swift      # 菜单栏图标绘制
├── Driver/                      # 虚拟麦克风 HAL 驱动源码与安装/卸载脚本
├── Resources/                   # 应用图标资源
├── Scripts/                     # 图标生成脚本
├── Probe/                       # 硬件键值与 BLE 探针工具
└── build.sh                     # 单步编译、签名与安装脚本
```

---

## 卸载

```zsh
# 1. 卸载虚拟麦克风驱动
./Driver/uninstall-driver.sh

# 2. 退出并移除应用与本地配置
pkill -x MIC || true
rm -rf /Applications/MIC.app
rm -rf "$HOME/Library/Application Support/MIC"
```

---

## 致谢与许可

- 虚拟音频驱动 `Driver/BlackHole.c` 基于 Existential Audio 的 [BlackHole](https://github.com/ExistentialAudio/BlackHole)（`v0.7.1`，GPL-3.0 协议，完整许可文本见 [Driver/LICENSE.BlackHole](Driver/LICENSE.BlackHole)），仅修改设备传输类型为 `kAudioDeviceTransportTypeUSB` 以兼容系统及第三方语音输入软件。
- 蓝牙音频协议参考了 Google Android TV Voice（ATVV）规范及开源社区实践。

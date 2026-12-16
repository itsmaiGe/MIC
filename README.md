<br />

<div align="center">
  <img src="Resources/AppIcon.png" width="88" height="88" alt="MIC" />
  <h1>MIC</h1>
  <p><strong>小米蓝牙遥控器 2 Pro 的 macOS 按键映射与无线麦克风工具。</strong></p>
  <p>
    <sub>macOS 27 &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; RC003（0x2717:0x32B8）&nbsp;·&nbsp; 仅需 Command Line Tools</sub>
  </p>
</div>

<br />

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/preview-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="Resources/preview-light.png" />
    <img src="Resources/preview-light.png" width="840" alt="MIC 悬浮总览与 3D 按键特写界面" />
  </picture>
</div>

<br />

<table>
  <tr>
    <td width="33.3%" valign="top">
      <h4>全键映射</h4>
      <p>通过 <code>IOHIDManager</code>、<code>hidutil</code> 与 <code>CGEvent</code> 独立接管全部 13 颗按键，支持自定义单按与双击：快捷键录制、<code>Fn</code>、右键、系统操作及媒体控制。</p>
    </td>
    <td width="33.3%" valign="top">
      <h4>内置无线麦克风</h4>
      <p>单条 BLE 链路同时读取电量（<code>180F</code>）与 ATVV 语音流（<code>AB5E0001</code>），实时解码 16 kHz 音频并经独立 USB 虚拟麦克风驱动输出至系统。</p>
    </td>
    <td width="33.3%" valign="top">
      <h4>无边框悬浮交互</h4>
      <p>点击菜单栏图标直出无边框遥控器与液态玻璃控件，点击按键平滑放大并 3D 侧倾特写；按住机身拖动定位，点击外部自动隐藏。</p>
    </td>
  </tr>
</table>

<br />

## 快速开始

<sub>要求：macOS 27 及以上（Apple Silicon） · 小米蓝牙遥控器 2 Pro（<code>RC003</code>） · 系统已安装 <code>xcode-select --install</code></sub>

<br />

#### 1. 编译并安装应用

```zsh
./build.sh
```

<sub>零第三方 Swift 依赖，使用系统自带 <code>swiftc</code> 与 <code>clang</code> 编译、临时签名并安装至 <code>/Applications/MIC.app</code>。</sub>

<br />

#### 2. 安装虚拟麦克风驱动

```zsh
sudo ./Driver/install-driver.sh
```

<sub>将 <code>MICAudio.driver</code> 安装至 <code>/Library/Audio/Plug-Ins/HAL/</code> 并重启 <code>coreaudiod</code>。设备以 USB 传输类型注册为 <strong>MIC 遥控器</strong>（<code>MICAudio2ch_UID</code>），可被系统听写、豆包输入法、微信输入法及其他音频软件直接识别。</sub>

<br />

#### 3. 首次使用

1. 在 macOS 系统设置中通过蓝牙配对并连接 **小米蓝牙遥控器 2 Pro**。
2. 打开 `/Applications/MIC.app`，按面板提示开启「输入监控」「设备控制和数据访问」与「蓝牙」权限。
3. 点击底部 `⋯` 菜单中的 **设为系统麦克风**（或在语音输入软件中选择 **MIC 遥控器**），按住物理语音键即可直接收音。

<br />

---

<br />

## 默认键位

| 按键 | 单按 | 双击 | &nbsp; | 按键 | 单按 | 双击 |
| :--- | :--- | :--- | :---: | :--- | :--- | :--- |
| **电源** | `Esc` | — | | **返回** | `Delete` | — |
| **语音** | `Fn`（同步收音） | — | | **主页** | 显示桌面 | — |
| **上** | `↑` | `⌘A` | | **菜单** | 右键（菜单键） | — |
| **下** | `↓` | — | | **音量 +** | `⌘C` | — |
| **左** | `←` | 上一曲 | | **音量 -** | `⌘V` | — |
| **右** | `→` | — | | **TV** | `⌘W` | — |
| **确认** | `Return` | — | | | | |

<br />

---

<br />

## 配置与细节

- **配置文件**：位于 `~/Library/Application Support/MIC/config.json`，支持外部编辑热重载；若文件损坏或版本高于当前程序，自动进入写保护。
- **双击判定窗口**：`timing.doubleClickMs` 默认 `250 ms`（有效范围 `80–1000 ms`）。未设置双击的按键单按立即触发；已设置双击的按键会在窗口结束后判定单按。
- **语音收音说明**：可通过底部 `⋯` 菜单随时开关遥控器麦克风（`voiceMicEnabled`）；`AudioQueue` 显式绑定虚拟回环设备，不影响系统默认扬声器或蓝牙耳机音质。RC003 硬件固件单次连续按住收音上限约 60 秒。

<details>
<summary>查看项目目录结构</summary>

<br />

```text
MIC/
├── Sources/
│   ├── App.swift                # 应用生命周期、状态栏与无边框悬浮窗调度
│   ├── Model.swift              # 配置模型、热重载与持久化状态
│   ├── HIDRemote.swift          # IOHIDManager 按键监听与帧差分去重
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
├── Resources/                   # 应用图标与界面预览图
├── Scripts/                     # 图标生成脚本
├── Probe/                       # 硬件键值与 BLE 探针工具
└── build.sh                     # 单步编译、签名与安装脚本
```

</details>

<br />

---

<br />

## 卸载

```zsh
./Driver/uninstall-driver.sh
pkill -x MIC || true
rm -rf /Applications/MIC.app
rm -rf "$HOME/Library/Application Support/MIC"
```

<br />

---

<br />

## 致谢与许可

<sub>虚拟麦克风驱动 <code>Driver/BlackHole.c</code> 基于 Existential Audio 的 <a href="https://github.com/ExistentialAudio/BlackHole">BlackHole</a>（<code>v0.7.1</code>，GPL-3.0 协议，完整许可见 <a href="Driver/LICENSE.BlackHole">Driver/LICENSE.BlackHole</a>），仅修改设备传输类型为 <code>kAudioDeviceTransportTypeUSB</code>。蓝牙语音通道参考 Google Android TV Voice（ATVV）规范与开源社区实现。</sub>

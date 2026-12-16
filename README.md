<br />

<div align="center">
  <img src="Resources/AppIcon.png" width="88" height="88" alt="MIC" />
  <h1>MIC</h1>
  <p>小米蓝牙遥控器 2 Pro 的 macOS 按键映射与无线麦克风工具。</p>
  <p><sub>macOS 27 &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; RC003（0x2717:0x32B8）</sub></p>
</div>

<br />

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/preview-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="Resources/preview-light.png" />
    <img src="Resources/preview-light.png" width="840" alt="MIC" />
  </picture>
</div>

<br />

## 安装

从 [Releases](https://github.com/itsmaiGe/MIC/releases) 下载，或本地编译（需 Command Line Tools）：

```zsh
./build.sh
sudo ./Driver/install-driver.sh
```

打开 `/Applications/MIC.app`，按提示授予「输入监控」「设备控制」与「蓝牙」权限；在底部 `⋯` 菜单点击 **设为系统麦克风**（设备名 **MIC 遥控器**），按住语音键即可收音。

<br />

## 默认键位

| 按键 | 单按 | 双击 | &nbsp; | 按键 | 单按 | 双击 |
| :--- | :--- | :--- | :---: | :--- | :--- | :--- |
| 电源 | `Esc` | — | | 返回 | `Delete` | — |
| 语音 | `Fn` | — | | 主页 | 显示桌面 | — |
| 上 | `↑` | `⌘A` | | 菜单 | 右键 | — |
| 下 | `↓` | — | | 音量 + | `⌘C` | — |
| 左 | `←` | 上一曲 | | 音量 - | `⌘V` | — |
| 右 | `→` | — | | TV | `⌘W` | — |
| 确认 | `Return` | — | | | | |

<sub>配置位于 <code>~/Library/Application Support/MIC/config.json</code> · 双击判定窗口默认 <code>250 ms</code>（<code>timing.doubleClickMs</code>） · 单次连续收音上限约 60 秒</sub>

<br />

## 卸载

```zsh
./Driver/uninstall-driver.sh
pkill -x MIC || true
rm -rf /Applications/MIC.app "$HOME/Library/Application Support/MIC"
```

<br />

<sub>虚拟麦克风驱动基于 <a href="https://github.com/ExistentialAudio/BlackHole">BlackHole</a>（GPL-3.0，见 <a href="Driver/LICENSE.BlackHole">LICENSE.BlackHole</a>）。</sub>

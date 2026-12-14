# MIC

面向 macOS 的小米蓝牙语音遥控器（RC003，`0x2717:0x32B8`）轻量按键映射工具。

## 目标

- 仅做按键映射与基础状态展示，不包含语音收音、虚拟声卡驱动、自动更新或诊断上报。
- 菜单栏图标展示连接状态与剩余电量。
- 单页设置窗口，支持修改全部 13 颗按键的单按、双击与长按连发配置。
- 零第三方依赖，使用 macOS 系统 CommandLineTools 编译为 `.app`（安装到 `~/Applications/MIC.app`）。

## 构建与安装

```zsh
./build.sh
```

编译中间产物默认放在 `/tmp/mic-build`，完成后临时签名并安装到 `~/Applications/MIC.app`。

## 文档

- 设计方案与分步计划见 [DESIGN.md](DESIGN.md)。
- 实机探针命令行工具见 [Probe/README.md](Probe/README.md)。

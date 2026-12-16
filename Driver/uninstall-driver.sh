#!/bin/bash
set -euo pipefail

DRIVER_DST="/Library/Audio/Plug-Ins/HAL/MICAudio.driver"
if [[ -d "$DRIVER_DST" ]]; then
  sudo rm -rf "$DRIVER_DST"
  sudo killall -9 coreaudiod || true
  echo "已卸载虚拟麦克风驱动并重启 coreaudiod"
else
  echo "未安装 MICAudio.driver"
fi

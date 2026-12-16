#!/bin/bash
set -euo pipefail

SRC_DRIVER="${1:-/Applications/MIC.app/Contents/Resources/MICAudio.driver}"
DST_DIR="/Library/Audio/Plug-Ins/HAL"
DST_DRIVER="$DST_DIR/MICAudio.driver"

if [[ ! -d "$SRC_DRIVER" ]]; then
  echo "找不到驱动包: $SRC_DRIVER" >&2
  exit 1
fi

mkdir -p "$DST_DIR"
rm -rf "$DST_DRIVER"
ditto "$SRC_DRIVER" "$DST_DRIVER"
chown -R root:wheel "$DST_DRIVER"
chmod -R a+rX "$DST_DRIVER"
killall -9 coreaudiod || true
echo "已安装虚拟麦克风驱动至 $DST_DRIVER 并重启 coreaudiod"

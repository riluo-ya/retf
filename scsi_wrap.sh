#!/data/data/com.termux/files/usr/bin/bash
# 参数换位器：termux-usb 把 fd 放在最后，scsi_dump 要 fd 在第一位
# 以脚本自身所在目录定位 scsi_dump，仓库克隆到任何位置都能直接跑
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
EXE="$SCRIPT_DIR/scsi_dump"
if [ $# -lt 1 ]; then
    echo "用法: $0 [scsi_dump参数...] <fd>" >&2
    exit 1
fi
FD="${!#}"
if [ $# -gt 1 ]; then
    ARGS=("${@:1:$(( $# - 1 ))}")
else
    ARGS=()
fi
echo "[wrapper] fd=$FD  参数: ${ARGS[*]}" >&2
exec "$EXE" "$FD" "${ARGS[@]}"

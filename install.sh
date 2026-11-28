#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  reTF 一键安装脚本（克隆仓库版）
#  无 root，用 Termux + OTG 读卡器，救回 TF/SD 卡里被删掉的照片
#
#  安装只需两步（克隆仓库即下载全部源码）：
#    pkg install -y git
#    git clone https://github.com/riluo-ya/retf.git && cd retf
#    bash install.sh
#
#  它会做四件事：
#    1. 装依赖（python / clang / libusb / termux-api / curl / git）
#    2. 确认仓库里 7 个脚本齐全
#    3. 编译核心读卡程序 scsi_dump
#    4. 申请存储权限、生成配置，然后进入主菜单
#
#  以后更新脚本：进主菜单选 11（git pull），或在仓库目录里直接 git pull。
# =====================================================================

set -u

# 项目仓库地址
REPO_URL="https://github.com/riluo-ya/retf.git"

# 安装目录 = 脚本所在目录（就是 git clone 出来的目录）
RETF="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
[ -z "${RETF:-}" ] && RETF="$PWD"

# 这个仓库必须带齐的脚本
NEED_FILES="main.sh scsi_dump.c scsi_wrap.sh seg_scan.sh carve_photos.py rename_by_exif.py generate_fonts_json.py"

if [ -t 1 ]; then
    G='\033[1;32m'; Y='\033[1;33m'; R='\033[1;31m'; B='\033[1;36m'; N='\033[0m'
else
    G=''; Y=''; R=''; B=''; N=''
fi
step() { printf "${B}==>%s${N} %s\n" "" "$*"; }
ok()   { printf "${G}[OK]${N} %s\n" "$*"; }
warn() { printf "${Y}[!]${N} %s\n" "$*"; }
err()  { printf "${R}[X]${N} %s\n" "$*"; }
die()  { printf "${R}[X]${N} %s\n" "$*"; exit 1; }

echo ""
echo "=========================================="
echo "  reTF 一键安装  （TF 卡照片恢复工具箱）"
echo "=========================================="
echo ""

# ---------- 1. 环境检查 ----------
step "1/4 检查环境"
if [ -z "${PREFIX:-}" ]; then
    warn "没检测到 Termux 环境（\$PREFIX 为空），本脚本是给 Android Termux 用的"
    printf "    仍然继续？[1=继续 0=退出]（默认 0）："
    read -r go
    [ "${go:-0}" = "1" ] || exit 1
fi
command -v pkg >/dev/null 2>&1 || warn "没找到 pkg（非 Termux？），将跳过依赖安装"
ok "环境检查通过"

# ---------- 2. 安装依赖 ----------
step "2/4 安装依赖（python / clang / libusb / termux-api / curl / git）"
echo ""
echo "     ⚠ 这一步要联网下载几十 MB，通常 2~10 分钟"
echo "       下面会滚动很多行，那就是进度，别关掉 Termux、别锁屏"
echo ""

chk() {
    case "$1" in
        python) command -v python3 >/dev/null 2>&1 ;;
        *)      command -v "$1" >/dev/null 2>&1 ;;
    esac
}

PKGS="python clang libusb termux-api curl git"
NPKG=$(echo "$PKGS" | wc -w | tr -d ' ')
i=0

if command -v pkg >/dev/null 2>&1; then
    printf "     ${B}· 更新软件源列表...${N}\n"
    pkg update -y
    echo ""
    for p in $PKGS; do
        i=$((i + 1))
        if chk "$p"; then
            printf "     ${G}[%d/%d] %-11s 已经装过了，跳过${N}\n" "$i" "$NPKG" "$p"
            echo ""
            continue
        fi
        printf "     ${B}>>> [%d/%d] 开始安装 %s${N}\n" "$i" "$NPKG" "$p"
        pkg install -y "$p"
        if chk "$p"; then
            printf "     ${G}<<< [%d/%d] %s 安装完成 ✓${N}\n" "$i" "$NPKG" "$p"
        else
            printf "     ${R}<<< [%d/%d] %s 安装失败 ✗${N}\n" "$i" "$NPKG" "$p"
            printf "         重试一次？[1=重试 0=跳过继续]（默认 1）："
            read -r r
            if [ "${r:-1}" = "1" ]; then
                printf "     ${B}>>> 重试安装 %s${N}\n" "$p"
                pkg install -y "$p"
                chk "$p" && printf "     ${G}<<< %s 这次装好了 ✓${N}\n" "$p" \
                         || printf "     ${Y}<<< %s 仍然失败，稍后可手动执行：pkg install %s${N}\n" "$p" "$p"
            fi
        fi
        echo ""
    done
else
    warn "没找到 pkg 命令（不是 Termux？），跳过自动安装，请自己确认依赖齐不齐"
fi

command -v python3 >/dev/null 2>&1 || die "python3 没装上，请手动执行：pkg install python"
command -v clang   >/dev/null 2>&1 || die "clang 没装上，请手动执行：pkg install clang"
command -v curl    >/dev/null 2>&1 || die "curl 没装上，请手动执行：pkg install curl"
ok "python3 / clang / curl 就绪"

if command -v termux-usb >/dev/null 2>&1; then
    ok "termux-usb 就绪"
else
    warn "termux-usb 不可用！请确认：① 装了 termux-api 包 ② 从 F-Droid 装了 Termux:API App（和 Termux 同渠道），并给它开自启动 + 后台运行"
fi

# ---------- 3. 检查脚本文件 ----------
step "3/4 检查仓库脚本是否齐全"
missing=0
for f in $NEED_FILES; do
    if [ -f "$RETF/$f" ]; then
        printf "     ${G}√${N} %s\n" "$f"
    else
        printf "     ${R}x${N} %s 缺失\n" "$f"
        missing=$((missing + 1))
    fi
done
if [ "$missing" -gt 0 ]; then
    echo ""
    err "有 $missing 个脚本缺失，仓库可能不完整"
    printf "    请删除后重新克隆：${B}git clone $REPO_URL${N}\n"
    die "安装中止"
fi
chmod +x "$RETF"/*.sh "$RETF"/*.py 2>/dev/null
ok "脚本齐全，已加上执行权限"

# ---------- 4. 编译 + 配置 ----------
step "4/4 编译 scsi_dump、申请权限、写入配置"
printf "     正在编译，通常十几秒...\n"
if clang -O2 -o "$RETF/scsi_dump" "$RETF/scsi_dump.c" -lusb-1.0 2>"$RETF/compile.log"; then
    ok "编译成功：$RETF/scsi_dump"
else
    printf "${R}编译失败，日志：${N}\n"
    tail -20 "$RETF/compile.log" 2>/dev/null
    die "请执行 pkg install clang libusb 后重新运行本脚本"
fi
rm -f "$RETF/compile.log"

command -v termux-setup-storage >/dev/null 2>&1 && termux-setup-storage >/dev/null 2>&1
mkdir -p /storage/emulated/0/DCIM/Camera 2>/dev/null

cat > "$RETF/retf.conf" <<EOF
# reTF 配置（main.sh 会自动读写，也可以手改）
RETF="$RETF"
DEVICE=""
SEG_GB=10
TOTAL_SECTORS=0
ONLY="jpg,png,heic,avi"
MINSIZE=50000
MAXERR=256
MAXFILEMB=120
OUTDIR="~/recovered"
SORTED="~/recovered_已整理"
TMP="~/retf_tmp"
ALBUM="/storage/emulated/0/DCIM/Camera"
EOF
ok "配置已写入 $RETF/retf.conf"

echo ""
echo "=========================================="
printf "${G}  安装完成！${N}\n"
echo "=========================================="
echo "  安装目录：$RETF"
echo "    main.sh                主页菜单"
echo "    scsi_dump              读卡核心程序（已编译）"
echo "    scsi_wrap.sh           参数换位器"
echo "    seg_scan.sh            分段扫描备用脚本"
echo "    carve_photos.py        按文件头抠图"
echo "    rename_by_exif.py      按拍摄时间整理命名"
echo "    generate_fonts_json.py 字体索引工具"
echo ""
echo "  开始之前请确认："
echo "    ① Termux:API App 已装好并允许后台运行"
echo "    ② 手机 OTG 开关已打开（小米默认关、10 分钟自动关）"
echo "    ③ 读卡器 + TF 卡已插好，且不要再往卡里写任何东西"
echo ""
echo "  以后想更新脚本：进 main.sh 选菜单 11（git pull）"
echo "  或在仓库目录执行：git pull && bash main.sh"
echo "  配置和已恢复的照片都会保留"
echo ""
printf "${B}马上进入 $RETF 并启动 main.sh ...${N}\n"
sleep 1

cd "$RETF" || exit 1
exec bash "$RETF/main.sh"

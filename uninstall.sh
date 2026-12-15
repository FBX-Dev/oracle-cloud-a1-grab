#!/usr/bin/env bash
# ============================================================================
#  Oracle Cloud A1 抢机 —— 卸载脚本
#
#  默认只清理本脚本安装的东西：
#    1. 停止并禁用 systemd 服务（a1grab / a1grab-report）
#    2. 删除 /etc/systemd/system 下的 unit 文件
#    3. 删除本仓库目录（BASE）
#
#  默认【保留】~/.oci 与 ~/ocicli：
#    前者可能被其它 OCI 工具共用，后者删了重装也麻烦。
#    需要一起删就加 --purge。
#
#  用法：
#    ./uninstall.sh            # 交互确认
#    ./uninstall.sh --yes      # 不询问直接执行
#    ./uninstall.sh --yes --purge
#
#  许可证：MIT
# ============================================================================
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="${A1GRAB_HOME:-$SCRIPT_DIR}"

YES=0
PURGE=0
for arg in "$@"; do
  case "$arg" in
    --yes|-y) YES=1 ;;
    --purge)  PURGE=1 ;;
    -h|--help)
      sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "未知参数：$arg（用 --help 查看用法）" >&2
      exit 2
      ;;
  esac
done

if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  HAVE_SYSTEMD=1
else
  HAVE_SYSTEMD=0
fi
if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
elif command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
else
  SUDO=""
fi

# 安全护栏：拒绝删除明显不是仓库的目录
if [ -z "$BASE" ] || [ "$BASE" = "/" ] || [ "$BASE" = "$HOME" ]; then
  echo "✗ 拒绝删除危险路径：'$BASE'" >&2
  exit 1
fi
if [ ! -f "$BASE/grab.sh" ]; then
  echo "✗ $BASE 下没有 grab.sh，看起来不是抢机工具目录，已中止。" >&2
  exit 1
fi

echo "将执行以下清理："
echo "  · 停止并删除 systemd 服务：a1grab.service / a1grab-report.service / a1grab-report.timer"
echo "  · 删除目录：$BASE"
if [ "$PURGE" -eq 1 ]; then
  echo "  · 删除 OCI CLI 与凭据：$HOME/ocicli、$HOME/.oci（⚠️ 不可恢复）"
else
  echo "  · 保留 $HOME/ocicli 与 $HOME/.oci（如需删除请加 --purge）"
fi

if [ "$YES" -ne 1 ]; then
  printf "\n确认继续？[y/N] "
  read -r ans || ans=""
  case "$ans" in
    y|Y|yes|YES) ;;
    *) echo "已取消。"; exit 0 ;;
  esac
fi

echo
echo "===== 开始清理 ====="

if [ "$HAVE_SYSTEMD" -eq 1 ]; then
  for unit in a1grab.service a1grab-report.timer a1grab-report.service; do
    $SUDO systemctl disable --now "$unit" >/dev/null 2>&1 || true
  done
  $SUDO rm -f /etc/systemd/system/a1grab.service \
               /etc/systemd/system/a1grab-report.service \
               /etc/systemd/system/a1grab-report.timer
  $SUDO systemctl daemon-reload >/dev/null 2>&1 || true
  $SUDO systemctl reset-failed >/dev/null 2>&1 || true
else
  echo "! 未检测到 systemd，跳过服务清理"
fi

if [ "$PURGE" -eq 1 ]; then
  $SUDO rm -rf -- "$HOME/ocicli" "$HOME/.oci"
fi

# 最后删仓库目录（脚本自身也在里面）。先切到 /，避免当前目录被删后报错。
cd / || true
$SUDO rm -rf -- "$BASE"

echo
echo "===== 清理结果检查 ====="
if [ "$HAVE_SYSTEMD" -eq 1 ]; then
  echo "--- 服务残留 ---"
  find /etc/systemd/system /run/systemd/system /usr/lib/systemd/system \
       -name '*a1grab*' -print 2>/dev/null || true
fi

echo "--- 抢机进程 ---"
pgrep -af 'grab\.sh|a1grab' 2>/dev/null || true

if [ -e "$BASE" ]; then
  echo "仍存在：$BASE"
else
  echo "已删除：$BASE"
fi
[ -e "$HOME/.oci" ] && echo "仍保留：$HOME/.oci（用 --purge 可删）" || true

echo
echo "===== 卸载完成 ====="
echo "提醒："
echo "  · SSH 私钥（如 ~/.ssh/id_rsa）未删除"
echo "  · Oracle 云端实例未操作，需要的话去控制台自行终止"
echo "  · OCI 控制台里的 API Key 建议去 My profile → API keys 撤销"

#!/usr/bin/env bash
# 《角线试玩》Windows 发版流水线，在 Git Bash 中从任意目录运行。
# bash tools/release.sh x.y.z --stage  演练，产物与 QA 日志留在当前工作树
# bash tools/release.sh x.y.z          完整发版，交付到游戏成果存放
set -o igncr  # Git for Windows can check this script out with CRLF.
set -euo pipefail

VER=${1:-}
if [[ ! "$VER" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || $# -gt 2 || ( $# -eq 2 && "$2" != --stage ) ]]; then
  echo "用法: release.sh <版本号 x.y.z> [--stage]" >&2
  exit 2
fi
MODE=${2:-}
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd -W)"
cd "$ROOT"
GODOT="$ROOT/.toolchain/Godot_v4.6.1-stable_win64_console.exe"
TAR=/c/Windows/System32/tar.exe
QA="$ROOT/.toolchain/release-qa/$VER"
FOLDER="角线试玩 v$VER"
ZIP="Angleline-v$VER-Windows-x64.zip"
OUT="$QA/pkg/$FOLDER"
EXE="$OUT/Angleline.exe"

mkdir -p "$QA"
export APPDATA
APPDATA="$(mktemp -d "$QA/appdata.XXXXXX")"
export LOCALAPPDATA="$APPDATA" TEMP="$APPDATA" TMP="$APPDATA" PYTHONUTF8=1

fail() {
  echo "[release] 失败: $1" >&2
  tail -n 20 "$2" >&2
  exit 1
}

run_logged() {
  local log="$QA/$1.log"
  shift
  "$@" >"$log" 2>&1 || fail "进程退出异常 ($log)" "$log"
  if grep -Eq '^(SCRIPT )?ERROR:|ObjectDB instances leaked|resources still in use at exit|Leaked instance:|Orphan StringName:' "$log"; then
    fail "引擎错误或退出泄漏 ($log)" "$log"
  fi
}

gate() {
  local name="$1" marker="$2"
  shift 2
  run_logged "$name" "$@"
  local result
  result="$(grep -m1 -E "$marker" "$QA/$name.log")" || fail "缺少 $marker ($name)" "$QA/$name.log"
  echo "[release] $name  $result"
}

# 四项门禁各执行两次。用源码项目时驱动位于 res://，用成品时只从磁盘读测试驱动。
shared_gates() {
  local prefix="$1" driver="$2"
  shift 2
  gate "${prefix}vm-action" '^VM_ACTION_CHECK errors=0' "$@" --script "${driver}vm_action_check.gd"
  gate "${prefix}recoil" '^RECOIL_CHECK shots=30 errors=0' "$@" --script "${driver}recoil_check.gd"
  gate "${prefix}duel-geometry" '^DUEL_CHECK errors=0' "$@" --script "${driver}duel_check.gd"
  gate "${prefix}fov" '^FOV_CHECK errors=0' "$@" --resolution 2560x1440 --script "${driver}fov_check.gd"
}

echo "[release] === v$VER 发版流水线 $(date '+%F %T') ==="
echo "[release] 1/5 源码 QA"
run_logged import "$GODOT" --headless --path . --import
SOURCE=("$GODOT" --headless --path . --fixed-fps 128)
gate self-test '^SELF_TEST PASS' "${SOURCE[@]}" -- --self-test
gate weapon '^WEAPON_CHECK errors=0' "${SOURCE[@]}" --script res://weapon_check.gd
gate auto-reload '^AUTO_RELOAD_CHECK errors=0' "${SOURCE[@]}" --script res://auto_reload_check.gd
gate kz '^KZ_CHECK errors=0' "${SOURCE[@]}" --script res://kz_check.gd
gate audio '^AUDIO_CHECK variants=6 voices=10 errors=0' "${SOURCE[@]}" --script res://audio_check.gd
shared_gates '' res:// "${SOURCE[@]}"
gate vm-land '^VM_LAND landed=true max_per_tick_dy=' "${SOURCE[@]}" --script res://vm_land.gd
gate leaks '^LEAK_CHECK PASS' python tools/check_leaks.py --out "$QA/leaks"
gate duel-source 'DUEL_NETWORK_CHECK PASS' python tools/check_duel.py --out "$QA/duel-source"

echo "[release] 2/5 同步版本号"
VERSION_FILES=(project.godot export_presets.cfg 试玩说明.txt)
restore_versions() {
  for file in "${VERSION_FILES[@]}"; do
    cp -- "$BACKUP/$file" "$ROOT/$file" || return 1
  done
}
if [[ "$MODE" == --stage ]]; then
  BACKUP="$(mktemp -d "$QA/versions.XXXXXX")"
  cp -- "${VERSION_FILES[@]}" "$BACKUP/"
  trap 'restore_versions || exit 1' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
fi
sed -i -E "s/^config\/version=\"[0-9.]+\"/config\/version=\"$VER\"/" project.godot
sed -i -E "s/^(application\/(file|product)_version=\")[0-9.]+(\")/\1$VER.0\3/" export_presets.cfg
sed -i -E "1s/v[0-9]+\.[0-9]+\.[0-9]+/v$VER/" 试玩说明.txt

echo "[release] 3/5 导出并复检 Windows 成品"
mkdir -p "$OUT"
run_logged export "$GODOT" --headless --path . --export-release "Windows Desktop" "$EXE"
[[ -s "$EXE" ]] || fail "导出产物为空" "$QA/export.log"
gate packed-self-test '^SELF_TEST PASS' "$EXE" --headless --fixed-fps 128 -- --self-test
gate packed-audio '^AUDIO_CHECK variants=6 voices=10 errors=0' "${SOURCE[@]}" --script res://audio_check.gd -- "--pack=$EXE"
grep -Eq '^AUDIO_PACK .*mounted=true' "$QA/packed-audio.log" || fail "枪声资源包挂载失败" "$QA/packed-audio.log"
gate packed-auto-reload '^AUTO_RELOAD_CHECK errors=0' "${SOURCE[@]}" --script res://auto_reload_check.gd -- "--pack=$EXE"
grep -q '^AUTO_RELOAD_PACK mounted=true' "$QA/packed-auto-reload.log" || fail "换弹资源包挂载失败" "$QA/packed-auto-reload.log"

# 从刚导出的 EXE 读取内嵌 PCK。在源码项目外启动，驱动里的 res:// 与全局类均来自成品。
PCK="$QA/Angleline.pck"
PYTHONPATH="$ROOT/tools" python -B - "$EXE" "$PCK" <<'PY'
import sys
from pathlib import Path
from check_duel import extract_pck

extract_pck(Path(sys.argv[1]), Path(sys.argv[2]))
PY
(
  cd "$QA"
  shared_gates packed- "$ROOT/" "$GODOT" --headless --main-pack "$PCK" --fixed-fps 128
)
gate duel-packed 'DUEL_NETWORK_CHECK PASS' python tools/check_duel.py --pack "$EXE" --out "$QA/duel-packed"

echo "[release] 4/5 组装并压缩"
cp -f LICENSE .toolchain/release-assets/Godot-LICENSES.txt 试玩说明.txt "$OUT/"
"$TAR" -a --options "zip:hdrcharset=UTF-8" -cf "$QA/$ZIP" -C "$QA/pkg" "$FOLDER"
[[ -s "$QA/$ZIP" ]] || { echo "[release] 失败: zip 为空" >&2; exit 1; }

if [[ "$MODE" == --stage ]]; then
  restore_versions
  trap - EXIT INT TERM
  echo "[release] 5/5 --stage，已还原源文件版本号。产物留在 $QA"
else
  DEST="D:/工作区/游戏成果存放"
  echo "[release] 5/5 交付到 $DEST"
  if [[ -e "$DEST/$FOLDER" || -e "$DEST/$ZIP" ]]; then
    echo "[release]     注意: 同名成品已存在，将覆盖（仅限用户验收前的返工）"
  fi
  mkdir -p "$DEST"
  cp -rT "$OUT" "$DEST/$FOLDER"
  cp -f "$QA/$ZIP" "$DEST/$ZIP"
fi

echo "[release] === 完成 v$VER ==="
echo "[release] exe: $(du -h "$EXE" | cut -f1)  zip: $(du -h "$QA/$ZIP" | cut -f1)"
echo "[release] QA 日志: $QA"

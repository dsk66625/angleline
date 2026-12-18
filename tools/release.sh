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

gate() (
  local name="$1" marker="$2"
  shift 2
  local profile="$APPDATA/$name"
  mkdir -p "$profile"
  export APPDATA="$profile" LOCALAPPDATA="$profile" TMP="$profile" TEMP="$profile"
  run_logged "$name" "$@"
  local result
  result="$(grep -m1 -E "$marker" "$QA/$name.log")" || fail "缺少 $marker ($name)" "$QA/$name.log"
  echo "[release] $name  $result"
)

# 同一批最多三个无窗口检查。失败也收齐本批的退出码，避免导出和后台检查重叠。
gate_pids=()
duel_pid=''
wait_gates() {
  local pid failed=0
  for pid in "${gate_pids[@]}"; do
    wait "$pid" || failed=1
  done
  gate_pids=()
  return "$failed"
}

queue_gate() {
  local limit=3
  [[ -z "$duel_pid" ]] || limit=2
  gate "$@" &
  gate_pids+=("$!")
  if (( ${#gate_pids[@]} == limit )); then
    wait_gates
  fi
}

# 联机自检涉及同一房间的多个游戏实例，始终占用一路，另两路连续处理专项检查。
start_duel_gate() {
  local name="$1"
  shift
  gate "$name" 'DUEL_NETWORK_CHECK PASS' python "$ROOT/tools/check_duel.py" --out "$QA/$name" "$@" &
  duel_pid=$!
}

wait_duel_gate() {
  if [[ -n "$duel_pid" ]]; then
    local status=0
    wait "$duel_pid" || status=$?
    duel_pid=''
    return "$status"
  fi
}

# 源码与内嵌 PCK 各跑一次。成品的测试驱动从磁盘读取，游戏资源从 PCK 读取。
shared_gates() {
  local prefix="$1" driver="$2"
  shift 2
  queue_gate "${prefix}duel-bot" '^DUEL_BOT_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}duel_bot_check.gd"
  queue_gate "${prefix}room-bot" '^ROOM_BOT_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}room_bot_check.gd"
  queue_gate "${prefix}multiplayer-stats" '^MULTIPLAYER_STATS_CHECK errors=0' "$@" --script "${driver}multiplayer_stats_check.gd"
  queue_gate "${prefix}scoreboard" '^SCOREBOARD_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}scoreboard_check.gd"
  queue_gate "${prefix}netcode" '^NETCODE_CHECK errors=0 ' "$@" --script "${driver}netcode_check.gd"
  queue_gate "${prefix}combat-feedback" '^COMBAT_FEEDBACK_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}combat_feedback_check.gd"
  queue_gate "${prefix}avatar" '^AVATAR_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}avatar_check.gd"
  queue_gate "${prefix}vm-action" '^VM_ACTION_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}vm_action_check.gd"
  queue_gate "${prefix}recoil" '^RECOIL_CHECK shots=30 errors=0[[:space:]]*$' "$@" --script "${driver}recoil_check.gd"
  queue_gate "${prefix}duel-geometry" '^DUEL_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}duel_check.gd"
  queue_gate "${prefix}dust2-geometry" '^DUST2_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}dust2_check.gd"
  queue_gate "${prefix}dust2-gameplay" '^DUST2_GAMEPLAY_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}dust2_gameplay_check.gd"
  queue_gate "${prefix}utility-bomb" '^UTILITY_BOMB_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}utility_bomb_check.gd"
  queue_gate "${prefix}radar" '^RADAR_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}radar_check.gd"
  queue_gate "${prefix}awp" '^AWP_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}awp_check.gd"
  queue_gate "${prefix}m4" '^M4_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}m4_check.gd"
  queue_gate "${prefix}fov" '^FOV_CHECK errors=0[[:space:]]*$' "$@" --resolution 2560x1440 --script "${driver}fov_check.gd"
  queue_gate "${prefix}weapon" '^WEAPON_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}weapon_check.gd"
  queue_gate "${prefix}kz" '^KZ_CHECK errors=0[[:space:]]*$' "$@" --script "${driver}kz_check.gd"
  queue_gate "${prefix}vm-land" '^VM_LAND landed=true max_per_tick_dy=' "$@" --script "${driver}vm_land.gd"
  wait_gates
}

trap 'wait_gates || :; wait_duel_gate || :' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echo "[release] === v$VER 发版流水线 $(date '+%F %T') ==="
echo "[release] 1/5 源码 QA"
run_logged import "$GODOT" --headless --path . --import
start_duel_gate duel-source
SOURCE=("$GODOT" --headless --path . --fixed-fps 128)
queue_gate self-test '^SELF_TEST PASS' "${SOURCE[@]}" -- --self-test
queue_gate auto-reload '^AUTO_RELOAD_CHECK errors=0' "${SOURCE[@]}" --script res://auto_reload_check.gd
queue_gate audio '^AUDIO_CHECK variants=6 voices=10 errors=0' "${SOURCE[@]}" --script res://audio_check.gd
queue_gate audio-mix '^AUDIO_MIX_CHECK errors=0[[:space:]]*$' "$GODOT" --headless --path . --quit-after 2400 --script res://audio_mix_check.gd
shared_gates '' res:// "${SOURCE[@]}"
wait_duel_gate
gate latency-source '^LATENCY_CHECK PASS' python -B tools/check_latency.py --out "$QA/latency-source"
gate leaks '^LEAK_CHECK PASS' python tools/check_leaks.py --out "$QA/leaks"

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
  trap 'wait_gates || :; wait_duel_gate || :; restore_versions || exit 1' EXIT
fi
sed -i -E "s/^config\/version=\"[0-9.]+\"/config\/version=\"$VER\"/" project.godot
sed -i -E "s/^(application\/(file|product)_version=\")[0-9.]+(\")/\1$VER.0\3/" export_presets.cfg
sed -i -E "1s/v[0-9]+\.[0-9]+\.[0-9]+/v$VER/" 试玩说明.txt

echo "[release] 3/5 导出并复检 Windows 成品"
mkdir -p "$OUT"
run_logged export "$GODOT" --headless --path . --export-release "Windows Desktop" "$EXE"
[[ -s "$EXE" ]] || fail "导出产物为空" "$QA/export.log"
start_duel_gate duel-packed --pack "$EXE"

# 从刚导出的 EXE 读取内嵌 PCK。在源码项目外启动，驱动里的 res:// 与全局类均来自成品。
PCK="$QA/Angleline.pck"
PYTHONPATH="$ROOT/tools" python -B - "$EXE" "$PCK" <<'PY'
import sys
from pathlib import Path
from check_duel import extract_pck

extract_pck(Path(sys.argv[1]), Path(sys.argv[2]))
PY
pushd "$QA" >/dev/null
PACKED=("$GODOT" --headless --main-pack "$PCK" --fixed-fps 128)
queue_gate packed-self-test '^SELF_TEST PASS' "$EXE" --headless --fixed-fps 128 -- --self-test
queue_gate packed-audio '^AUDIO_CHECK variants=6 voices=10 errors=0' "${PACKED[@]}" --script "$ROOT/audio_check.gd" -- "--pack=$EXE"
queue_gate packed-audio-mix '^AUDIO_MIX_CHECK errors=0[[:space:]]*$' "$GODOT" --headless --main-pack "$PCK" --quit-after 2400 --script "$ROOT/audio_mix_check.gd"
queue_gate packed-auto-reload '^AUTO_RELOAD_CHECK errors=0' "${PACKED[@]}" --script "$ROOT/auto_reload_check.gd" -- "--pack=$EXE"
wait_gates
grep -Eq '^AUDIO_PACK .*mounted=true' "$QA/packed-audio.log" || fail "枪声资源包挂载失败" "$QA/packed-audio.log"
grep -q '^AUTO_RELOAD_PACK mounted=true' "$QA/packed-auto-reload.log" || fail "换弹资源包挂载失败" "$QA/packed-auto-reload.log"
gate packed-contents '^PACK_CONTENTS PASS' "${PACKED[@]}" --script "$ROOT/tools/check_release_pack.gd" -- "$ROOT" "$VER"
shared_gates packed- "$ROOT/" "${PACKED[@]}"
popd >/dev/null
wait_duel_gate
gate latency-packed '^LATENCY_CHECK PASS' python -B tools/check_latency.py --out "$QA/latency-packed" --pack "$EXE"
gate packed-leaks '^LEAK_CHECK PASS' python tools/check_leaks.py --main-pack "$PCK" --out "$QA/packed-leaks"

echo "[release] 4/5 组装并压缩"
cp -f LICENSE .toolchain/release-assets/Godot-LICENSES.txt 试玩说明.txt "$OUT/"
rm -f "$QA/$ZIP"
# 四个文件平铺在 ZIP 根目录，兼容旧版及当前 update_install.ps1（只读取根目录 Angleline.exe）。
"$TAR" -a --options "zip:hdrcharset=UTF-8" -cf "$QA/$ZIP" -C "$OUT" Angleline.exe LICENSE Godot-LICENSES.txt 试玩说明.txt
[[ -s "$QA/$ZIP" ]] || { echo "[release] 失败: zip 为空" >&2; exit 1; }
gate release-zip '^RELEASE_ZIP_CHECK PASS' python "$ROOT/tools/check_release_zip.py" "$QA/$ZIP" "$OUT" --installer "$ROOT/update_install.ps1"

EXE_SIZE="$(du -h "$EXE" | cut -f1)"
ZIP_SIZE="$(du -h "$QA/$ZIP" | cut -f1)"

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
  # 交付完成后清理 QA 目录内的重复暂存成品与临时配置，保留全部检查日志。
  rm -rf "$QA/pkg" "$QA/$ZIP" "$PCK" "$APPDATA"
fi

echo "[release] === 完成 v$VER ==="
echo "[release] exe: $EXE_SIZE  zip: $ZIP_SIZE"
echo "[release] QA 日志: $QA"

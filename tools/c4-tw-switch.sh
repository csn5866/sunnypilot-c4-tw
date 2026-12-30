#!/bin/bash
# Bench test only. Back up first, disconnect from vehicle, keep stable power.
# An accepted request can apply at the next boot and update Panda firmware.
set -eu
b=s
stop(){ echo "$1"; exit 0; }
p=/data/params/d
f=/data/safe_staging/finalized
get(){ cat "$p/$1" 2>/dev/null || true; }
safe(){ [[ $(get IsOffroad) == 1 && $(get IsOnroad) == 0 && $(get OpenpilotEnabledToggle) == 0 && $(get dp_lat_alka) != 1 ]]; }
[[ $(tr -d '\000' </sys/firmware/devicetree/base/model) == "comma mici" ]] || stop "停止：無法確認為 comma 4"
[[ $(cat /VERSION) == 18.4 ]] || stop "停止：只支援 AGNOS 18.4"
safe || stop "停止：請確認離車，關閉主開關和 ALKA"
cd /data/openpilot || stop "未找到已安裝的程式"
url=https://github.com/csn5866/openpilot
origin=$(git remote get-url origin)
[[ ${origin%.git} == "$url" ]] || stop "停止：目前不是 csn5866/openpilot 發佈版，未修改"
s=7bd224efc9a89b63bbeabe828ffc8c7e88e1082c
d=19b9ad0b29deeaedecfabb0a7c778e7318843c35
current=$(git rev-parse HEAD)
branch=$(git branch --show-current)
[[ $branch == s && $current == "$s" || $branch == d && $current == "$d" ]] || stop "停止：來源版本未核對"
[[ $branch != "$b" ]] || stop "已經是 SunnyPilot 繁中版"
if [[ -f "$f/.overlay_consistent" || $(get UpdateAvailable) == 1 ]]; then
 if [[ -f "$f/.overlay_consistent" && $(get UpdateAvailable) == 1 && $(git -C "$f" rev-parse HEAD) == "${!b}" && $(git -C "$f" branch --show-current) == "$b" && -x "$f/launch_openpilot.sh" && ! -e /data/safe_staging/old_openpilot ]]; then
  stop "SunnyPilot 繁中版 已備妥。保持離車、穩定供電，從車機設定重新啟動套用。"
 fi
 stop "已有其他更新或仍在整理，未換裝。"
fi
[[ -f .overlay_init && ! -e /data/safe_staging/old_openpilot && -z $(find .git -newer .overlay_init -print -quit) ]] || stop "停止：更新區尚未就緒"
[[ -z $(git --no-optional-locks status --porcelain --untracked-files=no) ]] || stop "停止：目前有本機修改"
[[ $(df -Pk /data | awk 'END{print $4}') -ge 8388608 ]] || stop "停止：可用空間不足 8 GiB"
pid=$(pgrep -f '^system[.]updated[.]updated$' || true)
[[ $pid =~ ^[0-9]+$ && -O "$p/UpdaterTargetBranch" ]] || stop "停止：更新服務未就緒或權限不足"
[[ $(get UpdaterState) == idle ]] || stop "更新中，請保持供電，稍後再執行查詢"
[[ $(get UpdaterTargetBranch) != "$b" ]] || stop "已申請換裝，尚未確認完成。請查看車機更新狀態"
[[ $(get UpdaterTargetBranch) == "$branch" ]] || stop "已有其他更新要求"
remote=$(GIT_TERMINAL_PROMPT=0 timeout 12 git ls-remote origin "refs/heads/$b" | cut -f1)
[[ $remote == "${!b}" ]] || stop "下載來源或版本未通過核對"
safe && [[ $(get UpdaterState) == idle && $(get UpdateAvailable) != 1 && ! -f "$f/.overlay_consistent" && $(get UpdaterTargetBranch) == "$branch" && $(pgrep -f '^system[.]updated[.]updated$') == "$pid" ]] || stop "狀態改變，未換裝"
tmp=$(mktemp "$p/.tw-request.XXXXXX")
trap 'rm -f "$tmp"' EXIT
printf %s "$b" >"$tmp"
mv "$tmp" "$p/UpdaterTargetBranch"
if ! kill -HUP "$pid"; then
 printf %s "$branch" >"$tmp"
 mv "$tmp" "$p/UpdaterTargetBranch"
 stop "通知失敗，已還原目標分支"
fi
echo "已要求車機下載 SunnyPilot 繁中版，未重開機。保持離車和供電，稍後再執行同一命令查看狀態。"

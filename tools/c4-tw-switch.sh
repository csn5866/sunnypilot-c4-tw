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
version=$(cat /VERSION) || stop "無法讀取系統，未變更"
slot=$(/usr/sbin/abctl --boot_slot 2>/dev/null || true)
echo "SunnyPilot 繁中版 • AGNOS $version • $slot"
case "$version" in
  16) reason="沒有匹配的已驗證套件" ;;
  18.4) reason="沒有匹配的已驗證套件" ;;
  19.6) reason="缺少 xattr" ;;
  19.6.10) reason="僅測過隔離載入" ;;
  19.9) reason="缺少 xattr" ;;
  20.8) reason="沒有匹配的已驗證套件" ;;
  20.8-sunnypilot.1) reason="沒有匹配的已驗證套件" ;;
  20.8.3) reason="介面函式不相容" ;;
  20.8-sunnypilot.2) reason="沒有匹配的已驗證套件" ;;
  *) stop "未登錄版本，保留現況" ;;
esac
[[ $slot == _a || $slot == _b ]] || stop "無法確認啟動槽，保留現況"
case "$version:$slot:$b" in
  18.4:_a:s|18.4:_b:s) selected=7bd224efc9a89b63bbeabe828ffc8c7e88e1082c ;;
  18.4:_a:d|18.4:_b:d) selected=96925edfa5e0b065e0fa917f5a0992052476de85 ;;
  *) stop "${reason}，現有套件需要 18.4，未改動系統" ;;
esac
check_os(){
 [[ $(cat /VERSION) == "$version" && $(/usr/sbin/abctl --boot_slot) == "$slot" ]] &&
 [[ $(sha256sum /usr/comma/setup | cut -d" " -f1) == 1575da9a3e6d7e73040a1230475b1930ebbc18b7042cb437628f653a12edf3c8 ]] &&
 [[ $(sha256sum /usr/comma/comma.sh | cut -d" " -f1) == bcba2b336cf0ca852786f8a58bbce407e0e9fe952c26fc5d903f6d9a34b44b4f ]]
}
check_os || stop "系統檔與備份不符或無法讀取，保留現況"

safe || stop "停止：請確認離車，關閉主開關和 ALKA"
cd /data/openpilot || stop "未找到已安裝的程式"
url=https://github.com/csn5866/openpilot
origin=$(git remote get-url origin)
[[ ${origin%.git} == "$url" ]] || stop "停止：目前不是 csn5866/openpilot 發佈版，未修改"
s=7bd224efc9a89b63bbeabe828ffc8c7e88e1082c
d=96925edfa5e0b065e0fa917f5a0992052476de85
current=$(git rev-parse HEAD)
branch=$(git branch --show-current)
[[ $current != 19b9ad0b29deeaedecfabb0a7c778e7318843c35 ]] || stop "偵測到有 PC 錯誤的舊版，停止換裝，需先修復"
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
[[ $remote == "$selected" && $remote == "${!b}" ]] || stop "下載來源或版本未通過核對"
check_os && safe && [[ $(get UpdaterState) == idle && $(get UpdateAvailable) != 1 && ! -f "$f/.overlay_consistent" && $(get UpdaterTargetBranch) == "$branch" && $(pgrep -f '^system[.]updated[.]updated$') == "$pid" ]] || stop "狀態改變，未換裝"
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

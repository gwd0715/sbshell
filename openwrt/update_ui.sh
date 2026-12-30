#!/bin/bash
source "$(dirname "$0")/common.sh"
begin
[[ ! -L ui && ( ! -e ui || -d ui ) ]] || fail 'UI 路径异常'
echo '仅替换面板文件，保留现有监听和认证设置。'
choice=${1:-}
if [[ -z $choice ]]; then
    printf '  1. Zashboard\n  2. MetaCubeXD\n  3. Yacd-meta\n  0. 返回\n'
    read -rp '请输入选项 [0-3]: ' choice
fi
case $choice in
    1) repo=Zephyruso/zashboard ;;
    2) repo=MetaCubeX/metacubexd ;;
    3) repo=MetaCubeX/Yacd-meta ;;
    *) exit 0 ;;
esac
command -v unzip >/dev/null || fail '请先安装 unzip'
confirm "下载 $repo 的 gh-pages 分支静态页面并替换本地 UI？"
curl -q -fsSL --proto '=https' --proto-redir '=https' --max-time 120 \
    "https://github.com/$repo/archive/refs/heads/gh-pages.zip" -o "$scratch/ui.zip"
mkdir "$work/site"
unzip -q "$scratch/ui.zip" -d "$work/site"
pages=("$work/site"/*)
[[ ${#pages[@]} == 1 && -s ${pages[0]}/index.html && -z $(find "$work/site" -type l -print) ]] || fail '面板结构异常'
restore_ui() {
    if [[ -d $work/old && ! -e ui ]]; then mv "$work/old" ui || return 1; fi
}
undo=restore_ui
if [[ -d ui ]]; then mv ui "$work/old"; fi
mv "${pages[0]}" ui
undo=
echo '面板更新完成'

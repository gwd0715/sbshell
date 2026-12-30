#!/bin/bash
source "$(dirname "$0")/common.sh"
begin
bash "$DIR/manual_input.sh" "$work/defaults" defaults.conf
confirm '仅保存默认参数，不修改运行配置？'
mv -f "$work/defaults" defaults.conf

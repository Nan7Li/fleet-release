#!/usr/bin/env bash
# fleet setup / 安裝 / 安装
#   ./setup.sh check | ./setup.sh | ./setup.sh update
# Language: FLEET_LANG=en | zh-CN | zh-TW in setup.env (or the environment).
# Without it, an existing install keeps its language and a new one follows the system locale.
set -euo pipefail
cd "$(dirname "$0")"
L=
[ ! -f setup.env ] || L=$(sed -n 's/^FLEET_LANG="\{0,1\}\([A-Za-z-]*\).*/\1/p' setup.env | tail -1)
L=${L:-${FLEET_LANG:-}}
if [ -z "$L" ] && [ -s wrangler.local.jsonc ]; then
  L=$(sed -n 's|.*"main": *"lang/\([A-Za-z-]*\)/.*|\1|p' wrangler.local.jsonc | head -1)
  L=${L:-zh-TW} # installed before languages existed
fi
if [ -z "$L" ] && [ -t 0 ]; then
  read -rp "Language / 語言 / 语言: 1) English  2) 简体中文  3) 繁體中文  [1]: " a
  case $a in ""|1) L=en;; 2) L=zh-CN;; 3) L=zh-TW;; *) L=$a;; esac
fi
if [ -z "$L" ]; then
  case ${LC_ALL:-${LC_MESSAGES:-${LANG:-}}} in zh_TW*|zh_HK*|zh_MO*|zh_Hant*) L=zh-TW;; zh*) L=zh-CN;; *) L=en;; esac
fi
case $L in en|zh-CN|zh-TW) ;; *) echo "FLEET_LANG: en, zh-CN or zh-TW (got: $L)" >&2; exit 1;; esac
exec bash "lang/$L/setup.sh" "$@"

#!/usr/bin/env bash
set -euo pipefail
src=/usr/share/color-schemes/BreezeDark.colors
dst=/usr/share/color-schemes/HorOS.colors

sed -e 's/61,174,233/252,196,29/g' \
    -e '/^\[Colors:Selection\]/,/^$/ s/^ForegroundNormal=.*/ForegroundNormal=20,20,20/' \
    -e 's/^ColorScheme=.*/ColorScheme=HorOS/' \
    -e 's/^Name\(\[[^]]*\]\)\?=.*/Name=HorOS/' \
    "$src" > "$dst"

printf '\n' >> /etc/xdg/kdeglobals
cat "$dst" >> /etc/xdg/kdeglobals

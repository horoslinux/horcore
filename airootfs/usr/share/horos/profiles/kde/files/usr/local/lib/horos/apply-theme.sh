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

# Set the system default after merging the color scheme.
kwriteconfig6 --file /etc/xdg/kdeglobals --group Icons --key Theme Papirus-Dark

# Keep the installed color scheme and KDE's light/dark theme selector in sync.
kwriteconfig6 --file /etc/xdg/kdeglobals --group General --key ColorScheme HorOS
kwriteconfig6 --file /etc/xdg/kdeglobals --group KDE --key LookAndFeelPackage org.horos.desktop
kwriteconfig6 --file /etc/xdg/kdeglobals --group KDE --key DefaultDarkLookAndFeel org.horos.desktop
kwriteconfig6 --file /etc/xdg/kdeglobals --group KDE --key DefaultLightLookAndFeel org.kde.breeze.desktop

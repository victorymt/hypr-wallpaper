#!/usr/bin/env bash
set -euo pipefail
wallpaper_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
wallpaper_vfs="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickshell/vfs/hypr-wallpaper-ui"
if [[ ! -d "$wallpaper_vfs/qs" ]]; then
  printf 'Start the wallpaper UI once to generate Quickshell type metadata.\n' >&2
  exit 1
fi
# PanelWindow is registered dynamically by Quickshell; qmllint cannot instantiate it.
exec /usr/lib/qt6/bin/qmllint --uncreatable-type disable -I "$wallpaper_vfs" -I /usr/lib/qt6/qml \
  "$wallpaper_root/quickshell/shell.qml" "$wallpaper_root"/quickshell/{services,ui,components}/*.qml

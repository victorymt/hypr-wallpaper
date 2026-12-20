#!/usr/bin/env bash
set -euo pipefail
wallpaper_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if (( $# > 1 )); then
  printf 'Usage: %s [type-metadata-directory]\n' "$0" >&2
  exit 2
fi
wallpaper_vfs="${1:-${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickshell/vfs/hypr-wallpaper-ui}"
if [[ ! -d "$wallpaper_vfs/qs" ]]; then
  printf 'QML checks NOT RUN: no type metadata at %s/qs. Start the UI or pass its metadata directory.\n' "$wallpaper_vfs" >&2
  exit 1
fi
# Resolve each service next to Quickshell's generated singleton declarations.
# Fall back to the checkout for new files or metadata from another worktree.
services=()
for source in "$wallpaper_root"/quickshell/services/*.qml; do
  registered="$wallpaper_vfs/qs/services/${source##*/}"
  if [[ "$registered" -ef "$source" ]]; then
    services+=("$registered")
  else
    services+=("$source")
  fi
done
# PanelWindow is registered dynamically by Quickshell; qmllint cannot instantiate it.
exec /usr/lib/qt6/bin/qmllint --uncreatable-type disable -I "$wallpaper_vfs" -I /usr/lib/qt6/qml \
  "$wallpaper_root/quickshell/shell.qml" "${services[@]}" "$wallpaper_root"/quickshell/{ui,components}/*.qml

#!/usr/bin/env bash
set -euo pipefail
wallpaper_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
wallpaper_config="${HYPR_WALLPAPER_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr-wallpaper/ui.json}"
mkdir -p -- "$(dirname -- "$wallpaper_config")"
export HYPR_WALLPAPER_CONFIG="$wallpaper_config"
wallpaper_dependencies() {
  export UV_CACHE_DIR="${UV_CACHE_DIR:-$wallpaper_root/.uv-cache}"
  if [[ ! -x "$wallpaper_root/.venv/bin/python" || ! -f "$wallpaper_root/.venv/.wallpaper-lock" ]] || ! cmp -s "$wallpaper_root/uv.lock" "$wallpaper_root/.venv/.wallpaper-lock"; then
    uv sync --project "$wallpaper_root" --locked
    cp "$wallpaper_root/uv.lock" "$wallpaper_root/.venv/.wallpaper-lock"
  fi
  export HYPR_WALLPAPER_PYTHON="${HYPR_WALLPAPER_PYTHON:-$wallpaper_root/.venv/bin/python}"
}
case "${1:-toggle}" in
  start)
    wallpaper_dependencies
    exec quickshell -p "$wallpaper_root/quickshell" --no-duplicate --daemonize
    ;;
  open|close|toggle|status)
    wallpaper_action="${1:-toggle}"
    ;;
  *)
    printf 'Usage: %s [start|open|close|toggle|status]\n' "$0" >&2
    exit 2
    ;;
esac
if ! quickshell -p "$wallpaper_root/quickshell" ipc call wallpaper "$wallpaper_action" 2>/dev/null; then
  wallpaper_dependencies
  quickshell -p "$wallpaper_root/quickshell" --no-duplicate --daemonize
  for ((wallpaper_attempt = 0; wallpaper_attempt < 40; wallpaper_attempt++)); do
    if quickshell -p "$wallpaper_root/quickshell" ipc call wallpaper "$wallpaper_action" 2>/dev/null; then exit 0; fi
    sleep 0.05
  done
  printf 'Wallpaper UI did not become ready.\n' >&2
  exit 1
fi

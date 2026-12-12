#!/usr/bin/env bash
# Regenerates the Wayland protocol glue in Sources/CWayland with wayland-scanner.
# wlr-layer-shell is vendored in scripts/wayland (wlr-protocols a741f0ac5d655338a5100fc34bc8cec87d237346);
# the others come from the system's wayland-protocols (pkg-config wayland-protocols).
set -euo pipefail
cd "$(dirname "$0")/.."
system=$(pkg-config --variable=pkgdatadir wayland-protocols)
out=Sources/CWayland
protocols=(
  "scripts/wayland/wlr-layer-shell-unstable-v1.xml"
  "$system/stable/xdg-shell/xdg-shell.xml"
  "$system/stable/viewporter/viewporter.xml"
)
for xml in "${protocols[@]}"; do
  name=$(basename "$xml" .xml)
  wayland-scanner client-header "$xml" "$out/include/$name-client-protocol.h"
  wayland-scanner private-code "$xml" "$out/$name-protocol.c"
done
echo "regenerated ${#protocols[@]} protocols in $out"

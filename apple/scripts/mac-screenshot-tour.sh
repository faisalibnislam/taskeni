#!/bin/zsh
# Screenshots of every Mac screen in light, dark and dark with large text, then contact sheets.
#   apple/scripts/mac-screenshot-tour.sh <out-dir> [section ...]
# Builds nothing: run apple/scripts/mac-build.sh build first (same $TASKENI_DD).
apple="${0:A:h:h}"
out="${1:?usage: mac-screenshot-tour.sh <out-dir> [section ...]}"; shift
mkdir -p "$out"
sections=("$@")
if (( ${#sections} == 0 )); then
  sections=(
    home mytasks inbox search palette quickadd
    panel-task task-page panel-keni
    boards board board-list board-table board-calendar board-timeline boardsettings
    team person reports activity analytics timesheet workload
    workspace-settings
  )
fi
modes=("light:--appearance light" "dark:--appearance dark" "large:--appearance dark --type-size xxxLarge")
for s in $sections; do
  for m in $modes; do
    name=${m%%:*}; args=(${=m#*:})
    "$apple/scripts/mac-screenshot.sh" "$out/$s-$name.png" --section "$s" $args >/dev/null || echo "failed: $s $name"
  done
done
ls "$out"/*.png | wc -l
for name in light dark large; do
  files=("$out"/*-$name.png)
  (( ${#files} )) && swift "$apple/scripts/contact-sheet.swift" "$out/sheet-$name.jpg" "Taskeni for Mac — $name" 4 600 $files >/dev/null 2>&1
done

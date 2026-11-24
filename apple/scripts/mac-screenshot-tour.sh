#!/bin/zsh
# Screenshots of every Mac screen in light and dark, then contact sheets.
#   apple/scripts/mac-screenshot-tour.sh <out-dir> [name ...]
# Builds nothing: run apple/scripts/mac-build.sh build first (same $TASKENI_DD).
# macOS has no Dynamic Type, so there's no large-text pass (docs/MAC_NATIVE.md, open questions).
#
# Each shot is name|launch arguments|window: "main" (the largest window), "front" (the frontmost:
# the Settings window) or "panel" (the frontmost at any level: menu bar panel, quick-add bar).
apple="${0:A:h:h}"
out="${1:?usage: mac-screenshot-tour.sh <out-dir> [name ...]}"; shift
mkdir -p "$out"
shots=(
  "home|--section home|main"
  "mytasks|--section mytasks|main"
  "inbox|--section inbox|main"
  "search|--section search --search-query launch|main"
  "palette|--section palette|main"
  "quickadd|--section quickadd|main"
  "task-panel|--section panel-task|main"
  "task-page|--section task-page|main"
  "keni|--section panel-keni|main"
  "boards|--section boards|main"
  "board|--section board --no-guide|main"
  "board-list|--section board-list --no-guide|main"
  "board-table|--section board-table --no-guide|main"
  "board-calendar|--section board-calendar --no-guide|main"
  "board-timeline|--section board-timeline --no-guide|main"
  "board-settings|--section boardsettings|main"
  "board-settings-fields|--section boardsettings --boardsettings-page fields|main"
  "board-settings-automations|--section boardsettings --boardsettings-page automations|main"
  "team|--section team|main"
  "person|--section person|main"
  "reports|--section reports|main"
  "activity|--section activity|main"
  "analytics|--section analytics|main"
  "timesheet|--section timesheet|main"
  "workload|--section workload|main"
  "workspace-settings|--section workspace-settings|main"
  "workspace-members|--section workspace-settings --workspace-page members|main"
  "workspace-audit|--section workspace-settings --workspace-page audit|main"
  "sign-in|--signed-out|main"
  "settings-general|--section settings --settings-tab general|front"
  "settings-account|--section settings --settings-tab account|front"
  "settings-notifications|--section settings --settings-tab notifications|front"
  "settings-appearance|--section settings --settings-tab appearance|front"
  "settings-shortcuts|--section settings --settings-tab shortcuts|front"
  "menubar-panel|--menubar-panel --menubar-tab today|panel"
  "quickadd-bar|--quickadd-bar|panel"
)
wanted=("$@")
for entry in $shots; do
  name=${entry%%|*}; rest=${entry#*|}; launch=${rest%|*}; window=${rest##*|}
  (( ${#wanted} )) && [[ -z ${wanted[(r)$name]} ]] && continue
  for mode in light dark; do
    env=()
    [[ $window == front ]] && env=(TASKENI_SHOT_PICK=front)
    [[ $window == panel ]] && env=(TASKENI_SHOT_PICK=front TASKENI_SHOT_LAYER=any TASKENI_SHOT_WAIT=5)
    env $env "$apple/scripts/mac-screenshot.sh" "$out/$name-$mode.png" ${=launch} --appearance $mode >/dev/null \
      || echo "failed: $name $mode"
  done
done
ls "$out"/*.png | wc -l
for mode in light dark; do
  files=("$out"/*-$mode.png)
  (( ${#files} )) && swift "$apple/scripts/contact-sheet.swift" "$out/sheet-$mode.jpg" "Taskeni for Mac — $mode" 4 600 $files >/dev/null 2>&1
done

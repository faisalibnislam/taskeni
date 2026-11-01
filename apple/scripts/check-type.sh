#!/bin/zsh
# Fails when a screen sets type by hand instead of using the named styles in TK.Font
# (App/Kit/TKTokens.swift): literal sizes, the system text styles, extra weights, or capitals.
# The kit, the scale itself, and a few drawn graphics (avatar initials, the gauge, the date tile)
# are allowed to size text to their shape.
set -u
cd "$(dirname "$0")/../App"

allowed=(Kit/ Design/Theme.swift Design/Components.swift Home/WebHomeView.swift)
pattern='TK\.Font\.of\(|(^|[^A-Za-z])\.geist\(|\.custom\(Geist|\.(weight|fontWeight)\(\.(semibold|bold|heavy|black)\)|textCase\(\.uppercase\)|Font\.system\(|\.font\(\.system'

hits=$(grep -rnE "$pattern" --include='*.swift' . | grep -vE "^\./($(IFS='|'; echo "${allowed[*]}"))")
if [[ -n "$hits" ]]; then
  echo "Type set by hand (use a TK.Font style, sentence case, regular or medium):"
  echo "$hits"
  exit 1
fi
echo "Type check passed: every screen uses the named styles."

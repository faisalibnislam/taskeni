#!/usr/bin/env bash
# Sanity check of a minified release build: every @Serializable type the app restores by reflection or
# reads from the wire (Navigation 3 keys, API models, cached snapshots) still has its serializer after R8.
#
#   cd android && ./gradlew :app:assembleRelease && scripts/check-release-keeps.sh
#
# Reads app/build/outputs/mapping/release/mapping.txt (R8's map of what it kept): a class needs its
# generated `$$serializer`, an object needs to exist. Exits 1 and lists what's missing.
set -euo pipefail
cd "$(dirname "$0")/.."

mapping="app/build/outputs/mapping/release/mapping.txt"
src="app/src/main/java"
[[ -f "$mapping" ]] || { echo "No $mapping: run ./gradlew :app:assembleRelease first." >&2; exit 2; }

missing=0
checked=0
while IFS= read -r hit; do
  file="${hit%%:*}"
  decl="${hit##*:}"
  pkg=$(sed -n 's/^package \(.*\)$/\1/p' "$file" | head -1)
  kind=$(sed -E 's/.*(class|object) .*/\1/' <<<"$decl")
  # Enums and sealed classes are serialized through their companion, without a generated class.
  [[ "$decl" == *"enum class"* || "$decl" == *"sealed class"* ]] && kind=object
  simple=$(sed -E 's/.*(class|object) ([A-Za-z0-9_]+).*/\2/' <<<"$decl")
  # Nested declarations (Outer.Inner) aren't resolved here; top-level ones are what the app uses.
  fq="$pkg.$simple"
  pattern="${fq//./\\.}"
  checked=$((checked + 1))
  if [[ "$kind" == "class" ]]; then
    if grep -qE "^${pattern}\\\$\\\$serializer -> " "$mapping"; then
      :
    elif grep -qE "^${pattern} -> " "$mapping"; then
      # Kept but can't be (de)serialized: the bug this script exists to catch.
      echo "missing serializer: $fq"; missing=$((missing + 1))
    else
      # Not referenced anywhere in the app: R8 removed it together with its serializer.
      echo "unused (removed by R8): $fq"
    fi
  else
    grep -qE "^${pattern} -> " "$mapping" || { echo "missing object: $fq"; missing=$((missing + 1)); }
  fi
done < <(
  # "file:decl" for each top-level @Serializable class or object, annotation on the same or the line before.
  find "$src" -name '*.kt' -print0 | xargs -0 awk '
    FNR == 1 { pending = 0 }
    /^@[A-Za-z ]*@?Serializable/ { pending = 1 }
    pending && match($0, /^(@[A-Za-z]+ )*(private |internal )?(data |enum |sealed )?(class|object|interface) [A-Za-z0-9_]+/) {
      decl = substr($0, RSTART, RLENGTH); sub(/.*(class|object|interface) /, "&", decl)
      if (decl !~ /interface /) print FILENAME ":" decl
      pending = 0
    }'
)

echo "Checked $checked top-level @Serializable types: $missing missing."
[[ $missing -eq 0 ]]

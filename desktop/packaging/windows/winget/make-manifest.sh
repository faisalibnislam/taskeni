#!/usr/bin/env bash
# Writes the winget manifest (version, installer and en-US locale files) for one Taskeni release.
# Called by desktop/scripts/release-windows.sh; the owner submits the folder to
# https://github.com/microsoft/winget-pkgs (see README.md here).
#
#   make-manifest.sh <dir> <version 1.3.07> <semver 1.3.7> <exe url> <exe sha256> <msi url> <msi sha256>
set -euo pipefail
DIR="$1"; VERSION="$2"; SEMVER="$3"; EXE_URL="$4"; EXE_SHA="$5"; MSI_URL="$6"; MSI_SHA="$7"
ID="SpaceCherries.Taskeni"
SCHEMA="1.10.0"
mkdir -p "$DIR"

cat > "$DIR/$ID.yaml" <<YAML
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.version.$SCHEMA.schema.json
PackageIdentifier: $ID
PackageVersion: $VERSION
DefaultLocale: en-US
ManifestType: version
ManifestVersion: $SCHEMA
YAML

# The installers write the SemVer form (1.3.7) as the Apps & features version, so winget is told
# which entry is this version.
cat > "$DIR/$ID.installer.yaml" <<YAML
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.installer.$SCHEMA.schema.json
PackageIdentifier: $ID
PackageVersion: $VERSION
MinimumOSVersion: 10.0.17763.0
Protocols:
- taskeni
UpgradeBehavior: install
ReleaseDate: $(date -u +%Y-%m-%d)
AppsAndFeaturesEntries:
- DisplayName: Taskeni
  Publisher: Space Cherries LLC
  DisplayVersion: $SEMVER
Installers:
- Architecture: x64
  InstallerType: nullsoft
  Scope: user
  InstallerUrl: $EXE_URL
  InstallerSha256: $EXE_SHA
- Architecture: x64
  InstallerType: wix
  Scope: machine
  InstallerUrl: $MSI_URL
  InstallerSha256: $MSI_SHA
ManifestType: installer
ManifestVersion: $SCHEMA
YAML

cat > "$DIR/$ID.locale.en-US.yaml" <<YAML
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.defaultLocale.$SCHEMA.schema.json
PackageIdentifier: $ID
PackageVersion: $VERSION
PackageLocale: en-US
Publisher: Space Cherries LLC
PublisherUrl: https://www.spacecherries.com
PublisherSupportUrl: https://taskeni.app/help
PrivacyUrl: https://taskeni.app/legal/privacy
PackageName: Taskeni
PackageUrl: https://taskeni.app/download
License: Proprietary
LicenseUrl: https://taskeni.app/legal/terms
Copyright: Copyright (c) Space Cherries LLC
ShortDescription: Task management for cross-functional teams.
Description: |-
  Taskeni is task management for teams of 3 to 50 people: boards with Board, List, Table, Calendar
  and Timeline views, checklists, subtasks, time tracking, reminders and comments. The Windows app
  adds a tray icon, a global quick-add shortcut and notifications.
Moniker: taskeni
Tags:
- tasks
- todo
- kanban
- project-management
- productivity
ReleaseNotesUrl: https://taskeni.app/changelog
ManifestType: defaultLocale
ManifestVersion: $SCHEMA
YAML
echo "winget manifest: $DIR"

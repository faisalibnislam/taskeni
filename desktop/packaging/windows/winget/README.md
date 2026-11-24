# winget

`make-manifest.sh` (run by `desktop/scripts/release-windows.sh`) writes the manifest for each
release into `manifests/a/AirlyStudio/Taskeni/<version>/`, the same layout as
[microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs). Package id: `AirlyStudio.Taskeni`.

**The owner submits it** (nothing here submits automatically):

1. Check it: `winget validate --manifest manifests/a/AirlyStudio/Taskeni/<version>` on a Windows PC
   (optional: `winget install --manifest …` to try the install).
2. Submit: fork microsoft/winget-pkgs, copy the folder to the same path there, open a pull request
   (or `wingetcreate submit manifests/a/AirlyStudio/Taskeni/<version>`, which forks and opens the PR
   with a GitHub token).
3. After the first version is accepted, later versions can go through
   `wingetcreate update AirlyStudio.Taskeni --version <version> --urls <exe url> <msi url> --submit`.

The installers are not code-signed yet; winget accepts that, but Microsoft's validation and
SmartScreen are slower to trust unsigned installers.

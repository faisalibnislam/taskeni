# winget

`make-manifest.sh` (run by `desktop/scripts/release-windows.sh`) writes the manifest for each
release into `manifests/s/SpaceCherries/Taskeni/<version>/`, the same layout as
[microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs). Package id: `SpaceCherries.Taskeni` (from the release after 1.4.07; the 1.3.07 and 1.4.07 manifests
were written as `AirlyStudio.Taskeni`, publisher "Airly Studio", and stay in `manifests/a/` as they shipped).

**The owner submits it** (nothing here submits automatically):

1. Check it: `winget validate --manifest manifests/s/SpaceCherries/Taskeni/<version>` on a Windows PC
   (optional: `winget install --manifest …` to try the install).
2. Submit: fork microsoft/winget-pkgs, copy the folder to the same path there, open a pull request
   (or `wingetcreate submit manifests/s/SpaceCherries/Taskeni/<version>`, which forks and opens the PR
   with a GitHub token).
3. After the first version is accepted, later versions can go through
   `wingetcreate update SpaceCherries.Taskeni --version <version> --urls <exe url> <msi url> --submit`.

The installers are not code-signed yet; winget accepts that, but Microsoft's validation and
SmartScreen are slower to trust unsigned installers.

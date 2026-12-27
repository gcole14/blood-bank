Blood Bank now has a Windows installer. Blood Bank is an app manager for programs written in
[Blood](https://blood-lang.org).

- The installer adds Blood Bank to the Start menu and to Settings > Apps, where you can uninstall it. It's
  for your user only and doesn't need an administrator. Uninstalling keeps your library.
- When an installed copy updates itself, the version in Settings > Apps follows.
- A copy from the zip keeps working and updating as before. To have it in Settings > Apps, run the installer
  once and delete the old folder.

| system | file |
| --- | --- |
| Windows 10 or 11, x64 | `windows-x64-setup.exe`, or `windows-x64.zip` to run it without installing |
| Linux, x64 (Ubuntu 24.04 or as new) | `linux-x86_64.tar.gz` |
| macOS 15, Apple Silicon | `macos-arm64.zip` |

It isn't signed with a paid certificate, so your system warns you the first time. On Windows, choose
*More info*, then *Run anyway*. On a Mac, move it to Applications, try to open it once, then allow it in
System Settings under Privacy & Security.

On Linux, Blood 0.0.22 can't build other people's window programs yet
([issue 229](https://github.com/anomalyco/blood/issues/229)). Terminal programs work.

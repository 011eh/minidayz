# Export wrapper

`export.ps1` copies tracked and untracked production files into an isolated project under a timestamped `dev_res/verify/out/export-package` directory, installs the supplied Godot export-template archive into an isolated `APPDATA`, and exports Windows and Android presets. It runs the Windows build once with `--quit-after 120`.

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File dev_res/export/export.ps1 `
  -TemplateArchive path/to/Godot_v4.7-stable_export_templates.tpz
```

`OutDir` is optional and must remain below `dev_res/verify/out`. Results and logs are written below that directory. The wrapper returns the Windows import/export/run exit code; an Android failure is recorded separately in `results.txt`. Android export requires the Android SDK build tools and JDK configured for the Godot editor.

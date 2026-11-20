# App branding images

`app_icon.png` is the selected square launcher artwork (from `assets/1.png`).
`logo.png` is the HSK-DATA wordmark (from `assets/2.png`).

The `flutter_launcher_icons` configuration in `pubspec.yaml` uses the square
icon to generate launcher assets for Android, iOS, web, macOS, and Windows.
Linux desktop launchers are set up by the app's packaging/distribution files.
Keep the source artwork here and regenerate the supported platform assets with:

```powershell
dart run flutter_launcher_icons
```

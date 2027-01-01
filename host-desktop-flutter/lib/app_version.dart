/// Single source of truth for the UntouchDesk Host display version.
/// Updated alongside `pubspec.yaml` on each release, and automatically
/// overridden by `--dart-define=APP_VERSION=...` in GitHub Actions builds.
class AppVersion {
  static const String current = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.26',
  );
}

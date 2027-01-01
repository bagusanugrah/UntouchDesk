import 'package:material_ui/material_ui.dart';

import '../services/app_settings_service.dart';
import '../services/app_strings.dart';
import '../widgets/flag_icon.dart';

class SettingsScreen extends StatelessWidget {
  final AppSettingsService settings;

  const SettingsScreen({
    super.key,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final s = settings.strings;
        final width = MediaQuery.sizeOf(context).width;
        final maxContentWidth = width >= 840 ? 640.0 : double.infinity;

        return Scaffold(
          appBar: AppBar(
            title: Text(s.settingsTitle),
            centerTitle: false,
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxContentWidth),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      s.sectionAppearance,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              s.appThemeTitle,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.appThemeSubtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SegmentedButton<ThemeMode>(
                              showSelectedIcon: false,
                              style: const ButtonStyle(
                                visualDensity: VisualDensity.compact,
                                padding: WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                ),
                              ),
                              segments: [
                                ButtonSegment(
                                  value: ThemeMode.system,
                                  label: Text(
                                    s.themeSystem,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  icon: const Icon(Icons.brightness_auto_rounded, size: 17),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.dark,
                                  label: Text(
                                    s.themeDark,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  icon: const Icon(Icons.dark_mode_rounded, size: 17),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.light,
                                  label: Text(
                                    s.themeLight,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  icon: const Icon(Icons.light_mode_rounded, size: 17),
                                ),
                              ],
                              selected: {settings.themeMode},
                              onSelectionChanged: (set) =>
                                  settings.setThemeMode(set.first),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      s.sectionLanguage,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const FlagIcon(language: AppLanguage.en),
                            title: const Text('English'),
                            trailing: settings.language == AppLanguage.en
                                ? Icon(Icons.check_rounded, color: scheme.onSurface)
                                : null,
                            onTap: () => settings.setLanguage(AppLanguage.en),
                          ),
                          Divider(height: 1, color: scheme.outline),
                          ListTile(
                            leading: const FlagIcon(language: AppLanguage.id),
                            title: const Text('Indonesia'),
                            trailing: settings.language == AppLanguage.id
                                ? Icon(Icons.check_rounded, color: scheme.onSurface)
                                : null,
                            onTap: () => settings.setLanguage(AppLanguage.id),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      s.sectionControls,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: SwitchListTile(
                        title: Text(s.touchEffectTitle),
                        subtitle: Text(s.touchEffectSubtitle),
                        value: settings.showTouchEffect,
                        onChanged: settings.setShowTouchEffect,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

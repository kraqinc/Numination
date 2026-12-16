import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error_messages.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';

class ThemeScreen extends ConsumerWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appPaletteProvider);
    final currentMode = ref.watch(themeControllerProvider);
    final english = AppErrorMessages.isEnglish;
    const modes = [AppThemeMode.light, AppThemeMode.dark];

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(AppLocale.t('change_theme')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          Text(
            english ? 'APPEARANCE' : 'APARIENCIA',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < modes.length; i++) ...[
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 5,
                    ),
                    leading: Icon(
                      modes[i] == AppThemeMode.light
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      color: palette.textSecondary,
                      size: 21,
                    ),
                    title: Text(
                      modes[i].label,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: currentMode == modes[i]
                        ? Icon(Icons.check_circle, color: palette.accent)
                        : const SizedBox(width: 21),
                    onTap: () => ref
                        .read(themeControllerProvider.notifier)
                        .setMode(modes[i]),
                  ),
                  if (i == 0) const Divider(height: 1, indent: 54),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            english
                ? 'This appearance is used throughout the app.'
                : 'El aspecto se aplica a toda la aplicación.',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

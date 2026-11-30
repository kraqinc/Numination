import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth_controller.dart';
import '../../core/error_messages.dart';
import '../../core/i18n.dart';
import '../../core/theme_controller.dart';
import '../../core/theme.dart';
import '../../core/update_controller.dart';
import '../widgets/update_bottom_sheets.dart';
import 'connectors_screen.dart';
import 'credits_hub_screen.dart';
import 'custom_strings.dart';
import 'email_preferences_screen.dart';
import 'memory_screen.dart';
import 'notification_screen.dart';
import 'plans_screen.dart';
import 'privacy_screen.dart';
import 'projects_screen.dart';
import 'theme_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.desktopSheet = false});

  final bool desktopSheet;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _selectedCategory = 0;

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final auth = ref.watch(authControllerProvider);
    final email = auth is AuthAuthenticated ? auth.email : '';
    final autoUpdatesEnabled = ref.watch(autoUpdateProvider);
    final categories = _categories(context, email, autoUpdatesEnabled);
    final isWide =
        widget.desktopSheet && MediaQuery.sizeOf(context).width >= 680;

    final content = isWide
        ? Row(
            children: [
              SizedBox(
                width: 205,
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 16, 10, 16),
                  itemCount: categories.length,
                  itemBuilder: (context, index) {
                    final category = categories[index];
                    final selected = index == _selectedCategory;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        selected: selected,
                        selectedTileColor: palette.surfaceAlt,
                        leading: Icon(
                          category.icon,
                          size: 18,
                          color: selected
                              ? palette.accent
                              : palette.textSecondary,
                        ),
                        title: Text(
                          category.title,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        onTap: () => setState(() => _selectedCategory = index),
                      ),
                    );
                  },
                ),
              ),
              VerticalDivider(width: 1, color: palette.border),
              Expanded(
                child: _categoryContent(categories[_selectedCategory], palette),
              ),
            ],
          )
        : ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            itemCount: categories.length,
            itemBuilder: (context, index) =>
                _categoryCard(categories[index], palette),
          );

    if (widget.desktopSheet) {
      return Material(
        color: palette.background,
        elevation: 24,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocale.t('settings'),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(LucideIcons.x, color: palette.textSecondary),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        title: Text(
          AppLocale.t('settings'),
          style: TextStyle(color: palette.textPrimary),
        ),
      ),
      body: content,
    );
  }

  List<_SettingsCategory> _categories(
    BuildContext context,
    String email,
    bool autoUpdatesEnabled,
  ) {
    final palette = ref.watch(appPaletteProvider);
    Widget tile({
      required IconData icon,
      required String title,
      String? subtitle,
      required VoidCallback onTap,
      Color? color,
    }) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(icon, size: 19, color: color ?? palette.textPrimary),
      title: Text(
        title,
        style: TextStyle(color: color ?? palette.textPrimary, fontSize: 14),
      ),
      subtitle: subtitle == null || subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
      trailing: Icon(
        LucideIcons.chevronRight,
        size: 17,
        color: palette.textSecondary,
      ),
      onTap: onTap,
    );

    void push(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    Future<void> openUrl(String url) async {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }

    final groups = <_SettingsCategory>[
      _SettingsCategory('Cuenta', LucideIcons.userRound, [
        tile(
          icon: LucideIcons.userRound,
          title: AppLocale.t('profile'),
          subtitle: email,
          onTap: () => push(const CustomStringsScreen()),
        ),
      ]),
      _SettingsCategory('Facturación', LucideIcons.creditCard, [
        tile(
          icon: LucideIcons.coins,
          title: AppLocale.t('credits'),
          subtitle: AppLocale.t('credits_subtitle'),
          onTap: () => push(const CreditsHubScreen()),
        ),
        tile(
          icon: LucideIcons.crown,
          title: AppLocale.t('subscriptions'),
          subtitle: AppLocale.t('subscriptions_subtitle'),
          onTap: () => push(const PlansScreen()),
        ),
      ]),
      _SettingsCategory('Apariencia', LucideIcons.palette, [
        tile(
          icon: LucideIcons.palette,
          title: AppLocale.t('change_theme'),
          onTap: () => push(const ThemeScreen()),
        ),
      ]),
      _SettingsCategory('Memoria', LucideIcons.brain, [
        tile(
          icon: LucideIcons.brain,
          title: AppLocale.t('memory'),
          subtitle: AppLocale.t('memory_subtitle'),
          onTap: () => push(const MemoryScreen()),
        ),
      ]),
      _SettingsCategory('Notificaciones', LucideIcons.bell, [
        tile(
          icon: LucideIcons.bell,
          title: AppLocale.t('notifications'),
          onTap: () => push(const NotificationScreen()),
        ),
        tile(
          icon: LucideIcons.mail,
          title: AppLocale.t('email_preferences'),
          subtitle: AppLocale.t('email_preferences_subtitle'),
          onTap: () => push(const EmailPreferencesScreen()),
        ),
      ]),
      _SettingsCategory('Privacidad', LucideIcons.shieldCheck, [
        tile(
          icon: LucideIcons.shieldCheck,
          title: AppLocale.t('privacy'),
          onTap: () => push(const PrivacyScreen()),
        ),
        tile(
          icon: LucideIcons.fileText,
          title: AppLocale.t('terms_of_use'),
          subtitle: AppLocale.t('terms_subtitle'),
          onTap: () => openUrl('https://numination-swart.vercel.app/terminos'),
        ),
        tile(
          icon: LucideIcons.fileLock2,
          title: AppLocale.t('privacy_web_policy'),
          subtitle: AppLocale.t('privacy_web_subtitle'),
          onTap: () =>
              openUrl('https://numination-swart.vercel.app/privacidad'),
        ),
      ]),
      _SettingsCategory('Conectores', LucideIcons.plug, [
        tile(
          icon: LucideIcons.plug,
          title: 'Administrar conectores',
          onTap: () => push(const ConnectorsScreen()),
        ),
      ]),
      _SettingsCategory('Coder', LucideIcons.code2, [
        tile(
          icon: LucideIcons.folder,
          title: 'Proyectos',
          subtitle: 'Abrir tus proyectos de Coder',
          onTap: () => push(const ProjectsScreen()),
        ),
      ]),
      if (Platform.isWindows || Platform.isLinux || Platform.isAndroid)
        _SettingsCategory('Actualizaciones', LucideIcons.refreshCw, [
          if (Platform.isWindows || Platform.isLinux)
            tile(
              icon: LucideIcons.info,
              title: AppErrorMessages.isEnglish
                  ? 'Version and updates'
                  : 'Versión y actualizaciones',
              subtitle: AppErrorMessages.isEnglish
                  ? 'Installed version and available updates'
                  : 'Versión instalada y actualizaciones disponibles',
              onTap: () => UpdateBottomSheets.showVersionInfo(context),
            ),
          SwitchListTile(
            secondary: Icon(
              LucideIcons.refreshCw,
              size: 19,
              color: palette.textPrimary,
            ),
            value: autoUpdatesEnabled,
            activeThumbColor: palette.accent,
            title: Text(
              AppLocale.t('automatic_updates'),
              style: TextStyle(color: palette.textPrimary, fontSize: 14),
            ),
            subtitle: Text(
              AppLocale.t('automatic_updates_subtitle'),
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
            onChanged: (value) =>
                ref.read(autoUpdateProvider.notifier).setEnabled(value),
          ),
        ]),
      _SettingsCategory('Sesión', LucideIcons.logOut, [
        tile(
          icon: LucideIcons.logOut,
          title: AppLocale.t('log_out'),
          color: Colors.redAccent,
          onTap: () => ref.read(authControllerProvider.notifier).signOut(),
        ),
      ]),
    ];
    return groups;
  }

  Widget _categoryCard(_SettingsCategory category, AppPalette palette) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 5),
                child: Row(
                  children: [
                    Icon(category.icon, size: 17, color: palette.textSecondary),
                    const SizedBox(width: 9),
                    Text(
                      category.title,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              ...category.items,
            ],
          ),
        ),
      );

  Widget _categoryContent(_SettingsCategory category, AppPalette palette) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
            child: Text(
              category.title,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Divider(height: 1, color: palette.border),
          Expanded(child: ListView(children: category.items)),
        ],
      );
}

class _SettingsCategory {
  const _SettingsCategory(this.title, this.icon, this.items);
  final String title;
  final IconData icon;
  final List<Widget> items;
}

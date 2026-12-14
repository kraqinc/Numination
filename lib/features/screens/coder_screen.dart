import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/local_project_sync.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import 'coder_chat_screen.dart';
import '../widgets/numi_loading_animation.dart';

class CoderScreen extends ConsumerStatefulWidget {
  const CoderScreen({super.key, this.createNew = false, this.initialPrompt});

  final bool createNew;
  final String? initialPrompt;

  @override
  ConsumerState<CoderScreen> createState() => _CoderScreenState();
}

class _CoderScreenState extends ConsumerState<CoderScreen> {
  final _nameController = TextEditingController();

  int _step = 0;
  String _projectType = 'cloud';
  String? _localDirectoryPath;
  bool _isCreating = false;
  int _importProgress = 0;
  String? _errorText;
  bool _openingRecentProject = true;

  @override
  void initState() {
    super.initState();
    if (widget.createNew) {
      _openingRecentProject = false;
    } else {
      _openRecentProject();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_nameController.text.trim().isEmpty) {
      setState(() => _errorText = AppLocale.t('project_name_required'));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = 1;
      _errorText = null;
    });
  }

  Future<void> _openRecentProject() async {
    try {
      final response = await ApiClient.get('/projects');
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final projects =
          (data['projects'] as List? ?? [])
              .whereType<Map>()
              .map((row) => Project.fromJson(Map<String, dynamic>.from(row)))
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      if (!mounted) return;
      if (projects.isEmpty) {
        setState(() => _openingRecentProject = false);
        return;
      }

      final project = projects.first;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              CoderChatScreen(projectId: project.id, projectName: project.name),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _openingRecentProject = false);
    }
  }

  Future<void> _chooseLocalFolder() async {
    try {
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: AppLocale.t('folder_dialog_title'),
      );
      if (!mounted || path == null || path.trim().isEmpty) return;
      setState(() {
        _localDirectoryPath = path;
        _errorText = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = '${AppLocale.t('folder_open_error')} $error';
      });
    }
  }

  Future<void> _createProject() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _isCreating) return;
    if (_projectType == 'local' && _localDirectoryPath == null) {
      setState(() => _errorText = AppLocale.t('local_folder_required'));
      return;
    }

    setState(() {
      _isCreating = true;
      _importProgress = 0;
      _errorText = null;
    });

    try {
      // Keep the existing backend contract: project creation accepts a name.
      // Local folder contents are then imported through POST /projects/:id/files.
      final response = await ApiClient.post('/projects', {'name': name});
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final project = Map<String, dynamic>.from(data['project'] as Map);
      final projectId = '${project['id']}';
      final projectName = '${project['name'] ?? name}';
      final sourcePath = _projectType == 'local' ? _localDirectoryPath : null;

      LocalProjectImportResult? importResult;
      String? importError;
      if (sourcePath != null) {
        try {
          importResult = await LocalProjectSyncService.importDirectoryToCloud(
            projectId: projectId,
            directoryPath: sourcePath,
            onProgress: (current, total) {
              if (mounted) setState(() => _importProgress = current);
            },
          );
        } catch (error) {
          // Keep the created project accessible even if the import is partial.
          importError = error.toString();
        }

        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            'numination.coder.localDirectory.$projectId',
            sourcePath,
          );
        } catch (_) {
          // The current route still receives sourcePath; persistence is optional.
        }
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => CoderChatScreen(
            projectId: projectId,
            projectName: projectName,
            localDirectoryPath: sourcePath,
            initialPrompt: widget.initialPrompt,
          ),
        ),
      );

      if (importError != null) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              '${AppLocale.t('local_import_partial')} $importError',
            ),
            duration: const Duration(seconds: 7),
          ),
        );
      } else if (importResult != null && importResult.skippedFiles > 0) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.t('import_summary')
                  .replaceAll('{imported}', '${importResult.importedFiles}')
                  .replaceAll('{skipped}', '${importResult.skippedFiles}'),
            ),
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isCreating = false;
        _errorText = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isCreating = false;
        _errorText = 'No se pudo crear el proyecto: $error';
      });
    }
  }

  String _folderDisplayName(String path) {
    final parts = path
        .replaceAll('\\', '/')
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? path : parts.last;
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);

    if (_openingRecentProject) {
      return Scaffold(
        backgroundColor: palette.background,
        body: Center(child: CircularProgressIndicator(color: palette.accent)),
      );
    }

    final isLocal = _projectType == 'local';
    final canCreate = !isLocal || _localDirectoryPath != null;

    Widget projectTypeCard({
      required String value,
      required IconData icon,
      required String title,
      required String description,
    }) {
      final selected = _projectType == value;
      return Material(
        color: selected
            ? palette.accent.withValues(alpha: 0.09)
            : palette.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() {
            _projectType = value;
            _errorText = null;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? palette.accent : palette.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: selected
                        ? palette.accent.withValues(alpha: 0.15)
                        : palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    icon,
                    color: selected ? palette.accent : palette.textSecondary,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? LucideIcons.circleCheck : LucideIcons.circle,
                  color: selected ? palette.accent : palette.textSecondary,
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        leading: IconButton(
          tooltip: _step == 0
              ? AppLocale.t('back')
              : AppLocale.t('previous_step'),
          onPressed: () {
            if (_step == 1) {
              setState(() => _step = 0);
            } else {
              Navigator.maybePop(context);
            }
          },
          icon: Icon(LucideIcons.arrowLeft, color: palette.textPrimary),
        ),
        title: Text(
          AppLocale.t('coder_new_project'),
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: palette.accent.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      LucideIcons.code2,
                      color: palette.accent,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocale.t('workspace_eyebrow'),
                          style: TextStyle(
                            color: palette.accent,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocale.t('workspace_title'),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppLocale.t('workspace_subtitle'),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _stepIndicator(
                  palette,
                  number: '1',
                  label: AppLocale.t('step_name'),
                  selected: _step == 0,
                  complete: _step > 0,
                ),
                Expanded(child: Container(height: 1, color: palette.border)),
                _stepIndicator(
                  palette,
                  number: '2',
                  label: AppLocale.t('step_type'),
                  selected: _step == 1,
                  complete: false,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: palette.border),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _step == 0
                    ? Column(
                        key: const ValueKey('project-name'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              LucideIcons.code2,
                              color: palette.accent,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            AppLocale.t('project_name_title'),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppLocale.t('project_name_description'),
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 14,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 24),
                          TextField(
                            controller: _nameController,
                            autofocus: true,
                            maxLength: 80,
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _nextStep(),
                            cursorColor: palette.accent,
                            style: TextStyle(color: palette.textPrimary),
                            decoration: InputDecoration(
                              hintText: AppLocale.t('project_name_hint'),
                              labelText: AppLocale.t('project_name_label'),
                              hintStyle: TextStyle(
                                color: palette.textSecondary,
                              ),
                              labelStyle: TextStyle(
                                color: palette.textSecondary,
                              ),
                              filled: true,
                              fillColor: palette.surfaceAlt,
                              prefixIcon: Icon(
                                LucideIcons.folder,
                                color: palette.textSecondary,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        key: const ValueKey('project-type'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.t('project_type_title'),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppLocale.t('project_type_description'),
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 14,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 20),
                          projectTypeCard(
                            value: 'cloud',
                            icon: LucideIcons.cloud,
                            title: AppLocale.t('cloud_project'),
                            description: AppLocale.t(
                              'cloud_project_description',
                            ),
                          ),
                          const SizedBox(height: 12),
                          projectTypeCard(
                            value: 'local',
                            icon: LucideIcons.folderOpen,
                            title: AppLocale.t('local_project'),
                            description: AppLocale.t(
                              'local_project_description',
                            ),
                          ),
                          if (isLocal) ...[
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: _isCreating
                                  ? null
                                  : _chooseLocalFolder,
                              icon: const Icon(LucideIcons.folderOpen),
                              label: Text(
                                _localDirectoryPath == null
                                    ? AppLocale.t('choose_local_folder')
                                    : AppLocale.t('change_folder'),
                              ),
                            ),
                            if (_localDirectoryPath != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: palette.surfaceAlt,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.folderCheck,
                                      color: palette.accent,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _folderDisplayName(
                                          _localDirectoryPath!,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFFFFB020,
                                ).withValues(alpha: 0.09),
                                border: Border.all(
                                  color: const Color(
                                    0xFFFFB020,
                                  ).withValues(alpha: 0.42),
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    LucideIcons.triangleAlert,
                                    color: Color(0xFFFFB020),
                                    size: 21,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      AppLocale.t('local_folder_warning'),
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 13,
                                        height: 1.45,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              AppLocale.t('local_sync_description'),
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorText!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isCreating
                    ? null
                    : (_step == 0
                          ? _nextStep
                          : (canCreate ? _createProject : null)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.accent,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: palette.accent.withValues(
                    alpha: 0.35,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isCreating
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: NumiLoadingAnimation(),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _projectType == 'local'
                                ? AppLocale.t(
                                    'importing_files',
                                  ).replaceAll('{count}', '$_importProgress')
                                : AppLocale.t('creating_project'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _step == 0
                                ? AppLocale.t('next')
                                : AppLocale.t('create_project'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            _step == 0
                                ? LucideIcons.arrowRight
                                : LucideIcons.check,
                            size: 18,
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppLocale.t('wizard_footer'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepIndicator(
    AppPalette palette, {
    required String number,
    required String label,
    required bool selected,
    required bool complete,
  }) {
    final color = selected || complete ? palette.accent : palette.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected || complete
                  ? palette.accent.withValues(alpha: 0.15)
                  : palette.surface,
              border: Border.all(color: color.withValues(alpha: 0.75)),
            ),
            child: Text(
              number,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

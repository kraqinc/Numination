import 'package:flutter/material.dart';
import 'package:flutter_morphing_icons/flutter_morphing_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../../core/api.dart';
import '../../core/error_messages.dart';
import 'coder_chat_screen.dart';
import 'coder_screen.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import 'package:numination/core/numi_icons.dart';
import '../widgets/numi_skeleton.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key, this.onOpenChat, this.initialPrompt});

  final ValueChanged<ChatSession>? onOpenChat;
  final String? initialPrompt;

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  bool _isLoading = true;
  List<Project> _projects = [];
  List<ChatSession> _chats = [];
  final Set<String> _expandedProjects = <String>{};
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _searchQuery = '';
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorText = null;
      });
    }

    try {
      final responses = await Future.wait([
        ApiClient.get('/projects'),
        ApiClient.get('/chats'),
      ]);

      final projectsData =
          ApiClient.decode(responses[0]) as Map<String, dynamic>;
      final chatsData = ApiClient.decode(responses[1]) as Map<String, dynamic>;

      final projects = (projectsData['projects'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Project.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final chats = (chatsData['chats'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ChatSession.fromJson(Map<String, dynamic>.from(e)))
          .where((chat) => !chat.isGhost)
          .toList();

      if (!mounted) return;

      setState(() {
        _projects = projects;
        _chats = chats;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorText = AppErrorMessages.projectsLoadFailed;
      });
    }
  }

  Future<void> _createProject() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            CoderScreen(createNew: true, initialPrompt: widget.initialPrompt),
      ),
    );
    if (mounted) await _load();
  }

  List<ChatSession> _chatsForProject(Project project) {
    return _chats.where((chat) => chat.projectId == project.id).toList();
  }

  void _toggleProject(String projectId) {
    setState(() {
      if (_expandedProjects.contains(projectId)) {
        _expandedProjects.remove(projectId);
      } else {
        _expandedProjects.add(projectId);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final query = _searchQuery.trim().toLowerCase();
    final visibleProjects = _projects.where((project) {
      if (query.isEmpty) return true;
      return project.name.toLowerCase().contains(query) ||
          project.description.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: palette.background,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Menú',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(LucideIcons.menu, color: palette.textPrimary),
        ),
        title: IconButton(
          tooltip: 'Buscar proyectos',
          onPressed: () => _searchFocus.requestFocus(),
          icon: Icon(LucideIcons.search, color: palette.textPrimary),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: FilledButton.icon(
              onPressed: _createProject,
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('Nuevo'),
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: const Color(0xFF171717),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 15),
              ),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Text(
                  AppLocale.t('projects'),
                  style: TextStyle(color: palette.textPrimary, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                child: SizedBox(
                  height: 52,
                  child: TextField(
                    controller: _searchController,
                    focusNode: _searchFocus,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    style: TextStyle(color: palette.textPrimary, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'Buscar proyectos...',
                      hintStyle: TextStyle(color: palette.textSecondary),
                      prefixIcon: Icon(LucideIcons.search, color: palette.textSecondary),
                      filled: true,
                      fillColor: palette.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: palette.border)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: palette.border)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: palette.textSecondary)),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: _isLoading
                      ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: const [NumiSkeleton(kind: NumiSkeletonKind.projects)])
                      : visibleProjects.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                const SizedBox(height: 90),
                                if (query.isEmpty)
                                  _EmptyProjectsState(errorText: _errorText, palette: palette)
                                else
                                  Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text('No hay proyectos que coincidan con la búsqueda.', textAlign: TextAlign.center, style: TextStyle(color: palette.textSecondary)),
                                  ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                              itemCount: visibleProjects.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 14),
                              itemBuilder: (context, index) {
                                final project = visibleProjects[index];
                                final expanded = _expandedProjects.contains(project.id);
                                final chats = _chatsForProject(project);
                                return _ProjectCard(
                                  project: project,
                                  chats: chats,
                                  expanded: expanded,
                                  palette: palette,
                                  onToggle: () => _toggleProject(project.id),
                                  onOpenChat: widget.onOpenChat,
                                  onOpenCoder: () {
                                    final coderChats = chats.where((chat) => chat.mode.toLowerCase() == 'coder').toList();
                                    final latestChat = coderChats.isEmpty ? null : coderChats.first;
                                    Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => CoderChatScreen(
                                        projectId: project.id,
                                        projectName: project.name,
                                        chatId: widget.initialPrompt == null ? latestChat?.id : null,
                                        initialPrompt: widget.initialPrompt,
                                      ),
                                    )).then((_) { if (mounted) _load(); });
                                  },
                                );
                              },
                            ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}



class _ProjectCard extends StatelessWidget {
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.chats,
    required this.expanded,
    required this.palette,
    required this.onToggle,
    this.onOpenChat,
    this.onOpenCoder,
  });

  final Project project;
  final List<ChatSession> chats;
  final bool expanded;
  final AppPalette palette;
  final VoidCallback onToggle;
  final ValueChanged<ChatSession>? onOpenChat;
  final VoidCallback? onOpenCoder;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: expanded
                ? palette.accent.withValues(alpha: 0.45)
                : palette.border,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            children: [
              InkWell(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      MorphingIcon.icons(
                        icons: const [
                          NumiIcons.folder_outlined,
                          NumiIcons.folder_open_outlined,
                        ],
                        initialState: expanded ? 1 : 0,
                        size: 25,
                        color: palette.accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              project.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (project.description.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                project.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              AppLocale.t(
                                chats.length == 1 ? 'chat_one' : 'chat_many',
                              ).replaceAll('{count}', '${chats.length}'),
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: AppLocale.t('open_in_coder'),
                        onPressed: onOpenCoder,
                        icon: const Icon(LucideIcons.code2),
                      ),
                      const SizedBox(width: 4),
                      MorphingIcon.icons(
                        icons: const [
                          NumiIcons.keyboard_arrow_down_rounded,
                          NumiIcons.keyboard_arrow_up_rounded,
                        ],
                        initialState: expanded ? 1 : 0,
                        size: 25,
                        color: palette.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedCrossFade(
                firstChild: const SizedBox.shrink(),
                secondChild: _ProjectChats(
                  chats: chats,
                  palette: palette,
                  onOpenChat: onOpenChat,
                ),
                crossFadeState: expanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                duration: const Duration(milliseconds: 220),
                sizeCurve: Curves.easeOutCubic,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectChats extends StatelessWidget {
  const _ProjectChats({
    required this.chats,
    required this.palette,
    this.onOpenChat,
  });

  final List<ChatSession> chats;
  final AppPalette palette;
  final ValueChanged<ChatSession>? onOpenChat;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: chats.isEmpty
          ? Container(
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    NumiIcons.chat_bubble_outline_rounded,
                    color: palette.textSecondary,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppLocale.t('project_no_chats'),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                Divider(color: palette.border, height: 1),
                const SizedBox(height: 6),
                ...chats.map(
                  (chat) => _ProjectChatTile(
                    chat: chat,
                    palette: palette,
                    onOpenChat: onOpenChat,
                  ),
                ),
              ],
            ),
    );
  }
}

class _ProjectChatTile extends StatelessWidget {
  const _ProjectChatTile({
    required this.chat,
    required this.palette,
    this.onOpenChat,
  });

  final ChatSession chat;
  final AppPalette palette;
  final ValueChanged<ChatSession>? onOpenChat;

  @override
  Widget build(BuildContext context) {
    final isCoder = chat.mode == 'coder';

    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onOpenChat == null
              ? null
              : () {
                  Navigator.of(context).pop();
                  onOpenChat!(chat);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
            child: Row(
              children: [
                Icon(
                  isCoder
                      ? NumiIcons.code_rounded
                      : NumiIcons.chat_bubble_outline_rounded,
                  color: palette.accent,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    chat.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Icon(
                  NumiIcons.chevron_right_rounded,
                  color: palette.textSecondary,
                  size: 19,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyProjectsState extends StatelessWidget {
  const _EmptyProjectsState({this.errorText, required this.palette});

  final String? errorText;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: palette.border),
              ),
              child: Icon(
                NumiIcons.folder_copy_outlined,
                color: palette.accent,
                size: 36,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              AppLocale.t('no_projects_title'),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              AppLocale.t('no_projects_subtitle'),
              style: TextStyle(color: palette.textSecondary, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            if (errorText != null) ...[
              const SizedBox(height: 16),
              Text(
                errorText!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

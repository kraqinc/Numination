import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

enum CoderDiffAction { apply, discard }

typedef CoderDiffCallback = Future<String?> Function();

class CoderFileDiff {
  const CoderFileDiff({
    required this.path,
    required this.before,
    required this.after,
  });

  final String path;
  final String? before;
  final String? after;

  bool get isCreated => before == null && after != null;
  bool get isDeleted => before != null && after == null;
}

class CoderChangeProposal {
  const CoderChangeProposal({
    required this.id,
    required this.status,
    required this.response,
    required this.files,
  });

  final String id;
  final String status;
  final String response;
  final List<CoderFileDiff> files;

  int get addedCount => files.fold(0, (sum, file) => sum + file.addedLines);
  int get removedCount => files.fold(0, (sum, file) => sum + file.removedLines);
}

extension _CoderFileDiffCounts on CoderFileDiff {
  int get addedLines => _lineDiff(before, after).added;
  int get removedLines => _lineDiff(before, after).removed;
}

Future<void> showCoderDiffDialog(
  BuildContext context, {
  required CoderChangeProposal proposal,
  required CoderDiffCallback onApply,
  required CoderDiffCallback onDiscard,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => CoderDiffDialog(
      proposal: proposal,
      onApply: onApply,
      onDiscard: onDiscard,
    ),
  );
}

class CoderDiffDialog extends StatefulWidget {
  const CoderDiffDialog({
    super.key,
    required this.proposal,
    required this.onApply,
    required this.onDiscard,
  });

  final CoderChangeProposal proposal;
  final CoderDiffCallback onApply;
  final CoderDiffCallback onDiscard;

  @override
  State<CoderDiffDialog> createState() => _CoderDiffDialogState();
}

class _CoderDiffDialogState extends State<CoderDiffDialog> {
  int _selected = 0;
  bool _busy = false;
  String? _error;

  Future<void> _confirmAction(CoderDiffAction action) async {
    if (_busy) return;
    final apply = action == CoderDiffAction.apply;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(apply ? 'Aplicar cambios' : 'Descartar propuesta'),
        content: Text(
          apply
              ? 'Se actualizarán los archivos del proyecto con esta propuesta. ¿Confirmas la aplicación?'
              : 'La propuesta pendiente se descartará. Los archivos actuales no cambiarán. ¿Confirmas?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(apply ? 'Confirmar y aplicar' : 'Confirmar descarte'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await (apply ? widget.onApply : widget.onDiscard)();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final desktop = media.width >= 900;
    final colors = Theme.of(context).colorScheme;
    final width = math.min(media.width - 24, 1240.0);
    final height = math.min(media.height - 28, 820.0);
    final hasFiles = widget.proposal.files.isNotEmpty;
    final selected = hasFiles
        ? widget.proposal.files[_selected
              .clamp(0, widget.proposal.files.length - 1)
              .toInt()]
        : null;

    return Dialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            _buildHeader(context),
            Divider(height: 1, color: colors.outlineVariant),
            if (_error != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x22DC4444),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x66DC4444)),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: colors.error, fontSize: 12),
                ),
              ),
            Expanded(
              child: !hasFiles
                  ? _buildNoFiles(context)
                  : desktop
                  ? Row(
                      children: [
                        SizedBox(width: 250, child: _buildFileList(context)),
                        VerticalDivider(width: 1, color: colors.outlineVariant),
                        Expanded(
                          child: _buildSelectedDiff(
                            context,
                            selected!,
                            sideBySide: true,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        _buildMobileFilePicker(context),
                        Expanded(
                          child: _buildSelectedDiff(
                            context,
                            selected!,
                            sideBySide: false,
                          ),
                        ),
                      ],
                    ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            _buildFooter(context, canApply: hasFiles),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final proposal = widget.proposal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 10, 11),
      child: Row(
        children: [
          Icon(LucideIcons.gitCompareArrows, size: 19, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Revisar cambios',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  proposal.files.isEmpty
                      ? 'Propuesta pendiente · sin archivos modificados'
                      : '${proposal.files.length} archivos · +${proposal.addedCount}  −${proposal.removedCount}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          _StatusPill(status: proposal.status),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Cerrar sin aplicar ni descartar',
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(LucideIcons.x, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildNoFiles(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.fileCode2,
                size: 28,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'La propuesta no contiene archivos',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'No hay diferencias para revisar. Puedes descartar esta propuesta pendiente.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFileList(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 10, 8),
          child: Text(
            'ARCHIVOS',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            itemCount: widget.proposal.files.length,
            itemBuilder: (context, index) {
              final file = widget.proposal.files[index];
              final active = index == _selected;
              final color = file.isDeleted
                  ? const Color(0xFFE45A5A)
                  : file.isCreated
                  ? const Color(0xFF38A879)
                  : colors.primary;
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Material(
                  color: active
                      ? colors.surfaceContainerHighest
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _selected = index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            file.isCreated
                                ? LucideIcons.filePlus2
                                : file.isDeleted
                                ? LucideIcons.fileX2
                                : LucideIcons.fileCode2,
                            size: 15,
                            color: color,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              file.path,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '+${file.addedLines} −${file.removedLines}',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 9,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMobileFilePicker(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final file = widget
        .proposal
        .files[_selected.clamp(0, widget.proposal.files.length - 1).toInt()];
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.fileCode2, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: PopupMenuButton<int>(
              tooltip: 'Seleccionar archivo',
              onSelected: (index) => setState(() => _selected = index),
              itemBuilder: (context) => [
                for (
                  var index = 0;
                  index < widget.proposal.files.length;
                  index++
                )
                  PopupMenuItem(
                    value: index,
                    child: Text(
                      widget.proposal.files[index].path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      file.path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 12,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  const Icon(LucideIcons.chevronDown, size: 15),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedDiff(
    BuildContext context,
    CoderFileDiff file, {
    required bool sideBySide,
  }) {
    final colors = Theme.of(context).colorScheme;
    final diff = _lineDiff(file.before, file.after);
    final statusColor = file.isDeleted
        ? const Color(0xFFE45A5A)
        : file.isCreated
        ? const Color(0xFF38A879)
        : colors.primary;
    final status = file.isDeleted
        ? 'ELIMINADO'
        : file.isCreated
        ? 'CREADO'
        : 'MODIFICADO';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  file.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '+${diff.added}  −${diff.removed}',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 10,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        if (diff.simplified)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
            child: Text(
              'Archivo extenso: se muestra el reemplazo completo.',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        Expanded(
          child: sideBySide
              ? _buildSideBySide(context, diff)
              : _buildUnified(context, diff),
        ),
      ],
    );
  }

  Widget _buildSideBySide(BuildContext context, _DiffResult diff) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: _VersionColumn(
            title: 'Original',
            icon: LucideIcons.arrowLeft,
            lines: diff.lines,
            original: true,
            color: colors,
          ),
        ),
        VerticalDivider(width: 1, color: colors.outlineVariant),
        Expanded(
          child: _VersionColumn(
            title: 'Propuesta',
            icon: LucideIcons.arrowRight,
            lines: diff.lines,
            original: false,
            color: colors,
          ),
        ),
      ],
    );
  }

  Widget _buildUnified(BuildContext context, _DiffResult diff) {
    final colors = Theme.of(context).colorScheme;
    if (diff.lines.isEmpty) {
      return Center(
        child: Text(
          'No hay diferencias de contenido.',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
      );
    }
    return ListView.builder(
      itemCount: math.min(diff.lines.length, 800),
      itemBuilder: (context, index) {
        final line = diff.lines[index];
        final isRemoval = line.before != null && line.after == null;
        final isAddition = line.before == null && line.after != null;
        final number = isRemoval ? line.beforeNumber : line.afterNumber;
        return _DiffCodeRow(
          text: isRemoval ? line.before! : line.after ?? '',
          number: number,
          sign: isRemoval
              ? '−'
              : isAddition
              ? '+'
              : ' ',
          removed: isRemoval,
          added: isAddition,
          colors: colors,
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context, {required bool canApply}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _busy
                  ? 'Guardando decisión…'
                  : 'Cerrar conserva la propuesta pendiente.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => _confirmAction(CoderDiffAction.discard),
            child: const Text('Descartar'),
          ),
          const SizedBox(width: 6),
          FilledButton.icon(
            onPressed: _busy || !canApply
                ? null
                : () => _confirmAction(CoderDiffAction.apply),
            icon: _busy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.check, size: 15),
            label: const Text('Aplicar cambios'),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFFE9A23B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        status.isEmpty
            ? 'PENDIENTE'
            : status.toUpperCase().replaceAll('_', ' '),
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _VersionColumn extends StatelessWidget {
  const _VersionColumn({
    required this.title,
    required this.icon,
    required this.lines,
    required this.original,
    required this.color,
  });

  final String title;
  final IconData icon;
  final List<_DiffLine> lines;
  final bool original;
  final ColorScheme color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          color: color.surfaceContainerLow,
          child: Row(
            children: [
              Icon(icon, size: 13, color: color.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  color: color.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: math.min(lines.length, 800),
            itemBuilder: (context, index) {
              final line = lines[index];
              final value = original ? line.before : line.after;
              final changed = original
                  ? line.before != null && line.after == null
                  : line.before == null && line.after != null;
              return _DiffCodeRow(
                text: value ?? '',
                number: original ? line.beforeNumber : line.afterNumber,
                sign: value == null
                    ? ' '
                    : changed
                    ? (original ? '−' : '+')
                    : ' ',
                removed: original && changed,
                added: !original && changed,
                colors: color,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DiffCodeRow extends StatelessWidget {
  const _DiffCodeRow({
    required this.text,
    required this.number,
    required this.sign,
    required this.removed,
    required this.added,
    required this.colors,
  });

  final String text;
  final int? number;
  final String sign;
  final bool removed;
  final bool added;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final tint = removed
        ? const Color(0xFFE45A5A)
        : added
        ? const Color(0xFF38A879)
        : colors.onSurfaceVariant;
    final background = removed
        ? const Color(0x22E45A5A)
        : added
        ? const Color(0x2238A879)
        : Colors.transparent;
    return Container(
      color: background,
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              number?.toString() ?? '',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: colors.onSurfaceVariant.withValues(alpha: 0.65),
                fontFamily: 'monospace',
                fontSize: 10,
              ),
            ),
          ),
          SizedBox(
            width: 17,
            child: Text(
              sign,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tint,
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                text.isEmpty ? ' ' : text,
                maxLines: 1,
                style: TextStyle(
                  color: removed || added ? tint : colors.onSurface,
                  fontFamily: 'monospace',
                  fontSize: 11,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiffLine {
  const _DiffLine({
    this.before,
    this.after,
    this.beforeNumber,
    this.afterNumber,
  });

  final String? before;
  final String? after;
  final int? beforeNumber;
  final int? afterNumber;
}

class _DiffResult {
  const _DiffResult(
    this.lines, {
    required this.added,
    required this.removed,
    this.simplified = false,
  });

  final List<_DiffLine> lines;
  final int added;
  final int removed;
  final bool simplified;
}

_DiffResult _lineDiff(String? before, String? after) {
  if (before == after) {
    return const _DiffResult([], added: 0, removed: 0);
  }
  final oldLines = before?.split('\n') ?? const <String>[];
  final newLines = after?.split('\n') ?? const <String>[];
  final simplified = oldLines.length * newLines.length > 160000;
  if (simplified) {
    final limit = 800;
    final rows = <_DiffLine>[];
    for (var i = 0; i < math.min(oldLines.length, limit); i++) {
      rows.add(_DiffLine(before: oldLines[i], beforeNumber: i + 1));
    }
    for (var i = 0; i < math.min(newLines.length, limit); i++) {
      rows.add(_DiffLine(after: newLines[i], afterNumber: i + 1));
    }
    return _DiffResult(
      rows,
      added: newLines.length,
      removed: oldLines.length,
      simplified: true,
    );
  }

  final table = List.generate(
    oldLines.length + 1,
    (_) => List<int>.filled(newLines.length + 1, 0),
  );
  for (var i = oldLines.length - 1; i >= 0; i--) {
    for (var j = newLines.length - 1; j >= 0; j--) {
      table[i][j] = oldLines[i] == newLines[j]
          ? table[i + 1][j + 1] + 1
          : math.max(table[i + 1][j], table[i][j + 1]);
    }
  }

  final rows = <_DiffLine>[];
  var i = 0;
  var j = 0;
  var added = 0;
  var removed = 0;
  var oldNumber = 1;
  var newNumber = 1;
  while (i < oldLines.length && j < newLines.length) {
    if (oldLines[i] == newLines[j]) {
      rows.add(
        _DiffLine(
          before: oldLines[i],
          after: newLines[j],
          beforeNumber: oldNumber++,
          afterNumber: newNumber++,
        ),
      );
      i++;
      j++;
    } else if (table[i + 1][j] >= table[i][j + 1]) {
      rows.add(_DiffLine(before: oldLines[i], beforeNumber: oldNumber++));
      removed++;
      i++;
    } else {
      rows.add(_DiffLine(after: newLines[j], afterNumber: newNumber++));
      added++;
      j++;
    }
  }
  while (i < oldLines.length) {
    rows.add(_DiffLine(before: oldLines[i++], beforeNumber: oldNumber++));
    removed++;
  }
  while (j < newLines.length) {
    rows.add(_DiffLine(after: newLines[j++], afterNumber: newNumber++));
    added++;
  }

  return _DiffResult(rows, added: added, removed: removed);
}

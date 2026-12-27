import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// Presentation-only mobile header. Editing and cloud persistence remain in the
/// service workspace; this widget never writes to the backend.
class CompactServiceHeader extends StatelessWidget {
  const CompactServiceHeader({
    super.key,
    required this.name,
    required this.date,
    required this.summary,
    this.status,
    this.onRename,
    this.onDate,
    this.busy = false,
  });

  final String name, date, summary;
  final Widget? status;
  final VoidCallback? onRename, onDate;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text(name, style: theme.textTheme.headlineMedium)),
          if (onRename != null)
            IconButton(
              key: const ValueKey('service-phone-rename'),
              tooltip: 'Edit service name',
              onPressed: busy ? null : onRename,
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
        ]),
        if (onDate != null)
          TextButton.icon(
            key: const ValueKey('service-phone-date'),
            style: TextButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              padding: EdgeInsets.zero,
              foregroundColor: colors.onSurfaceVariant,
            ),
            onPressed: busy ? null : onDate,
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(date, style: theme.textTheme.bodyMedium),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(date, style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            )),
          ),
        const SizedBox(height: 2),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(summary, style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            )),
            if (status != null) status!,
          ],
        ),
      ],
    );
  }
}

/// A numbered, compact setlist row. The parent groups the rows in one surface
/// and retains the real roadmap, remove and reorder actions.
class CompactServiceSongRow extends StatelessWidget {
  const CompactServiceSongRow({
    super.key,
    required this.index,
    required this.title,
    required this.metadata,
    required this.sections,
    required this.editable,
    required this.busy,
    required this.unavailable,
    required this.onOpen,
    required this.onEdit,
    required this.onRemove,
    required this.editKey,
  });

  final int index;
  final String title, metadata, sections;
  final bool editable, busy, unavailable;
  final VoidCallback onOpen, onEdit, onRemove;
  final Key editKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canOpen = !busy && !unavailable;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 24,
            child: Text('${index + 1}', textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: canOpen ? onOpen : null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        if (metadata.isNotEmpty)
                          Text(metadata, style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          )),
                        Text(sections, style: theme.textTheme.labelSmall?.copyWith(
                          color: unavailable ? colors.error : colors.onSurfaceVariant,
                        )),
                      ],
                    ),
                  ),
                ),
              ),
              if (editable && !unavailable)
                TextButton.icon(
                  key: editKey,
                  onPressed: canOpen ? onEdit : null,
                  style: TextButton.styleFrom(
                    alignment: AlignmentDirectional.centerStart,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(44, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit roadmap'),
                ),
            ],
          )),
          if (editable)
            Column(mainAxisSize: MainAxisSize.min, children: [
              PopupMenuButton<String>(
                tooltip: 'Song options',
                enabled: !busy,
                icon: const Icon(Icons.more_horiz, size: 21),
                onSelected: (_) => onRemove(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'remove', child: Text('Remove from setlist')),
                ],
              ),
              ReorderableDragStartListener(
                index: index,
                enabled: !busy,
                child: Semantics(
                  label: 'Drag to reorder',
                  child: Tooltip(
                    message: 'Drag to reorder',
                    child: SizedBox(
                      width: 48, height: 44,
                      child: Icon(Icons.drag_handle, size: 20,
                        color: busy ? theme.disabledColor : colors.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
            ])
          else if (!unavailable)
            Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

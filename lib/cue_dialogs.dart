import 'package:flutter/material.dart';

enum CueDialogTone { standard, danger, success }

/// CueMap Pro's common dialog header. The waveform is part of the existing
/// Cue Wave brand; only the title/optional subtitle carry information.
class CueDialogHeader extends StatelessWidget {
  const CueDialogHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.tune_rounded,
    this.tone = CueDialogTone.standard,
    this.trailing,
    this.dense = false,
  });

  final Widget title;
  final String? subtitle;
  final IconData icon;
  final CueDialogTone tone;
  final Widget? trailing;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = switch (tone) {
      CueDialogTone.standard => const Color(0xffe8ad59),
      CueDialogTone.danger => const Color(0xffffa99e),
      CueDialogTone.success => const Color(0xffa4dfb9),
    };

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff202227), Color(0xff34343b)],
        ),
      ),
      child: Stack(children: [
        Positioned(
          right: 14, top: 7, bottom: 7,
          child: ExcludeSemantics(child: IgnorePointer(child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final height in [15.0, 26.0, 38.0, 23.0, 12.0])
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  width: 4, height: height,
                  decoration: BoxDecoration(color: accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(3)),
                ),
            ],
          ))),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: dense ? 11 : 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            ExcludeSemantics(child: Container(
              width: dense ? 38 : 46, height: dense ? 38 : 46,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: accent.withValues(alpha: .28)),
              ),
              child: Icon(icon, color: accent, size: 24),
            )),
            const SizedBox(width: 14),
            Expanded(child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle(
                  style: (theme.textTheme.titleLarge ?? const TextStyle(fontSize: 21)).copyWith(
                    color: Colors.white, fontWeight: FontWeight.w700, height: 1.2,
                  ),
                  child: title,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xffdfdfe3))),
                ],
              ],
            )),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ]),
        ),
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: Container(height: 3, color: accent),
        ),
      ]),
    );
  }
}

/// A bounded dialog avoids intrinsic layout probes of text fields and
/// responsive form widgets. Its scrollable body keeps the actions reachable
/// when the window or software keyboard reduces the available height.
class CueDialog extends StatelessWidget {
  const CueDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.tune_rounded,
    this.tone = CueDialogTone.standard,
    this.content,
    this.actions = const [],
    this.insetPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
    this.scrollable = false,
  });

  final Widget title;
  final String? subtitle;
  final IconData icon;
  final CueDialogTone tone;
  final Widget? content;
  final List<Widget> actions;
  final EdgeInsets insetPadding;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final compact = media.size.height - media.viewInsets.bottom < 520;
    final bodyContent = content;
    final boxed = bodyContent is SizedBox ? bodyContent : null;
    final preferredWidth = boxed?.width;
    final width = preferredWidth != null && preferredWidth.isFinite
        ? preferredWidth + 44
        : 440.0;
    final header = Semantics(
      namesRoute: true,
      container: true,
      child: CueDialogHeader(
        title: title, subtitle: subtitle, icon: icon, tone: tone,
        dense: compact,
      ),
    );
    final body = bodyContent == null ? null : Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
      child: bodyContent,
    );
    final scrollHeader = scrollable || compact || content is Text || content is TextFormField;
    // A fixed-height body (e.g. the song picker) already provides a bounded
    // viewport for its internal list. Do not add another scrolling viewport.
    final preferredHeight = boxed?.height;
    final boundedBody = preferredHeight != null && preferredHeight.isFinite;

    return Dialog(
      insetPadding: insetPadding,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scrollHeader)
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [header, if (body != null) body],
                  ),
                ),
              )
            else ...[
              header,
              if (body != null)
                Flexible(child: boundedBody ? body : SingleChildScrollView(child: body)),
            ],
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  overflowSpacing: 6,
                  children: actions,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Keep the choices and their original return values; style the container
/// with the same header as forms and confirmation dialogs.
class CueChoiceDialog extends StatelessWidget {
  const CueChoiceDialog({super.key, required this.title, required this.children,
    this.icon = Icons.checklist_rounded});
  final Widget title;
  final List<Widget> children;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SimpleDialog(
    titlePadding: EdgeInsets.zero,
    title: CueDialogHeader(title: title, icon: icon,
      dense: MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom < 520),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
    clipBehavior: Clip.antiAlias,
    children: children,
  );
}

/// A choice in a branded selection dialog. The original route result is
/// still supplied by its onTap callback.
class CueChoiceTile extends StatelessWidget {
  const CueChoiceTile({super.key, required this.title, required this.onTap,
    this.icon = Icons.chevron_right, this.destructive = false, this.showChevron = true});
  final String title;
  final VoidCallback? onTap;
  final IconData icon;
  final bool destructive, showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = destructive ? colors.error : colors.onPrimaryContainer;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 360, child: Padding(
            padding: const EdgeInsets.all(11),
            child: Row(children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: destructive ? colors.errorContainer : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: ink, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: theme.textTheme.titleSmall?.copyWith(
                color: destructive ? colors.error : colors.onSurface, fontWeight: FontWeight.w600))),
              if (showChevron)
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant, size: 19),
            ]),
          )),
        ),
      ),
    );
  }
}

class CueInfoCallout extends StatelessWidget {
  const CueInfoCallout({super.key, required this.icon, required this.text, this.caution = false});
  final IconData icon;
  final String text;
  final bool caution;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = caution ? colors.errorContainer : colors.primaryContainer;
    final foreground = caution ? colors.onErrorContainer : colors.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(11)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 19, color: foreground),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: foreground))),
      ]),
    );
  }
}

/// The existing three permission values. No ownership or permission checks
/// are changed; a null callback leaves the selection read-only.
class CuePermissionPicker extends StatelessWidget {
  const CuePermissionPicker({super.key, required this.value, required this.onChanged,
    this.allowGrid = true});
  final String value;
  final ValueChanged<String>? onChanged;
  final bool allowGrid;

  static const options = [
    ('viewer', 'Viewer', 'View arrangements and add personal notes', Icons.visibility_outlined),
    ('editor', 'Editor', 'Edit songs and services', Icons.edit_note_rounded),
    ('admin', 'Administrator', 'Manage members, songs and services', Icons.admin_panel_settings_outlined),
  ];

  Widget _option(BuildContext context, (String, String, String, IconData) option, bool grid) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = value == option.$1;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: selected ? colors.primary : colors.outlineVariant, width: selected ? 1.7 : 1),
    );
    final glyph = Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        color: selected ? colors.primary : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(option.$4, size: 20, color: selected ? colors.onPrimary : colors.onSurfaceVariant),
    );
    final indicator = Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
      size: 19, color: selected ? colors.primary : colors.onSurfaceVariant);
    final description = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(option.$2, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(option.$3, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
    ]);

    return Semantics(
      button: true,
      selected: selected,
      enabled: onChanged != null,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        shape: shape, clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('cue-permission-${option.$1}'),
          onTap: onChanged == null ? null : () => onChanged!(option.$1),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: grid
                ? ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 116),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [glyph, const Spacer(), indicator]),
                      const SizedBox(height: 11),
                      description,
                    ]),
                  )
                : Row(children: [glyph, const SizedBox(width: 12), Expanded(child: description), const SizedBox(width: 8), indicator]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final grid = allowGrid && box.maxWidth >= 520;
    final width = grid ? (box.maxWidth - 20) / 3 : box.maxWidth;
    return Wrap(spacing: 10, runSpacing: 9, children: [
      for (final option in options)
        SizedBox(width: width, child: _option(context, option, grid)),
    ]);
  });
}

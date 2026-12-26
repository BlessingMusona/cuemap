import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'section_types.dart';

/// A compact family-and-number palette, styled for CueMap Pro. A family
/// itself adds an unnumbered section; adjacent number buttons add variants.
class SectionPalette extends StatelessWidget {
  const SectionPalette({
    super.key,
    required this.labels,
    required this.onPick,
    this.onCustom,
    this.draggable = false,
    this.families = const [
      'Verse', 'Chorus', 'Bridge', 'Pre-Chorus', 'Post-Chorus',
      'Intro', 'Outro', 'Ending', 'Instrumental', 'Interlude',
      'Tag', 'Turnaround', 'Vamp', 'Refrain', 'Breakdown', 'Solo',
    ],
  });

  final Map<String, String> labels;
  final ValueChanged<String> onPick;
  final VoidCallback? onCustom;
  final bool draggable;
  final List<String> families;

  Future<void> _otherNumber(BuildContext context, String family) async {
    int? number;
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => CueDialog(
          title: Text('$family number'),
          icon: Icons.numbers,
          content: TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 2,
            decoration: const InputDecoration(labelText: 'Number (1–99)'),
            onChanged: (text) => update(() => number = int.tryParse(text)),
            onSubmitted: (_) {
              final n = number;
              if (n != null && n >= 1 && n <= 99) Navigator.pop(ctx, n);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: number != null && number! >= 1 && number! <= 99
                  ? () => Navigator.pop(ctx, number)
                  : null,
              child: const Text('Add section'),
            ),
          ],
        ),
      ),
    );
    if (value != null && context.mounted) onPick(numberedSection(family, value));
  }

  Widget _button(BuildContext context, String type, String text, {bool number = false}) {
    final colors = Theme.of(context).colorScheme;
    final button = OutlinedButton(
      key: ValueKey('section-choice-$type'),
      style: OutlinedButton.styleFrom(
        minimumSize: Size(number ? 36 : 64, 40),
        padding: EdgeInsets.symmetric(horizontal: number ? 9 : 12),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: number ? colors.onSurface : colors.primary,
        side: BorderSide(color: colors.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: () => onPick(type),
      child: Text(text),
    );
    final accessible = Tooltip(message: 'Add $type', child: button);
    if (!draggable) return accessible;
    return Draggable<String>(
      data: type,
      feedback: Material(
        color: colors.primaryContainer, elevation: 4,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(type, style: TextStyle(color: colors.onPrimaryContainer)),
        ),
      ),
      child: accessible,
    );
  }

  @override
  Widget build(BuildContext context) {
    final custom = labels.keys.where((type) => sectionFamily(type) == null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final family in families)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Wrap(
              spacing: 5, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _button(context, family, family),
                for (var n = 1; n <= (numberedSectionFamilies[family] ?? 0); n++)
                  _button(context, numberedSection(family, n), '$n', number: true),
                if (numberedSectionFamilies.containsKey(family))
                  IconButton(
                    key: ValueKey('section-number-$family'),
                    tooltip: 'Other $family number',
                    onPressed: () => _otherNumber(context, family),
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.add, size: 18),
                  ),
              ],
            ),
          ),
        if (custom.isNotEmpty) ...[
          const Divider(),
          Wrap(spacing: 5, runSpacing: 5, children: [
            for (final type in custom) _button(context, type, type),
          ]),
        ],
        if (onCustom != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onCustom,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Custom label'),
            ),
          ),
      ],
    );
  }
}

import 'dart:async';
import 'owner_telemetry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cuemap_design.dart';
import 'app_brand.dart';
export 'app_brand.dart';

const cueMapPublicUrl = String.fromEnvironment(
  'CUEMAP_PUBLIC_URL', defaultValue: 'https://blessingmusona.github.io/cuemap/',
);
const cueMapVersion = String.fromEnvironment('CUEMAP_VERSION', defaultValue: '1.0.0');

Future<void> _copy(BuildContext context, String value, String message, {String event = 'copy_link'}) async {
  try {
    await Clipboard.setData(ClipboardData(text: value));
    unawaited(recordCueMapEvent(event));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not copy. Select the link and copy it manually.')));
  }
}

class ShareCueMapPage extends StatelessWidget {
  const ShareCueMapPage({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Share $cueMapAppName')),
      body: WorkspaceCenteredPage(maxWidth: 820, child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspacePanel(padding: const EdgeInsets.all(28), child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const CueWaveLogo(size: 96),
              const SizedBox(height: 16),
              CueMapWordmark(prefix: 'Share ', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              const Text('Send the app link to your worship team or friends.', textAlign: TextAlign.center),
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                child: const Column(children: [
                  Text('App link', style: TextStyle(fontWeight: FontWeight.w600)),
                  SizedBox(height: 10),
                  SelectableText(cueMapPublicUrl, textAlign: TextAlign.center),
                ]),
              ),
              const SizedBox(height: 20),
              Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(icon: const Icon(Icons.link), label: const Text('Copy link'),
                  onPressed: () => _copy(context, cueMapPublicUrl, 'App link copied')),
                OutlinedButton.icon(icon: const Icon(Icons.content_copy), label: const Text('Copy invitation message'),
                  onPressed: () => _copy(context, 'Join me on $cueMapAppName, our worship planning and song roadmap workspace. $cueMapPublicUrl', 'Invitation message copied', event: 'copy_invite')),
              ]),
              const SizedBox(height: 22),
              Text('Team membership and account approval are still managed by your administrators.',
                textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          )),
        ],
      )),
    );
  }
}

class AboutCueMapPage extends StatelessWidget {
  const AboutCueMapPage({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    Widget detail(IconData icon, String label, String value) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        WorkspaceGlyph(icon),
        const SizedBox(height: 10),
        Text(label, style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant), textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('About $cueMapAppName')),
      body: WorkspaceCenteredPage(maxWidth: 900, child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspacePanel(padding: const EdgeInsets.fromLTRB(24, 32, 24, 26), child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const CueWaveLogo(size: 120),
              const SizedBox(height: 18),
              CueMapWordmark(style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text('Worship planning & live performance', textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(8)),
                child: Text('Version $cueMapVersion', style: theme.textTheme.labelLarge?.copyWith(color: colors.onPrimaryContainer)),
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: const Text('Plan worship services, organize song roadmaps, coordinate your team, and follow service cues during live worship.',
                  textAlign: TextAlign.center),
              ),
              const Divider(height: 40),
              LayoutBuilder(builder: (context, box) {
                final developer = detail(Icons.person_outline, 'Developer', cueMapDeveloper);
                final publisher = detail(Icons.business_outlined, 'Publisher', cueMapPublisher);
                return box.maxWidth >= 460
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: developer),
                        Container(height: 100, width: 1, color: colors.outlineVariant),
                        Expanded(child: publisher),
                      ])
                    : Column(children: [developer, const SizedBox(height: 20), publisher]);
              }),
              const Divider(height: 40),
              Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  icon: const Icon(Icons.share_outlined), label: const Text('Share $cueMapAppName'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    settings: const RouteSettings(name: '/share'), builder: (_) => const ShareCueMapPage(),
                  )),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.link), label: const Text('Copy app link'),
                  onPressed: () => _copy(context, cueMapPublicUrl, 'App link copied'),
                ),
              ]),
            ],
          )),
          const SizedBox(height: 18),
          Text('When signed in, CueMap Pro records in-app link-copy actions and limited error categories, platform, and app version to help maintain the service. No song content, notes, copied messages or error stack traces are included.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          const SizedBox(height: 12),
          Text(cueMapCopyright, textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      )),
    );
  }
}

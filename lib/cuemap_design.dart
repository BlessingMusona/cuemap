import 'package:flutter/material.dart';
import 'app_brand.dart';
import 'cuemap_brand_widgets.dart';
export 'cuemap_brand_widgets.dart';

/// A single shared logo asset for every screen, matching the launcher icons.
class CueWaveLogo extends StatelessWidget {
  const CueWaveLogo({super.key, this.size = 48});
  final double size;
  static const assetPath = 'assets/branding/cue_wave.png';

  @override
  Widget build(BuildContext context) => Image.asset(
    assetPath,
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    excludeFromSemantics: true,
  );
}

/// Shared responsive shell and layout primitives. Navigation is intentionally
/// presentation-only: the caller retains all route, access and data ownership.
const workspaceDesktopWidth = 760.0;
// Medium landscape windows (including small tablets) default to an icon rail.
// An explicit user choice still overrides the default.
const workspaceExpandedSidebarWidth = 1080.0;
bool workspaceCompactRail(double sidebarWidth) => sidebarWidth < 220;
const workspaceInk = Color(0xff202227);
const workspaceAccent = Color(0xffb17732);

/// The shell wraps the app's Navigator rather than just its home route. Pushed
/// routes and their dialogs therefore retain the same desktop navigation.
class WorkspaceShellScope extends InheritedWidget {
  const WorkspaceShellScope({super.key, required this.hasSidebar, required super.child});
  final bool hasSidebar;

  static bool hasDesktopSidebar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceShellScope>()?.hasSidebar ?? false;

  @override
  bool updateShouldNotify(WorkspaceShellScope oldWidget) => hasSidebar != oldWidget.hasSidebar;
}

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({super.key, required this.sidebar, required this.child, this.header,
    this.integrateHomeHeader = false});
  final Widget Function(double width) sidebar;
  final Widget child;
  final Widget? header;
  final bool integrateHomeHeader;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  // Provide an Overlay for sidebar tooltips as well as the route's own
  // Navigator overlay. The sidebar lives outside that Navigator.
  late final OverlayEntry _entry = OverlayEntry(builder: _buildShell);

  @override
  void didUpdateWidget(covariant WorkspaceShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);

  Widget _buildShell(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final desktop = box.maxWidth >= workspaceDesktopWidth;
    final header = widget.integrateHomeHeader ? null : widget.header;
    final routeContent = LayoutBuilder(builder: (context, content) {
      final media = MediaQuery.of(context);
      final available = header == null ? media : media.removePadding(removeTop: true);
      return MediaQuery(
        // Routes and dialogs measure the available workspace, not the entire window.
        data: available.copyWith(size: Size(content.maxWidth, content.maxHeight)),
        child: WorkspaceShellScope(hasSidebar: desktop, child: widget.child),
      );
    });
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (desktop) widget.sidebar(box.maxWidth >= workspaceExpandedSidebarWidth ? 224 : 188),
      Expanded(
        key: const ValueKey('workspace-shell-content'),
        // Keep the Navigator in the same keyed subtree when the mobile
        // home header integrates or a nested route restores the team bar.
        child: Column(children: [
          if (header != null) SafeArea(bottom: false, child: header),
          Expanded(key: const ValueKey('workspace-route-content'), child: routeContent),
        ]),
      ),
    ]);
  });
}

/// Tracks the real top route so global navigation can respect PopScope and
/// modal dialogs. It does not remove any route by force.
class WorkspaceRouteTracker extends NavigatorObserver {
  WorkspaceRouteTracker({this.onChanged});
  final VoidCallback? onChanged;
  Route<dynamic>? top;
  PageRoute<dynamic>? _visiblePage;
  bool get rootPageVisible => _visiblePage == null || _visiblePage!.isFirst;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    top = topRoute;
    if (topRoute is PageRoute<dynamic>) _visiblePage = topRoute;
    onChanged?.call();
  }

  Future<bool> returnToRoot(NavigatorState navigator) async {
    while (navigator.mounted && navigator.canPop()) {
      final previous = top;
      // Do not close modal confirmations or bypass page-specific leave guards.
      if (previous is! PageRoute<dynamic>) return false;
      final handled = await navigator.maybePop();
      if (!handled || !navigator.mounted || identical(top, previous) || top is PopupRoute<dynamic>) {
        return false;
      }
    }
    return navigator.mounted && top is! PopupRoute<dynamic>;
  }
}

class WorkspaceDestination {
  const WorkspaceDestination(this.label, this.icon);
  final String label;
  final IconData icon;
}

class WorkspaceSidebar extends StatefulWidget {
  const WorkspaceSidebar({
    super.key,
    required this.title,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.contextLabel,
    this.footer,
    this.compact = false,
    this.width = 240,
    this.bottomDestinationIndex,
    this.onCompactChanged,
  });
  final String title;
  final List<WorkspaceDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final String? contextLabel;
  final Widget? footer;
  final bool compact;
  final double width;
  final int? bottomDestinationIndex;
  final ValueChanged<bool>? onCompactChanged;

  @override
  State<WorkspaceSidebar> createState() => _WorkspaceSidebarState();
}

class _WorkspaceSidebarState extends State<WorkspaceSidebar> {
  late bool _compact = widget.compact;

  @override
  void didUpdateWidget(covariant WorkspaceSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.compact != widget.compact) _compact = widget.compact;
  }

  Widget _destination(BuildContext context, int index) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final destination = widget.destinations[index];
    final selected = index == widget.selectedIndex;
    final foreground = selected ? colors.onPrimaryContainer : colors.onSurfaceVariant;
    final item = Semantics(
      label: destination.label,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey('workspace-nav-${destination.label}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => widget.onSelected(index),
          child: _compact
              ? SizedBox(height: 48, child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(destination.icon, color: foreground, size: 23),
                    if (selected)
                      Positioned(left: 0, child: _selectionMarker(colors.primary)),
                  ],
                ))
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  child: Row(children: [
                    Icon(destination.icon, size: 21, color: foreground),
                    const SizedBox(width: 12),
                    Expanded(child: Text(destination.label,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected ? foreground : colors.onSurface,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500))),
                    if (selected) _selectionMarker(colors.primary),
                  ]),
                ),
        ),
      ),
    );
    return _compact ? Tooltip(message: destination.label, child: item) : item;
  }

  Widget _selectionMarker(Color color) => Container(width: 3, height: 20,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final requested = widget.bottomDestinationIndex;
    final pinned = requested != null && requested >= 0 && requested < widget.destinations.length
        ? requested : null;
    final horizontalPadding = _compact ? 10.0 : 12.0;
    final short = MediaQuery.sizeOf(context).height < 530;
    final toggle = IconButton(
      key: const ValueKey('workspace-sidebar-toggle'),
      tooltip: _compact ? 'Expand sidebar' : 'Collapse sidebar',
      onPressed: () {
        final next = !_compact;
        setState(() => _compact = next);
        widget.onCompactChanged?.call(next);
      },
      icon: Icon(_compact ? Icons.keyboard_double_arrow_right : Icons.keyboard_double_arrow_left,
        size: 21, color: colors.onSurfaceVariant),
    );

    return Material(
      color: colors.surface,
      child: SizedBox(
        width: _compact ? 72 : widget.width,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(right: BorderSide(color: colors.outlineVariant))),
          child: SafeArea(
            right: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_compact) ...[
                  const SizedBox(height: 12),
                  Tooltip(message: widget.title, child: const Center(child: CueWaveLogo(size: 46))),
                  const SizedBox(height: 3),
                  Center(child: toggle),
                  const SizedBox(height: 10),
                ] else ...[
                  Align(alignment: Alignment.centerRight, child: Padding(
                    padding: const EdgeInsets.only(top: 4, right: 5),
                    child: toggle,
                  )),
                  Padding(
                    padding: EdgeInsets.fromLTRB(12, 0, 12, short ? 8 : 15),
                    child: Column(children: [
                      CueWaveLogo(size: short ? 40 : 68),
                      const SizedBox(height: 6),
                      if (widget.title == cueMapAppName)
                        CueMapWordmark(textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onSurface, fontWeight: FontWeight.w700, letterSpacing: -.6))
                      else
                        Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onSurface, fontWeight: FontWeight.w700, letterSpacing: -.6)),
                    ]),
                  ),
                  if (widget.contextLabel != null)
                    Padding(padding: const EdgeInsets.fromLTRB(22, 0, 18, 14),
                      child: Text(widget.contextLabel!, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant, fontWeight: FontWeight.w600))),
                ],
                Expanded(child: ListView(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  children: [
                    for (var i = 0; i < widget.destinations.length; i++)
                      if (i != pinned)
                        Padding(padding: const EdgeInsets.only(bottom: 5), child: _destination(context, i)),
                  ],
                )),
                if (!_compact && widget.footer != null) ...[
                  const Divider(height: 1),
                  Padding(padding: const EdgeInsets.all(16), child: widget.footer!),
                ],
                if (pinned != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(horizontalPadding, 6, horizontalPadding, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      _destination(context, pinned),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _WorkspaceAccountAction { settings, signOut }

/// The main portal's toolbar uses the same surface as the rail. The account
/// menu is available to all approved users, not just administrators.
class WorkspaceTopBar extends StatelessWidget implements PreferredSizeWidget {
  const WorkspaceTopBar({
    super.key,
    required this.title,
    required this.sectionIcon,
    required this.appName,
    required this.desktop,
    required this.accountName,
    required this.isOwner,
    required this.mode,
    required this.onAppearanceChanged,
    required this.onAccountSettings,
    required this.onSignOut,
    required this.onShare,
    this.activeTeamName,
    this.onSwitchTeam,
  });

  final String title, appName, accountName;
  final String? activeTeamName;
  final VoidCallback? onSwitchTeam;
  bool get _integratedHome => activeTeamName != null;
  final IconData sectionIcon;
  final bool desktop, isOwner;
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onAppearanceChanged;
  final VoidCallback onAccountSettings, onSignOut, onShare;

  @override
  Size get preferredSize => Size.fromHeight(_integratedHome && !desktop ? 70 : desktop ? 60 : 56);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final showName = desktop && width >= 650;
    final showShareLabel = desktop && width >= 970;
    final name = accountName.trim().isEmpty ? 'Account' : accountName.trim();
    final initial = String.fromCharCode(name.runes.first).toUpperCase();

    return AppBar(
      toolbarHeight: preferredSize.height,
      automaticallyImplyLeading: false,
      titleSpacing: desktop ? 20 : _integratedHome ? 18 : 10,
      title: _integratedHome && desktop ? Row(children: [
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium)),
        const SizedBox(width: 12),
        Flexible(child: Align(alignment: AlignmentDirectional.centerEnd,
          child: Tooltip(message: 'Switch team', child: InkWell(
            key: const ValueKey('switch-team-portal'),
            onTap: onSwitchTeam,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(activeTeamName!, key: const ValueKey('active-team-name'),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant))),
                const SizedBox(width: 4),
                Icon(Icons.keyboard_arrow_down, size: 18, color: colors.primary),
              ]),
            ),
          )),
        )),
      ]) : _integratedHome ? Row(children: [
        if (desktop) WorkspaceGlyph(sectionIcon) else const CueWaveLogo(size: 42),
        const SizedBox(width: 11),
        Expanded(child: Tooltip(message: 'Switch team', child: InkWell(
          key: const ValueKey('switch-team-portal'),
          onTap: onSwitchTeam,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (desktop)
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))
              else
                CueMapWordmark(style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Row(children: [
                Flexible(child: Text(activeTeamName!, key: const ValueKey('active-team-name'),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: colors.onSurfaceVariant))),
                const SizedBox(width: 3),
                Icon(Icons.keyboard_arrow_down_rounded, color: colors.primary, size: 18),
              ]),
            ]),
          ),
        ))),
      ]) : Row(children: [
        if (desktop)
          WorkspaceGlyph(sectionIcon)
        else
          const CueWaveLogo(size: 28),
        const SizedBox(width: 8),
        Flexible(child: !desktop && appName == cueMapAppName
          ? CueMapWordmark(style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))
          : Text(desktop ? title : appName, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
      ]),
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
      actions: [
        if (!_integratedHome) ...[
        if (showShareLabel)
          TextButton.icon(onPressed: onShare, icon: const Icon(Icons.share_outlined, size: 19),
            label: const Text('Share app'))
        else
          IconButton(onPressed: onShare, icon: const Icon(Icons.share_outlined, size: 20),
            tooltip: 'Share $appName'),
        PopupMenuButton<ThemeMode>(
          tooltip: 'Appearance',
          icon: const Icon(Icons.contrast, size: 22),
          onSelected: onAppearanceChanged,
          itemBuilder: (_) => [
            for (final value in ThemeMode.values)
              CheckedPopupMenuItem(value: value, checked: mode == value,
                child: Text(switch (value) {
                  ThemeMode.system => 'System theme',
                  ThemeMode.light => 'Light mode',
                  ThemeMode.dark => 'Dark mode',
                })),
          ],
        ),
        ],
        if (showName)
          SizedBox(height: 32, child: VerticalDivider(width: 22, color: colors.outlineVariant)),
        PopupMenuButton<_WorkspaceAccountAction>(
          tooltip: 'Account menu',
          position: PopupMenuPosition.under,
          onSelected: (value) {
            switch (value) {
              case _WorkspaceAccountAction.settings: onAccountSettings();
              case _WorkspaceAccountAction.signOut: onSignOut();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(enabled: false, child: Text(isOwner ? '$name · Owner' : name,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium)),
            const PopupMenuDivider(),
            const PopupMenuItem(value: _WorkspaceAccountAction.settings, child: Row(children: [
              Icon(Icons.manage_accounts_outlined, size: 20), SizedBox(width: 12),
              Flexible(child: Text('Account settings')),
            ])),
            PopupMenuItem(value: _WorkspaceAccountAction.signOut, child: Row(children: [
              Icon(Icons.logout, size: 20, color: colors.error), const SizedBox(width: 12),
              Flexible(child: Text('Sign out', style: TextStyle(color: colors.error))),
            ])),
          ],
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: EdgeInsets.symmetric(horizontal: showName ? 10 : 5, vertical: 6),
            decoration: BoxDecoration(
              border: showName && !_integratedHome ? Border.all(color: colors.outlineVariant) : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CircleAvatar(radius: 17, backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w700))),
              if (showName) ...[
                const SizedBox(width: 9),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 142),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge),
                    if (isOwner && !_integratedHome)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.workspace_premium, size: 13, color: colors.primary),
                        const SizedBox(width: 3),
                        Text('Owner', style: theme.textTheme.labelSmall?.copyWith(color: colors.primary)),
                      ]),
                  ]),
                ),
                const SizedBox(width: 6),
                Icon(Icons.keyboard_arrow_down, size: 18, color: colors.onSurfaceVariant),
              ],
            ]),
          ),
        ),
        SizedBox(width: desktop ? 20 : 8),
      ],
    );
  }
}

/// The five phone tabs map to the established portal page IDs; Teams is
/// reachable from More without displacing the direct Live tab.
int mobileNavigationIndex(int page) => switch (page) {
  0 || 1 || 2 => page,
  5 => 3,
  _ => 4,
};

int mobileNavigationPage(int index) => switch (index) {
  0 || 1 || 2 => index,
  3 => 5,
  _ => 4,
};

class WorkspaceBottomNav extends StatelessWidget {
  const WorkspaceBottomNav({super.key, required this.destinations,
    required this.selectedIndex, required this.onSelected});
  final List<WorkspaceDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => NavigationBar(
    selectedIndex: selectedIndex,
    onDestinationSelected: onSelected,
    labelBehavior: MediaQuery.sizeOf(context).width < 360
        ? NavigationDestinationLabelBehavior.onlyShowSelected
        : NavigationDestinationLabelBehavior.alwaysShow,
    destinations: [
      for (final d in destinations)
        NavigationDestination(icon: Icon(d.icon), label: d.label),
    ],
  );
}

class WorkspacePage extends StatelessWidget {
  const WorkspacePage({super.key, required this.children, this.maxWidth = 1440,
    this.physics});
  final List<Widget> children;
  final double maxWidth;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: LayoutBuilder(builder: (context, box) {
      final padding = box.maxWidth >= 1100 ? 24.0 : box.maxWidth >= 600 ? 20.0 : 14.0;
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ListView(
            physics: physics,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(padding, 18, padding, 28),
            children: children,
          ),
        ),
      );
    }),
  );
}

/// Centers shorter pages horizontally and vertically while keeping long pages
/// scrollable on small screens and large accessibility text sizes.
class WorkspaceCenteredPage extends StatelessWidget {
  const WorkspaceCenteredPage({super.key, required this.child, this.maxWidth = 880});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final padding = box.maxWidth >= 600 ? 28.0 : 16.0;
    return SingleChildScrollView(
      padding: EdgeInsets.all(padding),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: (box.maxHeight - 2 * padding).clamp(0.0, double.infinity).toDouble()),
        child: Center(child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        )),
      ),
    );
  });
}

class WorkspaceHeading extends StatelessWidget {
  const WorkspaceHeading(this.title, {super.key, this.subtitle, this.action, this.large = false});
  final String title;
  final String? subtitle;
  final Widget? action;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, box) {
      final heading = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: large ? theme.textTheme.headlineMedium : theme.textTheme.titleLarge),
        if (subtitle != null) ...[
          const SizedBox(height: 5),
          Text(subtitle!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ]);
      if (action == null) return heading;
      if (box.maxWidth < 520) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          heading, const SizedBox(height: 12), action!,
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: heading), const SizedBox(width: 16), action!,
      ]);
    });
  }
}

class WorkspacePanel extends StatelessWidget {
  const WorkspacePanel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class WorkspaceGlyph extends StatelessWidget {
  const WorkspaceGlyph(this.icon, {super.key});
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 36, height: 36,
      decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(9)),
      child: Icon(icon, color: colors.onPrimaryContainer, size: 21),
    );
  }
}

class WorkspaceAction extends StatelessWidget {
  const WorkspaceAction({super.key, required this.icon, required this.title,
    required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    leading: WorkspaceGlyph(icon),
    title: Text(title, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: onTap,
  );
}


/// Planning content takes priority, while the calendar/coordination panel
/// has a readable width. A narrow tablet or phone stacks the same widgets.
class WorkspaceSplit extends StatelessWidget {
  const WorkspaceSplit({
    super.key, required this.primary, required this.secondary,
    this.breakpoint = 760, this.sidebarMaximum = 420,
  });
  final Widget primary, secondary;
  final double breakpoint, sidebarMaximum;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    if (box.maxWidth < breakpoint) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        primary, const SizedBox(height: 20), secondary,
      ]);
    }
    final sideWidth = (box.maxWidth * .36).clamp(300.0, sidebarMaximum).toDouble();
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: primary),
      const SizedBox(width: 20),
      SizedBox(width: sideWidth, child: secondary),
    ]);
  });
}

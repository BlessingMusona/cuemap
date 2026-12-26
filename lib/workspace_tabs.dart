import 'package:flutter/material.dart';

/// A single compact scrolling strip, avoiding multi-row chips on phones.
/// Tab IDs stay stable even when role-restricted tabs are absent.
class WorkspaceTab {
  const WorkspaceTab(this.id, this.label, this.icon);
  final int id;
  final String label;
  final IconData icon;
}

class WorkspaceSectionTabs extends StatefulWidget {
  const WorkspaceSectionTabs({super.key, required this.tabs,
    required this.selected, required this.onSelected});
  final List<WorkspaceTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<WorkspaceSectionTabs> createState() => _WorkspaceSectionTabsState();
}

class _WorkspaceSectionTabsState extends State<WorkspaceSectionTabs>
    with TickerProviderStateMixin {
  late TabController _controller;

  int get _index {
    final index = widget.tabs.indexWhere((tab) => tab.id == widget.selected);
    return index < 0 ? 0 : index;
  }

  TabController _makeController() => TabController(
    length: widget.tabs.length, initialIndex: _index, vsync: this);

  @override
  void initState() {
    super.initState();
    _controller = _makeController();
  }

  @override
  void didUpdateWidget(covariant WorkspaceSectionTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.length != widget.tabs.length) {
      _controller.dispose();
      _controller = _makeController();
    } else if (_controller.index != _index) {
      _controller.index = _index;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: TabBar(
        controller: _controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelPadding: const EdgeInsets.symmetric(horizontal: 13),
        labelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        dividerColor: Colors.transparent,
        indicatorColor: colors.primary,
        indicatorWeight: 2.5,
        onTap: (index) => widget.onSelected(widget.tabs[index].id),
        tabs: [
          for (final tab in widget.tabs)
            Tab(key: ValueKey('workspace-tab-${tab.id}'), child: Row(
              mainAxisSize: MainAxisSize.min, children: [
                Icon(tab.icon, size: 17),
                const SizedBox(width: 7),
                Text(tab.label),
              ],
            )),
        ],
      ),
    );
  }
}

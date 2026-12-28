import 'package:focus_on_it/focus_on_it.dart';
import 'package:material_ui/material_ui.dart';

class IndexedStackTabsExample extends StatefulWidget {
  const IndexedStackTabsExample({super.key});

  @override
  State<IndexedStackTabsExample> createState() =>
      _IndexedStackTabsExampleState();
}

class _IndexedStackTabsExampleState extends State<IndexedStackTabsExample> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('IndexedStack Tabs & Offstage')),
      body: IndexedStack(
        index: _currentIndex,
        children: const [
          _TabPane(label: 'Explore', showOffstageDemo: true),
          _TabPane(label: 'Favorites'),
          _TabPane(label: 'Profile'),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            selectedIcon: Icon(Icons.favorite),
            label: 'Favorites',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _TabPane extends StatefulWidget {
  const _TabPane({
    required this.label,
    this.showOffstageDemo = false,
  });

  final String label;
  final bool showOffstageDemo;

  @override
  State<_TabPane> createState() => _TabPaneState();
}

class _TabPaneState extends State<_TabPane> {
  FocusOnItController? _offstageController;
  int _focusCount = 0;
  int _unfocusCount = 0;
  bool _hideChild = false;

  @override
  void initState() {
    super.initState();
    if (widget.showOffstageDemo) {
      _offstageController = FocusOnItController();
    }
  }

  @override
  void dispose() {
    _offstageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offstageController = _offstageController;
    return FocusOnIt(
      onFocus: () {
        if (mounted) setState(() => _focusCount++);
      },
      onUnfocus: () {
        if (mounted) setState(() => _unfocusCount++);
      },
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TabFocusCard(
                label: widget.label,
                focusCount: _focusCount,
                unfocusCount: _unfocusCount,
              ),
              if (offstageController != null) ...[
                const SizedBox(height: 20),
                SwitchListTile(
                  title: const Text('Hide nested card with Offstage'),
                  value: _hideChild,
                  onChanged: (value) => setState(() => _hideChild = value),
                ),
                ValueListenableBuilder<FocusState>(
                  valueListenable: offstageController,
                  builder: (_, state, __) => Text(
                    state.isFocused
                        ? 'Offstage child status: Focused'
                        : 'Offstage child status: Unfocused',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Offstage(
                  offstage: _hideChild,
                  child: FocusOnIt(
                    controller: offstageController,
                    child: const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Tracked inside standalone Offstage'),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TabFocusCard extends StatelessWidget {
  const _TabFocusCard({
    required this.label,
    required this.focusCount,
    required this.unfocusCount,
  });

  final String label;
  final int focusCount;
  final int unfocusCount;

  @override
  Widget build(BuildContext context) {
    final isFocused = FocusOnIt.isFocusedOf(context);
    final accent =
        isFocused ? const Color(0xFF1B7F37) : const Color(0xFFB42318);
    final surface =
        isFocused ? const Color(0x1A1B7F37) : const Color(0x1AB42318);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent, width: 2),
      ),
      child: Column(
        children: [
          Icon(
            isFocused ? Icons.check_circle : Icons.pause_circle_outline,
            color: accent,
            size: 36,
          ),
          const SizedBox(height: 10),
          Text(
            '$label Tab',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            isFocused ? 'Status: Focused' : 'Status: Unfocused',
            style: TextStyle(color: accent, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text('onFocus calls: $focusCount | onUnfocus calls: $unfocusCount'),
        ],
      ),
    );
  }
}

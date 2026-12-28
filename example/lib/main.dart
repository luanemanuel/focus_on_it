import 'package:focus_on_it/focus_on_it.dart';
import 'package:focus_on_it_example/examples/indexed_stack_tabs_example.dart';
import 'package:focus_on_it_example/examples/route_lifecycle_example.dart';
import 'package:focus_on_it_example/examples/viewport_feed_example.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const FocusOnItExampleApp());
}

class FocusOnItExampleApp extends StatelessWidget {
  const FocusOnItExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Focus on It Examples',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0A66C2),
        ),
        useMaterial3: true,
      ),
      home: const _ExampleHomePage(),
    );
  }
}

class _ExampleHomePage extends StatefulWidget {
  const _ExampleHomePage();

  @override
  State<_ExampleHomePage> createState() => _ExampleHomePageState();
}

class _ExampleHomePageState extends State<_ExampleHomePage> {
  final FocusOnItController _controller = FocusOnItController();
  int _focusCount = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final examples = [
      (
        title: 'Route, Dialog & App Lifecycle',
        subtitle: 'Navigator push/pop, dialogs, sheets, and foreground events.',
        builder: (_) => const RouteLifecycleExample(),
      ),
      (
        title: 'Viewport Feed Visibility',
        subtitle:
            'ListView cards using FocusOnItController, threshold, and dwell.',
        builder: (_) => const ViewportFeedExample(),
      ),
      (
        title: 'IndexedStack Tabs & Offstage',
        subtitle: 'Automatic focus switching across tabs and Offstage widgets.',
        builder: (_) => const IndexedStackTabsExample(),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Focus on It 3.0 Examples')),
      body: FocusOnIt(
        controller: _controller,
        onFocus: () {
          if (mounted) setState(() => _focusCount++);
        },
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: _HomeFocusBanner(
                controller: _controller,
                focusCount: _focusCount,
              ),
            ),
            const Divider(height: 1),
            for (final item in examples) ...[
              ListTile(
                title: Text(item.title),
                subtitle: Text(item.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(builder: item.builder),
                ),
              ),
              const Divider(height: 1),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeFocusBanner extends StatelessWidget {
  const _HomeFocusBanner({
    required this.controller,
    required this.focusCount,
  });

  final FocusOnItController controller;
  final int focusCount;

  @override
  Widget build(BuildContext context) {
    final isFocused = FocusOnIt.isFocusedOf(context);
    final color = isFocused ? const Color(0xFF1B7F37) : const Color(0xFFB42318);
    final surface =
        isFocused ? const Color(0x141B7F37) : const Color(0x14B42318);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Row(
        children: [
          Icon(
            isFocused ? Icons.visibility : Icons.visibility_off,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ValueListenableBuilder<FocusState>(
              valueListenable: controller,
              builder: (_, state, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isFocused ? 'Home is focused' : 'Home is unfocused',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Focus visits: $focusCount | '
                    'foreground=${state.isInForeground}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

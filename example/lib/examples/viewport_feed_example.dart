import 'package:focus_on_it/focus_on_it.dart';
import 'package:material_ui/material_ui.dart';

class ViewportFeedExample extends StatelessWidget {
  const ViewportFeedExample({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Viewport Feed')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 10,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, index) => _FeedItemCard(index: index),
      ),
    );
  }
}

class _FeedItemCard extends StatefulWidget {
  const _FeedItemCard({required this.index});

  final int index;

  @override
  State<_FeedItemCard> createState() => _FeedItemCardState();
}

class _FeedItemCardState extends State<_FeedItemCard> {
  final FocusOnItController _controller = FocusOnItController();
  final ValueNotifier<double> _visibleFraction = ValueNotifier<double>(0);

  @override
  void dispose() {
    _controller.dispose();
    _visibleFraction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusOnIt(
      controller: _controller,
      viewport: FocusViewportConfig(
        threshold: 0.6,
        minFocusDuration: const Duration(milliseconds: 250),
        onVisibilityChanged: (info) =>
            _visibleFraction.value = info.visibleFraction,
      ),
      child: _FeedCardSurface(
        index: widget.index,
        controller: _controller,
        visibleFraction: _visibleFraction,
      ),
    );
  }
}

class _FeedCardSurface extends StatelessWidget {
  const _FeedCardSurface({
    required this.index,
    required this.controller,
    required this.visibleFraction,
  });

  final int index;
  final FocusOnItController controller;
  final ValueNotifier<double> visibleFraction;

  @override
  Widget build(BuildContext context) {
    final isFocused = FocusOnIt.isFocusedOf(context);
    final scheme = Theme.of(context).colorScheme;
    final borderColor = isFocused ? scheme.primary : scheme.outlineVariant;
    final cardColor =
        isFocused ? scheme.primaryContainer.withAlpha(90) : scheme.surface;

    return Card(
      color: cardColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: borderColor,
          width: isFocused ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Feed Card #${index + 1}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Chip(
                  avatar: Icon(
                    isFocused ? Icons.play_arrow : Icons.pause,
                    size: 18,
                    color: isFocused ? scheme.onPrimary : scheme.onSurface,
                  ),
                  backgroundColor: isFocused ? scheme.primary : scheme.surface,
                  labelStyle: TextStyle(
                    color: isFocused ? scheme.onPrimary : scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  label: Text(isFocused ? 'Focused (playing)' : 'Paused'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<double>(
              valueListenable: visibleFraction,
              builder: (_, fraction, __) {
                final waitingDwell = !controller.isFocused && fraction >= 0.6;
                final detail = waitingDwell
                    ? 'Visible: ${(fraction * 100).round()}% (waiting dwell...)'
                    : 'Visible: ${(fraction * 100).round()}%';

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(detail),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: fraction),
                  ],
                );
              },
            ),
            const SizedBox(height: 72),
          ],
        ),
      ),
    );
  }
}

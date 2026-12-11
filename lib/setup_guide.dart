import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _native = MethodChannel('reel_counter/native');

/// Where the phone's Accessibility screen lists Reelpoka, by phone brand.
String accessibilityListName(String brand) {
  final b = brand.toLowerCase();
  if (b.contains('samsung')) return 'Installed apps';
  if (['google', 'xiaomi', 'redmi', 'poco'].any(b.contains)) {
    return 'Downloaded apps';
  }
  return 'Downloaded apps or Installed apps';
}

/// Walks people through turning on the accessibility switch Reelpoka counts
/// with. Notices by itself when it's on, then closes with true.
class SetupGuidePage extends StatefulWidget {
  const SetupGuidePage({super.key});

  @override
  State<SetupGuidePage> createState() => _SetupGuidePageState();
}

class _SetupGuidePageState extends State<SetupGuidePage>
    with WidgetsBindingObserver {
  bool _on = false;
  String _brand = '';
  bool _mayBeRestricted = false;
  // Android adds "Allow restricted settings" to App info only after the
  // switch has been tried, so App info waits until the switch was opened.
  bool _triedSwitch = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    // Coming back from Settings is caught on resume. The timer also covers
    // split screen, where the app never leaves the screen.
    _poll = Timer.periodic(const Duration(milliseconds: 1500), (_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _load() async {
    try {
      final info =
          await _native.invokeMapMethod<String, dynamic>('getSetupInfo');
      if (mounted && info != null) {
        setState(() {
          _brand = info['brand'] as String? ?? '';
          _mayBeRestricted = info['mayBeRestricted'] as bool? ?? false;
        });
      }
    } on PlatformException catch (e) {
      debugPrint('getSetupInfo failed: $e');
    }
    await _check();
  }

  Future<void> _check() async {
    if (_on) return;
    try {
      final on = await _native.invokeMethod<bool>('isServiceEnabled') ?? false;
      if (!on || !mounted) return;
      _poll?.cancel();
      setState(() => _on = true);
    } on PlatformException catch (e) {
      debugPrint('isServiceEnabled failed: $e');
    }
  }

  Future<void> _call(String method) async {
    try {
      await _native.invokeMethod(method);
    } on PlatformException catch (e) {
      debugPrint('$method failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Turn on counting')),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _on ? _done(context) : _steps(context),
      ),
    );
  }

  // What Android warns about when the switch goes on.
  static const _allowText = 'Android warns that the app can see your screen. '
      'Reelpoka only uses that to count reels, measure scrolling and close '
      'reels at your limit. It keeps the numbers, not what you watched.';

  Widget _steps(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final where = accessibilityListName(_brand);
    Widget openSettings() => FilledButton.icon(
          onPressed: () {
            setState(() => _triedSwitch = true);
            _call('openAccessibilitySettings');
          },
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Open settings'),
        );
    return ListView(
      key: const ValueKey('steps'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text(
          'Reelpoka counts reels through an accessibility switch. '
          'Only you can turn it on, in Settings. It takes about 30 seconds.',
          style: tt.bodyLarge,
        ),
        const SizedBox(height: 24),
        if (_mayBeRestricted) ...[
          // Installed from a file: Android blocks the switch at first, and
          // only offers to unblock it once it has been tried.
          _Step(
            number: 1,
            title: 'Try the switch',
            body: 'Tap the button and try to turn Reelpoka on. If you see a '
                "list, it's under $where. Android blocks apps installed from "
                'a file at first, so the switch may be greyed out or say '
                '"Restricted setting". Tap OK and come back here.',
            action: openSettings(),
          ),
          _Step(
            number: 2,
            title: 'Unblock it',
            body: 'Tap the button, then ⋮ in the top corner, then Allow '
                'restricted settings. Some phones show it further down the '
                'page instead. Confirm with your PIN or fingerprint.\n'
                'No ⋮? Open Settings → Apps → Reelpoka yourself and look '
                'there.',
            action: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      _triedSwitch ? () => _call('openAppInfo') : null,
                  icon: const Icon(Icons.info_outline_rounded),
                  label: const Text('Open app info'),
                ),
                if (!_triedSwitch)
                  Text('Do step 1 first',
                      style: tt.bodyMedium
                          ?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          _Step(
            number: 3,
            title: 'Turn on Reelpoka',
            body: 'Open the switch again, turn it on and tap Allow. '
                '$_allowText',
            action: openSettings(),
          ),
          const _Step(
            number: 4,
            title: 'Come back here',
            body: 'Press Back. This page notices on its own.',
          ),
        ] else ...[
          _Step(
            number: 1,
            title: 'Open the switch',
            body: 'Tap the button. If you see a list instead, find Reelpoka '
                'under $where.',
            action: openSettings(),
          ),
          const _Step(
            number: 2,
            title: 'Turn on Reelpoka',
            body: 'Turn the switch on, then tap Allow. $_allowText',
          ),
          const _Step(
            number: 3,
            title: 'Come back here',
            body: 'Press Back. This page notices on its own.',
          ),
        ],
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.toggle_off_outlined, color: cs.error),
            const SizedBox(width: 8),
            Text('Counting is off for now',
                style: tt.bodyMedium?.copyWith(color: cs.error)),
          ],
        ),
      ],
    );
  }

  Widget _done(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      key: const ValueKey('done'),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 88, color: cs.primary),
            const SizedBox(height: 16),
            Text(
              "You're all set",
              textAlign: TextAlign.center,
              style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Reelpoka is counting reels and shorts now.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String title;
  final String body;
  final Widget? action;

  const _Step({
    required this.number,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: cs.primary,
            foregroundColor: cs.onPrimary,
            child: Text('$number',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style:
                        tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(body, style: tt.bodyMedium),
                if (action != null) ...[
                  const SizedBox(height: 12),
                  action!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

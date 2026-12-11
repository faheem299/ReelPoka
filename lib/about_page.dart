import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'intro.dart' show MascotPainter;

const _native = MethodChannel('reel_counter/native');

// ---- Edit these ----
const _name = 'Faheem Fayaz Ahammad';
const _tagline = 'Curious';
const _bio =
    "I built Reelpoka because during SPL my mind generates crazy ideas and they won't go";
const _email = 'fayazfaheem01@gmail.com';
const _github = 'github.com/Faheem299';
const _linkedin = 'linkedin.com/in/faheemfayazahammad/';

class _Link {
  final IconData icon;
  final String title;
  final String shown; // what the row shows, and what holding it copies
  final String url; // what tapping it opens
  const _Link(this.icon, this.title, this.shown, this.url);
}

const _links = [
  _Link(Icons.mail_outline_rounded, 'Email', _email, 'mailto:$_email'),
  _Link(Icons.code_rounded, 'GitHub', _github, 'https://$_github'),
  _Link(Icons.work_outline_rounded, 'LinkedIn', _linkedin, 'https://$_linkedin'),
];

/// What Reelpoka is and who made it. The portrait is the page's one bold
/// thing; everything around it stays quiet and follows the theme.
class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String? _version;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final v = await _native.invokeMethod<String>('getVersion');
      if (mounted && v != null) setState(() => _version = v);
    } on PlatformException catch (e) {
      debugPrint('getVersion failed: $e');
    } on MissingPluginException catch (e) {
      debugPrint('getVersion failed: $e');
    }
  }

  Future<void> _open(_Link link) async {
    var opened = false;
    try {
      opened = await _native.invokeMethod<bool>('openUrl', {'url': link.url}) ??
          false;
    } on PlatformException catch (e) {
      debugPrint('openUrl failed: $e');
    } on MissingPluginException catch (e) {
      debugPrint('openUrl failed: $e');
    }
    if (!opened && mounted) {
      _copy(link, 'No app to open it. ${link.title} copied.');
    }
  }

  void _copy(_Link link, [String? message]) {
    Clipboard.setData(ClipboardData(text: link.shown));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message ?? '${link.title} copied')));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final quiet = cs.onSurface.withValues(alpha: 0.7);

    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The app: its mascot as on the home screen icon, and the version.
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A0B52),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: CustomPaint(
                      painter: MascotPainter(const AlwaysStoppedAnimation(0)),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reelpoka',
                        style: tt.headlineSmall?.copyWith(
                          fontFamily: 'Montserrat',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (_version != null)
                        Text('Version $_version',
                            style: tt.bodyMedium?.copyWith(color: quiet)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Counts the reels and shorts you watch on YouTube, Instagram '
              'and Facebook, and closes them when you reach your daily limit.',
              style: tt.bodyLarge,
            ),
            const SizedBox(height: 10),
            Text(
              'It keeps the numbers, not what you watched. Only your daily '
              'count, scroll distance, username and photo go to the server, '
              'for your friends to see.',
              style: tt.bodyMedium?.copyWith(color: quiet, height: 1.4),
            ),
            const SizedBox(height: 36),

            // The maker.
            Text('Made by', style: tt.titleSmall?.copyWith(color: quiet)),
            const SizedBox(height: 12),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: Image.asset(
                      'assets/images/creator.jpg',
                      fit: BoxFit.cover,
                      semanticLabel: 'Portrait of $_name',
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _name,
              style: tt.headlineSmall?.copyWith(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(_tagline, style: tt.titleMedium?.copyWith(color: cs.primary)),
            const SizedBox(height: 10),
            Text(_bio, style: tt.bodyLarge?.copyWith(height: 1.4)),
            const SizedBox(height: 16),
            for (final link in _links)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(link.icon),
                title: Text(link.title),
                subtitle: Text(link.shown),
                trailing: Icon(Icons.open_in_new_rounded, size: 18, color: quiet),
                onTap: () => _open(link),
                onLongPress: () => _copy(link),
              ),
            const SizedBox(height: 4),
            Text('Hold a row to copy it.',
                style: tt.bodySmall?.copyWith(color: quiet)),
          ],
        ),
      ),
    );
  }
}

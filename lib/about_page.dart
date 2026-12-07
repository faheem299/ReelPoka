import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ---- Edit these ----
const _name = 'Faheem';
const _tagline = 'AI Engineer · Data Scientist · Developer · Competitor';
const _bio =
    'Student at KUET. I built Reelpoka to track and limit doom-scrolling, '
    'and to see who among friends is the biggest reel watcher.';
const _email = 'fayazfaheem01@gmail.com';
const _github = 'github.com/Faheem299';
const _linkedin = 'linkedin.com/in/yourname';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  void _copy(BuildContext context, String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$label copied')));
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(value),
        trailing: const Icon(Icons.content_copy_rounded, size: 18),
        onTap: () => _copy(context, title, value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 8),
          Text(_name,
              textAlign: TextAlign.center,
              style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(_tagline,
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: cs.primary)),
          const SizedBox(height: 16),
          Text(_bio, textAlign: TextAlign.center, style: tt.bodyMedium),
          const SizedBox(height: 24),
          _tile(context,
              icon: Icons.mail_outline_rounded, title: 'Email', value: _email),
          _tile(context, icon: Icons.code_rounded, title: 'GitHub', value: _github),
          _tile(context,
              icon: Icons.work_outline_rounded, title: 'LinkedIn', value: _linkedin),
          const SizedBox(height: 12),
          Text('Tap a row to copy it.',
              textAlign: TextAlign.center, style: tt.bodySmall),
        ],
      ),
    );
  }
}

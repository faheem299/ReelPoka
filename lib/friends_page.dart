import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'main.dart' show formatDistance;
import 'photo.dart';

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _search = TextEditingController();
  List<dynamic> _friends = [];
  List<dynamic> _requests = [];
  List<dynamic> _board = [];
  static const _medals = ['🥇', '🥈', '🥉'];
  List<dynamic>? _results; // null = not searching
  bool _loaded = false;
  String? _error;
  Timer? _poll;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        Api.instance.friendsToday(),
        Api.instance.incomingRequests(),
        Api.instance.leaderboard(),
      ]);
      if (!mounted) return;
      setState(() {
        _friends = r[0];
        _requests = r[1];
        _board = r[2];
        _loaded = true;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    final query = q.trim();
    if (query.length < 2) {
      setState(() => _results = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await Api.instance.searchUsers(query);
        if (mounted && _search.text.trim() == query) {
          setState(() => _results = r);
        }
      } on ApiException catch (e) {
        _toast(e.message);
      }
    });
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  final _adding = <String>{}; // usernames with a request on its way

  Future<void> _add(String username) async {
    if (!_adding.add(username)) return; // ignore double taps
    setState(() {});
    try {
      final s = await Api.instance.sendRequest(username);
      HapticFeedback.lightImpact();
      _toast(s == 'accepted'
          ? 'You are now friends with $username'
          : 'Request sent to $username');
      // Update the row in place, so you can add a few people in a row.
      final status = s == 'accepted' ? 'friend' : 'sent';
      if (mounted && _results != null) {
        setState(() => _results = [
              for (final u in _results!)
                u['username'] == username ? {...u as Map, 'status': status} : u,
            ]);
      }
      await _load();
    } on ApiException catch (e) {
      _toast(e.message);
    } finally {
      _adding.remove(username);
      if (mounted) setState(() {});
    }
  }

  Future<void> _decline(int requestId, int userId, String username) async {
    setState(() =>
        _requests = _requests.where((r) => r['id'] != requestId).toList());
    try {
      await Api.instance.removeFriend(userId);
      _toast('Declined $username');
    } on ApiException catch (e) {
      _toast(e.message);
    }
    await _load();
  }

  Future<void> _accept(int id) async {
    try {
      await Api.instance.acceptRequest(id);
      HapticFeedback.lightImpact();
      await _load();
    } on ApiException catch (e) {
      _toast(e.message);
    }
  }

  Future<bool> _confirmRemove(String username) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $username?'),
        content: const Text('You will no longer see each other\'s numbers.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove')),
        ],
      ),
    );
    return ok == true;
  }

  // Called after the swipe is confirmed. The row is already gone from the
  // screen, so drop it locally first and reload only if the server says no.
  Future<void> _remove(int userId, String username) async {
    setState(() => _friends = _friends.where((f) => f['id'] != userId).toList());
    try {
      await Api.instance.removeFriend(userId);
      _toast('Removed $username');
    } on ApiException catch (e) {
      _toast(e.message);
    }
    await _load();
  }

  String _ago(String? iso) {
    if (iso == null) return 'no data yet';
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return 'updated just now';
    if (d.inMinutes < 60) return 'updated ${d.inMinutes} min ago';
    if (d.inHours < 24) return 'updated ${d.inHours} h ago';
    return 'updated ${d.inDays} d ago';
  }

  // Medal for a friend who is in today's top 3, otherwise empty.
  String _medal(int userId) {
    for (final r in _board) {
      if (r['id'] == userId &&
          (r['reels'] as int) > 0 &&
          (r['rank'] as int) <= 3) {
        return '${_medals[(r['rank'] as int) - 1]} ';
      }
    }
    return '';
  }

  Widget _topThree() {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    // The board is sorted, so the first three with reels are the top three.
    final top = _board.where((r) => (r['reels'] as int) > 0).take(3).toList();
    if (top.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Top 3 today'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final r in top)
                ListTile(
                  tileColor: (r['is_me'] as bool) ? cs.primaryContainer : null,
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_medals[(r['rank'] as int) - 1],
                          style: const TextStyle(fontSize: 24)),
                      const SizedBox(width: 8),
                      ProfilePhoto(
                        userId: r['id'] as int,
                        version: r['photo'] as int?,
                        name: r['username'] as String,
                      ),
                    ],
                  ),
                  title: Text(
                      '${r['username']}${(r['is_me'] as bool) ? ' (you)' : ''}'),
                  subtitle: Text(
                    (r['title'] as String?) ?? '',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: cs.primary),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${r['reels']} reels',
                          style: tt.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text(
                          '${formatDistance((r['distance_cm'] as num).toDouble())} scrolled',
                          style: tt.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _friendTile(dynamic f, String today) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    // A row from another day means nothing yet today.
    final isToday = f['day'] == today;
    final reels = isToday ? f['reels'] as int : 0;
    final dist = isToday ? (f['distance_cm'] as num).toDouble() : 0.0;
    final id = f['id'] as int;
    final name = f['username'] as String;

    return Dismissible(
      key: ValueKey('friend-$id'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmRemove(name),
      onDismissed: (_) => _remove(id, name),
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.only(right: 24),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.person_remove_rounded, color: cs.onErrorContainer),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          leading: ProfilePhoto(
              userId: id, version: f['photo'] as int?, name: name),
          title: Text('${_medal(id)}$name'),
          subtitle: Text(_ago(f['updated_at'] as String?)),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$reels reels',
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              Text('${formatDistance(dist)} scrolled', style: tt.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchResults() {
    return Column(
      key: const ValueKey('results'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Results'),
        if (_results!.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Nobody has that username. Check the spelling.'),
          ),
        for (final (i, u) in _results!.indexed)
          FadeSlideIn(
            key: ValueKey('result-${u['id']}'),
            index: i,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: ProfilePhoto(
                userId: u['id'] as int,
                version: u['photo'] as int?,
                name: u['username'] as String,
              ),
              title: Text(u['username'] as String),
              trailing: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (c, a) =>
                    FadeTransition(opacity: a, child: ScaleTransition(scale: a, child: c)),
                child: _resultAction(u as Map),
              ),
            ),
          ),
      ],
    );
  }

  Widget _resultAction(Map u) {
    final name = u['username'] as String;
    final status = u['status'] as String?;
    if (_adding.contains(name)) {
      return const SizedBox.square(
        key: ValueKey('adding'),
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    switch (status) {
      case 'friend':
        return const Chip(
          key: ValueKey('friend'),
          avatar: Icon(Icons.check_rounded, size: 18),
          label: Text('Friends'),
        );
      case 'sent':
        return const Chip(
          key: ValueKey('sent'),
          avatar: Icon(Icons.schedule_rounded, size: 18),
          label: Text('Requested'),
        );
      case 'received':
        // Adding someone who already asked you accepts their request.
        return FilledButton(
          key: const ValueKey('received'),
          onPressed: () => _add(name),
          child: const Text('Accept'),
        );
      default:
        return FilledButton.tonalIcon(
          key: const ValueKey('add'),
          onPressed: () => _add(name),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
          label: const Text('Add'),
        );
    }
  }

  Widget _mainList(String today) {
    final tt = Theme.of(context).textTheme;
    return Column(
      key: const ValueKey('main'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---- incoming requests ----
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_requests.isNotEmpty) _label('Requests'),
              for (final r in _requests)
                Card(
                  key: ValueKey('request-${r['id']}'),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: ProfilePhoto(
                      userId: r['from_id'] as int,
                      version: r['from_photo'] as int?,
                      name: r['from_username'] as String,
                    ),
                    title: Text(r['from_username'] as String),
                    subtitle: const Text('wants to be your friend'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Decline',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => _decline(r['id'] as int,
                              r['from_id'] as int, r['from_username'] as String),
                        ),
                        FilledButton(
                          onPressed: () => _accept(r['id'] as int),
                          child: const Text('Accept'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        // ---- friends ----
        if (_friends.isNotEmpty) _topThree(),
        _label('Friends'),
        if (!_loaded && _error == null)
          for (var i = 0; i < 3; i++) const _SkeletonRow(),
        if (_loaded && _friends.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              children: [
                Icon(Icons.people_outline_rounded,
                    size: 48, color: Theme.of(context).colorScheme.outline),
                const SizedBox(height: 12),
                const Text('Search a username above to add a friend.',
                    textAlign: TextAlign.center),
              ],
            ),
          ),
        for (final (i, f) in _friends.indexed)
          FadeSlideIn(
            key: ValueKey('friend-row-${f['id']}'),
            index: i,
            child: _friendTile(f, today),
          ),
        if (_friends.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Swipe a friend left to remove them.',
                textAlign: TextAlign.center, style: tt.bodySmall),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final today = dateKey(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Friends')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextField(
              controller: _search,
              onChanged: _onQuery,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Find a username',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _results = null);
                        },
                      ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: _error == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!, style: TextStyle(color: cs.error)),
                    ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.04),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: _results != null ? _searchResults() : _mainList(today),
            ),
          ],
        ),
      ),
    );
  }
}


/// Fades and slides a row in once, a little after the row above it, so a
/// list arrives as a quick cascade instead of all at once.
class FadeSlideIn extends StatefulWidget {
  final int index;
  final Widget child;
  const FadeSlideIn({super.key, required this.index, required this.child});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _a =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    // Only the first several rows wait; rows further down are off screen.
    final wait = Duration(milliseconds: 45 * widget.index.clamp(0, 8));
    _delay = Timer(wait, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.15), end: Offset.zero)
              .animate(_a),
          child: widget.child,
        ),
      );
}

/// A grey stand-in row that gently pulses while friends load.
class _SkeletonRow extends StatefulWidget {
  const _SkeletonRow();

  @override
  State<_SkeletonRow> createState() => _SkeletonRowState();
}

class _SkeletonRowState extends State<_SkeletonRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface;
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: base.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(h / 2),
          ),
        );
    return FadeTransition(
      opacity: Tween(begin: 0.5, end: 1.0).animate(_c),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: base.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [bar(110, 12), const SizedBox(height: 8), bar(70, 10)],
                ),
              ),
              bar(56, 14),
            ],
          ),
        ),
      ),
    );
  }
}

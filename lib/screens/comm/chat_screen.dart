import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../services/call_service.dart';
import '../../services/chat_files.dart';
import '../../services/comm_api.dart';
import '../../services/comm_notifier.dart';
import '../../services/offline_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';
import '../../widgets/edox.dart';
import '../../services/motion.dart';
import '../common/attachment_view.dart';
import '../common/session.dart';
import 'chat_search_screen.dart';
import 'group_screens.dart';
import 'people_picker.dart';

/// One conversation: message history, live updates (polling, like the web)
/// and a send box.
class ChatScreen extends StatefulWidget {
  final int conversationId;
  final String title;
  final String? subtitle;
  const ChatScreen({super.key, required this.conversationId, required this.title, this.subtitle});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messages = <Map<String, dynamic>>[];
  final _input = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);
  Timer? _poll;
  bool _loading = true;
  bool _hasMore = false;
  bool _loadingOlder = false;
  bool _sending = false;
  String? _error;
  Map<String, dynamic>? _info; // type, members, myRole
  final _chosen = <ChatFile>[]; // files that go with the next message
  Map<String, dynamic>? _replyTo; // the message being answered
  final _typing = ValueNotifier<String>(''); // who else is writing
  DateTime _toldTyping = DateTime(2000);

  int? get _lastId => _messages.isEmpty ? null : _messages.last['id'] as int?;

  // The list grows from one message, up and down. What is added on either side
  // never moves what is being read.
  static const _older = ValueKey('older');
  int _from = 0; // id of that message
  int _opening = 0; // counts jumps: each one starts with a fresh list, without row heights from before
  bool _hasNewer = false; // the list was opened at an old message, newer ones are not here yet
  bool _loadingNewer = false;
  int? _newestId; // the newest message known, also when it is not in the list
  int? _found; // the search result being shown
  final _away = ValueNotifier<bool>(false); // far enough from the end for the button
  final _unseen = ValueNotifier<int>(0); // arrived while reading further up

  @override
  void initState() {
    super.initState();
    _load();
    _loadInfo();
    CommNotifier.instance.dismiss(chat: widget.conversationId);
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      final s = WidgetsBinding.instance.lifecycleState;
      if (s != null && s != AppLifecycleState.resumed) return; // not while minimised
      _fetchNew();
      _checkTyping();
    });
    _scroll.addListener(_onScroll);
    _input.addListener(_onInput);
    Outbox.instance.addListener(_onOutbox);
    ChatUploads.instance.addListener(_onOutbox);
    ChatUploads.instance.onSent = _onSent;
    ChatFiles.recovered(widget.conversationId).then(_choose);
    Outbox.instance.delivered.addListener(_fetchNew);
    NetworkStatus.instance.backOnline.addListener(_onBackOnline);
  }

  String _was = '';

  /// Tells the others that something is being written, at most every 3 seconds.
  void _onInput() {
    final now = _input.text;
    if (now == _was) return; // only the cursor moved
    final wrote = now.isNotEmpty;
    _was = now;
    if (!wrote || DateTime.now().difference(_toldTyping).inSeconds < 3 || !NetworkStatus.instance.online) return;
    _toldTyping = DateTime.now();
    unawaited(CommApi.setTyping(widget.conversationId).catchError((_) {}));
  }

  Future<void> _checkTyping() async {
    try {
      final who = await CommApi.typing(widget.conversationId);
      if (mounted) _typing.value = who.isEmpty ? '' : '${who.join(', ')} ${who.length == 1 ? 'is' : 'are'} typing';
    } catch (_) {
      if (mounted) _typing.value = '';
    }
  }

  bool get _atEnd => !_hasNewer && (!_scroll.hasClients || _scroll.position.pixels - _scroll.position.minScrollExtent < 80);

  void _onScroll() {
    final p = _scroll.position;
    if (p.pixels >= p.maxScrollExtent - 1200) _loadOlder(); // before the reader is there
    if (_hasNewer && p.pixels <= p.minScrollExtent + 1200) _loadNewer();
    _away.value = _hasNewer || p.pixels - p.minScrollExtent > 500;
    if (_atEnd) _unseen.value = 0;
  }

  /// To the newest message. From far away it goes near at once and glides the
  /// rest, so a slow phone does not have to draw everything in between.
  Future<void> _toEnd() async {
    if (_hasNewer) return _load();
    if (!_scroll.hasClients) return;
    _unseen.value = 0;
    final p = _scroll.position;
    if (p.pixels - p.minScrollExtent > 1600) _scroll.jumpTo(p.minScrollExtent + 900);
    if (MediaQuery.disableAnimationsOf(context) || Motion.less.value) {
      _scroll.jumpTo(p.minScrollExtent);
    } else {
      await _scroll.animateTo(p.minScrollExtent, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
    // rows below may have turned out taller than expected
    if (mounted && _scroll.hasClients && _scroll.position.pixels > _scroll.position.minScrollExtent) _scroll.jumpTo(_scroll.position.minScrollExtent);
  }

  void _stay() => WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _toEnd(); });

  /// Shows an old message with the ones around it.
  Future<void> _open(int id) async {
    if (_messages.any((m) => m['id'] == id)) {
      setState(() { _from = _found = id; _opening++; });
    } else {
      try {
        final r = await CommApi.messages(widget.conversationId, aroundId: id);
        if (!mounted) return;
        setState(() {
          _messages..clear()..addAll(_list(r['messages']));
          _hasMore = r['hasMore'] == true;
          _hasNewer = r['hasNewer'] == true;
          _from = _found = id;
          _opening++;
        });
      } on ApiException catch (e) {
        if (mounted) _say(e.message);
        return;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      // the message in the middle of the screen, or as near as the chat allows
      final p = _scroll.position;
      _scroll.jumpTo((-p.viewportDimension * 0.35).clamp(p.minScrollExtent, p.maxScrollExtent));
      _onScroll();
    });
    Future<void>.delayed(const Duration(seconds: 3), () { if (mounted && _found == id) setState(() => _found = null); });
  }

  Future<void> _loadNewer() async {
    if (!_hasNewer || _loadingNewer || _messages.isEmpty) return;
    _loadingNewer = true;
    try {
      final r = await CommApi.messages(widget.conversationId, afterId: _lastId);
      final add = _list(r['messages']);
      if (mounted) setState(() { _messages.addAll(add); _hasNewer = r['hasNewer'] == true; });
    } catch (_) {}
    _loadingNewer = false;
  }

  Future<void> _search() async {
    final id = await Navigator.push<int>(context,
        MaterialPageRoute(builder: (_) => ChatSearchScreen(conversationId: widget.conversationId, title: widget.title)));
    if (id != null && mounted) await _open(id);
  }

  void _onOutbox() {
    if (mounted) setState(() {});
  }

  void _onBackOnline() {
    if (_error != null) _load();
    _loadInfo();
  }

  /// Messages typed offline, shown with a clock until they are sent.
  List<Map<String, dynamic>> get _pending => [
        for (final i in Outbox.instance.withTag('chat:${widget.conversationId}'))
          {
            'id': 'p${i.id}', 'isMine': true, 'type': 'text', 'content': i.body['content'], 'pending': true,
            'failed': i.failedReason, 'outboxItem': i,
          },
        for (final u in ChatUploads.instance.of(widget.conversationId))
          {'id': u, 'isMine': true, 'type': u.file.kind, 'content': u.caption, 'upload': u},
      ];

  @override
  void dispose() {
    Outbox.instance.removeListener(_onOutbox);
    ChatUploads.instance.removeListener(_onOutbox);
    if (ChatUploads.instance.onSent == _onSent) ChatUploads.instance.onSent = null;
    Outbox.instance.delivered.removeListener(_fetchNew);
    NetworkStatus.instance.backOnline.removeListener(_onBackOnline);
    _poll?.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    _away.dispose();
    _unseen.dispose();
    _typing.dispose();
    CommNotifier.instance.check(); // refresh unread badges
    super.dispose();
  }

  Future<void> _load() async {
    await ChatPictures.prepare();
    try {
      final r = await CommApi.messages(widget.conversationId);
      _messages
        ..clear()
        ..addAll(_list(r['messages']));
      _hasMore = r['hasMore'] == true;
      _hasNewer = false;
      _from = _newestId = _lastId ?? 0;
      _unseen.value = 0;
      _error = null;
      _opening++;
    } on ApiException catch (e) {
      if (e.code == 401 && mounted) return handleSessionExpired(context);
      _messages.isEmpty || !mounted ? _error = e.message : _say(e.message);
    } catch (e) {
      if (_messages.isEmpty) _error = '$e';
    }
    if (!mounted) return;
    setState(() => _loading = false);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && _scroll.hasClients) _onScroll(); });
  }

  Future<void> _loadInfo() async {
    try {
      final d = await CommApi.conversation(widget.conversationId);
      if (mounted) setState(() => _info = d);
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _members =>
      (_info?['members'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  void _call(bool video) => CallService.instance.startCall(context, _members, video: video);

  Future<void> _openInfo() async {
    final left = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => GroupInfoScreen(conversationId: widget.conversationId)));
    if (left == true && mounted) {
      Navigator.pop(context);
    } else {
      _loadInfo();
    }
  }

  Future<void> _loadOlder() async {
    if (!_hasMore || _loadingOlder || _messages.isEmpty) return;
    _loadingOlder = true; // its row is there already
    try {
      final r = await CommApi.messages(widget.conversationId, beforeId: _messages.first['id'] as int?);
      _messages.insertAll(0, _list(r['messages']));
      _hasMore = r['hasMore'] == true;
    } catch (_) {}
    if (mounted) setState(() => _loadingOlder = false);
  }

  Future<void> _fetchNew() async {
    if (_loading) return;
    try {
      // every fourth time also ask which attachments were deleted since the last time
      final now = DateTime.now();
      final known = _newestId ?? _lastId;
      final ask = known != null && ++_polls % 4 == 0 ? now.difference(_changesAt).inSeconds + 5 : null;
      final fresh = await CommApi.newMessages(widget.conversationId, known, changedWithin: ask);
      if (ask != null) _changesAt = now;
      if (!mounted) return;
      final ids = _messages.map((m) => m['id']).toSet();
      final add = fresh.where((m) => !ids.contains(m['id']) && (known == null || (m['id'] as int) > known)).toList();
      final changed = _replace(fresh), end = _atEnd;
      if (add.isNotEmpty) _newestId = add.last['id'] as int;
      if (_hasNewer) {
        // reading an old part of the chat: only counted, the list gets there by scrolling
        if (changed) setState(() {});
      } else if (add.isNotEmpty || changed) {
        setState(() => _messages.addAll(add));
      }
      if (add.isEmpty) return;
      if (end || add.any((m) => m['isMine'] == true)) {
        _stay();
      } else {
        _unseen.value += add.length;
      }
    } catch (_) {}
  }

  int _polls = 0;
  DateTime _changesAt = DateTime.now();

  /// Puts in messages whose attachment is gone. True when something changed.
  bool _replace(List<Map<String, dynamic>> now) {
    var changed = false;
    for (final m in now) {
      if (m['attachmentDeletedAt'] == null) continue;
      final i = _messages.indexWhere((x) => x['id'] == m['id']);
      if (i < 0 || _messages[i]['attachmentDeletedAt'] != null) continue;
      if (_messages[i]['fileUrl'] case final String url) ChatPictures.drop(url);
      _messages[i] = m;
      changed = true;
    }
    return changed;
  }

  Future<void> _deleteFile(Map<String, dynamic> msg) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this attachment?'),
        content: Text('${msg['fileName'] ?? 'The file'} is removed for everyone in this chat and from the server. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Delete', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (yes != true) return;
    try {
      final now = await CommApi.deleteAttachment(msg['id'] as int);
      if (mounted) setState(() => _replace([now]));
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _onSent(int convId) async {
    if (convId == widget.conversationId) await _fetchNew();
  }

  void _choose(List<ChatFile> files) {
    if (!mounted || files.isEmpty) return;
    final bad = [for (final f in files) if (f.problem != null) f.problem!];
    setState(() => _chosen.addAll(files.where((f) => f.problem == null)));
    if (bad.isNotEmpty) _say(bad.join('\n'));
  }

  /// Above the message box, so that writing and attaching stay possible.
  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating, margin: const EdgeInsets.fromLTRB(12, 0, 12, 76), content: Text(text)));

  Future<void> _attach() async {
    FocusScope.of(context).unfocus();
    final from = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          for (final (i, icon, label, sub) in const [
            (0, Icons.photo_camera_outlined, 'Take a photo', null),
            (1, Icons.photo_library_outlined, 'Photos and videos', 'Up to 10 at a time'),
            (2, Icons.description_outlined, 'Document', 'PDF, Word, Excel, sound or zip, up to 25 MB'),
          ])
            ListTile(
              leading: Icon(icon, color: AppColors.accent),
              title: Text(label),
              subtitle: sub == null ? null : Text(sub),
              onTap: () => Navigator.pop(c, i),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (from == null || !mounted) return;
    try {
      _choose(await switch (from) {
        0 => ChatFiles.takePhoto(widget.conversationId),
        1 => ChatFiles.fromGallery(),
        _ => ChatFiles.documents(),
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      _say(e.code.contains('camera_access') ? 'Allow the camera for this app in the phone\'s settings to take a photo.' : 'The file could not be read.');
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (_chosen.isNotEmpty) {
      ChatUploads.instance.send(widget.conversationId, [..._chosen], text, replyTo: _replyTo?['id'] as int?);
      _input.clear();
      setState(() { _chosen.clear(); _replyTo = null; });
      _stay();
      return;
    }
    if (text.isEmpty || _sending) return;
    // emptied at once: what is typed while this one is on its way must stay
    final reply = _replyTo;
    _input.clear();
    setState(() { _sending = true; _replyTo = null; });
    try {
      final queued = await CommApi.sendMessage(widget.conversationId, text, replyTo: reply?['id'] as int?);
      if (!queued) await _fetchNew();
      if (queued) _stay();
    } on ApiException catch (e) {
      if (!mounted) return;
      // back into the box, before anything typed meanwhile
      _input.text = [text, _input.text].where((t) => t.isNotEmpty).join('\n');
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
      _replyTo ??= reply;
      _say(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Press and hold on a message.
  Future<void> _menu(Map<String, dynamic> m) async {
    HapticFeedback.mediumImpact();
    final text = m['attachmentDeletedAt'] != null && m['content'] == 'Deleted an attachment' ? '' : '${m['content'] ?? ''}'.trim();
    final sendable = text.isNotEmpty || m['fileUrl'] != null;
    final pick = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          ListTile(leading: Icon(Icons.reply, color: AppColors.accent), title: const Text('Reply'), onTap: () => Navigator.pop(c, 'reply')),
          if (text.isNotEmpty) ListTile(leading: Icon(Icons.copy, color: AppColors.accent), title: const Text('Copy text'), onTap: () => Navigator.pop(c, 'copy')),
          if (sendable) ListTile(leading: Icon(Icons.shortcut, color: AppColors.accent), title: const Text('Forward'), onTap: () => Navigator.pop(c, 'forward')),
          if (m['isMine'] == true && m['fileUrl'] != null)
            ListTile(leading: Icon(Icons.delete_outline, color: AppColors.danger), title: const Text('Delete attachment'), onTap: () => Navigator.pop(c, 'delete')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted) return;
    switch (pick) {
      case 'reply':
        setState(() => _replyTo = m);
        _focus.requestFocus();
      case 'copy':
        await Clipboard.setData(ClipboardData(text: text));
        if (mounted) _say('Copied');
      case 'forward':
        await _forward(m['id'] as int);
      case 'delete':
        await _deleteFile(m);
    }
  }

  final _focus = FocusNode();

  Future<void> _forward(int id) async {
    final to = await pickPeople(context, title: 'Forward to', action: 'Send', exclude: {ApiService.instance.userId ?? 0});
    if (to == null || to.isEmpty || !mounted) return;
    try {
      await CommApi.forward(id, [for (final p in to) (p['userId'] as num).toInt()]);
      if (mounted) _say('Sent to ${to.length == 1 ? to.first['userName'] : '${to.length} people'}');
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  static List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

  @override
  Widget build(BuildContext context) {
    final msgs = [..._messages, if (!_hasNewer) ..._pending];
    final cut = _messages.indexWhere((m) => (m['id'] as int) > _from);
    final up = cut < 0 ? _messages.length : cut; // these and older grow upwards, the rest downwards
    Widget row(int i) {
      final m = msgs[i], before = i > 0 ? msgs[i - 1] : null;
      final day = '${m['sentAt'] ?? ''}'.split(' ').first, newDay = day.isNotEmpty && (before == null ? !_hasMore : !'${before['sentAt'] ?? day}'.startsWith(day));
      final bubble = _Bubble(
        key: ValueKey(m['id']), msg: m, found: _found != null && m['id'] == _found,
        showName: m['isMine'] != true && (before == null || newDay || before['senderId'] != m['senderId']),
        onDeleteFile: m['isMine'] == true && m['fileUrl'] != null ? () => _deleteFile(m) : null,
        onHold: m['id'] is int ? () => _menu(m) : null, // only what the server has
        onReplyTap: m['replyToId'] is int ? () => _open(m['replyToId'] as int) : null,
      );
      return newDay ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_Day(day), bubble]) : bubble;
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: PPAppBar(
        title: '${_info?['type'] == 'group' && _info?['name'] != null ? _info!['name'] : widget.title}',
        subtitle: widget.subtitle ?? (_info?['type'] == 'group' ? '${_info?['memberCount'] ?? ''} members' : null),
        actions: [
          if (_info?['type'] != 'group')
            IconButton(tooltip: 'Search in this chat', onPressed: _search, icon: const Icon(Icons.search, color: Colors.white)),
          if (_members.length > 1) ...[
            IconButton(
              tooltip: 'Video call',
              onPressed: () => _call(true),
              icon: const Icon(Icons.videocam_outlined, color: Colors.white),
            ),
            IconButton(
              tooltip: 'Voice call',
              onPressed: () => _call(false),
              icon: const Icon(Icons.call_outlined, color: Colors.white),
            ),
          ],
          if (_info?['type'] == 'group')
            // four buttons would leave no room for the group's name
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                PopupMenuItem(value: _search, child: const Text('Search in this chat')),
                PopupMenuItem(value: _openInfo, child: const Text('Group info')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const EdoxLoader()
                : _error != null
                    ? EmptyState(icon: Icons.cloud_off_outlined, title: 'Could not load messages', message: _error)
                    : msgs.isEmpty
                        ? const EmptyState(icon: Icons.chat_bubble_outline_outlined, title: 'No messages yet', message: 'Send the first one.')
                        : Stack(children: [
                            Positioned.fill(
                              child: CustomScrollView(
                                key: ValueKey(_opening),
                                controller: _scroll,
                                reverse: true,
                                center: _older,
                                slivers: [
                                  // newer than the message the list grows from
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                                    sliver: SliverList.builder(itemCount: msgs.length - up, itemBuilder: (_, i) => row(up + i)),
                                  ),
                                  SliverPadding(
                                    key: _older,
                                    padding: EdgeInsets.fromLTRB(10, 10, 10, msgs.length == up ? 10 : 0),
                                    sliver: SliverList.builder(
                                      itemCount: up + (_hasMore ? 1 : 0),
                                      itemBuilder: (_, i) => i < up
                                          ? row(up - 1 - i)
                                          : const Padding(
                                              padding: EdgeInsets.all(12),
                                              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(right: 14, bottom: 14, child: _ToEnd(away: _away, unseen: _unseen, onTap: _toEnd)),
                          ]),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(2, 8, 6, 8),
              color: AppColors.bgCard,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ValueListenableBuilder(
                  valueListenable: _typing,
                  builder: (_, who, __) => who.isEmpty
                      ? const SizedBox.shrink()
                      : Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 6), child: Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.meta))),
                ),
                if (_replyTo case final r?) _ReplyBar(r, onClose: () => setState(() => _replyTo = null)),
                if (_chosen.isNotEmpty)
                  _ChosenFiles(_chosen, onRemove: (f) { setState(() => _chosen.remove(f)); ChatUploads.forget(f); }),
                Row(children: [
                  IconButton(
                    tooltip: 'Attach a photo or file',
                    onPressed: _attach,
                    icon: Icon(Icons.attach_file, color: AppColors.textSecondary),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: _chosen.isEmpty ? 'Type a message' : 'Add a caption',
                        filled: true,
                        fillColor: AppColors.bg,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Send',
                    style: IconButton.styleFrom(backgroundColor: AppColors.accent),
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send, color: Colors.white),
                  ),
                ]),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// The day the messages under it were sent.
class _Day extends StatelessWidget {
  final String day;
  const _Day(this.day);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
        child: Text(CommApi.dayName(day), textAlign: TextAlign.center, style: AppText.meta.copyWith(fontWeight: FontWeight.w600)),
      );
}

/// Back to the newest message, with how many arrived meanwhile.
class _ToEnd extends StatelessWidget {
  final ValueNotifier<bool> away;
  final ValueNotifier<int> unseen;
  final VoidCallback onTap;
  const _ToEnd({required this.away, required this.unseen, required this.onTap});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: away,
        builder: (_, show, button) => IgnorePointer(
          ignoring: !show,
          child: AnimatedScale(scale: show ? 1 : 0, duration: const Duration(milliseconds: 140), curve: Curves.easeOut, child: button),
        ),
        child: ValueListenableBuilder(
          valueListenable: unseen,
          builder: (_, n, icon) => Badge(isLabelVisible: n > 0, backgroundColor: AppColors.accent, label: Text(n > 99 ? '99+' : '$n'), child: icon),
          child: Material(
            color: AppColors.bgCard,
            shape: CircleBorder(side: BorderSide(color: AppColors.divider)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Semantics(
                button: true,
                label: 'Go to the newest message',
                child: SizedBox(width: 44, height: 44, child: Icon(Icons.keyboard_double_arrow_down, color: AppColors.textSecondary)),
              ),
            ),
          ),
        ),
      );
}

class _Bubble extends StatelessWidget {
  final Map<String, dynamic> msg;
  final bool showName;
  final VoidCallback? onDeleteFile; // only for one's own files
  final VoidCallback? onHold, onReplyTap;
  final bool found; // the search result
  const _Bubble({super.key, required this.msg, required this.showName, this.onDeleteFile, this.onHold, this.onReplyTap, this.found = false});

  @override
  Widget build(BuildContext context) {
    final mine = msg['isMine'] == true;
    final type = '${msg['type'] ?? 'text'}';
    final gone = msg['attachmentDeletedAt'] as String?;
    final text = gone != null && msg['content'] == 'Deleted an attachment' ? '' : '${msg['content'] ?? ''}';
    final reply = msg['replyTo'];
    final fileUrl = msg['fileUrl'] as String?;
    final isImage = type == 'image' && fileUrl != null && fileUrl.startsWith('http');
    final upload = msg['upload'] as ChatUpload?;
    final name = '${msg['fileName'] ?? (isImage ? 'Photo' : 'Attachment')}';
    // one size for every picture: the chat does not jump when they arrive
    const w = 220.0, h = 165.0;
    final px = (w * MediaQuery.devicePixelRatioOf(context)).round();
    Widget none() => SizedBox(width: w, height: h, child: Center(child: Icon(Icons.image_not_supported_outlined, color: AppColors.textMuted)));

    final body = <Widget>[
      if (showName)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text('${msg['senderName'] ?? ''}',
              style: TextStyle(color: AppColors.accent, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      if (reply is Map)
        GestureDetector(
          onTap: onReplyTap,
          child: Container(
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.textMuted.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text('${reply['senderName'] ?? ''}: ${reply['content'] ?? reply['fileName'] ?? ''}',
              maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ),
        ),
      if (upload != null) ...[
        if (upload.file.isImage)
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(File(upload.file.path), width: w, height: h, fit: BoxFit.cover, cacheWidth: px, errorBuilder: (_, __, ___) => none()),
          )
        else
          _FileChip(name: upload.file.name, size: upload.file.size),
      ] else if (isImage)
        _Picture(key: ValueKey(fileUrl), url: fileUrl, name: name, size: msg['fileSize'], px: px)
      else if (fileUrl != null)
        InkWell(onTap: () => openAttachment(context, fileUrl, name), child: _FileChip(name: name, size: msg['fileSize'])),
      if (gone != null)
        Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.delete_outline, size: 15, color: AppColors.textMuted)),
          const SizedBox(width: 5),
          Flexible(
            child: Text('${mine ? 'You' : msg['senderName'] ?? 'Someone'} deleted an attachment, ${CommApi.dayTime(gone)}',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.3)),
          ),
        ]),
      if (text.isNotEmpty && !(fileUrl != null && text == msg['fileName']))
        Padding(
          padding: EdgeInsets.only(top: fileUrl != null || upload != null || gone != null ? 5 : 0),
          child: Text(text, style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, height: 1.3)),
        ),
      const SizedBox(height: 3),
      Align(
        alignment: Alignment.bottomRight,
        child: upload != null
            ? _UploadState(upload)
            : msg['pending'] == true && msg['failed'] != null
            ? _FailedActions.of(msg['outboxItem'] as OutboxItem)
            : msg['pending'] == true
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.schedule_outlined, size: 12, color: AppColors.textMuted),
                const SizedBox(width: 3),
                Text('Waiting for internet', style: TextStyle(color: AppColors.textMuted, fontSize: 10.5)),
              ])
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (onDeleteFile != null)
                  Semantics(
                    button: true,
                    label: 'Delete attachment',
                    child: InkWell(
                      onTap: onDeleteFile,
                      child: Padding(padding: const EdgeInsets.fromLTRB(14, 6, 12, 6), child: Icon(Icons.delete_outline, size: 18, color: AppColors.textMuted)),
                    ),
                  ),
                Text(CommApi.clock('${msg['sentAt'] ?? ''}'), style: TextStyle(color: AppColors.textMuted, fontSize: 10.5)),
              ]),
      ),
    ];

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onHold,
        child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        margin: EdgeInsets.only(top: showName ? 8 : 3, bottom: 1),
        padding: const EdgeInsets.fromLTRB(11, 7, 11, 6),
        decoration: BoxDecoration(
          color: found ? Color.alphaBlend(AppColors.warning.withValues(alpha: 0.3), AppColors.bgCard) : mine ? AppColors.accent.withValues(alpha: 0.14) : AppColors.bgCard,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(10),
            topRight: const Radius.circular(10),
            bottomLeft: Radius.circular(mine ? 10 : 3),
            bottomRight: Radius.circular(mine ? 3 : 10),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: body),
        ),
      ),
    );
  }
}

/// Above the message box: which message is being answered.
class _ReplyBar extends StatelessWidget {
  final Map<String, dynamic> msg;
  final VoidCallback onClose;
  const _ReplyBar(this.msg, {required this.onClose});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 0, 6),
        child: Row(children: [
          Icon(Icons.reply, size: 18, color: AppColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Replying to ${msg['isMine'] == true ? 'yourself' : msg['senderName'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppText.meta.copyWith(color: AppColors.accent, fontWeight: FontWeight.w600)),
              Text('${msg['content'] ?? msg['fileName'] ?? 'Attachment'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.meta),
            ]),
          ),
          IconButton(tooltip: 'Do not reply to it', onPressed: onClose, icon: Icon(Icons.close, size: 20, color: AppColors.textSecondary)),
        ]),
      );
}

/// Under a message the server refused: why, and Retry / Delete.
class _FailedActions extends StatelessWidget {
  final String reason;
  final VoidCallback onRetry, onDelete;
  const _FailedActions({required this.reason, required this.onRetry, required this.onDelete});
  _FailedActions.of(OutboxItem i)
      : this(reason: '${i.failedReason}', onRetry: () => Outbox.instance.retry(i), onDelete: () => Outbox.instance.discard(i));

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: AppColors.accent3, fontSize: 11, fontWeight: FontWeight.w600);
    return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.error_outline_outlined, size: 12, color: AppColors.accent3),
        const SizedBox(width: 3),
        Flexible(child: Text('Not sent: $reason', style: style, maxLines: 2, overflow: TextOverflow.ellipsis)),
      ]),
      const SizedBox(height: 2),
      Row(mainAxisSize: MainAxisSize.min, children: [
        InkWell(onTap: onRetry, child: Padding(padding: const EdgeInsets.all(3), child: Text('Retry', style: style))),
        const SizedBox(width: 10),
        InkWell(onTap: onDelete, child: Padding(padding: const EdgeInsets.all(3), child: Text('Delete', style: style))),
      ]),
    ]);
  }
}

/// A picture somebody sent. Only its place and size are shown until it is tapped;
/// then it is fetched once and kept on the phone. A second tap opens it full screen.
class _Picture extends StatefulWidget {
  final String url, name;
  final Object? size;
  final int px;
  const _Picture({super.key, required this.url, required this.name, required this.size, required this.px});
  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  bool _busy = false, _failed = false;

  Future<void> _tap() async {
    final f = ChatPictures.of(widget.url);
    if (f != null) return openAttachment(context, widget.url, widget.name, saved: f);
    if (_busy) return;
    setState(() { _busy = true; _failed = false; });
    try {
      await ChatPictures.fetch(widget.url);
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final f = ChatPictures.of(widget.url);
    final size = widget.size is num ? fileSize(widget.size as num) : null;
    return Semantics(
      button: true,
      label: f == null ? 'Show the picture' : 'Open the picture',
      child: GestureDetector(
        onTap: _tap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: ColoredBox(
            color: AppColors.textMuted.withValues(alpha: 0.12),
            child: SizedBox(
              width: 220,
              height: 165,
              child: f != null
                  ? Image.file(f, fit: BoxFit.cover, cacheWidth: widget.px, errorBuilder: (_, __, ___) => Icon(Icons.image_not_supported_outlined, color: AppColors.textMuted))
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (_busy)
                        SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent))
                      else
                        Icon(_failed ? Icons.refresh : Icons.image_outlined, size: 28, color: AppColors.textSecondary),
                      const SizedBox(height: 7),
                      Text(_failed ? 'Not loaded, tap to try again' : [_busy ? 'Loading' : 'Tap to show', if (size != null) size].join(', '),
                          style: AppText.meta.copyWith(color: AppColors.textSecondary)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Under a file on its way: how far it is, or why it stopped.
class _UploadState extends StatelessWidget {
  final ChatUpload upload;
  const _UploadState(this.upload);

  @override
  Widget build(BuildContext context) => upload.error != null
      ? _FailedActions(reason: upload.error!, onRetry: () => ChatUploads.instance.retry(upload), onDelete: () => ChatUploads.instance.discard(upload))
      : Padding(
          padding: const EdgeInsets.only(top: 3, bottom: 2),
          child: SizedBox(
            width: 220,
            child: ValueListenableBuilder(
              valueListenable: upload.progress,
              builder: (_, p, __) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                LinearProgressIndicator(minHeight: 2, value: p),
                const SizedBox(height: 3),
                Text(p == 0 ? 'Waiting' : p < 1 ? 'Sending, ${(p * 100).round()}%' : 'Almost done', style: TextStyle(color: AppColors.textMuted, fontSize: 10.5)),
              ]),
            ),
          ),
        );
}

/// The files that will go with the next message, each with a way to drop it.
class _ChosenFiles extends StatelessWidget {
  final List<ChatFile> files;
  final void Function(ChatFile) onRemove;
  const _ChosenFiles(this.files, {required this.onRemove});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 74,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          itemCount: files.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final f = files[i];
            return Container(
              color: AppColors.bg,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (f.isImage)
                  Image.file(File(f.path), width: 64, height: 64, fit: BoxFit.cover, cacheWidth: 192, errorBuilder: (_, __, ___) => const SizedBox(width: 64))
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body),
                        Text(fileSize(f.size), style: AppText.meta),
                      ]),
                    ),
                  ),
                IconButton(tooltip: 'Remove ${f.name}', onPressed: () => onRemove(f), icon: Icon(Icons.close, size: 20, color: AppColors.textSecondary)),
              ]),
            );
          },
        ),
      );
}

class _FileChip extends StatelessWidget {
  final String name;
  final Object? size;
  const _FileChip({required this.name, this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: AppColors.textMuted.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.insert_drive_file_outlined, color: AppColors.accent, size: 22),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            size is num ? '$name, ${fileSize(size as num)}' : name,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5),
          ),
        ),
      ]),
    );
  }
}

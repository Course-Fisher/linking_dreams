import 'dart:async';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'chat_state.dart';

/// Drives one course's chat room. On [load] it fetches the most recent page of
/// messages, marks them read, and starts a light poll (every [_pollInterval])
/// that merges in anything new — the app has no SSE infra, so polling keeps the
/// thread live cheaply. The screen [pausePolling]s whenever it isn't visible
/// (app backgrounded or covered by another route) so we don't hit the API when
/// nobody's looking — push notifications cover those gaps. Owns sending,
/// editing, deleting, replying and "load older" pagination.
class ChatCubit extends AppCubit<ChatState> {
  ChatCubit(this._service) : super(const ChatState());

  final ChatService _service;

  static const int _pageSize = 30;
  static const Duration _pollInterval = Duration(seconds: 30);

  int _courseId = 0;
  int _latestPage = 1;
  Timer? _pollTimer;
  bool _polling = false;

  Future<void> load(int courseId, {String currentUserId = ''}) async {
    _courseId = courseId;
    emit(ChatState(status: ChatStatus.loading, currentUserId: currentUserId));

    final result = await _service.fetchMessages(courseId, limit: _pageSize);
    if (isClosed) return;

    switch (result) {
      case Success(:final data):
        final sorted = _sortedById(data);
        safeEmit(
          state.copyWith(
            status: ChatStatus.success,
            messages: sorted,
            hasMoreOlder: data.length >= _pageSize,
          ),
        );
        _markReadLatest(sorted);
        _loadMemberCount();
        _startPolling();
      case ResultFailure(:final failure):
        safeEmit(state.copyWith(status: ChatStatus.failure, failure: failure));
    }
  }

  Future<void> retry() => load(_courseId, currentUserId: state.currentUserId);

  /// Fetches the next older page and prepends it.
  Future<void> loadOlder() async {
    if (state.isLoadingOlder || !state.hasMoreOlder) return;
    safeEmit(state.copyWith(isLoadingOlder: true));

    final result = await _service.fetchMessages(
      _courseId,
      page: _latestPage + 1,
      limit: _pageSize,
    );
    if (isClosed) return;

    switch (result) {
      case Success(:final data):
        _latestPage += 1;
        safeEmit(
          state.copyWith(
            messages: _sortedById([...data, ...state.messages]),
            hasMoreOlder: data.length >= _pageSize,
            isLoadingOlder: false,
          ),
        );
      case ResultFailure():
        safeEmit(state.copyWith(isLoadingOlder: false));
    }
  }

  /// Sends the composer's text — a new message, an edit, or a quote-reply
  /// depending on the current composer mode. Returns false so the caller can
  /// surface a snackbar on failure.
  Future<bool> send(String text) async {
    final body = text.trim();
    if (body.isEmpty || state.isSending) return false;

    final editing = state.editing;
    safeEmit(state.copyWith(isSending: true));

    final Result<ChatMessageModel> result = editing != null
        ? await _service.updateMessage(_courseId, editing.id, body: body)
        : await _service.sendMessage(
            _courseId,
            body: body,
            parentId: state.replyingTo?.id,
          );
    if (isClosed) return false;

    switch (result) {
      case Success(:final data):
        safeEmit(
          state.copyWith(
            messages: _mergeMessages([data]),
            isSending: false,
            clearReplyingTo: true,
            clearEditing: true,
          ),
        );
        _markReadLatest(state.messages);
        return true;
      case ResultFailure():
        safeEmit(state.copyWith(isSending: false));
        return false;
    }
  }

  Future<bool> deleteMessage(ChatMessageModel message) async {
    final result = await _service.deleteMessage(_courseId, message.id);
    if (isClosed) return false;
    if (result.isFailure) return false;
    // Reflect the deletion locally (tombstone) without waiting for a poll.
    final updated = state.messages
        .map((m) => m.id == message.id ? m.copyWith(isDeleted: true) : m)
        .toList();
    safeEmit(state.copyWith(messages: updated, clearEditing: true));
    return true;
  }

  void startReply(ChatMessageModel message) =>
      safeEmit(state.copyWith(replyingTo: message, clearEditing: true));

  void startEdit(ChatMessageModel message) =>
      safeEmit(state.copyWith(editing: message, clearReplyingTo: true));

  void cancelComposerAction() =>
      safeEmit(state.copyWith(clearReplyingTo: true, clearEditing: true));

  /// Stop the poll while the screen isn't visible (backgrounded or covered).
  void pausePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Resume once the screen is visible again: catch up immediately, then keep
  /// the 30s cadence. No-op until the first load has succeeded.
  void resumePolling() {
    if (isClosed || state.status != ChatStatus.success) return;
    if (_pollTimer != null) return; // already running
    _poll();
    _startPolling();
  }

  // ── internals ──────────────────────────────────────────────────────────

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  Future<void> _poll() async {
    if (_polling || isClosed) return;
    _polling = true;
    try {
      final result = await _service.fetchMessages(_courseId, limit: _pageSize);
      if (isClosed) return;
      if (result case Success(:final data)) {
        final before = state.messages.length;
        final merged = _mergeMessages(data);
        safeEmit(state.copyWith(messages: merged));
        if (merged.length != before) _markReadLatest(merged);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _loadMemberCount() async {
    final result = await _service.fetchMembers(_courseId);
    if (isClosed) return;
    if (result case Success(:final data)) {
      safeEmit(state.copyWith(memberCount: data.length));
    }
  }

  void _markReadLatest(List<ChatMessageModel> messages) {
    if (messages.isEmpty) return;
    final lastId = messages.last.id;
    if (lastId > 0) _service.markRead(_courseId, lastId);
  }

  /// Merge [incoming] into the current list, replacing by id (so edits/deletes
  /// win) and keeping the result sorted by id.
  List<ChatMessageModel> _mergeMessages(List<ChatMessageModel> incoming) {
    final byId = {for (final m in state.messages) m.id: m};
    for (final m in incoming) {
      byId[m.id] = m;
    }
    return _sortedById(byId.values);
  }

  static List<ChatMessageModel> _sortedById(Iterable<ChatMessageModel> items) {
    final list = items.toList()..sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  @override
  Future<void> close() {
    _pollTimer?.cancel();
    return super.close();
  }
}

import 'dart:async';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'forum_list_state.dart';

/// Drives the course-forum thread list: initial load, type/sort/search filters
/// (search debounced), pull-to-refresh, infinite-scroll pagination, and
/// optimistic thread upvotes. Newly created threads are prepended; edits from
/// the detail screen are merged back via [mergeThread].
class ForumListCubit extends AppCubit<ForumListState> {
  ForumListCubit(this._service) : super(const ForumListState());

  final ForumService _service;

  static const int _pageSize = 15;

  int _courseId = 0;
  int _page = 1;
  Timer? _searchDebounce;

  Future<void> load(int courseId, {String currentUserId = ''}) async {
    _courseId = courseId;
    emit(
      ForumListState(
        status: ForumListStatus.loading,
        currentUserId: currentUserId,
      ),
    );
    await _fetchFirstPage();
  }

  Future<void> retry() => _fetchFirstPage();

  Future<void> refresh() => _fetchFirstPage(isRefresh: true);

  void setType(ForumThreadType? type) {
    if (type == state.type) return;
    emit(
      type == null
          ? state.copyWith(clearType: true)
          : state.copyWith(type: type),
    );
    _fetchFirstPage(isFilter: true);
  }

  void setSort(ForumSort sort) {
    if (sort == state.sort) return;
    emit(state.copyWith(sort: sort));
    _fetchFirstPage(isFilter: true);
  }

  /// Debounced free-text search — re-fetches page 1 ~350ms after typing stops.
  void applySearch(String value) {
    emit(state.copyWith(search: value));
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _fetchFirstPage(isFilter: true),
    );
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore ||
        !state.hasMore ||
        state.status != ForumListStatus.success) {
      return;
    }
    safeEmit(state.copyWith(isLoadingMore: true));
    final result = await _fetch(_page + 1);
    if (isClosed) return;
    switch (result) {
      case Success(:final data):
        _page += 1;
        safeEmit(
          state.copyWith(
            threads: [...state.threads, ...data],
            hasMore: data.length >= _pageSize,
            isLoadingMore: false,
          ),
        );
      case ResultFailure():
        safeEmit(state.copyWith(isLoadingMore: false));
    }
  }

  /// Optimistic upvote toggle; rolls back on failure.
  Future<void> toggleVote(ForumThreadModel thread) async {
    final up = !thread.hasVoted;
    _replaceThread(_applyVote(thread, up));
    final result = await _service.voteThread(thread.id, up: up);
    if (isClosed) return;
    if (result.isFailure) _replaceThread(thread); // revert
  }

  /// Create a thread and prepend it on success; returns it (or null on error)
  /// so the compose screen can close and open it.
  Future<ForumThreadModel?> createThread({
    required ForumThreadType type,
    required String title,
    required String body,
  }) async {
    final result = await _service.createThread(
      _courseId,
      type: type,
      title: title,
      body: body,
    );
    if (isClosed) return null;
    return result.when(
      success: (thread) {
        safeEmit(state.copyWith(threads: [thread, ...state.threads]));
        return thread;
      },
      failure: (_) => null,
    );
  }

  /// Merge an updated thread (from the detail screen) back into the list, or
  /// drop it if [removed].
  void mergeThread(ForumThreadModel thread, {bool removed = false}) {
    if (removed) {
      safeEmit(
        state.copyWith(
          threads: state.threads.where((t) => t.id != thread.id).toList(),
        ),
      );
      return;
    }
    if (state.threads.any((t) => t.id == thread.id)) _replaceThread(thread);
  }

  // ── internals ────────────────────────────────────────────────────────────

  Future<void> _fetchFirstPage({
    bool isRefresh = false,
    bool isFilter = false,
  }) async {
    if (isFilter) safeEmit(state.copyWith(isReloadingFilter: true));
    final result = await _fetch(1);
    if (isClosed) return;
    switch (result) {
      case Success(:final data):
        _page = 1;
        safeEmit(
          state.copyWith(
            status: ForumListStatus.success,
            threads: data,
            hasMore: data.length >= _pageSize,
            isReloadingFilter: false,
          ),
        );
      case ResultFailure(:final failure):
        // On refresh/filter, keep the existing list; only hard-fail a cold load.
        if (state.status == ForumListStatus.success) {
          safeEmit(state.copyWith(isReloadingFilter: false));
        } else {
          safeEmit(
            state.copyWith(status: ForumListStatus.failure, failure: failure),
          );
        }
    }
  }

  Future<Result<List<ForumThreadModel>>> _fetch(int page) {
    return _service.fetchThreads(
      _courseId,
      page: page,
      limit: _pageSize,
      type: state.type,
      sort: state.sort,
      search: state.search,
    );
  }

  ForumThreadModel _applyVote(ForumThreadModel t, bool up) => t.copyWith(
    hasVoted: up,
    voteCount: (t.voteCount + (up ? 1 : -1)).clamp(0, 1 << 31),
  );

  void _replaceThread(ForumThreadModel thread) {
    safeEmit(
      state.copyWith(
        threads: [
          for (final t in state.threads)
            if (t.id == thread.id) thread else t,
        ],
      ),
    );
  }

  @override
  Future<void> close() {
    _searchDebounce?.cancel();
    return super.close();
  }
}

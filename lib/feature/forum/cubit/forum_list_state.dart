part of 'forum_list_cubit.dart';

enum ForumListStatus { loading, success, failure }

/// State for the thread list of one course forum. [type] `null` means "all
/// types". Threads are the current filtered/sorted page set.
class ForumListState {
  const ForumListState({
    this.status = ForumListStatus.loading,
    this.threads = const [],
    this.failure,
    this.currentUserId = '',
    this.type,
    this.sort = ForumSort.latest,
    this.search = '',
    this.isLoadingMore = false,
    this.hasMore = false,
    this.isReloadingFilter = false,
  });

  final ForumListStatus status;
  final List<ForumThreadModel> threads;
  final Failure? failure;
  final String currentUserId;

  /// Active type filter; `null` = all.
  final ForumThreadType? type;
  final ForumSort sort;
  final String search;

  final bool isLoadingMore;
  final bool hasMore;

  /// A filter/sort/search change is re-fetching page 1 (keeps the old list
  /// visible under a subtle overlay instead of flashing a skeleton).
  final bool isReloadingFilter;

  bool isMine(ForumThreadModel t) =>
      t.isMineFlag ?? (t.author.id.isNotEmpty && t.author.id == currentUserId);

  ForumListState copyWith({
    ForumListStatus? status,
    List<ForumThreadModel>? threads,
    Failure? failure,
    String? currentUserId,
    ForumThreadType? type,
    bool clearType = false,
    ForumSort? sort,
    String? search,
    bool? isLoadingMore,
    bool? hasMore,
    bool? isReloadingFilter,
  }) {
    return ForumListState(
      status: status ?? this.status,
      threads: threads ?? this.threads,
      failure: failure ?? this.failure,
      currentUserId: currentUserId ?? this.currentUserId,
      type: clearType ? null : (type ?? this.type),
      sort: sort ?? this.sort,
      search: search ?? this.search,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      isReloadingFilter: isReloadingFilter ?? this.isReloadingFilter,
    );
  }
}

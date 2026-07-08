part of 'wishlist_cubit.dart';

enum WishlistStatus { initial, loading, success, failure }

class WishlistState {
  const WishlistState({
    this.status = WishlistStatus.initial,
    this.items = const [],
    this.failure,
    this.feedback,
    this.feedbackId = 0,
  });

  final WishlistStatus status;
  final List<WishlistItemModel> items;
  final Failure? failure;

  /// Transient user-facing message (e.g. a failed toggle), surfaced once via a
  /// [feedbackId]-gated listener so it isn't shown twice on rebuild.
  final String? feedback;
  final int feedbackId;

  WishlistState copyWith({
    WishlistStatus? status,
    List<WishlistItemModel>? items,
    Failure? failure,
  }) {
    return WishlistState(
      status: status ?? this.status,
      items: items ?? this.items,
      failure: failure ?? this.failure,
      feedback: feedback,
      feedbackId: feedbackId,
    );
  }

  /// Returns a copy carrying a new one-shot [message].
  WishlistState withFeedback(String message) {
    return WishlistState(
      status: status,
      items: items,
      failure: failure,
      feedback: message,
      feedbackId: feedbackId + 1,
    );
  }
}

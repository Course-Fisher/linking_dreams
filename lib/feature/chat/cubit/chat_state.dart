part of 'chat_cubit.dart';

enum ChatStatus { loading, success, failure }

/// State for a single course's chat room. [messages] are always kept sorted by
/// ascending id (oldest → newest) so the ListView renders newest at the bottom
/// regardless of the server's page ordering.
class ChatState {
  const ChatState({
    this.status = ChatStatus.loading,
    this.messages = const [],
    this.failure,
    this.currentUserId = '',
    this.isSending = false,
    this.hasMoreOlder = false,
    this.isLoadingOlder = false,
    this.replyingTo,
    this.editing,
    this.memberCount,
  });

  final ChatStatus status;
  final List<ChatMessageModel> messages;
  final Failure? failure;

  /// Signed-in user id — used to render "my" messages on the right.
  final String currentUserId;

  final bool isSending;
  final bool hasMoreOlder;
  final bool isLoadingOlder;

  /// The message being quote-replied to, if the composer is in reply mode.
  final ChatMessageModel? replyingTo;

  /// The message being edited, if the composer is in edit mode.
  final ChatMessageModel? editing;

  final int? memberCount;

  bool isMine(ChatMessageModel m) =>
      m.isMineFlag ?? (m.senderId.isNotEmpty && m.senderId == currentUserId);

  ChatState copyWith({
    ChatStatus? status,
    List<ChatMessageModel>? messages,
    Failure? failure,
    String? currentUserId,
    bool? isSending,
    bool? hasMoreOlder,
    bool? isLoadingOlder,
    int? memberCount,
    // Nullable fields need explicit clear flags in a value-type copyWith.
    ChatMessageModel? replyingTo,
    bool clearReplyingTo = false,
    ChatMessageModel? editing,
    bool clearEditing = false,
  }) {
    return ChatState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      failure: failure ?? this.failure,
      currentUserId: currentUserId ?? this.currentUserId,
      isSending: isSending ?? this.isSending,
      hasMoreOlder: hasMoreOlder ?? this.hasMoreOlder,
      isLoadingOlder: isLoadingOlder ?? this.isLoadingOlder,
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      editing: clearEditing ? null : (editing ?? this.editing),
      memberCount: memberCount ?? this.memberCount,
    );
  }
}

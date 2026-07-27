import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../auth/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// The per-course discussion room, reached from the course player ("Go to
/// course"). Streams the thread (via poll), lets the student post, reply, edit
/// and delete their own messages, and keeps the read marker advanced.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

  @override
  Widget build(BuildContext context) {
    final userId = locator<AuthCubit>().state.user?.id ?? '';
    return BlocProvider<ChatCubit>(
      create: (_) =>
          locator<ChatCubit>()..load(courseId, currentUserId: userId),
      child: _ChatView(courseTitle: courseTitle),
    );
  }
}

class _ChatView extends StatefulWidget {
  const _ChatView({this.courseTitle});

  final String? courseTitle;

  @override
  State<_ChatView> createState() => _ChatViewState();
}

/// Pauses the cubit's poll whenever the chat isn't visible — the app is
/// backgrounded ([didChangeAppLifecycleState]) or another route is pushed over
/// it ([didPushNext]) — and resumes (with an immediate catch-up) when it's back
/// on screen. Keeps the 30s poll from running for nobody.
class _ChatViewState extends State<_ChatView>
    with WidgetsBindingObserver, RouteAware {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of<void>(context);
    if (route != null) AppRouter.routeObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppRouter.routeObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final cubit = context.read<ChatCubit>();
    if (state == AppLifecycleState.resumed) {
      cubit.resumePolling();
    } else {
      cubit.pausePolling();
    }
  }

  @override
  void didPushNext() => context.read<ChatCubit>().pausePolling();

  @override
  void didPopNext() => context.read<ChatCubit>().resumePolling();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: _buildAppBar(context),
      body: BlocBuilder<ChatCubit, ChatState>(
        builder: (context, state) {
          return switch (state.status) {
            ChatStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            ChatStatus.failure => AppErrorView(
              failure: state.failure!,
              onRetry: context.read<ChatCubit>().retry,
            ),
            ChatStatus.success => Column(
              children: [
                Expanded(child: _MessageList(state: state)),
                const ChatComposer(),
              ],
            ),
          };
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: context.colors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => context.pop(),
      ),
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Course chat',
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          BlocBuilder<ChatCubit, ChatState>(
            buildWhen: (p, c) =>
                p.memberCount != c.memberCount ||
                (widget.courseTitle == null &&
                    p.messages.length != c.messages.length),
            builder: (context, state) {
              final subtitle = widget.courseTitle?.trim().isNotEmpty == true
                  ? widget.courseTitle!
                  : state.memberCount != null
                  ? '${state.memberCount} members'
                  : 'Discussion';
              return Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MessageList extends StatefulWidget {
  const _MessageList({required this.state});

  final ChatState state;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  final _controller = ScrollController();
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    _lastCount = widget.state.messages.length;
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Near the top (list is reversed) → older messages.
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 200) {
      context.read<ChatCubit>().loadOlder();
    }
  }

  @override
  void didUpdateWidget(covariant _MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New message arrived while pinned to the bottom → stick to the bottom.
    final count = widget.state.messages.length;
    if (count > _lastCount && _controller.hasClients) {
      final atBottom = _controller.position.pixels <= 60;
      if (atBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_controller.hasClients) {
            _controller.animateTo(
              0,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
      }
    }
    _lastCount = count;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final messages = state.messages;
    if (messages.isEmpty) {
      return const PremiumEmptyView(
        icon: Icons.forum_outlined,
        title: 'No messages yet',
        message: 'Start the conversation — say hello to your classmates.',
      );
    }

    // Reversed list: index 0 = newest (rendered at the bottom).
    final reversed = messages.reversed.toList();
    final cubit = context.read<ChatCubit>();

    return ListView.builder(
      controller: _controller,
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingSm),
      itemCount: reversed.length + (state.hasMoreOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == reversed.length) {
          return const Padding(
            padding: EdgeInsets.all(AppConstants.spacingMd),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final message = reversed[index];
        final isMine = state.isMine(message);
        // `next` (visually above) is the previous message chronologically.
        final older = index + 1 < reversed.length ? reversed[index + 1] : null;
        final showHeader =
            older == null ||
            older.senderId != message.senderId ||
            _isNewDay(older.createdAt, message.createdAt);

        final bubble = ChatMessageBubble(
          message: message,
          isMine: isMine,
          showHeader: showHeader,
          onReply: () => cubit.startReply(message),
          onEdit: isMine ? () => cubit.startEdit(message) : null,
          onDelete: isMine
              ? () => _confirmDelete(context, cubit, message)
              : null,
        );

        if (showHeader && _isNewDay(older?.createdAt, message.createdAt)) {
          return Column(
            children: [
              _DateDivider(date: message.createdAt),
              bubble,
            ],
          );
        }
        return bubble;
      },
    );
  }

  bool _isNewDay(DateTime? a, DateTime? b) {
    if (b == null) return false;
    if (a == null) return true;
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year != lb.year || la.month != lb.month || la.day != lb.day;
  }

  Future<void> _confirmDelete(
    BuildContext context,
    ChatCubit cubit,
    ChatMessageModel message,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This message will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Delete',
              style: TextStyle(color: context.colors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await cubit.deleteMessage(message);
    if (!ok && context.mounted) {
      context.showSnackBar('Could not delete message', isError: true);
    }
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    if (date == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingSm),
      child: Text(
        DateFormat.yMMMMd().format(date!.toLocal()),
        style: context.textTheme.labelSmall?.copyWith(
          color: context.colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

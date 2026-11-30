import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/index.dart';
import '../../auth/cubit/auth_cubit.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'notification_state.dart';

/// App-wide notification state — the bell badge, the list, the filters, and the
/// two live delivery channels behind them.
///
/// Registered as a singleton because the badge (Home header) and the
/// notifications screen must agree: marking something read on the screen has to
/// drop the badge instantly, and an SSE arrival has to bump both.
///
/// ## The two channels
/// Push (FCM) and SSE are only *nudges* — the server persists every
/// notification either way, so `GET /notifications` is always the source of
/// truth. That's why every live signal here ends in a reconcile rather than in
/// state assembled from the payload:
///  * **SSE** (`GET /notifications/stream`) runs while a session is open and
///    inserts arrivals straight into the list. It's in-process per server
///    instance, so on every reconnect the list is re-fetched to catch whatever
///    was missed while it was down.
///  * **Push** wakes the app from the background. Its `data` block carries the
///    server-computed `deepLink`, so a tap refreshes *and* routes to whatever
///    the notification is about — see [onPushOpened].
///
/// The session (stream + device token + first load) starts on
/// [ensureLoaded] and is torn down by [reset]; it also tears itself down if the
/// session dies elsewhere (a 401 anywhere in the app), because a stale device
/// token would keep pushing the previous account's notifications to this phone.
class NotificationCubit extends AppCubit<NotificationState> {
  NotificationCubit(this._service, this._stream, this._push, this._auth)
    : super(const NotificationState()) {
    _authSubscription = _auth.stream.listen(_onAuthChanged);
    // A session can expire while the app is backgrounded and the SSE socket can
    // die with the radio, so reconcile every time we come back to the front.
    _lifecycle = AppLifecycleListener(onResume: _onAppResumed);
  }

  /// Page size for `GET /notifications`.
  static const int _pageSize = 20;

  final NotificationService _service;
  final NotificationStreamService _stream;
  final PushService _push;
  final AuthCubit _auth;

  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<NotificationModel>? _streamSubscription;
  StreamSubscription<void>? _resubscribeSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<PushMessage>? _foregroundSubscription;
  StreamSubscription<PushMessage>? _openedSubscription;
  late final AppLifecycleListener _lifecycle;

  /// Emits when the user taps a push notification, carrying the payload so the
  /// listener can follow its `deepLink`. The list has already been re-fetched
  /// by the time this fires, so landing on the notifications screen (the
  /// fallback for a push with no destination) shows the up-to-date feed.
  final StreamController<PushMessage> _pushOpened =
      StreamController<PushMessage>.broadcast();
  Stream<PushMessage> get onPushOpened => _pushOpened.stream;

  /// Emits the course id whenever a `chat_message` notification arrives live
  /// (SSE, or a foreground push), so the chat badge inside that course can
  /// re-count without waiting for its next poll.
  final StreamController<int> _chatMessages = StreamController<int>.broadcast();
  Stream<int> get onChatMessage => _chatMessages.stream;

  /// Emits the course id whenever a live notification says that course's
  /// class list changed (`class_rescheduled`, `class_cancelled`), so an open
  /// course player can refetch its classes.
  final StreamController<int> _scheduleChanges =
      StreamController<int>.broadcast();
  Stream<int> get onScheduleChanged => _scheduleChanges.stream;

  /// The tap that launched the app from a terminated state, held until someone
  /// asks for it.
  ///
  /// A broadcast stream drops anything emitted before the first subscriber, and
  /// on a cold start `getInitialMessage()` can resolve before the widget tree
  /// that listens is mounted. Parking it here makes the ordering irrelevant:
  /// the listener drains this on subscribe and receives later taps live.
  PushMessage? _pendingPushOpen;

  /// Takes the launch tap, if one is still waiting. Returns null once consumed.
  PushMessage? takePendingPushOpen() {
    final pending = _pendingPushOpen;
    _pendingPushOpen = null;
    return pending;
  }

  /// The FCM token currently registered with the server, so sign-out can
  /// unregister exactly that one and a refresh can skip a redundant POST.
  String? _registeredToken;

  bool _sessionStarted = false;

  bool get _isAuthenticated => _auth.state.isAuthenticated;

  // ── Session lifecycle ─────────────────────────────────────────────────────

  /// Starts the notification session once: first page, unread count, filter
  /// chips, SSE stream and push registration. No-op for guests and on repeat
  /// calls, so it's safe to call from `build`.
  Future<void> ensureLoaded() async {
    if (_sessionStarted || !_isAuthenticated) return;
    _sessionStarted = true;

    _stream.connect();
    _streamSubscription = _stream.onNotification.listen(_onStreamNotification);
    // The stream is best-effort: after a drop, whatever arrived while we were
    // disconnected only exists in the list endpoint.
    _resubscribeSubscription = _stream.onResubscribe.listen((_) => reconcile());

    unawaited(_loadFilters());
    unawaited(_registerForPush());
    await refresh();
  }

  /// Clears everything and tears the session down — called on sign-out so the
  /// next account doesn't inherit this one's notifications or push.
  ///
  /// Call this *before* `AuthCubit.signOut()`: unregistering the device token
  /// is itself a session-protected request, so it has to go out while the
  /// bearer token is still valid.
  Future<void> reset() async {
    await _endSession(unregisterServerToken: true, deleteFcmToken: true);
    safeEmit(const NotificationState());
  }

  void _onAuthChanged(AuthState auth) {
    if (!auth.isAuthenticated && _sessionStarted) {
      // The session died somewhere else (expired token, 401 on any request).
      // Our bearer token is already gone, so `DELETE /device-tokens/:token`
      // would 401 — drop the FCM token locally instead so this device goes
      // quiet until the next sign-in registers a fresh one.
      unawaited(_endSession(deleteFcmToken: true));
      safeEmit(const NotificationState());
    }
  }

  /// Unwinds the session. The two flags are deliberately separate:
  /// [unregisterServerToken] needs a live session, and [deleteFcmToken] must
  /// stay off when the app is merely shutting down — dropping the FCM token on
  /// [close] would silently disable push for the next launch.
  Future<void> _endSession({
    bool unregisterServerToken = false,
    bool deleteFcmToken = false,
  }) async {
    _sessionStarted = false;
    // A tap that never got routed must not fire against the next account.
    _pendingPushOpen = null;

    await _streamSubscription?.cancel();
    _streamSubscription = null;
    await _resubscribeSubscription?.cancel();
    _resubscribeSubscription = null;
    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;
    await _foregroundSubscription?.cancel();
    _foregroundSubscription = null;
    await _openedSubscription?.cancel();
    _openedSubscription = null;
    await _stream.disconnect();

    final token = _registeredToken;
    _registeredToken = null;
    if (token != null && unregisterServerToken) {
      // Best-effort: a failure here only means this device may keep receiving
      // push until the token rotates, so don't surface it to the user.
      await _service.unregisterDeviceToken(token);
    }
    if (deleteFcmToken) await _push.deleteToken();
  }

  void _onAppResumed() {
    if (!_sessionStarted || !_isAuthenticated) return;
    _stream.connect();
    unawaited(reconcile());
    // A device that never produced a token stays unreachable for the whole run
    // otherwise — only an FCM rotation would rescue it, and FCM does not rotate
    // a token it never issued. Resume is precisely when the situation changes:
    // it is the moment the user comes back from granting notifications in
    // system Settings, and on iOS it covers APNs having since answered.
    if (_registeredToken == null) unawaited(_retryPushRegistration());
  }

  // ── Push registration ─────────────────────────────────────────────────────

  Future<void> _registerForPush() async {
    final token = await _push.initialize();

    // Re-registering is an upsert, so a rotated token just needs the same POST.
    _tokenRefreshSubscription = _push.onTokenRefresh.listen(_syncDeviceToken);

    // A foreground push duplicates what SSE already delivered — only act on it
    // when the stream is down, as a safety net for the badge.
    _foregroundSubscription = _push.onForegroundMessage.listen((message) {
      if (_stream.isConnected) return;
      unawaited(reconcile());
      // SSE would have announced this itself; with it down, the push is the
      // only word the chat badge gets.
      final type = NotificationType.fromWire(message.data['type']?.toString());
      if (type == NotificationType.chatMessage) {
        _announceChatMessage(message.target);
      }
      _announceScheduleChange(type, message.target);
    });

    // Tapping a push from the background.
    _openedSubscription = _push.onMessageOpened.listen(_onPushOpened);
    // …and the one that launched the app from a terminated state, which only
    // ever resolves once.
    final launchMessage = await _push.initialMessage();
    if (launchMessage != null) _onPushOpened(launchMessage);

    if (token != null) await _syncDeviceToken(token);
  }

  /// Re-asks for a token after an attempt that produced none.
  ///
  /// [PushService.initialize] is idempotent — its stream subscriptions sit
  /// behind an internal `_initialized` guard — so this re-runs only the
  /// permission check and `getToken()`, and never double-subscribes.
  Future<void> _retryPushRegistration() async {
    final token = await _push.initialize();
    if (token != null) await _syncDeviceToken(token);
  }

  Future<void> _syncDeviceToken(String token) async {
    if (!_isAuthenticated || token.isEmpty || token == _registeredToken) return;
    final result = await _service.registerDeviceToken(
      token: token,
      platform: DevicePlatform.current,
    );
    result.when(
      success: (_) {
        _registeredToken = token;
        AppLogger.i('Device token registered', name: 'NOTIFY');
      },
      // A device with no registered token simply gets no push; everything else
      // (list, SSE, badge) still works, so this stays silent.
      failure: (failure) => AppLogger.e(
        'Device token registration failed: ${failure.displayMessage}',
        name: 'NOTIFY',
      ),
    );
  }

  void _onPushOpened(PushMessage message) {
    AppLogger.i(
      'Push tapped → ${message.deepLink ?? 'no deep link'}',
      name: 'NOTIFY',
    );
    unawaited(reconcile());
    if (_pushOpened.hasListener && !_pushOpened.isClosed) {
      _pushOpened.add(message);
    } else {
      // Nobody is listening yet (cold start) — hold it for the first listener.
      _pendingPushOpen = message;
    }
  }

  // ── Loading ───────────────────────────────────────────────────────────────

  Future<void> _loadFilters() async {
    final result = await _service.fetchFilters();
    // Advisory only — on failure the UI falls back to the built-in categories.
    result.when(
      success: (filters) => safeEmit(state.copyWith(filters: filters)),
      failure: (_) {},
    );
  }

  /// Reloads page 1 with the current filter, plus the unread count.
  Future<void> refresh() async {
    if (!_isAuthenticated) return;
    if (state.status != NotificationStatus.success) {
      emit(state.copyWith(status: NotificationStatus.loading));
    }

    final result = await _service.fetchNotifications(
      query: state.query,
      page: 1,
      limit: _pageSize,
    );
    safeEmit(
      result.when(
        success: (page) => state.copyWith(
          status: NotificationStatus.success,
          items: page.items.where(_shownToStudents).toList(),
          page: page.page,
          hasNextPage: page.hasNextPage,
          isLoadingMore: false,
        ),
        failure: (failure) => state.copyWith(
          status: NotificationStatus.failure,
          failure: failure,
          isLoadingMore: false,
        ),
      ),
    );
    await refreshUnreadCount();
  }

  /// Re-syncs against the server after a live channel may have missed
  /// something — a stream reconnect, an app resume, or a push tap.
  Future<void> reconcile() => refresh();

  Future<void> refreshUnreadCount() async {
    if (!_isAuthenticated) return;
    final result = await _service.fetchUnreadCount();
    result.when(
      success: (count) => safeEmit(state.copyWith(unreadCount: count)),
      failure: (_) {},
    );
  }

  /// Appends the next page. No-op while one is already in flight or when the
  /// server says there's nothing after the current page.
  Future<void> loadMore() async {
    if (!_isAuthenticated ||
        state.isLoadingMore ||
        !state.hasNextPage ||
        state.status != NotificationStatus.success) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true));

    final nextPage = state.page + 1;
    final result = await _service.fetchNotifications(
      query: state.query,
      page: nextPage,
      limit: _pageSize,
    );
    safeEmit(
      result.when(
        success: (page) {
          // Guard against a duplicate id slipping in from an SSE arrival that
          // landed between the request and its response.
          final seen = state.items.map((item) => item.id).toSet();
          return state.copyWith(
            items: [
              ...state.items,
              ...page.items.where(
                (item) => _shownToStudents(item) && seen.add(item.id),
              ),
            ],
            page: page.page,
            hasNextPage: page.hasNextPage,
            isLoadingMore: false,
          );
        },
        failure: (_) => state
            .copyWith(isLoadingMore: false)
            .withFeedback("Couldn't load more notifications"),
      ),
    );
  }

  /// Swaps the filter and reloads from page 1.
  Future<void> applyQuery(NotificationQuery query) async {
    safeEmit(
      state.copyWith(
        query: query,
        status: NotificationStatus.loading,
        items: const [],
        page: 1,
        hasNextPage: false,
      ),
    );
    await refresh();
  }

  Future<void> clearFilters() => applyQuery(const NotificationQuery());

  // ── Live arrivals ─────────────────────────────────────────────────────────

  void _announceChatMessage(NotificationTarget? target) {
    // A chat target's own id *is* the course.
    final courseId = target?.courseId ?? target?.id;
    if (courseId != null && !_chatMessages.isClosed) {
      _chatMessages.add(courseId);
    }
  }

  /// `class_started` goes to staff only; drop it if one ever reaches here.
  static bool _shownToStudents(NotificationModel n) =>
      n.type != NotificationType.classStarted;

  void _announceScheduleChange(
    NotificationType type,
    NotificationTarget? target,
  ) {
    if (type != NotificationType.classRescheduled &&
        type != NotificationType.classCancelled) {
      return;
    }
    final courseId =
        target?.courseId ??
        (target?.type == NotificationTargetType.course ? target?.id : null);
    if (courseId != null && !_scheduleChanges.isClosed) {
      _scheduleChanges.add(courseId);
    }
  }

  void _onStreamNotification(NotificationModel notification) {
    // Staff-only (a teacher started a class); never shown in the student app.
    if (notification.type == NotificationType.classStarted) return;
    if (notification.type == NotificationType.chatMessage) {
      _announceChatMessage(notification.target);
    }
    _announceScheduleChange(notification.type, notification.target);

    // Always bump the badge — the notification exists whether or not the
    // current filter happens to show it.
    final unread = notification.isRead
        ? state.unreadCount
        : state.unreadCount + 1;

    // Only splice into a list that's actually loaded — mid-load, the in-flight
    // page is about to replace `items` anyway and would already include this
    // notification, so inserting here would just double it up.
    if (state.status != NotificationStatus.success ||
        state.items.any((item) => item.id == notification.id) ||
        !_matchesQuery(notification)) {
      safeEmit(state.copyWith(unreadCount: unread));
      return;
    }
    // Newest first.
    safeEmit(
      state.copyWith(
        items: [notification, ...state.items],
        unreadCount: unread,
      ),
    );
  }

  /// Whether a live arrival belongs in the currently filtered list. Mirrors the
  /// server's filtering so the stream can't inject a row the user filtered out.
  bool _matchesQuery(NotificationModel notification) {
    final query = state.query;
    if (query.isRead != null && notification.isRead != query.isRead) {
      return false;
    }
    if (query.types.isNotEmpty && !query.types.contains(notification.type)) {
      return false;
    }
    // `category` is a server-side bundle of types; without the mapping the app
    // can't evaluate it locally, so a filtered list only gets the arrival on
    // its next reconcile.
    if (query.category != null) return false;
    return true;
  }

  // ── Read state ────────────────────────────────────────────────────────────

  /// Marks one notification read, updating the row and badge immediately and
  /// rolling both back if the server refuses.
  Future<void> markAsRead(int id) async {
    final index = state.items.indexWhere((item) => item.id == id);
    if (index == -1) {
      // Not on a loaded page (opened from a push, or filtered out) — there is
      // no row to flip, but it still has to stop counting towards the badge.
      if (!_isAuthenticated) return;
      final result = await _service.markAsRead(id);
      if (result.isSuccess) await refreshUnreadCount();
      return;
    }
    if (state.items[index].isRead) return;

    final previousItems = state.items;
    final previousCount = state.unreadCount;
    safeEmit(
      state.copyWith(
        items: _replace(previousItems, id, isRead: true),
        unreadCount: (previousCount - 1).clamp(0, previousCount),
      ),
    );

    final result = await _service.markAsRead(id);
    result.when(
      success: (_) {},
      failure: (_) => safeEmit(
        state.copyWith(items: previousItems, unreadCount: previousCount),
      ),
    );
  }

  /// `PATCH /notifications/read-all` — clears the badge for the whole account,
  /// not just the loaded pages.
  Future<void> markAllAsRead() async {
    if (!_isAuthenticated || state.isMarkingAll || !state.hasUnread) return;

    final previousItems = state.items;
    final previousCount = state.unreadCount;
    safeEmit(
      state.copyWith(
        isMarkingAll: true,
        items: [for (final item in previousItems) item.copyWith(isRead: true)],
        unreadCount: 0,
      ),
    );

    final result = await _service.markAllAsRead();
    result.when(
      success: (_) {
        safeEmit(state.copyWith(isMarkingAll: false));
        // "Unread only" is now an empty list by definition — reload so the
        // screen shows its empty state instead of stale rows.
        if (state.query.unreadOnly) unawaited(refresh());
      },
      failure: (_) => safeEmit(
        state
            .copyWith(
              isMarkingAll: false,
              items: previousItems,
              unreadCount: previousCount,
            )
            .withFeedback("Couldn't mark everything as read"),
      ),
    );
  }

  static List<NotificationModel> _replace(
    List<NotificationModel> items,
    int id, {
    required bool isRead,
  }) {
    return [
      for (final item in items)
        if (item.id == id) item.copyWith(isRead: isRead) else item,
    ];
  }

  @override
  Future<void> close() async {
    _lifecycle.dispose();
    await _authSubscription?.cancel();
    await _endSession();
    await _pushOpened.close();
    await _chatMessages.close();
    await _scheduleChanges.close();
    return super.close();
  }
}

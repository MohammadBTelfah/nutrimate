import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

/// Device notifications. Only these routes may be opened from a notification.
const notificationRoutes = {'/schedule', '/water', '/fasting', '/body', '/plans'};

abstract interface class ReminderNotifier {
  /// Asks the system for permission if needed; true when notifications can be shown.
  Future<bool> ensurePermission();
  Future<bool> enabled();
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String channel,
    required String channelName,
    required String title,
    required String body,
    required String route,
  });
  Future<List<int>> pendingIds();
  Future<void> cancel(int id);
  Future<void> cancelAll();

  /// Routes from tapped notifications (including the one that launched the app).
  Stream<String> get taps;
  String? takeLaunchRoute();
}

final notifierProvider = Provider<ReminderNotifier>((ref) => throw UnimplementedError('Override in main()'));

class LocalNotifier implements ReminderNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<String>.broadcast();
  String? _launchRoute;

  Future<void> init() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final route = r.payload;
        if (route != null && notificationRoutes.contains(route)) _taps.add(route);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final route = launch?.notificationResponse?.payload;
    if ((launch?.didNotificationLaunchApp ?? false) && route != null && notificationRoutes.contains(route)) {
      _launchRoute = route;
    }
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  String? takeLaunchRoute() {
    final r = _launchRoute;
    _launchRoute = null;
    return r;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> ensurePermission() async {
    if (_android case final a?) return await a.requestNotificationsPermission() ?? false;
    if (_ios case final i?) return await i.requestPermissions(alert: true, sound: true) ?? false;
    return false;
  }

  @override
  Future<bool> enabled() async {
    if (_android case final a?) return await a.areNotificationsEnabled() ?? false;
    if (_ios case final i?) return (await i.checkPermissions())?.isEnabled ?? false;
    return false;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String channel,
    required String channelName,
    required String title,
    required String body,
    required String route,
  }) async =>
      _plugin.zonedSchedule(
        id: id,
        // An absolute instant: correct whatever the device's time zone.
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            channelName,
            importance: Importance.high,
            priority: Priority.high,
            // Hide the text on a locked screen that hides sensitive content.
            visibility: NotificationVisibility.private,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        // Inexact alarms may arrive up to an hour late, so they are only the fallback.
        androidScheduleMode: await _android?.canScheduleExactNotifications() ?? false
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        payload: route,
      );

  @override
  Future<List<int>> pendingIds() async => [for (final p in await _plugin.pendingNotificationRequests()) p.id];

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();
}

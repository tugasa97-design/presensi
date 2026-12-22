part of '../../main.dart';

class LocalReminderService {
  LocalReminderService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static final List<Timer> _webTimers = [];
  static Future<void> _queue = Future<void>.value();
  static bool _initialized = false;
  static int _revision = 0;
  static final tz.Location _jakarta = tz.getLocation('Asia/Jakarta');

  static Future<void> initialize() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(_jakarta);

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
    }
    _initialized = true;
  }

  static Future<bool> requestPermission() async {
    if (kIsWeb) return true;

    if (defaultTargetPlatform == TargetPlatform.android) {
      final result = await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      return result ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final result = await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      return result ?? false;
    }
    return false;
  }

  static Future<void> sync(ApiClient client, bool enabled) async {
    final revision = ++_revision;
    if (!_initialized) return;
    if (!enabled) {
      try {
        await _enqueue(_cancelAll);
      } catch (_) {}
      return;
    }

    dynamic response;
    try {
      response = await client.get('/jadwal-pelajaran/pengingat');
    } catch (_) {
      return;
    }
    final data = response is Map ? response['data'] : null;
    final reminders = data is List
        ? data.whereType<Map>().map((item) => Map<String, dynamic>.from(item))
        : const <Map<String, dynamic>>[];
    final now = tz.TZDateTime.now(_jakarta);
    final entries = <({int id, String title, String body, tz.TZDateTime at})>[];

    for (final item in reminders) {
      final schedule = _parseReminder(item);
      if (schedule == null) continue;
      final reminderAt = schedule.at.subtract(const Duration(minutes: 10));
      if (!reminderAt.isAfter(now)) continue;
      entries.add((
        id: _notificationId(item),
        title: 'Pengingat pelajaran',
        body: '${schedule.subject} dimulai pukul ${schedule.time}.',
        at: reminderAt,
      ));
    }
    entries.sort((a, b) => a.at.compareTo(b.at));

    try {
      await _enqueue(() => _apply(entries, revision));
    } catch (_) {
      // Pengingat akan disinkronkan kembali ketika app dibuka atau di-resume.
    }
  }

  static Future<void> _apply(
    List<({int id, String title, String body, tz.TZDateTime at})> entries,
    int revision,
  ) async {
    if (revision != _revision) return;
    if (kIsWeb) {
      _cancelWebTimers();
      for (final entry in entries) {
        _scheduleWebReminder(entry.title, entry.body, entry.at);
      }
      return;
    }

    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS && entries.length > 60) {
      entries.removeRange(60, entries.length);
    }
    await _plugin.cancelAllPendingNotifications();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'pengingat_jadwal',
        'Pengingat jadwal pelajaran',
        channelDescription: 'Pengingat sebelum jadwal pelajaran dimulai.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    for (final entry in entries) {
      await _plugin.zonedSchedule(
        id: entry.id,
        title: entry.title,
        body: entry.body,
        scheduledDate: entry.at,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  static Future<void> cancelAll() {
    _revision++;
    return _enqueue(_cancelAll);
  }

  static Future<void> _cancelAll() async {
    _cancelWebTimers();
    if (_initialized &&
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await _plugin.cancelAll();
    }
  }

  static Future<void> _enqueue(Future<void> Function() action) {
    final operation = _queue.then((_) => action());
    _queue = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  static ({tz.TZDateTime at, String subject, String time})? _parseReminder(
    Map<String, dynamic> item,
  ) {
    final date = item['tanggal']?.toString();
    final time = item['jam_mulai']?.toString();
    final subject = item['nama_mapel']?.toString().trim();
    if (date == null || time == null || subject == null || subject.isEmpty) {
      return null;
    }
    final partsDate = date.split('-');
    final partsTime = time.split(':');
    if (partsDate.length != 3 || partsTime.length < 2) return null;
    final year = int.tryParse(partsDate[0]);
    final month = int.tryParse(partsDate[1]);
    final day = int.tryParse(partsDate[2]);
    final hour = int.tryParse(partsTime[0]);
    final minute = int.tryParse(partsTime[1]);
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null) {
      return null;
    }

    try {
      final scheduledAt = tz.TZDateTime(
        _jakarta,
        year,
        month,
        day,
        hour,
        minute,
      );
      if (scheduledAt.year != year ||
          scheduledAt.month != month ||
          scheduledAt.day != day ||
          scheduledAt.hour != hour ||
          scheduledAt.minute != minute) {
        return null;
      }
      return (at: scheduledAt, subject: subject, time: time);
    } on ArgumentError {
      return null;
    }
  }

  static int _notificationId(Map<String, dynamic> item) {
    final key = '${item['id_jadwal_pelajaran']}:${item['tanggal']}';
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  static void _scheduleWebReminder(
    String title,
    String body,
    tz.TZDateTime scheduledAt,
  ) {
    void arm() {
      final remaining = scheduledAt.difference(tz.TZDateTime.now(_jakarta));
      if (remaining <= Duration.zero) {
        _scaffoldMessengerKey.currentState
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$title: $body')));
        return;
      }
      final delay = remaining > const Duration(days: 24)
          ? const Duration(days: 24)
          : remaining;
      _webTimers.add(Timer(delay, arm));
    }

    arm();
  }

  static void _cancelWebTimers() {
    for (final timer in _webTimers) {
      timer.cancel();
    }
    _webTimers.clear();
  }
}

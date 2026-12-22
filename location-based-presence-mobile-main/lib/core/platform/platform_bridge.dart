part of '../../main.dart';

class PlatformBridge {
  static const _channel = MethodChannel('presensi/device');
  static const _storage = FlutterSecureStorage();
  static const _webDeviceIdKey = 'presensi_web_device_id';

  static Future<Map<String, dynamic>> deviceInfo() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'deviceInfo',
      );
      return Map<String, dynamic>.from(raw ?? {});
    }

    final deviceInfo = DeviceInfoPlugin();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final info = await deviceInfo.iosInfo;
      return {
        'device_id': info.identifierForVendor ?? await _persistentDeviceId(),
        'device_name': info.name,
        'platform': 'ios',
      };
    }

    if (kIsWeb) {
      final info = await deviceInfo.webBrowserInfo;
      return {
        'device_id': await _persistentDeviceId(),
        'device_name': info.browserName.name,
        'platform': 'web',
      };
    }

    return {
      'device_id': await _persistentDeviceId(),
      'device_name': defaultTargetPlatform.name,
      'platform': defaultTargetPlatform.name.toLowerCase(),
    };
  }

  static Future<String> _persistentDeviceId() async {
    final existing = await _storage.read(key: _webDeviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;

    final random = Random.secure();
    final generated = List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    await _storage.write(key: _webDeviceIdKey, value: generated);
    return generated;
  }

  static Future<LocationSnapshot> location() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw PlatformException(
          code: 'location_disabled',
          message: 'Layanan lokasi belum aktif.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw PlatformException(
          code: 'permission_denied',
          message: 'Izin lokasi belum diberikan.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      final ageMs = DateTime.now()
          .toUtc()
          .difference(position.timestamp.toUtc())
          .inMilliseconds
          .abs();
      final accuracy = position.accuracy.ceil();
      if (ageMs > 15_000) {
        throw PlatformException(
          code: 'stale_location',
          message: 'Lokasi terlalu lama. Coba ambil lokasi lagi.',
        );
      }
      if (accuracy > 50) {
        throw PlatformException(
          code: 'inaccurate_location',
          message: 'Akurasi lokasi harus 50 meter atau lebih baik.',
        );
      }

      return LocationSnapshot(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: accuracy,
        mockedLocation: position.isMocked,
        timestamp: position.timestamp.toUtc(),
      );
    } on PlatformException {
      rethrow;
    } on PermissionDeniedException {
      throw PlatformException(
        code: 'permission_denied',
        message: 'Izin lokasi belum diberikan.',
      );
    } on LocationServiceDisabledException {
      throw PlatformException(
        code: 'location_disabled',
        message: 'Layanan lokasi belum aktif.',
      );
    } on TimeoutException {
      throw PlatformException(
        code: 'location_timeout',
        message: 'Lokasi belum diperoleh. Coba lagi di area terbuka.',
      );
    } on PositionUpdateException {
      throw PlatformException(
        code: 'location_unavailable',
        message: 'Lokasi tidak tersedia. Periksa izin dan layanan lokasi.',
      );
    } catch (_) {
      throw PlatformException(
        code: 'location_unavailable',
        message: 'Lokasi tidak dapat diperoleh saat ini.',
      );
    }
  }

  static Future<void> saveValue(String key, String value) =>
      _storage.write(key: key, value: value);

  static Future<String?> readValue(String key) => _storage.read(key: key);

  static Future<void> clearValue(String key) => _storage.delete(key: key);

  static Future<bool> requestNotificationPermission() =>
      LocalReminderService.requestPermission();

  static Future<PickedDocument?> pickDocument() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (files.isEmpty) return null;

    final file = files.first;
    final size = await file.length();
    if (size != null && size > 4 * 1024 * 1024) {
      throw PlatformException(
        code: 'document_too_large',
        message: 'Ukuran dokumen maksimal 4 MB.',
      );
    }
    late final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      throw PlatformException(
        code: 'document_unavailable',
        message: 'Isi dokumen tidak dapat dibaca.',
      );
    }
    if (bytes.length > 4 * 1024 * 1024) {
      throw PlatformException(
        code: 'document_too_large',
        message: 'Ukuran dokumen maksimal 4 MB.',
      );
    }
    final extension = file.extension?.toLowerCase();
    final mimeType = switch (extension) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      _ => null,
    };

    return PickedDocument(name: file.name, mimeType: mimeType, bytes: bytes);
  }
}

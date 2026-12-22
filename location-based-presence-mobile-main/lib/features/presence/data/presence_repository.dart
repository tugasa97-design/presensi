part of '../../../main.dart';

class PresenceRepository {
  const PresenceRepository(this.client);

  final ApiClient client;

  Future<Map<String, dynamic>> today() async {
    return await client.get('/presensi/hari-ini') as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> todaySchedule() async {
    return await client.get('/jadwal-pelajaran/hari-ini')
        as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> scanQr(String kodeQr) async {
    final location = await PlatformBridge.location();
    final device = await PlatformBridge.deviceInfo();
    final response =
        await client.post(
              '/presensi/scan',
              body: {
                'kode_qr': kodeQr.trim(),
                'latitude': location.latitude,
                'longitude': location.longitude,
                'akurasi': location.accuracy,
                'waktu_lokasi': location.timestamp.toIso8601String(),
                'id_perangkat': device['device_id'],
                'lokasi_palsu': location.mockedLocation,
                'waktu_klien': isoWaktuJakartaSekarang(),
              },
            )
            as Map<String, dynamic>;

    return {
      'message': response['pesan'] as String,
      'attendance': Map<String, dynamic>.from(response['presensi'] as Map),
      'location': location,
    };
  }
}

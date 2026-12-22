part of '../../../main.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.client});

  final ApiClient client;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _loading = true;
  bool _processing = false;
  String? _error;
  Map<String, dynamic>? _schedulePayload;
  LocationSnapshot? _location;

  PresenceRepository get _repository => PresenceRepository(widget.client);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final schedule = await _repository.todaySchedule();
      LocationSnapshot? location;
      try {
        location = await PlatformBridge.location();
      } on PlatformException catch (error) {
        _error = error.message;
      }
      setState(() {
        _schedulePayload = schedule;
        _location = location;
      });
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleScan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const QrScannerPage()),
    );

    if (code == null || code.trim().isEmpty || !mounted) return;

    setState(() {
      _processing = true;
      _error = null;
    });

    try {
      final result = await _repository.scanQr(code);
      final att = result['attendance'] as Map<String, dynamic>;
      final mapel = att['mata_pelajaran']?['nama'] ?? 'Mata Pelajaran';
      final status = att['status']?.toString().toUpperCase() ?? 'HADIR';

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Colors.teal, size: 52),
          title: const Text(
            'Presensi Berhasil!',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Kehadiran Anda di mata pelajaran $mapel berhasil dicatat.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: status == 'HADIR'
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: status == 'HADIR'
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFFFDE68A),
                  ),
                ),
                child: Text(
                  'STATUS: $status',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: status == 'HADIR'
                        ? const Color(0xFF065F46)
                        : const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );

      _refresh();
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } on PlatformException catch (error) {
      setState(() => _error = error.message ?? 'Lokasi tidak tersedia.');
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final school = _schedulePayload?['lokasi_sekolah'] == null
        ? null
        : Map<String, dynamic>.from(_schedulePayload!['lokasi_sekolah'] as Map);
    final scheduleList =
        (_schedulePayload?['jadwal'] as List?)
            ?.map((item) => Map<String, dynamic>.from(item as Map))
            .toList() ??
        [];

    final distance = school != null && _location != null
        ? haversineMeters(
            _location!.latitude,
            _location!.longitude,
            (school['latitude'] as num).toDouble(),
            (school['longitude'] as num).toDouble(),
          )
        : null;

    final radius = (school?['radius_meter'] as num?)?.toInt() ?? 100;
    final inRadius = distance != null && distance <= radius;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: paddingHalaman(context),
        children: [
          if (_error != null) ...[
            ErrorBox(message: _error!),
            const SizedBox(height: 12),
          ],

          // Geofence status card
          Panel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Lokasi Presensi',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _warnaTeksRedup,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: inRadius
                            ? const Color(0xFFECFDF5)
                            : const Color(0xFFFFF1F2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: inRadius
                              ? const Color(0xFFA7F3D0)
                              : const Color(0xFFFECDD3),
                        ),
                      ),
                      child: Text(
                        inRadius ? 'Dalam Radius Sekolah' : 'Di Luar Radius',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: inRadius
                              ? const Color(0xFF065F46)
                              : const Color(0xFF9F1239),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  school?['nama']?.toString() ?? 'Lokasi Sekolah',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _warnaTeksUtama,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  distance != null
                      ? 'Jarak saat ini: $distance meter (Maksimal radius $radius m)'
                      : 'Mendeteksi titik koordinat GPS...',
                  style: const TextStyle(fontSize: 12, color: _warnaTeksRedup),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Scan QR Button
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _warnaPrimer,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _processing ? null : _handleScan,
            icon: _processing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.qr_code_scanner, size: 22),
            label: Text(
              _processing ? 'Memproses Presensi...' : 'Scan QR Presensi Kelas',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
          ),

          const SizedBox(height: 24),

          // Jadwal Pelajaran Hari Ini
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Jadwal Pelajaran Hari Ini',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _warnaTeksUtama,
                ),
              ),
              Text(
                _schedulePayload?['tanggal']?.toString() ?? '',
                style: const TextStyle(fontSize: 12, color: _warnaTeksRedup),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (scheduleList.isEmpty)
            Panel(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: const [
                  Icon(Icons.event_available, size: 40, color: _warnaTeksRedup),
                  SizedBox(height: 8),
                  Text(
                    'Tidak ada jadwal pelajaran hari ini.',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _warnaTeksRedup,
                    ),
                  ),
                ],
              ),
            )
          else
            ...scheduleList.map((item) {
              final mapel =
                  item['mata_pelajaran']?['nama']?.toString() ?? 'Pelajaran';
              final guru = item['guru']?['nama']?.toString() ?? 'Guru';
              final jam = '${item['jam_mulai']} - ${item['jam_selesai']}';
              final ruangan = item['ruangan']?.toString();
              final sudah = item['sudah_presensi'] == true;
              final status = item['status_presensi']?.toString();

              Color badgeBg = const Color(0xFFF1F5F9);
              Color badgeText = const Color(0xFF475569);
              String badgeLabel = 'Belum Presensi';

              if (sudah) {
                if (status == 'hadir') {
                  badgeBg = const Color(0xFFECFDF5);
                  badgeText = const Color(0xFF065F46);
                  badgeLabel = 'Hadir';
                } else if (status == 'terlambat') {
                  badgeBg = const Color(0xFFFFFBEB);
                  badgeText = const Color(0xFF92400E);
                  badgeLabel = 'Terlambat';
                } else if (status == 'izin' || status == 'sakit') {
                  badgeBg = const Color(0xFFEFF6FF);
                  badgeText = const Color(0xFF1E40AF);
                  badgeLabel = status?.toUpperCase() ?? 'IZIN';
                }
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: sudah
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          sudah ? Icons.check_circle : Icons.schedule,
                          color: sudah ? _warnaPrimer : const Color(0xFF64748B),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mapel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _warnaTeksUtama,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Guru: $guru',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _warnaTeksRedup,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Icons.access_time,
                                  size: 13,
                                  color: Color(0xFF64748B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  jam,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _warnaTeksUtama,
                                  ),
                                ),
                                if (ruangan != null && ruangan.isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  const Icon(
                                    Icons.room,
                                    size: 13,
                                    color: Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    ruangan,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _warnaTeksRedup,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badgeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: badgeText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

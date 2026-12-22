part of '../../../main.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.client,
    required this.user,
    required this.onLogout,
    required this.onUserChanged,
  });

  final ApiClient client;
  final Map<String, dynamic> user;
  final Future<void> Function() onLogout;
  final ValueChanged<Map<String, dynamic>> onUserChanged;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _saving = false;

  ProfileRepository get _repository => ProfileRepository(widget.client);

  Map<String, dynamic> get teacher => widget.user['guru'] == null
      ? {}
      : Map<String, dynamic>.from(widget.user['guru'] as Map);

  Map<String, dynamic> get student => widget.user['murid'] == null
      ? {}
      : Map<String, dynamic>.from(widget.user['murid'] as Map);

  Future<void> _confirmLogout() async {
    final confirmed = await konfirmasiTindakan(
      context,
      judul: 'Keluar dari akun?',
      pesan: 'Anda perlu masuk lagi untuk mencatat presensi berikutnya.',
      labelSetuju: 'Keluar',
      ikon: Icons.logout,
    );
    if (confirmed && mounted) {
      await widget.onLogout();
    }
  }

  Future<void> _setNotifications(bool value) async {
    if (value) {
      bool allowed;
      try {
        allowed = await PlatformBridge.requestNotificationPermission();
      } on PlatformException catch (error) {
        if (!mounted) return;
        tampilkanNotifikasi(
          context,
          error.message ?? 'Izin notifikasi tidak dapat diminta.',
          tipe: TipeNotifikasi.gagal,
        );
        return;
      }
      if (!allowed) {
        if (!mounted) return;
        tampilkanNotifikasi(
          context,
          'Izin notifikasi belum diberikan di perangkat.',
          tipe: TipeNotifikasi.gagal,
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final user = await _repository.updateNotifications(value);
      widget.onUserChanged(user);
      try {
        await LocalReminderService.sync(widget.client, value);
      } catch (_) {
        // Preferensi sudah tersimpan; sinkronisasi akan dicoba lagi saat app dibuka.
      }
      if (!mounted) return;
      tampilkanNotifikasi(
        context,
        value ? 'Notifikasi diaktifkan.' : 'Notifikasi dinonaktifkan.',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      tampilkanNotifikasi(context, error.message, tipe: TipeNotifikasi.gagal);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: paddingHalaman(context),
      children: [
        PageHeader(
          icon: Icons.person_outline,
          title: 'Profil',
          subtitle: 'Data akun dan pengaturan aplikasi.',
        ),
        const SizedBox(height: 12),
        ProfileHero(user: widget.user, teacher: teacher, student: student),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle(
                icon: Icons.school_outlined,
                title: 'Informasi Murid',
                subtitle: 'Data kesiswaan dan kelas terdaftar.',
              ),
              const SizedBox(height: 12),
              ResponsivePair(
                first: MetricTile(
                  icon: Icons.badge_outlined,
                  label: 'NIS',
                  value:
                      student['nis']?.toString() ??
                      widget.user['nomor_pegawai']?.toString() ??
                      '-',
                  color: _warnaPrimer,
                  compact: true,
                ),
                second: MetricTile(
                  icon: Icons.meeting_room_outlined,
                  label: 'Kelas',
                  value:
                      (student['kelas'] is Map
                          ? student['kelas']['nama']?.toString()
                          : null) ??
                      '-',
                  color: _warnaBiru,
                  compact: true,
                ),
              ),
              const SizedBox(height: 10),
              ResponsivePair(
                first: MetricTile(
                  icon: Icons.tag_outlined,
                  label: 'NISN',
                  value: student['nisn']?.toString() ?? '-',
                  color: _warnaAksen,
                  compact: true,
                ),
                second: MetricTile(
                  icon: Icons.phone_outlined,
                  label: 'No. Wali',
                  value: student['telepon_wali']?.toString() ?? '-',
                  color: _warnaPrimerGelap,
                  compact: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                secondary: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _warnaPrimer.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(_radiusKartu),
                  ),
                  child: const Icon(
                    Icons.notifications_active_outlined,
                    color: _warnaPrimerGelap,
                    size: 20,
                  ),
                ),
                title: const Text(
                  'Notifikasi',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Pengingat jadwal pelajaran 10 menit sebelum dimulai.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                value:
                    ((student['notifikasi_aktif'] ??
                            teacher['notifikasi_aktif']) ??
                        true) ==
                    true,
                onChanged: _saving ? null : _setNotifications,
              ),
              if (_saving)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(minHeight: 3),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _confirmLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Keluar'),
        ),
      ],
    );
  }
}

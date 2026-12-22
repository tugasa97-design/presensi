<?php

namespace Tests\Feature;

use App\Models\DokumenIzin;
use App\Models\Guru;
use App\Models\HariLibur;
use App\Models\JadwalPelajaran;
use App\Models\Kelas;
use App\Models\LokasiSekolah;
use App\Models\MataPelajaran;
use App\Models\Murid;
use App\Models\PengajuanIzin;
use App\Models\Pengguna;
use App\Models\Presensi;
use App\Models\SesiPresensi;
use Database\Seeders\PresensiDemoSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Str;
use Illuminate\Auth\Notifications\ResetPassword;
use Tests\TestCase;

class PresensiMobileTest extends TestCase
{
    use RefreshDatabase;

    public function test_murid_masuk_mengikat_perangkat_pertama(): void
    {
        $data = $this->buatMurid();
        $murid = $data['murid'];

        $response = $this->postJson('/api/mobile/autentikasi/masuk', [
            'email' => $murid->pengguna->email,
            'kata_sandi' => 'password',
            'id_perangkat' => 'perangkat-1',
            'nama_perangkat' => 'Android Demo',
        ]);

        $response->assertOk()
            ->assertJsonStructure(['token', 'tipe_token', 'pengguna' => ['murid']])
            ->assertJsonPath('pengguna.murid.nis', $murid->nis)
            ->assertJsonMissingPath('pengguna.murid.id');

        $this->assertDatabaseHas('perangkat_pengguna', [
            'id_pengguna' => $murid->id_pengguna,
            'id_perangkat' => 'perangkat-1',
            'aktif' => true,
        ]);
    }

    public function test_murid_bisa_masuk_menggunakan_nis(): void
    {
        $data = $this->buatMurid();
        $murid = $data['murid'];

        $response = $this->postJson('/api/mobile/autentikasi/masuk', [
            'email' => $murid->nis,
            'kata_sandi' => 'password',
            'id_perangkat' => 'perangkat-1',
            'nama_perangkat' => 'Android Demo',
        ]);

        $response->assertOk()
            ->assertJsonStructure(['token', 'tipe_token', 'pengguna' => ['murid']]);
    }

    public function test_masuk_dari_perangkat_berbeda_ditolak(): void
    {
        $data = $this->buatMurid();
        $murid = $data['murid'];

        $murid->pengguna->perangkat()->create([
            'id_perangkat' => 'perangkat-1',
            'nama_perangkat' => 'Android Demo',
            'platform' => 'android',
            'aktif' => true,
            'pertama_terlihat_pada' => now(),
            'terakhir_terlihat_pada' => now(),
        ]);

        $this->postJson('/api/mobile/autentikasi/masuk', [
            'email' => $murid->pengguna->email,
            'kata_sandi' => 'password',
            'id_perangkat' => 'perangkat-2',
        ])->assertStatus(423);
    }

    public function test_murid_bisa_presensi_dengan_scan_qr_dan_di_dalam_geofence(): void
    {
        $data = $this->buatMurid();
        $murid = $data['murid'];
        $jadwal = $data['jadwal'];
        $token = $this->masuk($murid);

        $sesi = SesiPresensi::create([
            'id_jadwal_pelajaran' => $jadwal->id,
            'nip_guru' => $jadwal->nip_guru,
            'tanggal' => today(),
            'kode_qr' => 'QR-TEST-'.Str::upper(Str::random(12)),
            'waktu_buka' => now()->subMinutes(5),
            'waktu_tutup' => now()->addMinutes(45),
            'status' => 'aktif',
        ]);

        $this->postJson('/api/mobile/presensi/scan', [
            'kode_qr' => $sesi->kode_qr,
            'latitude' => -6.2,
            'longitude' => 106.816666,
            'akurasi' => 8,
            'waktu_lokasi' => now()->toIso8601String(),
            'id_perangkat' => 'perangkat-1',
            'lokasi_palsu' => false,
        ], ['Authorization' => 'Bearer '.$token])
            ->assertOk()
            ->assertJsonPath('presensi.tanggal', today()->toDateString());

        $this->assertTrue(Presensi::query()
            ->where('nis_murid', $murid->nis)
            ->where('id_jadwal_pelajaran', $jadwal->id)
            ->whereDate('tanggal_presensi', today())
            ->exists());
    }

    public function test_lokasi_palsu_diblokir_dan_dicatat_di_log(): void
    {
        $data = $this->buatMurid();
        $murid = $data['murid'];
        $jadwal = $data['jadwal'];
        $token = $this->masuk($murid);

        $sesi = SesiPresensi::create([
            'id_jadwal_pelajaran' => $jadwal->id,
            'nip_guru' => $jadwal->nip_guru,
            'tanggal' => today(),
            'kode_qr' => 'QR-FAKE-'.Str::upper(Str::random(12)),
            'waktu_buka' => now()->subMinutes(5),
            'waktu_tutup' => now()->addMinutes(45),
            'status' => 'aktif',
        ]);

        $this->postJson('/api/mobile/presensi/scan', [
            'kode_qr' => $sesi->kode_qr,
            'latitude' => -6.2,
            'longitude' => 106.816666,
            'akurasi' => 8,
            'waktu_lokasi' => now()->toIso8601String(),
            'id_perangkat' => 'perangkat-1',
            'lokasi_palsu' => true,
        ], ['Authorization' => 'Bearer '.$token])
            ->assertStatus(422)
            ->assertJsonValidationErrors('lokasi_palsu');

        $this->assertDatabaseMissing('presensi', ['nis_murid' => $murid->nis]);
        $this->assertDatabaseHas('log_audit_presensi', [
            'id_pengguna' => $murid->id_pengguna,
            'aksi' => 'lokasi_palsu_diblokir',
        ]);
    }

    public function test_presensi_menolak_akurasi_buruk_dan_timestamp_lokasi_kedaluwarsa(): void
    {
        $murid = $this->buatMurid()['murid'];
        $token = $this->masuk($murid);
        $headers = ['Authorization' => 'Bearer '.$token];
        $payload = [
            'kode_qr' => 'QR-TEST',
            'latitude' => -6.2,
            'longitude' => 106.816666,
            'akurasi' => 51,
            'waktu_lokasi' => now()->toIso8601String(),
            'id_perangkat' => 'perangkat-1',
        ];

        $this->postJson('/api/mobile/presensi/scan', $payload, $headers)
            ->assertUnprocessable()
            ->assertJsonValidationErrors('akurasi');

        $payload['akurasi'] = 5;
        $payload['waktu_lokasi'] = now()->subSeconds(16)->toIso8601String();
        $this->postJson('/api/mobile/presensi/scan', $payload, $headers)
            ->assertUnprocessable()
            ->assertJsonValidationErrors('waktu_lokasi');
    }

    public function test_pengajuan_izin_menolak_jadwal_dari_kelas_lain(): void
    {
        $data = $this->buatMurid();
        $token = $this->masuk($data['murid']);
        $kelasLain = Kelas::create([
            'nama_kelas' => 'XI-MIPA-2',
            'tingkat' => 'XI',
            'jurusan' => 'MIPA',
        ]);
        $jadwalLain = $data['jadwal']->replicate();
        $jadwalLain->id_kelas = $kelasLain->id;
        $jadwalLain->save();

        $this->withHeaders([
            'Accept' => 'application/json',
            'Authorization' => 'Bearer '.$token,
        ])->postJson('/api/mobile/pengajuan-izin', [
            'id_jadwal_pelajaran' => $jadwalLain->id,
            'jenis' => 'sakit',
            'tanggal_mulai' => today()->toDateString(),
            'tanggal_selesai' => today()->toDateString(),
            'alasan' => 'Demam tinggi.',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('id_jadwal_pelajaran');
    }

    public function test_endpoint_pengingat_mengecualikan_hari_libur_dan_jadwal_nonaktif(): void
    {
        $data = $this->buatMurid();
        $token = $this->masuk($data['murid']);
        $jadwalNonaktif = $data['jadwal']->replicate();
        $jadwalNonaktif->aktif = false;
        $jadwalNonaktif->save();
        HariLibur::create([
            'tanggal' => today()->toDateString(),
            'nama' => 'Hari libur pengujian',
            'jenis' => 'sekolah',
        ]);

        $items = $this->getJson('/api/mobile/jadwal-pelajaran/pengingat', [
            'Authorization' => 'Bearer '.$token,
        ])->assertOk()->json('data');

        $this->assertNotEmpty($items);
        $this->assertNotContains(today()->toDateString(), array_column($items, 'tanggal'));
        $this->assertSame(
            [$data['jadwal']->id],
            array_values(array_unique(array_column($items, 'id_jadwal_pelajaran'))),
        );
    }

    public function test_pengaturan_notifikasi_murid_dapat_disimpan(): void
    {
        $murid = $this->buatMurid()['murid'];
        $token = $this->masuk($murid);

        $this->putJson('/api/mobile/profil/pengaturan-notifikasi', [
            'notifikasi_aktif' => false,
        ], ['Authorization' => 'Bearer '.$token])
            ->assertOk()
            ->assertJsonPath('pengguna.murid.notifikasi_aktif', false);

        $this->assertDatabaseHas('murid', [
            'nis' => $murid->nis,
            'notifikasi_aktif' => false,
        ]);
    }

    public function test_admin_dapat_menyetujui_izin_murid_untuk_jadwal_terpilih(): void
    {
        $data = $this->buatMurid();
        $pengajuan = PengajuanIzin::create([
            'id_pengguna' => $data['murid']->id_pengguna,
            'nis_murid' => $data['murid']->nis,
            'id_jadwal_pelajaran' => $data['jadwal']->id,
            'jenis' => 'sakit',
            'tanggal_mulai' => today()->toDateString(),
            'tanggal_selesai' => today()->toDateString(),
            'alasan' => 'Demam.',
            'status' => 'menunggu',
        ]);
        $admin = Pengguna::create([
            'nama' => 'Admin Pengujian',
            'email' => 'admin.pengujian@example.test',
            'kata_sandi' => Hash::make('password'),
            'peran' => 'admin',
            'status' => 'aktif',
        ]);

        $this->actingAs($admin)
            ->post(route('admin.pengajuan-izin.setujui', $pengajuan))
            ->assertRedirect();

        $this->assertDatabaseHas('presensi', [
            'nis_murid' => $data['murid']->nis,
            'id_jadwal_pelajaran' => $data['jadwal']->id,
            'status' => 'sakit',
            'metode' => 'izin_disetujui',
        ]);
        $this->assertTrue(Presensi::query()
            ->where('nis_murid', $data['murid']->nis)
            ->where('id_jadwal_pelajaran', $data['jadwal']->id)
            ->whereDate('tanggal_presensi', today())
            ->exists());
    }

    public function test_seeder_membuat_surat_sakit_demo_berformat_pdf(): void
    {
        Storage::fake('private');

        $this->seed(PresensiDemoSeeder::class);

        $this->assertDatabaseHas('dokumen_izin', [
            'nama_asli' => 'surat-dokter-klinik-dian.pdf',
            'tipe_mime' => 'application/pdf',
        ]);

        $dokumen = DokumenIzin::query()
            ->where('nama_asli', 'surat-dokter-klinik-dian.pdf')
            ->firstOrFail();

        Storage::disk('private')->assertExists($dokumen->path);
        $this->assertStringStartsWith('%PDF-1.4', Storage::disk('private')->get($dokumen->path));
    }

    public function test_pengajuan_izin_mobile_menolak_dokumen_txt(): void
    {
        $data = $this->buatMurid();
        $murid = $data['murid'];
        $jadwal = $data['jadwal'];
        $token = $this->masuk($murid);

        $this->withHeaders([
            'Accept' => 'application/json',
            'Authorization' => 'Bearer '.$token,
        ])->post('/api/mobile/pengajuan-izin', [
            'id_jadwal_pelajaran' => $jadwal->id,
            'jenis' => 'sakit',
            'tanggal_mulai' => today()->toDateString(),
            'tanggal_selesai' => today()->toDateString(),
            'alasan' => 'Demam tinggi.',
            'dokumen' => UploadedFile::fake()->createWithContent('surat-sakit.txt', 'Surat sakit demo'),
        ])->assertStatus(422)
            ->assertJsonValidationErrors('dokumen');
    }

    public function test_pengajuan_izin_mobile_menerima_dokumen_pdf(): void
    {
        Storage::fake('private');

        $data = $this->buatMurid();
        $murid = $data['murid'];
        $jadwal = $data['jadwal'];
        $token = $this->masuk($murid);

        $response = $this->withHeaders([
            'Accept' => 'application/json',
            'Authorization' => 'Bearer '.$token,
        ])->post('/api/mobile/pengajuan-izin', [
            'id_jadwal_pelajaran' => $jadwal->id,
            'jenis' => 'sakit',
            'tanggal_mulai' => today()->toDateString(),
            'tanggal_selesai' => today()->toDateString(),
            'alasan' => 'Demam tinggi.',
            'dokumen' => UploadedFile::fake()->create('surat-sakit.pdf', 100, 'application/pdf'),
        ])->assertCreated()
            ->assertJsonPath('pengajuan_izin.jenis', 'sakit');

        $this->assertDatabaseHas('dokumen_izin', [
            'nama_asli' => 'surat-sakit.pdf',
            'tipe_mime' => 'application/pdf',
        ]);

        $dokumen = DokumenIzin::query()->where('nama_asli', 'surat-sakit.pdf')->firstOrFail();
        Storage::disk('private')->assertExists($dokumen->path);
        $daftar = $this->getJson('/api/mobile/pengajuan-izin', [
            'Authorization' => 'Bearer '.$token,
        ])->assertOk();
        $url = $daftar->json('data.0.dokumen.0.url');
        $this->get($url, ['Authorization' => 'Bearer '.$token])->assertOk();
        $this->get($url, ['Authorization' => 'Bearer invalid-token'])->assertUnauthorized();
    }

    public function test_reset_kata_sandi_mobile_mengirim_link_yang_dapat_digunakan_di_web(): void
    {
        Notification::fake();
        $murid = $this->buatMurid()['murid'];
        $pengguna = $murid->pengguna;

        $this->postJson('/api/mobile/autentikasi/reset-kata-sandi', [
            'email' => $pengguna->email,
        ])->assertOk();

        Notification::assertSentTo($pengguna, ResetPassword::class);
        $notifikasi = Notification::sent($pengguna, ResetPassword::class)->first();
        $this->get(route('password.reset', [
            'token' => $notifikasi->token,
            'email' => $pengguna->email,
        ]))->assertOk();

        $this->post(route('password.update'), [
            'token' => $notifikasi->token,
            'email' => $pengguna->email,
            'password' => 'kata-sandi-baru',
            'password_confirmation' => 'kata-sandi-baru',
        ])->assertOk();

        $this->assertTrue(Hash::check('kata-sandi-baru', $pengguna->fresh()->kata_sandi));
    }

    private function buatMurid(): array
    {
        $kelas = Kelas::create([
            'nama_kelas' => 'X-MIPA-1',
            'tingkat' => 'X',
            'jurusan' => 'MIPA',
        ]);

        $mapel = MataPelajaran::create([
            'kode_mapel' => 'MAT-01',
            'nama_mapel' => 'Matematika Wajib',
            'deskripsi' => 'Pelajaran matematika',
        ]);

        $lokasi = LokasiSekolah::create([
            'nama' => 'Sekolah',
            'latitude' => -6.2,
            'longitude' => 106.816666,
            'radius_meter' => 100,
            'aktif' => true,
        ]);

        $penggunaGuru = Pengguna::create([
            'nama' => 'Guru Pengampu Test',
            'email' => 'guru.pengampu@example.test',
            'kata_sandi' => Hash::make('password'),
            'peran' => 'guru',
            'status' => 'aktif',
        ]);

        $guru = Guru::create([
            'id_pengguna' => $penggunaGuru->id,
            'nip' => 'G-TEST-001',
            'aktif' => true,
        ]);

        $hariMap = [
            0 => 'minggu',
            1 => 'senin',
            2 => 'selasa',
            3 => 'rabu',
            4 => 'kamis',
            5 => 'jumat',
            6 => 'sabtu',
        ];
        $hariIni = $hariMap[now()->dayOfWeek] ?? 'senin';

        $jadwal = JadwalPelajaran::create([
            'id_mata_pelajaran' => $mapel->id,
            'id_kelas' => $kelas->id,
            'nip_guru' => $guru->nip,
            'id_lokasi_sekolah' => $lokasi->id,
            'hari' => $hariIni,
            'jam_mulai' => now()->subMinutes(10)->format('H:i:s'),
            'jam_selesai' => now()->addMinutes(60)->format('H:i:s'),
            'toleransi_terlambat_menit' => 15,
            'ruangan' => 'R-101',
            'aktif' => true,
        ]);

        $penggunaMurid = Pengguna::create([
            'nama' => 'Murid Test',
            'email' => 'murid.test@example.test',
            'kata_sandi' => Hash::make('password'),
            'peran' => 'murid',
            'status' => 'aktif',
        ]);

        $murid = Murid::create([
            'id_pengguna' => $penggunaMurid->id,
            'id_kelas' => $kelas->id,
            'nis' => '20261001',
            'nisn' => '0098765432',
            'jenis_kelamin' => 'L',
        ]);

        return [
            'murid' => $murid,
            'jadwal' => $jadwal,
            'guru' => $guru,
            'lokasi' => $lokasi,
        ];
    }

    private function masuk(Murid $murid): string
    {
        return $this->postJson('/api/mobile/autentikasi/masuk', [
            'email' => $murid->pengguna->email,
            'kata_sandi' => 'password',
            'id_perangkat' => 'perangkat-1',
        ])->json('token');
    }
}

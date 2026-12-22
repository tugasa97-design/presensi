<?php

namespace Tests\Feature;

use App\Models\Guru;
use App\Models\JadwalPelajaran;
use App\Models\Murid;
use App\Models\Pengguna;
use App\Support\PresensiFormatter;
use Database\Seeders\PresensiDemoSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class NaturalPrimaryKeyTest extends TestCase
{
    use RefreshDatabase;

    public function test_nis_dan_nip_menjadi_primary_key_string_tanpa_kolom_id(): void
    {
        $murid = new Murid();
        $guru = new Guru();

        $this->assertSame('nis', $murid->getKeyName());
        $this->assertSame('string', $murid->getKeyType());
        $this->assertFalse($murid->getIncrementing());
        $this->assertFalse(Schema::hasColumn('murid', 'id'));

        $this->assertSame('nip', $guru->getKeyName());
        $this->assertSame('string', $guru->getKeyType());
        $this->assertFalse($guru->getIncrementing());
        $this->assertFalse(Schema::hasColumn('guru', 'id'));

        $this->assertTrue(Schema::hasColumn('presensi', 'nis_murid'));
        $this->assertTrue(Schema::hasColumn('pengajuan_izin', 'nis_murid'));
        $this->assertTrue(Schema::hasColumn('jadwal_pelajaran', 'nip_guru'));
        $this->assertTrue(Schema::hasColumn('sesi_presensi', 'nip_guru'));
    }

    public function test_relasi_natural_key_dan_perubahan_nis_nip_mengalir_ke_foreign_key(): void
    {
        $this->seed(PresensiDemoSeeder::class);

        $murid = Murid::query()->where('nis', '20261004')->firstOrFail();
        $guru = Guru::query()->where('nip', '198501012010011001')->firstOrFail();
        $jadwal = JadwalPelajaran::query()->where('nip_guru', $guru->nip)->firstOrFail();

        $this->assertSame($murid->nis, $murid->presensi()->firstOrFail()->murid->nis);
        $this->assertSame($murid->nis, $murid->pengajuanIzin()->firstOrFail()->murid->nis);
        $this->assertSame($guru->nip, $jadwal->guru->nip);
        $this->assertTrue($guru->sesiPresensi()->exists());
        $this->assertTrue($guru->presensi()->exists());

        $oldNis = $murid->nis;
        $newNis = 'TEST-NIS-20261004';
        $murid->nis = $newNis;
        $murid->save();

        $this->assertDatabaseHas('presensi', ['nis_murid' => $newNis]);
        $this->assertDatabaseHas('pengajuan_izin', ['nis_murid' => $newNis]);
        $this->assertDatabaseMissing('presensi', ['nis_murid' => $oldNis]);
        $this->assertDatabaseMissing('pengajuan_izin', ['nis_murid' => $oldNis]);

        $oldNip = $guru->nip;
        $newNip = 'TEST-NIP-19850101';
        $guru->nip = $newNip;
        $guru->save();

        $this->assertDatabaseHas('jadwal_pelajaran', ['nip_guru' => $newNip]);
        $this->assertDatabaseHas('sesi_presensi', ['nip_guru' => $newNip]);
        $this->assertDatabaseMissing('jadwal_pelajaran', ['nip_guru' => $oldNip]);
        $this->assertDatabaseMissing('sesi_presensi', ['nip_guru' => $oldNip]);

        $admin = Pengguna::query()->where('peran', 'admin')->firstOrFail();
        $this->actingAs($admin)->get(route('admin.murid.edit', $murid))->assertOk();
        $this->actingAs($admin)->get(route('admin.guru.edit', $guru))->assertOk();
    }

    public function test_json_profil_mengirim_nis_dan_nip_tanpa_id_murid_atau_guru(): void
    {
        $this->seed(PresensiDemoSeeder::class);

        $murid = Murid::query()->where('nis', '20261001')->firstOrFail();
        $guru = Guru::query()->where('nip', '198501012010011001')->firstOrFail();

        $profilMurid = PresensiFormatter::pengguna($murid->pengguna->load('murid.kelas'));
        $profilGuru = PresensiFormatter::pengguna($guru->pengguna->load('guru'));

        $this->assertSame($murid->nis, $profilMurid['murid']['nis']);
        $this->assertArrayNotHasKey('id', $profilMurid['murid']);
        $this->assertSame($guru->nip, $profilGuru['guru']['nip']);
        $this->assertArrayNotHasKey('id', $profilGuru['guru']);
    }
}

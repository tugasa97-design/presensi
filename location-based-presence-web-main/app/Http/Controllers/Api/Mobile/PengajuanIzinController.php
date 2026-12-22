<?php

namespace App\Http\Controllers\Api\Mobile;

use App\Http\Controllers\Controller;
use App\Models\DokumenIzin;
use App\Models\JadwalPelajaran;
use App\Models\PengajuanIzin;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\ValidationException;

class PengajuanIzinController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $murid = $request->user()->murid;

        $items = PengajuanIzin::query()
            ->with(['dokumen', 'jadwalPelajaran.mataPelajaran', 'jadwalPelajaran.guru.pengguna'])
            ->where('nis_murid', $murid?->nis)
            ->latest('dibuat_pada')
            ->get()
            ->map(fn (PengajuanIzin $pengajuan) => [
                'id' => $pengajuan->id,
                'jenis' => $pengajuan->jenis,
                'tanggal_mulai' => $pengajuan->tanggal_mulai->toDateString(),
                'tanggal_selesai' => $pengajuan->tanggal_selesai->toDateString(),
                'alasan' => $pengajuan->alasan,
                'status' => $pengajuan->status,
                'alasan_penolakan' => $pengajuan->alasan_penolakan,
                'mata_pelajaran' => $pengajuan->jadwalPelajaran?->mataPelajaran ? [
                    'id' => $pengajuan->jadwalPelajaran->mataPelajaran->id,
                    'nama' => $pengajuan->jadwalPelajaran->mataPelajaran->nama_mapel,
                ] : null,
                'dokumen' => $pengajuan->dokumen->map(fn ($dokumen) => [
                    'id' => $dokumen->id,
                    'nama_asli' => $dokumen->nama_asli,
                    'path' => $dokumen->path,
                    'url' => route('mobile.pengajuan-izin.dokumen', [$pengajuan->id, $dokumen->id]),
                ]),
            ]);

        return response()->json(['data' => $items]);
    }

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'id_jadwal_pelajaran' => ['nullable', 'integer', 'exists:jadwal_pelajaran,id'],
            'jenis' => ['required', 'in:izin,sakit'],
            'tanggal_mulai' => ['required', 'date'],
            'tanggal_selesai' => ['required', 'date', 'after_or_equal:tanggal_mulai'],
            'alasan' => ['required', 'string', 'max:2000'],
            'dokumen' => ['nullable', 'file', 'mimes:pdf,jpg,jpeg,png', 'max:4096'],
        ]);

        $murid = $request->user()->murid;

        if (! $murid) {
            return response()->json(['pesan' => 'Akun bukan murid.'], 403);
        }

        if (! empty($data['id_jadwal_pelajaran'])) {
            $jadwal = JadwalPelajaran::query()->findOrFail($data['id_jadwal_pelajaran']);
            if (! $jadwal->aktif || (int) $jadwal->id_kelas !== (int) $murid->id_kelas) {
                throw ValidationException::withMessages([
                    'id_jadwal_pelajaran' => 'Jadwal harus aktif dan berasal dari kelas Anda.',
                ]);
            }
        }

        $pengajuan = PengajuanIzin::create([
            'id_pengguna' => $request->user()->id,
            'nis_murid' => $murid->nis,
            'id_jadwal_pelajaran' => $data['id_jadwal_pelajaran'] ?? null,
            'jenis' => $data['jenis'],
            'tanggal_mulai' => $data['tanggal_mulai'],
            'tanggal_selesai' => $data['tanggal_selesai'],
            'alasan' => $data['alasan'],
            'status' => 'menunggu',
        ]);

        if ($request->hasFile('dokumen')) {
            $file = $request->file('dokumen');
            $path = $file->store('dokumen-izin', 'private');
            $pengajuan->dokumen()->create([
                'disk' => 'private',
                'path' => $path,
                'nama_asli' => $file->getClientOriginalName(),
                'tipe_mime' => $file->getMimeType(),
                'ukuran' => $file->getSize() ?: 0,
            ]);
        }

        return response()->json([
            'pesan' => 'Pengajuan izin/sakit berhasil dikirim.',
            'pengajuan_izin' => $pengajuan->load(['dokumen', 'jadwalPelajaran.mataPelajaran']),
        ], 201);
    }

    public function download(Request $request, PengajuanIzin $pengajuanIzin, DokumenIzin $dokumenIzin)
    {
        abort_unless($pengajuanIzin->nis_murid === $request->user()->murid?->nis, 404);
        abort_unless($dokumenIzin->id_pengajuan_izin === $pengajuanIzin->id, 404);
        abort_unless(Storage::disk($dokumenIzin->disk)->exists($dokumenIzin->path), 404);

        return Storage::disk($dokumenIzin->disk)->download($dokumenIzin->path, $dokumenIzin->nama_asli);
    }
}

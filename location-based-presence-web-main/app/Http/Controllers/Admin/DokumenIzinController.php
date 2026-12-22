<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\DokumenIzin;
use App\Models\JadwalPelajaran;
use App\Models\PengajuanIzin;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\StreamedResponse;

class DokumenIzinController extends Controller
{
    public function download(Request $request, PengajuanIzin $pengajuanIzin, DokumenIzin $dokumenIzin): StreamedResponse
    {
        abort_unless($dokumenIzin->id_pengajuan_izin === $pengajuanIzin->id, 404);

        $user = $request->user();
        if ($user->adalahGuru()) {
            $kelasGuru = JadwalPelajaran::query()
                ->where('nip_guru', $user->guru?->nip)
                ->pluck('id_kelas');
            abort_unless($kelasGuru->contains($pengajuanIzin->murid?->id_kelas), 403);
        }

        abort_unless(Storage::disk($dokumenIzin->disk)->exists($dokumenIzin->path), 404);

        return Storage::disk($dokumenIzin->disk)->download($dokumenIzin->path, $dokumenIzin->nama_asli);
    }
}

<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('presensi', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('id_pengguna')->constrained('pengguna')->cascadeOnDelete();
            $table->string('nis_murid', 50);
            $table->foreign('nis_murid')->references('nis')->on('murid')->cascadeOnDelete()->cascadeOnUpdate();
            $table->foreignId('id_jadwal_pelajaran')->constrained('jadwal_pelajaran')->cascadeOnDelete();
            $table->foreignId('id_sesi_presensi')->nullable()->constrained('sesi_presensi')->nullOnDelete();
            $table->foreignId('id_lokasi_sekolah')->nullable()->constrained('lokasi_sekolah')->nullOnDelete();
            $table->date('tanggal_presensi');
            $table->timestamp('waktu_presensi')->nullable();
            $table->string('status')->default('hadir');
            $table->string('metode')->default('qr_lokasi');
            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();
            $table->unsignedInteger('akurasi')->nullable();
            $table->unsignedInteger('jarak_meter')->nullable();
            $table->boolean('terdeteksi_lokasi_palsu')->default(false);
            $table->string('id_perangkat')->nullable();
            $table->text('catatan')->nullable();
            $table->foreignId('id_pengoreksi')->nullable()->constrained('pengguna')->nullOnDelete();
            $table->text('alasan_koreksi')->nullable();
            $table->timestamp('dibuat_pada')->nullable();
            $table->timestamp('diubah_pada')->nullable();

            $table->unique(['nis_murid', 'id_jadwal_pelajaran', 'tanggal_presensi'], 'murid_jadwal_tanggal_unik');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('presensi');
    }
};

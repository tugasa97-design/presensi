<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Reset Kata Sandi - Presensi Murid</title>
    @vite(['resources/css/app.css', 'resources/js/app.js'])
</head>
<body class="min-h-screen bg-slate-100 px-4 py-10 text-slate-900">
    <main class="mx-auto max-w-md rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
        <h1 class="text-xl font-bold">Buat kata sandi baru</h1>
        <p class="mt-2 text-sm text-slate-600">Masukkan kata sandi baru untuk akun presensi murid.</p>

        @if (session('status'))
            <p class="mt-4 rounded-md bg-emerald-50 p-3 text-sm text-emerald-800">{{ session('status') }}</p>
        @endif

        @if ($errors->any())
            <div class="mt-4 rounded-md bg-rose-50 p-3 text-sm text-rose-800">
                @foreach ($errors->all() as $error)
                    <p>{{ $error }}</p>
                @endforeach
            </div>
        @endif

        <form method="post" action="{{ route('password.update') }}" class="mt-5 space-y-4">
            @csrf
            <input type="hidden" name="token" value="{{ $token }}">
            <label class="block text-sm font-medium">Email
                <input name="email" type="email" required autocomplete="email" value="{{ old('email', $email) }}" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2">
            </label>
            <label class="block text-sm font-medium">Kata sandi baru
                <input name="password" type="password" required minlength="8" autocomplete="new-password" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2">
            </label>
            <label class="block text-sm font-medium">Ulangi kata sandi baru
                <input name="password_confirmation" type="password" required minlength="8" autocomplete="new-password" class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2">
            </label>
            <button class="w-full rounded-md bg-teal-700 px-4 py-2.5 text-sm font-bold text-white">Simpan kata sandi</button>
        </form>
    </main>
</body>
</html>

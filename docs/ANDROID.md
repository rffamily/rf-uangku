# Membangun APK di GitHub

APK adalah pembungkus TWA yang membuka `https://rf-uangku.vercel.app`, jadi fitur web
ikut terbarui tanpa memasang ulang APK. APK hanya perlu dibangun ulang bila ikon, nama,
atau pengaturan Android berubah. Semua dilakukan di server GitHub (workflow `Build APK`),
cukup dari HP.

## Sekali saja: simpan kunci tanda tangan lama sebagai secret

Pakai **keystore yang sama** dengan APK lama (dari paket PWABuilder: `signing.keystore` dan
`signing-key-info.txt`) agar APK baru bisa menimpa yang lama dan `assetlinks.json` tetap cocok.

1. Buka `https://rf-uangku.vercel.app/keystore-base64.html`, pilih `signing.keystore`,
   lalu **Salin teks Base64** (berkas tidak dikirim ke mana pun).
2. GitHub → repo → **Settings → Secrets and variables → Actions → New repository secret**.
   Buat empat secret:

| Nama | Isi |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | teks Base64 dari langkah 1 |
| `ANDROID_KEYSTORE_PASSWORD` | *Key store password* dari `signing-key-info.txt` |
| `ANDROID_KEY_ALIAS` | *Key alias* dari `signing-key-info.txt` |
| `ANDROID_KEY_PASSWORD` | *Key password* dari `signing-key-info.txt` (kosongkan bila sama dengan store password: isi saja dengan nilai yang sama) |

## Membangun

**Actions → Build APK → Run workflow** (pilih branch `main`). Sekitar 2 menit kemudian:
- APK muncul di **Releases** (nama `rf-uangku.apk`), dan
- salinan di **Artifacts** pada halaman run (disimpan 30 hari).

Unduh `rf-uangku.apk` dari Releases di HP lalu pasang (izinkan "pasang dari sumber ini").
Versi (`versionCode`) naik otomatis tiap build.

## Tanpa secret kunci
Workflow tetap jalan memakai kunci sementara, tetapi hasilnya hanya tersedia di Artifacts
(tidak dirilis), dan karena tanda tangannya tidak cocok dengan `assetlinks.json`, aplikasi
menampilkan bilah alamat browser. Pakai ini hanya untuk uji coba.

## Bila keystore lama hilang
Tidak bisa menimpa APK lama; pasang sebagai aplikasi baru (hapus yang lama dulu). Buat
keystore baru (`keytool -genkeypair ...`), simpan sebagai secret di atas, dan tambahkan
sidik jari SHA-256 barunya ke `public/.well-known/assetlinks.json` (log build menampilkannya).
Data aplikasi ada di penyimpanan browser untuk alamat web ini, jadi tetap unduh backup JSON
sebelum menghapus aplikasi lama.

## Catatan
- Notifikasi push dari Supabase tetap bekerja di APK (notifikasi didelegasikan ke Chrome).
- Jangan commit keystore atau `signing-key-info.txt` ke repositori.

## Aplikasi native (Capacitor) — `Build APK Native`

APK terpisah (ID `com.rf_uangku.app`) yang membundel seluruh web di dalamnya. Selain empat
secret kunci di atas, tambahkan dua secret agar sinkronisasi Supabase aktif:

| Nama | Isi |
| --- | --- |
| `SUPABASE_URL` | Project URL Supabase (sama dengan `VITE_SUPABASE_URL` di Vercel) |
| `SUPABASE_ANON_KEY` | anon public key (sama dengan `VITE_SUPABASE_ANON_KEY` di Vercel; bukan `service_role`) |

Di Supabase → **Authentication → URL Configuration → Redirect URLs**, tambahkan `rfuangku://auth`
agar login Google bisa kembali ke aplikasi. Data aplikasi native terpisah dari versi web/TWA;
samakan lewat sinkronisasi atau backup JSON.

## Aplikasi native Flutter — `Build APK Flutter`

APK Flutter murni dengan ID `app.rf_uangku` (berdampingan dengan `com.rf_uangku.app`), versi
`1.4.0+1` di `flutter/pubspec.yaml`, terpisah dari versi web. Sumber ada di folder `flutter/`,
dibangun oleh `.github/workflows/flutter.yml` dengan secret yang sama seperti bagian Capacitor:
empat secret kunci tanda tangan + `SUPABASE_URL` + `SUPABASE_ANON_KEY`.

Isi APK ini mencakup dashboard, transaksi, rencana (budget, berulang, target, hutang, KPR),
laporan PDF/CSV, impor CSV, foto struk, AI Groq, PIN/biometrik, backup JSON terenkripsi,
sinkronisasi Supabase Google, notifikasi bank, notifikasi pengingat, dan lima widget layar utama
(saldo, ringkas, rekening, tren, jatuh tempo). Widget memakai `SharedPreferences` `rf_widget`
dengan kunci `hidden` yang sama dengan aplikasi native sebelumnya.

Cara rilis: **Actions → Build APK Flutter → Run workflow** (branch `main`). Workflow menjalankan
`flutter analyze`, `flutter test`, membangun APK universal dan arm64, memverifikasi tanda tangan
terhadap keystore rilis, lalu menerbitkan `rf-uangku-flutter.apk`,
`rf-uangku-flutter-arm64.apk`, dan `SHA256SUMS.txt` di Releases dengan tag
`flutter-v<versi>-<nomor run>`. Bila secret kunci belum diisi, hasil hanya menjadi artifact uji
coba dan tidak dirilis.

Data lokal lama tidak direset atau dimigrasi secara destruktif. Untuk memindahkan data dari web
atau APK lama, pakai sinkronisasi Supabase atau backup JSON. Sinkronisasi tetap kompatibel mundur:
klien lama yang tidak mengenal field baru tidak menghapus data baru di server.

### Status rilis

Rilis terbaru: `flutter-v1.4.3-6`, versi `1.4.3+4`, ID `app.rf_uangku`. Rilis ini mencakup
perbaikan biometrik (`FlutterFragmentActivity`, pengecekan ketersediaan sidik jari, pesan
kesalahan yang jelas), perapian UI beranda (kartu saldo, aksi cepat, ringkasan, tarik untuk
memuat ulang, tooltip grafik), dan tautan kartu notifikasi bank ke tab Pengaturan.

- Release: https://github.com/rffamily/rf-uangku/releases/tag/flutter-v1.4.3-6
- CI `Build APK Flutter` (success): https://github.com/rffamily/rf-uangku/actions/runs/52632917630
- `rf-uangku-flutter.apk` (universal): `7ca0eaa1e5f167387846a5bae4643a538f5744e480d8d0de0858150ff070684e`
- `rf-uangku-flutter-arm64.apk`: `c1cbe39681b0f631cd0012ab268b78ec6c17958f079f5e50100280d7085aa33f`
- Sidik jari sertifikat signing kedua APK (terverifikasi cocok dengan keystore rilis dan
  `public/.well-known/assetlinks.json`):
  `0D:86:32:FB:77:D4:C2:F4:78:7D:EE:F4:C1:C0:57:9B:F6:6A:9E:09:C9:0C:8A:6C:65:13:BF:1D:C0:57:28:58`

`SHA256SUMS.txt` tersedia di halaman release yang sama. Rilis sebelumnya:
`flutter-v1.4.2-5` (https://github.com/rffamily/rf-uangku/releases/tag/flutter-v1.4.2-5)
dan `flutter-v1.4.1-4` (https://github.com/rffamily/rf-uangku/releases/tag/flutter-v1.4.1-4).

# RF Uangku Flutter: keputusan arsitektur

Dokumen ini menetapkan batas antara aplikasi Flutter baru dan web PWA yang sudah ada.
Versi web, `sw.js`, `changelog.json`, `APP_VERSION`, `package.json`, dan alur deploy web tidak disentuh.

## Keputusan utama

1. **Paket dan identitas.** `app.rf_uangku`, nama tampilan "RF Uangku". Berdampingan dengan APK Capacitor `com.rf_uangku.app`, bukan penimpaan. Data antar aplikasi disamakan lewat Supabase atau backup JSON.
2. **Penyimpanan lokal.** SQLite (`sqflite`) menyimpan tabel dengan nama dan kolom JSON yang sama dengan Dexie di web: `accounts`, `categories`, `transactions`, `budgets`, `recurringTransactions`, `transfers`, `goals`, `goalContributions`, `debts`, `debtPayments`, `favorites`, `receipts`, `kprSimulations`, `trash`, `syncState`, `settings`. Tidak ada migrasi destruktif. Versi skema lokal dimulai dari 1 dan hanya `CREATE TABLE IF NOT EXISTS`.
3. **Kompatibilitas data lama.** Format record mengikuti `src/types/index.ts` dan backup JSON web versi 1 sampai 8. Impor backup JSON lama menambah atau memperbarui record berdasarkan ID tanpa menghapus data yang tidak ada di berkas backup. Tidak ada reset lokal otomatis.
4. **Sinkronisasi Supabase.** Memakai endpoint dan skema yang sama persis: `sync_records` dengan `record_key = "<table>|<id>"`, `data jsonb`, `deleted boolean`, `client_ts bigint`, `server_ts timestamptz`. Autentikasi Google memakai REST Supabase Auth (`/auth/v1/authorize`, `/auth/v1/user`, `/auth/v1/token`, `/auth/v1/logout`) dengan Custom Tab atau browser sistem dan deep link `rfuangku://auth` (sama dengan APK Capacitor). Hanya kunci anon/publishable yang dibundel dari secret GitHub Actions, bukan service_role.
5. **Kompatibilitas mundur sinkron.** Klien lama yang tidak mengirim field baru tidak boleh menghapus data baru. aturan: `client_ts` monoton per record, konflik versi terbaru menang, tombstone hanya dibuat bila record benar-benar hilang secara lokal, dan `data` baru disimpan apa adanya di `jsonb` tanpa validasi kolom tambahan yang memaksa klien lama menimpa. `sync_records_guard` di server sudah menolak `client_ts` mundur. Semua field baru bersifat opsional dan dibaca dengan fallback.
6. **Sinkron pertama.** Perangkat baru dengan cursor kosong mendahulukan cloud untuk ID yang sama, lalu mengunggah record lokal yang belum ada di cloud. Ini mencegah data bawaan menimpa perubahan cloud, sama seperti web.
7. **Pengaturan lokal.** PIN, API key Groq, tema, profil, dan preferensi notifikasi tetap di perangkat dan tidak ikut `sync_records`, sesuai perilaku web.
8. **Keamanan.** PIN disimpan sebagai hash salted di `settings`, bukan plaintext. Biometrik memakai `local_auth` hanya untuk membuka tampilan, bukan enkripsi database. Rahasia tidak pernah ditulis ke repo, log, atau chat.
9. **Native Android.** Widget layar utama, pengingat lokal, penerima notifikasi bank, dan konfigurasi tautan aplikasi memakai `android/app/src/main` Flutter. Kode widget di-port dari `android-native-patch/java` ke package `app.rf_uangku` dengan SharedPreferences `rf_widget` yang sama, sehingga lockdown/penyembunyian saldo dan format data tetap kompatibel.
10. **Rilis.** Workflow baru `.github/workflows/flutter.yml` membangun dua APK (`apk --split-per-abi` untuk arm64 dan universal), menandatangani dengan `ANDROID_KEYSTORE_BASE64` dan secret kunci yang sudah ada, menerbitkan keduanya ke GitHub Releases, serta menuliskan SHA-256. Workflow web (`ci.yml`, `android.yml`, `native.yml`) tidak diubah.

## Design Read (antislop)

Reading this as: aplikasi keuangan pribadi untuk pengguna Android Indonesia, dalam bahasa visual yang tenang dan tegas seperti buku kas rapi, dial **ENERGY 1 / RHYTHM 2 / MOTION 1**.

| Keputusan | Alasan satu baris |
| --- | --- |
| Palet hijau hutan (#065F46) sebagai aksi utama, merah (#BE123C) untuk pengeluaran, biru (#0369A1) untuk pemasukan | Tiga warna bermakna sesuai buku kas, bukan gradasi dekoratif |
| Latar krem netral terang (#F7F8F5) dan biru arang gelap (#0F172A) | Kontras tinggi untuk angka dan teks di siang serta malam hari |
| Tipografi sans sistem dengan tabular figures untuk nominal | Angka sejajar saat dibaca berurutan, tanpa font dekoratif |
| Daftar transaksi dan ringkasan angka sebagai fokus, tanpa kartu metrik empat kotak | Fokus pada keputusan pengguna: melihat saldo dan mencatat uang |
| Bottom navigation 5 tujuan nyata dengan label teks | Satu jempol menjangkau semua halaman, tidak ada menu tersembunyi |
| Radius 12 dp untuk permukaan, 8 dp untuk input, 999 dp hanya untuk chip status | Memisahkan permukaan, input, dan status tanpa membuat semuanya pil |
| Gerak hanya perpindahan tab dan umpan balik tekan | Motion 1, tanpa animasi dekoratif |
| Tidak ada emoji dekoratif, tidak ada em dash | Teks natural Bahasa Indonesia yang konsisten |

Kontras teks diverifikasi dengan formula WCAG 2.x pada `test/theme_contrast_test.dart` untuk kedua tema.

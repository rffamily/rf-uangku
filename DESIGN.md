# Arah desain RF Uangku

Dial: ENERGY 2 / RHYTHM 2 / MOTION 1

Design Read: aplikasi keuangan pribadi untuk keluarga sendiri, gaya permukaan datar berwarna dengan lapisan kaca hanya untuk navigasi dan dialog, bekerja offline.

## Alasan keputusan (satu baris per keputusan)

- **Warna fungsi.** Pemilik menyetujui palet di atas batas 2-3 warna (pengecualian R-29). Satu warna per fungsi supaya mata menemukan jenis informasi tanpa membaca: hijau = pemasukan/saldo, rose = pengeluaran/anggaran/utang, sky = rekening/arus kas, amber = tagihan/peringatan, violet = target/KPR/insight. Warna kategori buatan pengguna bebas.
- **Latar halaman.** Satu aksen per bagian aplikasi (hijau Dashboard, biru Transaksi, ungu Rencana, kuning Laporan, teal Pengaturan) lewat `--accent` dan `data-section`; ini motif identitas: warna menandai di mana pengguna berada. Hanya satu aksen yang tampil sekaligus.
- **Kaca (blur).** Hanya Topbar, navigasi bawah, dialog, dan prompt PWA yang melayang di atas konten; kartu data datar agar angka terbaca dan batas 1-2 elemen kaca terjaga.
- **Bayangan.** Hanya lapisan melayang (nav, dialog, toast) yang punya bayangan sebagai penanda elevasi; kartu hanya garis tepi tipis.
- **Radius.** Navigasi berbentuk pil (target sentuh besar), kartu data `rounded-2xl`, kontrol form `rounded-xl`; variasi menandai hierarki.
- **Hierarki kartu.** Tiga tingkat: kartu saldo hijau pekat (fokus utama dashboard), kartu berwarna fungsi, kartu netral untuk daftar panjang.
- **Tipografi.** Font sistem: tanpa unduhan font, cepat dan tetap berfungsi offline. `tabular-nums` di seluruh isi supaya digit nominal rupiah sejajar.
- **Ikon.** Lucide dipakai karena sudah ada di seluruh aplikasi dan konsisten; ikon bergaya AI (percikan, tongkat sihir, robot) diganti ikon yang menjelaskan fungsi: struk untuk catat transaksi, pesan untuk chat, lampu untuk insight, label untuk kategori.
- **Gerak.** Hanya indikator loading; semua gerak berhenti di bawah `prefers-reduced-motion`.
- **Kontras.** Teks sekunder minimal `slate-500` di tema terang (4,5:1 di atas putih) dan `slate-400` di tema gelap; teks di kartu saldo memakai emerald-50 di atas emerald-700.
- **Fokus.** Semua kontrol punya penanda fokus 2px hijau (`:focus-visible`); field memakai border dan ring hijau penuh.
- **Teks.** Tidak memakai em dash; tanda baca diganti titik dua, koma, atau titik.

## Identitas warna per bagian (motif utama)

- **Navigasi.** Tiap menu punya warna tetap yang sama di bilah bawah, sidebar, dan aksen latar halaman. Alasan: pengguna HP berpindah halaman terus; warna adalah petunjuk lokasi tercepat. Ikon tidak aktif berwarna, label tetap slate tua untuk kontras.
- **Transaksi.** Kartu bertint hijau (masuk) atau rose (keluar) dan nominal dalam chip berwarna. Alasan: arah uang terbaca dari jauh, bukan hanya dari tanda plus/minus.
- **Kartu saldo.** Tiga chip kecil (hijau, rose, sky) untuk masuk, keluar, selisih. Alasan: tiga angka berbeda arti harus dapat dibedakan tanpa membaca label.
- **Pengaturan.** Chip ikon tiap grup berwarna bergilir. Alasan: daftar panjang lebih mudah dipindai dengan penanda warna.

## Kontrol mengikuti warna bagian

- **Tombol utama, chip terpilih, tombol tambah mengambang, tab Rencana.** Memakai warna bagian lewat `--accent-*`. Terang: latar 700 dengan teks putih (kontras 5:1 atau lebih). Gelap: latar 400 dengan teks hampir hitam, karena putih di atas hijau muda tidak terbaca.
- **Judul bilah atas** memakai warna bagian supaya lokasi terbaca dari judul.
- **Teks kecil.** Ukuran terkecil 11px (tidak ada lagi 10px). Teks bermakna yang lebih kecil dari itu tidak dipakai.
- **Area sentuh.** Tombol ikon 36px diperluas ke 44px dengan area sentuh tak terlihat (`hit-44`); tombol kecil lain dibesarkan.
- **Grafik.** Gaya tooltip satu sumber (`chartTheme.ts`); warna grafik KPR memakai warna masuk/keluar yang sama dengan arus kas.

## Perbaikan audit 002

- **Tombol tambah mengambang** menepi saat menggulir ke bawah dan muncul lagi saat menggulir ke atas atau di dekat puncak halaman, supaya tidak menutupi nominal dan tombol ubah.
- **Filter Transaksi di HP** dilipat: hanya Cari yang selalu tampil, sisanya di balik tombol "Filter lainnya" dengan jumlah filter aktif; di layar lebar tetap terbuka.
- **Bilah atas** menampilkan nama aplikasi (berwarna bagian) dan tanggal; judul halaman hanya satu, di dalam halaman.
- **Label kecil di atas judul** mengikuti warna bagian.
- **Budget** memakai warna bagian Rencana (ungu): rose hanya untuk pengeluaran dan utang, supaya anggaran kosong tidak terbaca sebagai peringatan.
- **Kartu saldo.** Chip Masuk/Keluar/Selisih berlatar gelap transparan dengan label berwarna terang (hijau, rose, biru muda); dekorasi lingkaran dihapus karena tidak melayani fungsi.
- **Pengaturan.** Ikon kartu statistik berwarna per jenis.
- **Laporan.** Ikon kategori pada rincian versi HP, dan kartu ringkasan bertint (hijau, rose, biru).

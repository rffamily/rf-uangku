# Arah desain RF Uangku

Dial: ENERGY 2 / RHYTHM 2 / MOTION 1

Design Read: aplikasi keuangan pribadi untuk keluarga sendiri, gaya permukaan datar berwarna dengan lapisan kaca hanya untuk navigasi dan dialog, bekerja offline.

## Alasan keputusan (satu baris per keputusan)

- **Warna fungsi.** Pemilik menyetujui palet di atas batas 2-3 warna (pengecualian R-29). Satu warna per fungsi supaya mata menemukan jenis informasi tanpa membaca: hijau = pemasukan/saldo, rose = pengeluaran/anggaran/utang, sky = rekening/arus kas, amber = tagihan/peringatan, violet = target/KPR/insight. Warna kategori buatan pengguna bebas.
- **Latar halaman.** Satu aksen hijau di pojok kiri atas, karena hijau adalah identitas "uang bertambah"; warna lain ada di kartu, bukan di latar.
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

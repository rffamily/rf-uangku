# RF Uangku (Flutter)

Aplikasi Android native untuk RF Uangku dengan ID `app.rf_uangku`, berdampingan dengan APK
TWA (`com.rf_uangku.twa`) dan APK Capacitor (`com.rf_uangku.app`). Versi web tidak diubah
oleh proyek ini.

Keputusan arsitektur, batas data, dan Design Read ada di [ARCHITECTURE.md](ARCHITECTURE.md).
Panduan secret, rilis, dan checksum ada di [../docs/ANDROID.md](../docs/ANDROID.md).

## Perintah lokal

```bash
flutter pub get
flutter analyze --no-pub --no-fatal-infos
flutter test
flutter build apk --release
flutter build apk --release --split-per-abi
```

Untuk membangun APK dengan kunci rilis secara lokal, simpan keystore di
`android/app/signing.keystore` lalu buat `android/key.properties` (keduanya diabaikan git):

```text
storeFile=signing.keystore
storePassword=...
keyAlias=...
keyPassword=...
```

Tanpa `key.properties`, Gradle memakai kunci debug agar build lokal tetap bisa diuji.
Jangan menulis password atau token ke repositori.

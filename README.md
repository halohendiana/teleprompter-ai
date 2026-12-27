# Teleprompter

Aplikasi teleprompter untuk iPhone (iOS 17 ke atas, dirancang untuk iPhone 15).

- **Rekam**: naskah tampil di atas gambar kamera, dekat lensa. Teks mengikuti ucapan sambil merekam, dan video tersimpan di Foto.
- **Melayang**: naskah tampil di jendela Picture in Picture di atas aplikasi lain.
- Tempel naskah, ubah ukuran teks (tombol, penggeser, atau cubit), potret dan lanskap.
- Ketuk kata untuk melompat, geser untuk memindahkan teks.

## Memasang di iPhone

Perlu Mac dengan Xcode 16 atau lebih baru dan kabel USB.

1. Buka `Teleprompter.xcodeproj` di Xcode.
2. Pilih target **Teleprompter**, tab **Signing & Capabilities**, lalu pilih Apple ID Anda di **Team**. Bila Xcode menolak bundle identifier, ganti dengan nama yang unik.
3. Sambungkan iPhone. Aktifkan **Pengaturan > Privasi & Keamanan > Mode Pengembang**.
4. Pilih iPhone Anda di bagian atas Xcode, lalu tekan **Run** (⌘R).
5. Bila iPhone menolak membuka aplikasi, percayai Apple ID Anda di **Pengaturan > Umum > VPN & Manajemen Perangkat**.

Dengan Apple ID gratis, aplikasi berlaku 7 hari lalu perlu dipasang ulang dari Xcode.

## Batasan iOS

iOS memberi mikrofon ke satu aplikasi saja pada satu waktu. Saat aplikasi lain merekam, jendela melayang tidak bisa mendengar ucapan, sehingga teks berpindah ke kecepatan tetap. Untuk merekam video sambil teks mengikuti suara, pakai **Rekam**.

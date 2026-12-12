# SiFasilitas (Campus Facility Care)

> Sistem pelaporan dan penanganan kerusakan fasilitas kampus berbasis mobile dengan arsitektur multi-peran (*Pelapor*, *Admin Fasilitas*, dan *Teknisi*), didukung verifikasi berbasis QR Code, *smart triage* AI (Gemini), serta *state machine* pelacakan tiket secara terintegrasi.

---

## 📱 Deskripsi Proyek
**SiFasilitas** adalah aplikasi mobile berbasis Flutter dan Google Firebase yang dirancang untuk mendigitalkan dan mengoptimalkan proses penanganan aduan sarana-prasarana kampus. Sistem ini menggantikan proses pelaporan manual dengan alur kerja yang transparan, terukur (berbasis SLA), dan terhindar dari duplikasi tiket.

Aplikasi menerapkan **Role-Based Access Control (RBAC)** dengan 3 peran utama:
1. **Pelapor (Mahasiswa, Dosen, Staf):** Membuat laporan, memantau status dan aktivitas terbaru, menghubungi Admin, membatalkan laporan yang belum diverifikasi dan belum didukung pengguna lain, serta memberi rating setelah mengonfirmasi perbaikan.
2. **Admin Fasilitas:** Memverifikasi tiket masuk, menolak aduan yang tidak relevan/valid (*Rejected*), memprioritaskan antrean, dan menugaskan tiket kepada teknisi lapangan yang bertugas (*Assigned*).
3. **Teknisi Perbaikan:** Menerima penugasan tugas kerja, memperbarui status pengerjaan ke tahap pengerjaan (*In Progress*), serta menutup tiket (*Resolved*) dengan kewajiban melampirkan foto bukti hasil perbaikan.

> Deskripsi peran di atas adalah target fungsional aplikasi. Bagian mana yang sudah ada kodenya tercantum di [Status Implementasi](#-status-implementasi).

---

## 👥 Anggota Tim & Pembagian Tanggung Jawab

| No | Nama Lengkap | NIM | Peran Utama | Fokus Tanggung Jawab |
|---|---|---|---|---|
| 1 | Wira Hari Pratama | 241402111 | **Project Lead & Core Architecture** | Setup fondasi Flutter & Firebase (`main.dart`, `firebase_options.dart`), perancangan model entitas data (`report_models.dart`), *state machine engine* & transaksi anti-duplikasi/auto-upvote (`ReportService`), kontrak query real-time (`ReportRepository`), kompresi & penyimpanan foto (`PhotoStore`, `ReportPhoto`), master data seeder (`FirebaseSeeder`, `SeedMasterDataButton`), aturan keamanan & indeks (`firestore.rules`, `firestore.indexes.json`), serta dokumentasi arsitektur & kolaborasi (`README.md`, `docs/PEMBAGIAN_FILE.md`). |
| 2 | Leondo Admiral Purba | 241402053 | **Frontend Dev (Auth, Design System & Beranda Pelapor)** | Implementasi autentikasi & RBAC (`AuthService`, `AuthGate`, `screens/auth/`, `validators.dart`), Splash & Onboarding (`screens/splash/`, `screens/onboarding/`), Design System & tema tim (`lib/theme/`, `AppButton`, `AppTopBar`, `PelaporBottomNavBar`), profil & privasi pelapor (`screens/profile/`), serta Beranda Pelapor & Pusat Pembaruan (`pelapor_home.dart`, `pelapor_updates_screen.dart`, `screens/home/widgets/`) dan dukungan fitur chat, feedback, serta pembatalan di layanan/model/rules. |
| 3 | Aldrik Noel Sianipar | 241402049 | **Frontend Dev (Reporting, Kamera & QR Scanner)** | Implementasi modul pembuatan laporan (`lib/screens/report/`): pemindai QR Code ruangan/aset dengan senter & validasi lokasi (`ScanQrScreen`), pemilihan ruangan manual dengan pencarian & riwayat lokasi (`SelectLocationScreen`), form laporan dengan draf lokal, ambil/pilih foto kamera & galeri (`PhotoPickerField`), penyambungan UI saran kategori & prioritas AI (`CategorySection`, `report_form_logic.dart`), layar hasil kirim 3 varian (`ReportSubmittedScreen`), pengembalian `report_id` di `ReportService`, pembaruan Gradle/AGP Android, serta suite pengujian di `test/report/`. |
| 4 | Rafi Andara Nasution | 241402095 | **Frontend Dev (Tracking, Timeline, Chat & Konfirmasi)** | Implementasi & audit modul pelacakan tiket (`lib/screens/tracking/`): detail tracking, visualisasi tahapan status, audit trail berlabel peran, indikator SLA terlewat & foto sebelum/sesudah (`ReportTrackingScreen`), pratinjau foto interaktif *pinch-to-zoom* & tombol zoom (`PhotoPreviewDialog`), layar chat real-time Pelapor–Admin dengan lampiran foto & penanda baca (`ReportChatScreen`), konfirmasi/penolakan hasil perbaikan, pembatalan tiket & rating 1–5 bintang, serta suite widget test di `test/tracking/`. |
| 5 | Vincent Christian Simbolon | 241402039 | **Frontend Dev (Dashboard Admin & Teknisi)** | Implementasi `AdminDashboard` (antrean laporan real-time, filter status, urgensi & kategori, verifikasi/penolakan laporan, penugasan teknisi, akses chat pelapor, dan tampilan ulasan rating) serta `TeknisiDashboard` (daftar tugas teknisi, filter status, aksi mulai pengerjaan, dan penyelesaian tiket berlampiran foto sesudah pengerjaan), beserta pengujian di `test/admin_dashboard_test.dart` dan `test/teknisi_dashboard_test.dart`. |
| 6 | Yosia Marcel Simanjuntak | 241402114 | **BaaS, AI Integration & Data Engineer** | Pengembangan & penguatan *Smart AI Classifier* (`lib/services/ai_classifier_service.dart`): integrasi Google Gemini API (default `gemini-3.5-flash-lite`, dapat dioverride lewat `--dart-define=GEMINI_MODEL=...`), validasi & normalisasi output JSON (pembersihan *code fence*, whitelist 6 `category_id` & 4 `prioritas`, konversi alias bahasa Inggris, fallback aman), heuristik lokal berbobot dengan pencocokan batas kata (*word-boundary*, perbaikan bug `kaca`/`macet` & `keran toilet bocor`) dan eskalasi otomatis kondisi bahaya ke `darurat`, dukungan mock `http.Client?`, serta 11 unit test di `test/ai_classifier_service_test.dart`. |

---

## ✅ Status Implementasi

| Komponen | Status | Keterangan |
|---|---|---|
| Splash, Onboarding & Design System | Ada | `SplashScreen`, `OnboardingScreen`, tema & token desain di `lib/theme/`, serta komponen bersama (`AppButton`, `AppTopBar`, `PelaporBottomNavBar`). |
| Autentikasi & RBAC | Ada | `AuthService` (daftar, masuk, lupa password, verifikasi email, ubah nama), layar `screens/auth/`, `screens/profile/` (termasuk `ReporterPrivacyScreen`), `validators.dart`, dan `AuthGate` (navigasi berdasarkan `users/{uid}.role`). |
| Beranda Pelapor & Pusat Pembaruan | Ada | `PelaporHome` dengan bilah pencarian, filter prioritas, *hero carousel*, grid kategori, daftar laporan aktif, riwayat laporan (filter status & rentang tanggal), serta `PelaporUpdatesScreen`. |
| Mesin tiket (`ReportService`) & query (`ReportRepository`) | Ada | Buat tiket + anti-duplikasi + upvote transaksional + dukungan tiket aktif tanpa membuat laporan/foto baru (`submitReport`, `addSupport`), ubah status dengan state machine (`updateReportStatus`), otorisasi peran, audit log, chat, feedback, serta query real-time & lookup QR (`ReportRepository`). |
| Klasifikasi AI (`AiClassifierService`) | Ada & terintegrasi di UI | Gemini (default `gemini-3.5-flash-lite`) menganalisis teks dan foto bila `GEMINI_API_KEY` diberikan; tanpa kunci atau saat layanan gagal, klasifikasi teks memakai heuristik lokal. Hasil visi dapat mengisi draf deskripsi/kategori dan menilai kelayakan foto. |
| Pemindai QR & Paspor Kesehatan Ruangan | Ada | `ScanQrScreen` memvalidasi QR ruangan, menampilkan tiket aktif di ruangan tersebut dan menyediakan dukungan `+1` tanpa foto/form; tersedia jalur pemilihan manual (`SelectLocationScreen`). |
| Form Laporan & Foto Kerusakan | Ada | `CreateReportScreen` menyimpan draf lokal, memeriksa duplikasi segera setelah ruangan/kategori dipilih, dan memberi pilihan `+1` sebelum pelapor mengambil foto. Foto dikompresi `< 200 KB`, dianalisis AI bila aktif, lalu disimpan di `report_photos/{photoId}` saat laporan dikirim. |
| Tracking, Timeline, Chat, Konfirmasi & Rating | Ada | `ReportTrackingScreen` (tahapan status, audit trail berlabel peran, SLA terlewat, foto sebelum & sesudah), `PhotoPreviewDialog` (zoom interaktif), `ReportChatScreen` (chat real-time Pelapor–Admin dengan lampiran foto & penanda baca), pembatalan laporan, konfirmasi/penolakan perbaikan, rating 1–5 bintang, serta widget test di `test/tracking/`. |
| Dashboard Admin, analitik & peringatan | Ada | `AdminDashboard` menyajikan kepatuhan/pelanggaran SLA, rata-rata durasi perbaikan, rata-rata rating teknisi, dan peringatan berulang (≥3 laporan per ruangan/kategori dalam 30 hari), selain antrean tiket dan tindak lanjut admin. |
| Kelola master data & stiker QR | Ada | `AdminMasterDataScreen` memungkinkan admin menambah/mengedit ruangan dan kategori serta membagikan gambar PNG atau mencetak/menyimpan PDF stiker QR ruangan. Seeder tetap tersedia untuk data awal. |
| Verifikasi bukti teknisi | Ada | `TeknisiDashboard` dapat membandingkan foto sebelum/sesudah dengan Gemini; hasil tidak cocok/tidak tampak diperbaiki menghalangi penutupan, sedangkan kegagalan AI memerlukan konfirmasi manual. |
| Aturan keamanan & indeks (`firestore.rules`, `firestore.indexes.json`) | Ada | Perlu di-deploy sendiri (lihat [Deploy Firestore Rules & Indexes](#5-deploy-firestore-rules--indexes)). |

---

## 🔄 Alur Siklus Hidup Tiket (State Machine)

Siklus hidup setiap tiket laporan dikontrol oleh *state machine* ketat pada `ReportService` untuk menjamin integritas alur operasional:

```mermaid
stateDiagram-v2
    [*] --> Reported: Pelapor membuat laporan baru
    Reported --> Cancelled: Pelapor asli membatalkan sebelum diverifikasi
    Reported --> Verified: Diverifikasi oleh Admin
    Reported --> Rejected: Ditolak oleh Admin (tidak valid)
    Verified --> Assigned: Admin menugaskan Teknisi
    Verified --> Rejected: Ditolak oleh Admin
    Assigned --> InProgress: Teknisi memulai pengerjaan
    InProgress --> Resolved: Teknisi mengunggah bukti perbaikan
    Resolved --> InProgress: Pelapor menolak hasil perbaikan
    Resolved --> [*]
    Rejected --> [*]
    Cancelled --> [*]
```

### Penjelasan Status Tiket:
* **`reported` (Reported / Menunggu Verifikasi):** Aduan berhasil dibuat oleh pelapor dan masuk ke dalam antrean sistem.
* **`verified` (Verified / Terverifikasi Admin):** Admin fasilitas memvalidasi kelayakan fisik dan substansi aduan.
* **`assigned` (Assigned / Teknisi Ditugaskan):** Admin menugaskan teknisi spesifik (`assigned_teknisi_uid`) untuk menangani masalah tersebut.
* **`in_progress` (In Progress / Sedang Dikerjakan):** Teknisi mengonfirmasi bahwa penanganan di lapangan sedang berlangsung.
* **`resolved` (Resolved / Selesai Diperbaiki):** Perbaikan tuntas dan teknisi mengunggah foto bukti penyelesaian (`foto_sesudah_url`).
* **`rejected` (Rejected / Ditolak):** Laporan ditolak Admin disertai alasan tertulis.
* **`cancelled` (Dibatalkan Pelapor):** Pelapor asli membatalkan laporan sebelum diverifikasi; laporan yang sudah didukung pengguna lain harus dimintakan bantuan Admin.

### Siapa yang Boleh Mengubah Status

| Status tujuan | Aktor | Syarat tambahan |
|---|---|---|
| `verified` | Admin | |
| `rejected` | Admin | `catatan` (alasan) wajib diisi |
| `assigned` | Admin | `assignedTeknisiUid` wajib dan harus akun berperan `teknisi` |
| `in_progress` | Teknisi yang ditugaskan pada tiket | |
| `resolved` | Teknisi yang ditugaskan pada tiket | `fotoSesudahUrl` wajib |
| `cancelled` | Pelapor asli | Hanya saat `reported` dan belum ada pendukung lain |
| `reported` | Tidak ada | Hanya terjadi saat tiket dibuat |
| Konfirmasi / tolak hasil (`resolved` ➔ `resolved` atau `in_progress`) | Pelapor asli tiket | Lewat `ReportService.confirmResolution`; `catatan` wajib diisi jika menolak (`diterima: false`) |

Aturan ini ditegakkan dua kali: di `ReportService` (`canChangeStatus`, `isValidTransition`, `confirmResolution`) dan di `firestore.rules`.

---

## 💡 Fitur Utama Sistem

### 1. Smart Triage & AI Classifier (`AiClassifierService`)
* Memanggil **Google Gemini API** (default **`gemini-3.5-flash-lite`**, dapat dioverride lewat `--dart-define=GEMINI_MODEL=...`; `gemini-2.5-flash` mengembalikan HTTP 404 untuk API key baru Google AI Studio) untuk menganalisis deskripsi keluhan bila `GEMINI_API_KEY` diberikan lewat `--dart-define` (batas waktu 8 detik). Cara memberikannya ada di [Menjalankan Aplikasi](#6-menjalankan-aplikasi).
* Membersihkan wrapper *code fence* dan memvalidasi/menormalisasi output JSON AI ke 6 kategori fasilitas resmi (`cat_ac`, `cat_proyektor`, `cat_jaringan`, `cat_lampu`, `cat_toilet`, `cat_ruang_kelas`) serta 4 tingkat prioritas (*rendah*, *sedang*, *tinggi*, *darurat*), termasuk pemetaan alias bahasa Inggris. Target SLA mengikuti kategori yang dipilih (`target_sla_jam`), bukan dihitung oleh AI.
* Terintegrasi di UI `CreateReportScreen` & `CategorySection`: tanpa foto, **Minta saran AI** mengklasifikasikan teks. Jika foto dipilih, tombol beralih menjadi **Ulangi saran foto** dan analisis ulang foto; hasilnya dapat mengisi atau memperbaiki deskripsi serta menerapkan kategori yang disarankan.
* Dengan `GEMINI_API_KEY`, foto terkompresi dapat dianalisis untuk menyarankan kategori, prioritas, dan draf deskripsi serta menilai apakah foto tampak buram/gelap atau tidak relevan. Analisis otomatis saat foto dipilih hanya mengisi deskripsi kosong; tombol saran foto dapat mengganti deskripsi yang sudah ada. AI hanya memblokir pengiriman jika secara eksplisit menilai foto tidak layak; jika analisis gagal, pelapor diberi tahu dan dapat melanjutkan secara manual. Foto dikirim ke Google Gemini untuk analisis, bukan hanya ke Firebase.
* Bila kunci tidak diberikan, perangkat sedang offline, respons tidak valid, kuota API habis, atau permintaan melewati batas waktu, klasifikasi otomatis beralih ke **heuristik kata kunci lokal berbobot** dengan pencocokan batas kata (*word-boundary*) serta eskalasi otomatis kondisi berbahaya (seperti korsleting, percikan api, asap, bau hangus, atau banjir) ke prioritas `darurat`.

### 2. QR Code Scanner Ruangan & Aset (`mobile_scanner`) & Pilih Ruangan Manual
* Menggantikan GPS konvensional yang kerap tidak presisi di area dalam gedung (*indoor*) dan bertingkat.
* Melalui `ScanQrScreen`, mahasiswa memindai QR Code pada pintu ruangan atau stiker aset (contoh: `QR-GDA-101` untuk Gedung A R.101) — dilengkapi kontrol senter dan penanganan izin kamera — lalu nilai QR dicocokkan dengan `locations/{id}.kode_ruangan`.
* Tersedia juga jalur pemilihan ruangan manual lewat `SelectLocationScreen` dengan filter gedung, pencarian nama/kode ruangan, dan akses cepat lokasi terakhir.
* Setelah ruangan ditemukan, panel paspor kondisi menampilkan laporan aktif di ruangan itu dan status tiket. Pelapor dapat mendukung laporan yang sama dengan satu ketukan tanpa mengulang foto atau deskripsi.

### 3. Deteksi Anti-Duplikasi & Auto-Upvoting
* Setiap pasangan lokasi + kategori hanya boleh punya satu tiket aktif. Pengecekan dan pembuatan tiket terjadi dalam **satu transaksi Firestore** lewat dokumen kunci `active_tickets/{locationId}_{categoryId}`, sehingga dua pelapor yang bersamaan tidak bisa membuat dua tiket aktif yang sama.
* Jika keluhan sudah pernah dilaporkan dan masih berstatus aktif (*Reported*, *Verified*, *Assigned*, atau *In Progress*), laporan baru otomatis digabungkan (*merged*) dan akun pelapor didaftarkan sebagai pendukung tiket tersebut (+1 Upvote). Pelapor yang sudah tercatat sebagai pendukung tidak dihitung dua kali (`already_supported`).
* Form memeriksa tiket aktif begitu ruangan dan kategori diketahui, sebelum pelapor mengisi deskripsi atau mengambil foto, lalu menawarkan dukungan langsung. Dukungan dari form maupun paspor QR dicatat transaksional dan tidak membuat tiket baru.
* Dokumen kunci dihapus dalam transaksi yang sama saat tiket menjadi *Resolved* atau *Rejected*; kunci basi (tiket hilang atau sudah selesai) otomatis ditimpa tiket baru.

### 4. SLA (Service Level Agreement) Tracking
Setiap kategori fasilitas memiliki target batas waktu penanganan (`sla_deadline` = jam perangkat saat laporan dibuat + `target_sla_jam`):
* ⚡ **Lampu & Kelistrikan:** Darurat (Target SLA: 2 Jam)
* ❄️ **AC & Pendingin Ruangan:** Tinggi (Target SLA: 6 Jam)
* 📽️ **Proyektor & Presentasi:** Tinggi (Target SLA: 4 Jam)
* 📶 **Jaringan Wi-Fi & LAN:** Tinggi (Target SLA: 4 Jam)
* 🚰 **Toilet & Sanitasi:** Sedang (Target SLA: 8 Jam)
* 🪑 **Ruang Kelas (Inventaris):** Rendah (Target SLA: 24 Jam)

### 5. Analitik Admin & Pemeliharaan Preventif
* `AdminDashboard` merangkum persentase tiket selesai tepat waktu dan terlambat, rata-rata waktu perbaikan, serta rata-rata rating per teknisi.
* Peringatan pemeliharaan berulang muncul saat kombinasi ruangan/kategori memiliki sedikitnya tiga laporan non-batal/non-ditolak dalam 30 hari terakhir. Ini adalah sinyal untuk pemeriksaan lanjutan, bukan diagnosis atau rekomendasi penggantian otomatis.

### 6. Pengelolaan Ruangan, Kategori & Stiker QR
* Admin dapat menambah/mengedit data ruangan dan kategori melalui **Kelola ruangan dan kategori** di dashboard. Kode QR ruangan harus unik.
* Setiap ruangan dapat dibuatkan stiker dengan logo SiFasilitas, nama gedung/ruangan, dan QR; hasilnya dapat dibagikan sebagai PNG atau dicetak/disimpan sebagai PDF.
* `SeedMasterDataButton` tetap dapat mengisi data awal. Perubahan master data dilakukan oleh admin sesuai Firestore Rules.

### 7. Verifikasi Foto Perbaikan
* Jika Gemini tersedia, `TeknisiDashboard` membandingkan foto awal dan foto sesudah untuk menilai apakah objek/fasilitas sama dan kerusakan tampak diperbaiki.
* Hasil eksplisit “objek berbeda” atau “belum diperbaiki” menahan penyelesaian tiket. Jika pemeriksaan AI tidak tersedia, teknisi harus memberi konfirmasi manual sebelum menutup tiket.

### 8. Atomic Audit Trail Logging
Setiap mutasi status laporan dicatat ke sub-koleksi `reports/{reportId}/logs` dalam transaksi yang sama dengan perubahan status. Log mendokumentasikan:
* ID & nama aktor pengubah status
* Peran aktor (*Admin*, *Teknisi*, atau *Pelapor* untuk log awal pembuatan tiket)
* Status sebelum dan status sesudah
* Catatan pengerjaan atau verifikasi
* *Timestamp* server: `created_at` dipaksa sama dengan `request.time` oleh `firestore.rules`, sehingga tidak bisa diisi dengan jam perangkat

Rules juga memastikan log hanya bisa dibuat oleh aktor yang berwenang atas perubahan status tersebut (atau pelapor yang membuat tiket, untuk log awal), dan tidak bisa diubah atau dihapus setelah dibuat.

### 6. Pelacakan Real-Time, Chat Pelapor–Admin & Umpan Balik
* Melalui `ReportTrackingScreen`, pelapor dan pihak terkait dapat memantau detail tiket, tahapan progres status, indikator SLA terlewat, foto sebelum & sesudah perbaikan, serta audit trail berlabel peran.
* Lampiran foto laporan dan chat dapat diperbesar secara interaktif lewat `PhotoPreviewDialog` (*pinch-to-zoom* dan tombol kontrol zoom).
* `ReportChatScreen` menyediakan komunikasi dua arah Pelapor–Admin secara real-time lengkap dengan lampiran foto dan penanda status baca (`chat_reads`).
* Setelah tiket berstatus `resolved`, pelapor asli dapat mengonfirmasi atau menolak hasil perbaikan (`confirmResolution`) serta memberikan rating 1–5 bintang dan komentar (`feedback`), atau membatalkan tiket `reported` sebelum diverifikasi dan belum didukung pengguna lain.

---

## 🗄️ Skema Basis Data (Cloud Firestore)

```text
Firestore Root
├── categories/ {categoryId}
│   ├── id: string (e.g. "cat_ac")
│   ├── nama_objek: string
│   ├── prioritas_default: string ("rendah" | "sedang" | "tinggi" | "darurat")
│   └── target_sla_jam: number
│
├── locations/ {locationId}
│   ├── id: string (e.g. "loc_r101")
│   ├── kode_ruangan: string (e.g. "QR-GDA-101")
│   ├── nama_gedung: string
│   ├── nama_ruangan: string
│   └── lantai: number
│
├── users/ {uid}                          # uid = Firebase Auth UID
│   ├── nama: string
│   ├── identity_number: string           # NIM (9 digit) / NIP (18 digit)
│   ├── email: string
│   ├── sub_role: string ("mahasiswa" | "dosen" | "staf" | "admin" | "teknisi")
│   ├── role: string ("pelapor" | "admin" | "teknisi")
│   ├── fcm_tokens: string[]              # diisi kosong saat daftar; belum dipakai
│   └── created_at: Timestamp (server)
│
├── active_tickets/ {locationId}_{categoryId}   # kunci anti-duplikasi, 1 tiket aktif per lokasi+kategori
│   ├── report_id: string                 # ID dokumen di reports/
│   ├── location_id: string
│   ├── category_id: string
│   └── created_at: Timestamp (server)
│
├── report_photos/ {photoId}              # foto terkompresi (< 200 KB biner), direferensikan sbg "photo:{photoId}"
│   ├── data_base64: string               # base64 JPEG (<= 275.000 karakter)
│   ├── mime_type: string                 # "image/jpeg"
│   ├── owner_uid: string                 # UID pengunggah
│   └── created_at: Timestamp (server, == request.time)
│
└── reports/ {reportId}
    ├── ticket_number: string (format "TKT-YYYYMMDD-XXXXXX": tanggal jam perangkat + 6 karakter pertama {reportId}, e.g. "TKT-20261117-aB3xK9")
    ├── reporter_uid: string
    ├── reporter_name: string
    ├── reporter_sub_role: string ("mahasiswa" | "dosen" | "staf")
    ├── location_id: string
    ├── kode_ruangan: string
    ├── nama_gedung: string
    ├── nama_ruangan: string
    ├── category_id: string
    ├── nama_objek: string
    ├── prioritas: string
    ├── prioritas_rank: number (1="darurat" | 2="tinggi" | 3="sedang" | 4="rendah", untuk sorting antrean)
    ├── target_sla_jam: number
    ├── deskripsi: string
    ├── foto_sebelum_url: string          # "photo:{photoId}" atau URL http/https
    ├── foto_sesudah_url: string | null   # "photo:{photoId}" atau URL http/https
    ├── status: string ("reported" | "verified" | "assigned" | "in_progress" | "resolved" | "rejected" | "cancelled")
    ├── assigned_teknisi_uid: string | null
    ├── assigned_teknisi_nama: string | null
    ├── upvotes_count: number
    ├── supporter_uids: string[]          # daftar UID pelapor & pendukung (untuk query riwayat & anti-duplikasi)
    ├── confirmed_by_reporter: boolean
    ├── created_at: Timestamp (server)
    ├── sla_deadline: Timestamp           # jam perangkat saat dibuat + target_sla_jam
    ├── updated_at: Timestamp (server)
    ├── cancelled_at: Timestamp (server, opsional)
    │
    ├── [subcollection] supporters/ {userUid}
    │   ├── user_uid: string
    │   ├── nama: string
    │   └── created_at: Timestamp (server)
    │
    ├── [subcollection] logs/ {logId}
    │   ├── actor_uid: string
    │   ├── actor_nama: string
    │   ├── actor_role: string
    │   ├── status_lama: string | null
    │   ├── status_baru: string
    │   ├── catatan: string
    │   └── created_at: Timestamp (server, == request.time)
    │
    ├── [subcollection] messages/ {messageId}
    │   ├── sender_uid: string
    │   ├── sender_name: string
    │   ├── sender_role: string ("pelapor" | "admin")
    │   ├── text: string (maks. 2000 karakter)
    │   ├── photo_ref: string ("photo:{photoId}", opsional)
    │   └── created_at: Timestamp (server, == request.time)
    │
    ├── [subcollection] chat_reads/ {readerUid}
    │   └── read_at: Timestamp (server, == request.time)
    │
    └── [subcollection] feedback/ {reporterUid}
        ├── reporter_uid: string
        ├── rating: integer (1..5)
        ├── comment: string (maks. 500 karakter)
        └── created_at: Timestamp (server, == request.time)
```

### Ringkasan Aturan Keamanan (`firestore.rules`)

Role pengguna selalu dibaca dari `users/{uid}.role`, bukan dari data kiriman klien.

| Koleksi | Baca | Tulis |
|---|---|---|
| `categories`, `locations` | Pengguna login | Admin |
| `users/{uid}` | Pemilik akun, atau admin | **Buat:** pemilik, hanya `role: pelapor` dengan `sub_role` `mahasiswa`/`dosen`/`staf`. **Ubah:** pemilik (tanpa mengubah `role` dan `sub_role`), atau admin untuk akun lain. **Hapus:** pemilik akun sendiri (`uid == request.auth.uid`). |
| `report_photos/{photoId}` | **Get saja (tanpa `list`):** pemilik foto, admin/teknisi, atau (untuk foto chat terhubung ke `report_id`) pelapor/pendukung laporan terkait | **Buat:** pengguna login dengan `owner_uid == request.auth.uid`, `scope` valid, `data_base64 <= 275.000` karakter, `created_at == request.time`. **Ubah/Hapus:** tidak ada. |
| `active_tickets` | Pengguna login | Hanya bersamaan dengan tiket yang dibuat, dibuka ulang oleh pelapor (`confirmResolution`), atau diselesaikan/ditolak/dibatalkan melalui `ReportService` |
| `reports` | Pengguna login | **Buat:** pelapor terverifikasi email (pada login password), kondisi awal baku (`supporter_uids == [uid]`, `prioritas_rank in [1..4]`), dan kunci atomik `active_tickets/{locationId}_{categoryId}` tersedia. **Ubah:** admin/teknisi sesuai tabel peran, upvote +1 oleh akun terverifikasi (`supporter_uids`), konfirmasi/tolak hasil, atau pembatalan aman oleh pelapor asli. **Hapus:** tidak ada. |
| `reports/*/supporters` | Pengguna login | Pemilik terverifikasi, dibuat sekali |
| `reports/*/logs` | Pengguna login | Aktor berwenang (termasuk pelapor asli untuk log awal dan konfirmasi/tolak hasil), `created_at == request.time`, tidak bisa diubah atau dihapus |
| `reports/*/messages` | Admin dan pelapor/pendukung laporan tersebut | Admin atau pelapor/pendukung mengirim atas UID dan peran sendiri; pesan teks maksimal 2000 karakter atau lampiran foto milik pengirim, timestamp server; tidak bisa diubah atau dihapus |
| `reports/*/chat_reads/{uid}` | Pemilik penanda baca yang punya akses ke percakapan | Pemilik hanya dapat membuat/memperbarui `read_at` dengan timestamp server; tidak bisa dihapus |
| `reports/*/feedback/{uid}` | Pelapor pemilik umpan balik, atau Admin | Pelapor asli hanya dapat membuat sekali setelah mengonfirmasi perbaikan; rating 1–5, komentar maksimal 500 karakter; tidak dapat diubah atau dihapus |

Pembaruan status, aktivitas terbaru, dan pesan tersedia di Pusat Pembaruan serta indikator chat dalam aplikasi. Notifikasi hanya ditampilkan di dalam aplikasi ketika aplikasi digunakan; push notification ke tray sistem tidak digunakan. Form laporan menyimpan draf lokal dan mendukung `OfflineReportQueue` untuk mengantrekan pengiriman saat offline, mengirim ulang otomatis saat kembali ke beranda atau membuka aplikasi kembali, serta menyediakan tombol kirim ulang manual bila masih gagal.

---

## 🧩 Kontrak Service, Repository & PhotoStore (untuk tim UI)

Seluruh layanan inti sudah didaftarkan di `MultiProvider` pada `lib/main.dart` (`AuthService`, `ReportService`, `ReportRepository`, `PhotoStore`, `AiClassifierService`), sehingga UI dapat langsung mengambilnya via `context.read<...>()` setelah `Firebase.initializeApp`.

### 1. Mutasi & State Machine (`ReportService`)

```dart
final service = context.read<ReportService>();

// Buat laporan, atau gabung ke tiket aktif yang sama (+1 upvote).
final hasil = await service.submitReport(
  reporter: appUser,              // AppUser dari AuthService.watchAppUser
  location: lokasi,               // CampusLocation
  category: kategori,             // FacilityCategory
  deskripsi: 'AC tidak dingin',
  fotoSebelumUrl: photoRef,       // "photo:{photoId}" dari PhotoStore atau URL
  aiSuggestedPriority: 'tinggi',  // opsional; default = prioritas_default kategori
);
// hasil['merged'] (bool), hasil['ticket_number'], hasil['message'],
// hasil['already_supported'] (hanya ada bila merged == true)

// Ubah status tiket (Admin / Teknisi).
await service.updateReportStatus(
  reportId: reportId,
  actorUid: auth.currentUser!.uid,  // hanya UID; role & nama dibaca dari users/{uid}
  newStatus: ReportStatus.assigned,
  catatan: 'Ditugaskan ke teknisi gedung A',
  assignedTeknisiUid: teknisiUid,   // wajib & hanya untuk assigned
  fotoSesudahUrl: null,             // wajib untuk resolved
);

// Konfirmasi atau tolak hasil perbaikan oleh pelapor asli pada tiket `resolved`.
await service.confirmResolution(
  reportId,
  auth.currentUser!.uid,
  diterima: true,                   // false -> status kembali ke in_progress & catatan wajib diisi
  catatan: 'AC sudah dingin kembali',
);
```

| Anggota `ReportService` | Keterangan |
|---|---|
| `Future<Map<String, dynamic>> submitReport({reporter, location, category, deskripsi, fotoSebelumUrl, aiSuggestedPriority})` | Satu transaksi: cek kunci `active_tickets`, lalu merge-upvote (`supporter_uids`, `upvotes_count`) atau buat tiket (`prioritas_rank`, `supporter_uids`) + supporter + log awal + kunci. |
| `Future<void> updateReportStatus({reportId, actorUid, newStatus, catatan, assignedTeknisiUid, fotoSesudahUrl})` | Satu transaksi: otorisasi peran, validasi transisi dan parameter, update tiket, hapus kunci (bila `resolved`/`rejected`), tulis log. |
| `Future<void> cancelUnverifiedReport({reportId, reporterUid, reason})` | Membatalkan laporan `reported` milik pelapor asli hanya jika belum ada pendukung lain; hapus kunci yang cocok dan tulis audit log secara atomik. |
| `Future<void> confirmResolution(String reportId, String actorUid, {required bool diterima, String? catatan})` | Satu transaksi khusus pelapor asli pada tiket `resolved`: menerima (`confirmed_by_reporter = true`) atau menolak (`status = in_progress`, pulihkan kunci `active_tickets` bila kosong, `catatan` wajib), plus tulis log audit. |
| `static bool isValidTransition(ReportStatus current, ReportStatus next)` | Transisi sah menurut state machine. |
| `static bool canChangeStatus({role, actorUid, newStatus, currentAssignedUid})` | Tabel peran untuk `updateReportStatus` (untuk menampilkan/menyembunyikan tombol di UI). |
| `static String activeTicketKey(String locationId, String categoryId)` | ID dokumen `active_tickets`. |
| `static String ticketNumberFor(DateTime date, String reportId)` | Nomor tiket `TKT-YYYYMMDD-XXXXXX`. |

### 2. Query & Stream Data (`ReportRepository`)

Semua query UI menggunakan `ReportRepository` (`lib/services/report_repository.dart`) tanpa menulis query Firestore langsung di layar. Indeks kompositnya didefinisikan di `firestore.indexes.json`.

| Anggota `ReportRepository` | Keterangan |
|---|---|
| `Future<CampusLocation?> getLocationByQr(String kodeRuangan)` | Mencari lokasi berdasarkan isi QR Code (`locations.kode_ruangan`). |
| `Stream<List<FacilityCategory>> watchCategories()` | Stream 6 master kategori diurutkan menurut `target_sla_jam`. |
| `Stream<List<CampusLocation>> watchLocations()` | Stream master lokasi diurutkan menurut gedung lalu nama ruangan. |
| `Stream<List<Report>> watchReportsForReporter(String uid)` | Stream laporan yang dibuat (`reporter_uid == uid`) atau didukung (`supporter_uids array-contains uid`), diurutkan `prioritas_rank` lalu `created_at`. |
| `Stream<List<Report>> watchReportsForAdmin({ReportStatus? status, String? prioritas})` | Stream antrean laporan admin dengan filter opsional `status` dan `prioritas`, diurutkan `prioritas_rank` lalu `created_at`. *(Filter kategori dapat dilakukan di sisi klien pada `report.categoryId`.)* |
| `Stream<List<Report>> watchReportsForTeknisi(String uid)` | Stream tugas laporan yang ditugaskan kepada teknisi `uid`, diurutkan `prioritas_rank` lalu `created_at`. |
| `Stream<Report?> watchReport(String id)` | Stream detail satu laporan secara real-time (`null` bila tidak ada). |
| `Stream<List<ReportLog>> watchLogs(String reportId)` | Stream audit trail `reports/{reportId}/logs` secara kronologis (`created_at` ASC). |
| `Stream<ReportLog?> watchLatestLog(String reportId)` | Mengambil satu aktivitas terbaru untuk ringkasan Pusat Pembaruan. |
| `Stream<ReportFeedback?> watchReportFeedback(String reportId, String reporterUid)` | Stream umpan balik laporan; Firestore Rules membatasi baca kepada pelapor terkait dan Admin. |
| `Future<void> submitReportFeedback({required reportId, required reporterUid, required rating, comment})` | Menyimpan satu rating 1–5 dan komentar opsional setelah pelapor mengonfirmasi perbaikan. |
| `Stream<List<ReportChatMessage>> watchChatMessages(String reportId)` | Stream percakapan laporan secara kronologis; hanya admin dan pelapor/pedukung laporan dapat membaca. |
| `Future<void> sendChatMessage({required String reportId, required AppUser sender, required String text, String? photoRef})` | Mengirim pesan teks (maksimal 2000 karakter), lampiran foto milik pengirim, atau keduanya ke percakapan laporan. |
| `Future<List<AppUser>> listTeknisi()` | Daftar akun berperan `teknisi` untuk dialog penugasan admin (aturan Firestore hanya mengizinkan `admin`). |

### 3. Penyimpanan & Penampil Foto (`PhotoStore` & `ReportPhoto`)

* **Unggah (`PhotoStore` / `FirestorePhotoStore`):** panggil `await context.read<PhotoStore>().uploadPhoto(file)` (atau `FirestorePhotoStore.shared.uploadPhoto(file)`). Foto otomatis dikompres bertahap (`1024px`, kualitas `60 -> 45 -> 35 -> 25`) hingga `< 200 KB`, disimpan sebagai base64 di `report_photos/{photoId}`, dan mengembalikan string referensi `"photo:{photoId}"` untuk dikirim ke `fotoSebelumUrl` / `fotoSesudahUrl`.
* **Tampil (`ReportPhoto`):** gunakan `ReportPhoto(ref: report.fotoSebelumUrl)` (`lib/widgets/report_photo.dart`) yang mendukung baik referensi `"photo:{photoId}"` (dengan cache memori) maupun URL `http`/`https`.

### 4. Panduan Singkat per Anggota UI & AI

Lihat pembagian kepemilikan file lengkap dan aturan PR di [docs/PEMBAGIAN_FILE.md](docs/PEMBAGIAN_FILE.md):
* **Leondo (`screens/auth/`, `screens/splash/`, `screens/onboarding/`, `screens/profile/`, `lib/theme/`, `pelapor_home.dart`, `pelapor_updates_screen.dart`):** Mengelola autentikasi & `AuthGate`, *design system*, Splash/Onboarding, profil & privasi pelapor, serta beranda pelapor dan Pusat Pembaruan.
* **Aldrik (`lib/screens/report/`):** Scan QR ➔ `getLocationByQr` / pilih manual di `SelectLocationScreen` (`watchLocations()`) ➔ isi deskripsi ➔ `AiClassifierService.classifyComplaint` ➔ ambil foto (`PhotoPickerField`) ➔ `PhotoStore.uploadPhoto` ➔ `ReportService.submitReport` ➔ `ReportSubmittedScreen`.
* **Rafi (`lib/screens/tracking/`):** Daftar riwayat & detail via `watchReport(id)` & `watchLogs(id)` ➔ pratinjau foto via `ReportPhoto` & `PhotoPreviewDialog` ➔ chat via `ReportChatScreen` ➔ konfirmasi/penolakan hasil (`ReportService.confirmResolution`), pembatalan tiket, dan rating 1–5 bintang.
* **Vincent (`lib/screens/home/admin_dashboard.dart`, `teknisi_dashboard.dart`):** Antrean admin via `watchReportsForAdmin`, daftar teknisi via `listTeknisi()`, tugas teknisi via `watchReportsForTeknisi(uid)`, mutasi status via `canChangeStatus` + `updateReportStatus`, foto sesudah via `PhotoStore.uploadPhoto`. *Pertahankan `SeedMasterDataButton()` di `AdminDashboard`.*
* **Yosia Marcel (`lib/services/ai_classifier_service.dart`):** Kembangkan `AiClassifierService.classifyComplaint` (integrasi Gemini default `gemini-3.5-flash-lite`, validasi/normalisasi output JSON terhadap 6 ID kategori & 4 level prioritas, heuristik lokal berbobot dengan pencocokan batas kata & eskalasi `darurat`, dukungan mock `http.Client?`, serta unit test di `test/ai_classifier_service_test.dart`).

Catatan:
* **Perubahan dari versi lama:** `updateReportStatus` kini menerima `actorUid` (String), bukan `actor: AppUser`, dan parameter `assignedTeknisiNama` dihapus (nama teknisi diambil dari `users/{assignedTeknisiUid}`). Kode yang masih memakai signature lama tidak akan lolos kompilasi.
* Pelanggaran aturan dilaporkan sebagai `Exception` dengan pesan berawalan `403 Forbidden:` (tidak berwenang) atau `422 ...` (transisi/validasi gagal); tiket yang tidak ada: `Laporan tidak ditemukan.`
* Transaksi Firestore membutuhkan koneksi; saat pengiriman offline, `CreateReportScreen` dapat menyimpan tiket ke `OfflineReportQueue` (bersama draf lokal) untuk dikirim ulang otomatis saat beranda dibuka/aplikasi kembali aktif atau lewat tombol kirim ulang manual.

---

## 🛠️ Tech Stack & Dependensi

* **Platform & SDK:** Flutter **≥ 3.35** (Dart `^3.9.2`, lihat `pubspec.yaml`). Diuji dengan Flutter 3.35.3 / Dart 3.9.2.
* **Backend as a Service (BaaS):**
  * `firebase_core: ^5.1.0` - Inisialisasi Firebase App
  * `firebase_auth: ^7.0.1` - Autentikasi Pengguna
  * `cloud_firestore: ^7.1.0` - Database Real-Time NoSQL
* **State Management:**
  * `provider: ^6.1.5+1` - Pengelolaan State Aplikasi (`AuthService`, `ReportService`, `ReportRepository`, `PhotoStore`, `AiClassifierService`)
* **Network & Intelligence:**
  * `http: ^1.6.0` - Komunikasi REST API ke Google Gemini API (default `gemini-3.5-flash-lite`)
* **Kamera, QR Scanner & Kompresi Foto:**
  * `mobile_scanner: ^7.4.2` - Pemindai Barcode/QR Code Ruangan & Aset (`ScanQrScreen`)
  * `image_picker: ^1.2.2` - Pengambilan Gambar dari Kamera & Galeri (`PhotoPickerField`, `ReportChatScreen`, `TeknisiDashboard`)
  * `flutter_image_compress: ^2.5.1` - Kompresi foto oleh `FirestorePhotoStore` sebelum disimpan sebagai base64 di Firestore
  * `qr_flutter: ^4.1.0`, `share_plus: 10.1.4`, `pdf: >=3.11.3 <3.12.0`, `printing: >=5.13.4 <5.14.0` - Pembuatan, berbagi, dan pencetakan stiker QR
* **Penyimpanan Lokal, UI, Animasi & Utilitas:**
  * `shared_preferences: ^2.5.5` & `path_provider: ^2.1.5` - Penyimpanan draf laporan, antrean offline, foto draf, dan status onboarding lokal
  * `google_fonts: ^8.1.0` & `flutter_animate: ^4.5.2` - Tipografi UI (`Poppins`), transisi, dan animasi onboarding (font `Roboto` TTF dibundel di `assets/fonts/` untuk ekspor PDF)
  * `url_launcher: ^6.3.2` - Pembukaan tautan eksternal (`mailto` helpdesk) serta pemformatan tanggal lokal di `lib/utils/date_formatting.dart`

---

## 📁 Struktur Direktori

```
.
├── docs/
│   └── PEMBAGIAN_FILE.md                  # Kepemilikan file & aturan Git/PR per anggota
├── firebase.json                          # Konfigurasi Firebase CLI (rules & indexes Firestore) & FlutterFire
├── firestore.indexes.json                 # Indeks komposit Cloud Firestore untuk query ReportRepository
├── firestore.rules                        # Aturan keamanan Cloud Firestore
├── pubspec.yaml
├── android/ ios/ linux/ macos/ web/       # Proyek platform (android/app/google-services.json sudah ter-commit)
├── lib/
│   ├── firebase_options.dart              # Konfigurasi platform Firebase (FlutterFire CLI)
│   ├── main.dart                          # Entry point: init Firebase, MultiProvider, AuthGate
│   ├── models/
│   │   └── report_models.dart             # AppUser, CampusLocation, FacilityCategory, Report, ReportLog, ReportChatMessage, ReportFeedback, Supporter, enum
│   ├── screens/
│   │   ├── auth_gate.dart                 # Navigasi berbasis peran (splash/onboarding/login/verifikasi email/beranda per role)
│   │   ├── auth/                          # auth_scaffold, login, register, forgot_password, verify_email
│   │   ├── home/                          # pelapor_home, pelapor_updates_screen, admin_dashboard, admin_master_data_screen, teknisi_dashboard, widgets/ (termasuk admin_analytics_panel, admin_filters, admin_report_card, user_role_management_sheet)
│   │   ├── onboarding/                    # onboarding_screen
│   │   ├── profile/                       # profile_screen, reporter_privacy_screen, widgets/ (profile_dialogs, profile_widgets)
│   │   ├── report/                        # scan_qr, select_location, create_report, create_report_widgets, report_draft_storage, category_section, photo_picker_field, report_form_logic, report_section_header, report_submitted
│   │   ├── splash/                        # splash_screen
│   │   └── tracking/                      # report_tracking_screen, report_chat_screen, photo_preview_dialog, widgets/ (tracking_action_cards, tracking_progress_section, tracking_summary_card)
│   ├── services/
│   │   ├── ai_classifier_service.dart     # Triage teks/foto dan verifikasi foto (proxy / Gemini) + heuristik lokal
│   │   ├── auth_service.dart              # Firebase Auth + profil users/{uid}
│   │   ├── firebase_seeder.dart           # Seeder master data (6 kategori & 10 lokasi), dipicu manual admin (non-release)
│   │   ├── offline_report_queue.dart      # Antrean offline laporan per akun + retry aman anti-duplikat upload foto
│   │   ├── photo_store.dart               # Kompresi & penyimpanan foto terkompresi di report_photos/{photoId}
│   │   ├── report_pdf_exporter.dart       # Ekspor ringkasan laporan PDF dengan font Roboto & sanitasi teks
│   │   ├── report_repository.dart         # Query real-time berbatas, master data, lookup Firestore, dan analitik
│   │   └── report_service.dart            # State machine, anti-duplikasi/upvote, pembatalan, konfirmasi, audit log
│   ├── theme/                             # app_colors, app_icon_size, app_radius, app_spacing, app_text_theme, app_theme
│   ├── utils/
│   │   ├── date_formatting.dart           # Pemformatan tanggal/waktu lokal tanpa ketergantungan intl
│   │   ├── error_messages.dart            # Pemetaan pesan error ramah pengguna
│   │   ├── storage_keys.dart              # Kunci penyimpanan lokal
│   │   └── validators.dart                # Validator form (email registrasi / REQUIRE_CAMPUS_EMAIL, NIM/NIP, password)
│   └── widgets/
│       ├── app_button.dart                # Tombol standar desain sistem
│       ├── app_top_bar.dart               # Top bar standar aplikasi
│       ├── empty_state_card.dart          # Kartu empty state bersama
│       ├── loading_button.dart
│       ├── pelapor_bottom_nav_bar.dart    # Navigasi bawah peran Pelapor
│       ├── report_photo.dart              # Penampil foto laporan ("photo:{photoId}" atau URL http/https)
│       ├── section_header.dart              # Header bagian berulang
│       └── seed_master_data_button.dart   # Tombol "Isi Data Master" di dashboard admin (khusus non-release)
└── test/
    ├── firestore_rules/                   # Pengujian Firestore Rules via Firebase Emulator (package.json, rules.test.mjs)
    ├── report/                            # create_report_screen_test, report_form_logic_test, report_navigation_test, report_submitted_screen_test, scan_qr_screen_test, select_location_screen_test, fake_*.dart
    ├── tracking/                          # report_tracking_screen_test, report_chat_screen_test, fake_tracking_deps.dart
    ├── widgets/                           # app_top_bar_test, pelapor_bottom_nav_bar_test
    ├── admin_dashboard_test.dart
    ├── admin_master_data_screen_test.dart
    ├── ai_classifier_service_test.dart
    ├── auth_delete_account_test.dart
    ├── auth_gate_test.dart
    ├── firebase_seeder_test.dart
    ├── offline_report_queue_test.dart
    ├── onboarding_screen_test.dart
    ├── pelapor_hero_carousel_test.dart
    ├── pelapor_home_test.dart
    ├── photo_store_test.dart
    ├── profile_screen_test.dart
    ├── report_models_test.dart
    ├── report_pdf_exporter_test.dart
    ├── report_service_test.dart
    ├── seed_master_data_button_test.dart
    ├── splash_screen_test.dart
    ├── teknisi_dashboard_test.dart
    ├── validators_test.dart
    └── widget_test.dart
└── test/
    ├── report/                            # create_report_screen_test, report_form_logic_test, report_navigation_test, report_submitted_screen_test, scan_qr_screen_test, select_location_screen_test, fake_*.dart
    ├── tracking/                          # report_tracking_screen_test, report_chat_screen_test, fake_tracking_deps.dart
    ├── widgets/                           # app_top_bar_test, pelapor_bottom_nav_bar_test
    ├── admin_dashboard_test.dart
    ├── ai_classifier_service_test.dart
    ├── firebase_seeder_test.dart
    ├── onboarding_screen_test.dart
    ├── pelapor_hero_carousel_test.dart
    ├── pelapor_home_test.dart
    ├── profile_screen_test.dart
    ├── report_models_test.dart
    ├── report_service_test.dart
    ├── seed_master_data_button_test.dart
    ├── splash_screen_test.dart
    ├── teknisi_dashboard_test.dart
    ├── validators_test.dart
    └── widget_test.dart
```

---

## 🚀 Panduan Memulai (Getting Started)

### 1. Prasyarat
* [Flutter SDK](https://docs.flutter.dev/get-started/install) **versi minimal 3.35** (membawa Dart 3.9.2; versi lebih lama gagal pada `flutter pub get`)
* Android Studio / Xcode dengan emulator atau perangkat fisik (diperlukan kamera untuk QR Scanner)
* [Firebase CLI](https://firebase.google.com/docs/cli) (`npm install -g firebase-tools`) dan akses ke proyek Firebase `sifasilitas-kampus`
* Konfigurasi Firebase sudah ada di repo: `lib/firebase_options.dart` dan `android/app/google-services.json`. `GoogleService-Info.plist` tidak diperlukan (inisialisasi lewat `firebase_options.dart`; berkas itu masuk `.gitignore`).

### 2. Instalasi Dependensi
Jalankan perintah berikut di terminal root proyek:
```bash
flutter pub get
```

### 3. Membuat Akun Admin & Teknisi
Pendaftaran di aplikasi hanya menghasilkan akun **pelapor** dengan email kampus (`@students.usu.ac.id` atau `@usu.ac.id`) dan `sub_role` `mahasiswa`/`dosen`/`staf`. `firestore.rules` menolak pendaftaran atau perubahan role/sub_role mandiri selain itu, jadi akun admin dan teknisi **harus** disiapkan lewat Firebase Console. Admin pertama pun harus dibuat dengan cara ini.

**Cara A, dari akun yang sudah mendaftar:**
1. Daftar lewat aplikasi seperti pelapor biasa.
2. Buka Firebase Console → Firestore Database → `users/{uid}` milik akun itu.
3. Ubah `role` menjadi `admin` atau `teknisi`, dan `sub_role` dengan nilai yang sama (`admin` / `teknisi`).
4. `AuthGate` mengikuti perubahan secara real-time; akun langsung diarahkan ke dashboard sesuai role. Verifikasi email hanya diwajibkan untuk pelapor.

**Cara B, tanpa mendaftar di aplikasi (email bebas):**
1. Firebase Console → Authentication → Add user (email + password).
2. Firestore → buat dokumen `users/{uid}` dengan ID = UID akun tersebut dan field: `nama` (string), `identity_number` (string), `email` (string), `role` (`admin`/`teknisi`), `sub_role` (`admin`/`teknisi`), `created_at` (timestamp).
3. Tanpa dokumen `users/{uid}`, akun yang masuk akan melihat layar "Profil akun tidak ditemukan".

### 4. Pengisian Data Awal (Seeder & Kelola Master Data)
Admin dapat mengisi data contoh awal (6 kategori dan 10 ruangan) dengan seeder di build debug/profile (`!kReleaseMode`), atau menambah/mengedit data kampus melalui menu pengelolaan master data. Tombol `SeedMasterDataButton` disembunyikan secara otomatis pada build release, dan `main()` tidak memanggil seeder otomatis karena `firestore.rules` hanya mengizinkan admin menulis koleksi `categories` dan `locations`.

1. Deploy rules & indeks ([langkah 5](#5-deploy--uji-firestore-rules--indexes)).
2. Siapkan akun admin ([langkah 3](#3-membuat-akun-admin--teknisi)).
3. Masuk sebagai admin, lalu pilih **Isi Data Master** (pada build non-release) untuk data contoh atau **Kelola ruangan dan kategori** untuk mengelola data kampus. Menu kelola ruangan juga dapat membuat stiker QR PNG/PDF.

`FirebaseSeeder.seedMasterDataIfNeeded()` memeriksa `categories` dan `locations` secara terpisah: koleksi yang sudah berisi dilewati, sehingga aman dijalankan ulang.

### 5. Deploy & Uji Firestore Rules & Indexes
Konfigurasi proyek default sudah tersedia di `.firebaserc` (`sifasilitas-kampus`). Perintah berikut men-deploy `firestore.rules` sekaligus `firestore.indexes.json`:
```bash
firebase login
firebase deploy --only firestore
```
Untuk hanya memeriksa sintaks tanpa merilis apa pun, tambahkan `--dry-run`. Rules dan indeks harus di-deploy ulang setiap kali `firestore.rules` atau `firestore.indexes.json` berubah; aplikasi tidak akan bisa menulis `categories`, `locations`, `report_photos`, log tiket, atau menjalankan query `ReportRepository` sebelum konfigurasi terbaru aktif.

Untuk menguji `firestore.rules` secara lokal menggunakan Firebase Firestore Emulator (membutuhkan Java ≥ 21 dan dependensi di `test/firestore_rules/`):
```bash
cd test/firestore_rules
npm install
cd ../..
firebase emulators:exec --only firestore "npm --prefix test/firestore_rules test"
```

### 6. Menjalankan Aplikasi
Konfigurasi runtime/build didukung melalui `--dart-define` / `--dart-define-from-file`:
* `AI_PROXY_URL` *(disarankan untuk produksi)*: endpoint backend proxy AI agar `GEMINI_API_KEY` tidak ikut tertanam di biner aplikasi klien.
* `GEMINI_API_KEY`: kunci Gemini API langsung (opsional untuk pengembangan lokal; tanpa `AI_PROXY_URL` maupun `GEMINI_API_KEY`, aplikasi otomatis memakai heuristik lokal untuk klasifikasi teks, sementara analisis foto dan perbandingan foto teknisi tidak aktif).
* `GEMINI_MODEL`: override model Gemini (default `gemini-3.5-flash-lite`).
* `REQUIRE_CAMPUS_EMAIL`: set `true` (`--dart-define=REQUIRE_CAMPUS_EMAIL=true`) untuk mewajibkan registrasi memakai domain email kampus (`@usu.ac.id` / `@students.usu.ac.id`); secara default format email valid umum diterima sesuai alur uji/pengembangan.

```bash
flutter run --dart-define=AI_PROXY_URL=https://contoh-proxy-ai.anda/analyze --dart-define=REQUIRE_CAMPUS_EMAIL=true
```
Jika tetap memakai `GEMINI_API_KEY` saat pengembangan lokal, pastikan pengguna menyetujui pemrosesan foto terkompresi oleh Google Gemini. Agar kunci tidak tertinggal di riwayat shell, simpan di `env.json` (sudah di-`.gitignore`) lalu jalankan dengan `--dart-define-from-file`:
```json
{
  "AI_PROXY_URL": "",
  "GEMINI_API_KEY": "<kunci-gemini-anda>",
  "GEMINI_MODEL": "gemini-3.5-flash-lite",
  "REQUIRE_CAMPUS_EMAIL": "true"
}
```
```bash
flutter run --dart-define-from-file=env.json
```
Kunci yang diberikan lewat `--dart-define` (seperti `GEMINI_API_KEY`) ikut tertanam di berkas aplikasi hasil build, jadi gunakan `AI_PROXY_URL` untuk rilis produksi dan jangan pernah membagikan build pribadi atau meng-commit `env.json`.

### 7. Menjalankan Test
```bash
flutter analyze
flutter test
```

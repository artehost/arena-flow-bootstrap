# Panduan End-to-End: Otomatisasi Ekosistem Google Flow di Arena.ai (Setiap Sesi Baru & Multi-Akun)

Dokumen ini merangkum arsitektur menyeluruh serta SOP praktis agar setiap kali Anda membuka **sesi baru di Arena.ai Agent Mode**, seluruh ekosistem **`flow-mcp` + `flow-tools-mcp` + Engine Pendukung + Skills + Sesi Akun Cookies** langsung terpasang dan siap dipakai secara otomatis.

Seluruh file pembangunnya sudah disiapkan dan diperbarui di workspace ini:
1. **Folder Repo Siap Push**: `/home/user/arena-flow-bootstrap/`
2. **Paket Tunggal Siap Unduh (`1.8 MB`)**: `/home/user/arena-flow-starter-kit.zip`

---

## 1. Jawaban Penting: Apakah Harus Connect Repo GitHub / Connector di Awal?

**Tidak wajib, dan tidak memakai menu "Connected Apps" Arena.**

1. **Status Connector di Arena**:
   - Connector aplikasi `github` bawaan Arena berstatus **`unsupported`**, dan untuk menjalankan Google Flow **tidak diperlukan connector aplikasi eksternal apa pun**.
   - Connector lain (seperti *Notion* atau *Google Drive*) **100% opsional**—hanya relevan bila suatu saat Anda ingin menyuruh Agent membaca naskah cerita/brief dari dokumen Notion/Drive Anda.
2. **Cara Terbaik Memulai Sesi Baru (Mode Hybrid)**:
   - **Jalur A — Via Repo GitHub Publik (1 Prompt Tanpa Upload Bootstrap)**:  
     Push isi folder `arena-flow-bootstrap` ke akun GitHub Anda sekali saja. Karena isinya murni kode, skema, `SKILL.md`, dan binary Whisper (tanpa cookie/kredensial apa pun—diproteksi `.gitignore`), sandbox Arena di sesi baru langsung melakukan `git clone` tanpa login GitHub. *(File cookies tetap dilampirkan terpisah dari Mac Anda agar tetap rahasia).*
   - **Jalur B — Via Upload File `arena-flow-starter-kit.zip` (Tanpa GitHub Sama Sekali)**:  
     Simpan `arena-flow-starter-kit.zip` (`1.8 MB`) di Mac Anda. Setiap buka sesi baru, cukup *drag-and-drop* file ZIP tersebut (bahkan bisa **sekaligus** bersama file `flow-cookies.json` Anda dalam 1 pesan pertama!).

---

## 2. Arsitektur Keseluruhan yang Dibangun Otomatis

Setiap kali bootstrap dijalankan di sesi baru, sistem membangun **5 lapisan terintegrasi**:

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                     AI AGENT ARENA.AI (Otak & Eksekutor)                     │
│  Dibimbing otomatis oleh:                                                    │
│  • AGENT-BOOTSTRAP.md (SOP instalasi, Live Preview, multi-akun & recovery)   │
│  • skills/google-flow-full-ecosystem/SKILL.md (+ skill tambahan Anda)        │
│  • schemas/google-flow-tools.schema.json + ~/.flow-mcp/tool-recipes/*.json   │
└───────────────────┬──────────────────────────────────────┬───────────────────┘
                    │ via `flow-cli` (HTTP 8787 + Token)   │ via `flow-tools-cli` (MCP Stdio)
                    ▼                                      ▼
┌─────────────────────────────────────┐  ┌─────────────────────────────────────┐
│   MCP 1: GTAI-1/flow-mcp (22 Tools) │  │ MCP 2: flow-tools-mcp (9 Tools)     │
│ • Otomatis git clone versi terbaru  │  │ • Sidecar mandiri (0% konflik git)  │
│ • Auto-patch Arena (*.e2b.app, HEAD)│  │ • 34 Template + 39+ Community Tools │
│ • Panel Web: Flow Studio (Port 8787)│  │ • Canvas Draw, 3D Orbit, Recipes    │
└───────────────────┬─────────────────┘  └─────────────────┬───────────────────┘
                    │ Mengontrol Tab #1 (All media)        │ Mengontrol Tab #2 (Menu Tools)
                    └──────────────────┬───────────────────┘
                                       ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│          DEDICATED GOOGLE CHROME (CDP Port 9333 • DISPLAY=:99)               │
│  • Profil persisten: /home/user/.flow-mcp/chrome-profile                     │
│  • Live Preview #1 (Port 6080): Login Google (Remote Chrome via noVNC)       │
│  • Multi-Account Cookie Engine: `flow-cookie-import` & `flow-cookie-export`  │
└──────────────────────────────────────┬───────────────────────────────────────┘
                                       ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                        LAPISAN ENGINE MEDIA & SUARA                          │
│  • Node.js v22.23.5 LTS (Global PATH)                                        │
│  • FFmpeg & FFprobe 7.1 (rakit video, trim presisi, musik, loudness)         │
│  • Whisper.cpp Prebuilt x64 (`whisper-cli` + VAD — siap < 1 detik!)          │
│  • Kokoro TTS Lokal (28 suara gratis, CPU non-CUDA) + Opsi Gemini TTS Key    │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Persiapan Awal di Mac Anda (Cukup Lakukan Sekali)

1. **Unduh Bekal dari Workspace Ini ke Mac Anda**:
   - **`arena-flow-starter-kit.zip`** (`1.8 MB`) — paket semua engine, MCP, skill, dan script.
   - **`flow-cookies.json`** — file sesi akun Google Flow Anda (disarankan beri nama rapi di Mac bila punya beberapa akun, misalnya `flow-akun-1.json`, `flow-akun-2.json`, dst.).
2. *(Opsional — Jika Ingin Mode GitHub)*: Ekstrak `arena-flow-starter-kit.zip` di Mac, lalu push folder `arena-flow-bootstrap` ke GitHub Anda:
   ```bash
   cd arena-flow-bootstrap
   git init && git add . && git commit -m "Initial Arena.ai Google Flow bootstrap"
   git branch -M main
   git remote add origin https://github.com/USERNAME_ANDA/arena-flow-bootstrap.git
   git push -u origin main
   ```
   > **PENTING**: **Jangan pernah** memasukkan file `flow-cookies*.json` ke dalam repo GitHub. Simpan file cookies khusus di folder pribadi Mac Anda.

---

## 4. Cara Memulai Sesi Baru (Bisa Sekaligus Langsung Login!)

### Cara Paling Cepat (1 Pesan = Install Semua + Langsung Login Akun Pilihan Anda)

#### A. Jika Pakai File ZIP + Cookies Sekaligus:
Lampirkan **2 file sekaligus** di pesan pertama sesi baru (**`arena-flow-starter-kit.zip`** + **`flow-akun-1.json`**), lalu kirim prompt ini:

```text
Ekstrak arena-flow-starter-kit.zip dari /home/user/uploads ke /home/user, lalu baca dan jalankan seluruh instruksi di /home/user/arena-flow-bootstrap/AGENT-BOOTSTRAP.md (termasuk import cookies yang saya lampirkan dengan --shred) sampai siap pakai.
```

#### B. Jika Pakai Repo GitHub + Lampirkan Cookies:
Lampirkan **1 file cookies** (**`flow-akun-1.json`**) di pesan pertama, lalu kirim prompt ini:

```text
Clone https://github.com/USERNAME_ANDA/arena-flow-bootstrap.git ke /home/user/arena-flow-bootstrap, lalu baca dan jalankan seluruh instruksi di /home/user/arena-flow-bootstrap/AGENT-BOOTSTRAP.md (termasuk import cookies yang saya lampirkan dengan --shred) sampai siap pakai.
```

> *Hasilnya:* Dalam ~1 menit, Agent menginstal seluruh engine, menyalakan **Flow Studio (`8787`)** & **Remote Chrome (`6080`)**, menyuntikkan cookies akun Anda, menghapus bersih file upload cookies (`--shred`), membuka proyek Flow, dan melaporkan sisa kredit siap pakai!

---

## 5. Panduan Lengkap Memasukkan & Mengganti Cookies ke Agent (Akun Sama maupun Beda Akun)

Tool **`flow-cookie-import`** sudah dirancang khusus mendukung **Single-Account** maupun **Rotasi Multi-Akun** tanpa bentrok sesi.

### Skenario A — Memasukkan Cookies Setelah Sandbox Menyala (Login Pertama / Akun yang Sama)
Jika saat membuka sesi baru tadi Anda belum melampirkan cookies (atau cookies lama diperbarui):
1. Lampirkan file `flow-cookies.json` (atau `flow-akun-1.json`) ke kolom chat Arena.
2. Ketik instruksi singkat ini:
   ```text
   Import file cookies ini ke Flow pakai --shred lalu cek flow_status.
   ```
3. **Apa yang dikerjakan Agent otomatis?**
   - Menjalankan `flow-cookie-import /home/user/uploads/<nama-file>.json --shred` (tanpa pernah membuka/menampilkan isi teks token di chat).
   - Mengarahkan Chrome ke `https://flow.google.com/?hl=en`, membuka/membuat proyek, menghancurkan file upload cookies, dan melaporkan sisa kredit.

---

### Skenario B — Mengganti ke Cookies Berbeda / Beda Akun di Tengah Sesi (Rotasi Kredit!)
Misalnya kredit harian `Akun 1` sudah habis (`0` kredit) dan Anda ingin langsung lanjut kerja memakai `Akun 2` (`flow-akun-2.json`) **di sesi chat yang sedang berjalan tanpa setup ulang**:

1. Cukup lampirkan file **`flow-akun-2.json`** ke chat, lalu ketik:
   ```text
   Ganti akun Flow ke file cookies baru ini pakai --shred, buat/buka project baru, lalu cek sisa kreditnya.
   ```
2. **Apa yang dikerjakan `flow-cookie-import` secara otomatis di belakang layar?**
   - **Membersihkan Sesi Lama (`Clean Switch`)**: Menghapus seluruh cookies `Akun 1` serta membersihkan `localStorage`, `sessionStorage`, dan `IndexedDB` di `flow.google.com` & `accounts.google.com` agar tidak terjadi bentrok akun (*account mismatch / redirect loop*).
   - **Menutup Tab Proyek Lama**: Otomatis menutup Tab #2 (`Tools`) atau tab proyek milik `Akun 1` agar `Akun 2` tidak terkena error `403 Project Not Found`.
   - **Menyuntikkan Cookies `Akun 2`** & mengarahkan Tab #1 ke beranda `Akun 2`, membuat proyek kerja baru (`flow_new_project`), serta menghapus bersih file `flow-akun-2.json` dari folder upload (`--shred`).
   - *(Catatan penting Multi-Akun)*: Proyek dan karakter di Google Flow melekat pada masing-masing akun Google. Namun semua video/gambar yang **sudah terunduh** ke `/home/user/flow-mcp-out/` di workspace tetap aman dan tetap bisa digabung (`flow_assemble` / `flow_captions`) lintas akun!

---

### Skenario C — Cara Membuat File Cookies untuk Akun ke-2, ke-3, dst.
Jika Anda memiliki akun Google lain yang belum punya file `.json`-nya, ada **2 cara mudah** membuatnya:

#### Cara 1 — Langsung dari Browser Chrome di Mac Anda *(Paling Cepat, 20 Detik)*
1. Buka profil Chrome (atau jendela *Incognito* baru) di Mac Anda, lalu login ke `https://flow.google.com` menggunakan **Akun ke-2**.
2. Klik ikon ekstensi **Cookie-Editor** → klik **Export** → pilih **JSON** *(otomatis tersalin ke clipboard Mac)*.
3. Buka aplikasi teks di Mac (TextEdit *Plain Text* / VS Code), paste isinya, lalu simpan sebagai **`flow-akun-2.json`**.  
   *(Jika tadi pakai Incognito: setelah menyimpan file JSON-nya, **tutup saja jendela Incognito** tanpa menekan tombol Sign Out—kalau menekan Sign Out, token cookies akan ikut mati di server Google!).*

#### Cara 2 — Login di Remote Chrome Sandbox Ini, Lalu Minta Agent Eksporkan
1. Buka Live Preview **`Login Google (Remote Chrome)`** (port `6080`), login ke akun baru tersebut sampai masuk ke halaman Google Flow.
2. Ketik di chat ke Agent:
   ```text
   Eksporkan cookies akun Flow yang sedang aktif sekarang ke file flow-akun-2.json agar bisa saya download.
   ```
3. Agent akan menjalankan `flow-cookie-export /home/user/flow-akun-2.json` dan membukanya di panel kanan untuk langsung Anda klik **Download** ke Mac.

---

## 6. Cara Merawat Skill, Schema, Resep UI, & Engine Tambahan

Agar kustomisasi Anda **selalu terbawa otomatis** ke sesi-sesi baru berikutnya, simpan di dalam `arena-flow-bootstrap/`:

| Komponen | Lokasi di Paket Bootstrap | Keterangan |
| :--- | :--- | :--- |
| **Skill Utama & Tambahan** | `skills/<nama-skill>/SKILL.md` | Semua folder di dalam `skills/` otomatis disalin ke `/home/user/skills/` dan dibaca oleh Agent. |
| **Kontrak 34 Template Tools** | `flow-tools-mcp/schemas/google-flow-tools.schema.json` | Ganti/perbarui file ini jika Anda punya definisi parameter detail dari `Google Flow.md`. |
| **Cache Resep UI (`tool-recipes`)** | `recipes/*.json` | Saat Agent berhasil mengkalibrasi suatu tool di sesi berjalan (`/home/user/.flow-mcp/tool-recipes/*.json`), minta Agent menyalinnya ke `arena-flow-bootstrap/recipes/` lalu buat ulang ZIP / `git push`. |
| **Suara Google AI Studio (Opsional)** | Variabel `GEMINI_API_KEY` | Kokoro TTS lokal (28 suara) langsung aktif gratis tanpa key. Untuk suara Gemini TTS, jalankan `flow-cli set_key '{"key":"AIza..."}'`. |

---

## 7. Penanganan Sesi Idle (*Resume*) & Penutupan Sesi Aman

- **Saat Sesi Idle / Muncul Tombol *Resume Preview***:  
  Klik tombol **Resume** pada preview Arena (atau ketik *"Resume layanan Flow"*). Agent otomatis menjalankan `/home/user/flow-mcp/start-services.sh` dan menghidupkan kembali port `8787` & `6080` beserta sesi Chrome aktif Anda.
- **Menghapus File Cookies Sementara & Sesi Saat Selesai**:  
  - Selalu sertakan kata **`pakai --shred`** saat mengunggah file cookies agar file `.json` di `/home/user/uploads/` langsung dihancurkan detik itu juga setelah masuk ke Chrome.
  - Di akhir pekerjaan, Anda bisa mengatakan: *"Logout dan bersihkan sesi Chrome Flow"* untuk menghapus `/home/user/.flow-mcp/chrome-profile`.

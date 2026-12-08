# AGENT-BOOTSTRAP.md — Instruksi Otomatis untuk AI Agent Arena.ai

Dokumen ini adalah SOP eksekusi otomatis bagi **AI Agent Arena.ai** setiap kali memulai sesi baru, memulihkan sesi yang terputus, atau menerima/mengganti akun cookies Google Flow. **Jalankan langkah yang sesuai secara langsung tanpa perlu bertanya ulang ke user.**

---

## A. Saat Sesi Baru Dimulai (Fresh Sandbox)

### Langkah 1 — Jalankan Installer Utama (`bash` tool)
Jalankan perintah berikut dengan `timeout: 600` (mode rootless pertama kali bisa sampai `1200` karena unduhan paket besar):
```bash
bash /home/user/arena-flow-bootstrap/bootstrap.sh
```
*(Jika dijalankan dari repo GitHub, clone repo ke `/home/user/arena-flow-bootstrap` terlebih dahulu).*

**Mode ROOTLESS otomatis:** bila `sudo -n true` gagal (sandbox minta password), bootstrap tidak berhenti — semua paket sistem diunduh **tanpa sudo** ke `/home/user/tools/sysroot` lalu dibungkus wrapper di `/home/user/tools/bin` (ffmpeg, Xvfb, x11vnc, websockify, chromium, dll). Lanjutkan Langkah 2 seperti biasa; banner akhir akan menulis `mode: ROOTLESS`.

### Langkah 2 — Nyalakan 4 Layanan Background (`start_process` tool)
Penting: Di Arena.ai, hanya port yang bind ke **`0.0.0.0`** yang muncul sebagai **Live Preview** untuk user. Jalankan keempat `start_process` berikut dengan konfigurasi persis ini:

1. **Layar Virtual X11 (`:99`)**:
   - `name`: `Virtual Display :99`
   - `command`: `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" && Xvfb :99 -screen 0 1920x1080x24 -ac`
2. **VNC Backend Internal (`127.0.0.1:5900` — WAJIB pakai `-localhost` agar tidak membuat preview kosong)**:
   - `name`: `VNC backend (internal)`
   - `command`: `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" && x11vnc -display :99 -localhost -rfbport 5900 -forever -shared -nopw -xkb -noshm`
3. **Live Preview #1 — Login Google Remote Chrome (`0.0.0.0:6080`)**:
   - `name`: `Login Google (Remote Chrome)`
   - `command`: `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" && websockify --web=/home/user/tools/novnc 0.0.0.0:6080 127.0.0.1:5900`
4. **Live Preview #2 — Flow Studio (`0.0.0.0:8787`)**:
   - `name`: `Flow Studio`
   - `command`: `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" && export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib" && export DISPLAY=":99" && node /home/user/flow-mcp/dist/studio.js`
5. **Chromium Flow CDP (`127.0.0.1:9333`)**:
   - `name`: `Flow Chrome`
   - `command`: `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" && export DISPLAY=":99" && chromium --user-data-dir=/home/user/.flow-mcp/chrome-profile --remote-debugging-port=9333 --no-first-run --no-default-browser-check --disable-dev-shm-usage --disable-gpu --window-position=0,0 --window-size=1920,1080 "https://flow.google.com/?hl=en"`
   - Catatan (per 6 Des 2026): `google-chrome` tidak ada di container — install deb-nya OOM di RAM 2 GB. Pakai **`chromium`**; `FLOW_MCP_CHROME=/usr/bin/chromium` sudah diset di `mcp-config.json` dan `chrome.ts` otomatis mendeteksinya.

### Langkah 3 — Buka Chrome Murni di `:99` & Cek Apakah User Sekaligus Melampirkan File Cookies
1. Jalankan (script otomatis memilih `google-chrome`/`chromium` + mengekspor `FLOW_MCP_CHROME`):
   ```bash
   /home/user/tools/bin/launch-login-chrome.sh
   ```
1b. **VERIFIKASI JENDELA — anti layar hitam (wajib sebelum melaporkan "layanan siap"):**
   ```bash
   xdotool search --onlyvisible --class chromium | head -1
   ```
   - **Kosong** → jalankan ulang `/home/user/tools/bin/launch-login-chrome.sh`, tunggu 2 dtk, ulangi. Masih kosong → `tail -20 /tmp/flow-chrome.log` lalu cek `/proc/loadavg` (tunggu bila load 1 menit ≥2 — chromium mudah OOM di RAM 2 GB).
   - **Jangan pernah klaim "siap" sebelum perintah ini mengembalikan ID jendela.**
   - Infobar `unsupported command-line flag: --no-sandbox` = **NORMAL di mode rootless** (chromium wajib flag itu di container tanpa root) — abaikan, jangan dihapus flag-nya.
2. **Periksa `/home/user/uploads/`!**
   - **JIKA user melampirkan file cookies (`.json` atau `.txt`) bersamaan di pesan pertama**:
     Langsung suntikkan dan hapus file cookies tersebut, buat/buka proyek awal bila belum masuk proyek, lalu cek status:
     ```bash
     flow-cookie-import "/home/user/uploads/<nama-file-cookies>" --shred
     flow-cli status
     ```
     *(Jika `signedIn: true` namun `inProject: false`, panggil `flow-cli new_project '{"title":"Workspace"}'` agar langsung siap generate!)*
   - **JIKA user BELUM melampirkan file cookies**:
     **JANGAN** memanggil `flow-cli status` dulu (agar tidak membuka tab baru di atas halaman Sign-In Google). Cukup verifikasi `flow-cli caption_setup && flow-tools-cli list`, baca `/home/user/skills/google-flow-full-ecosystem/SKILL.md`, lalu kabari user bahwa mereka bisa langsung upload file JSON cookies atau login lewat preview port `6080`.

---

## B. SOP Memasukkan / Mengganti Cookies Akun (Akun Sama maupun Beda Akun)

1. **Saat User Mengirim File Cookies Baru (Baik Login Awal maupun Ganti Akun / Rotasi Kredit)**:
   - **DILARANG** menampilkan isi nilai token cookies di log chat (`cat` / `read_file`).
   - Langsung jalankan:
     ```bash
     flow-cookie-import "/home/user/uploads/<nama-file-cookies>" --shred
     ```
     *(Secara default `flow-cookie-import` otomatis membersihkan cookies & storage akun lama, menutup Tab #2 milik akun lama agar tidak error `403 Project Not Found`, menyuntikkan cookies akun baru, mengarahkan Tab #1 ke `https://flow.google.com/?hl=en`, dan menghancurkan file upload dengan `--shred`).*
   - Lanjutkan verifikasi sesi akun baru:
     ```bash
     flow-cli status
     ```
   - Jika `signedIn: true` tetapi `inProject: false` (karena baru mendarat di dashboard beranda akun baru), jalankan `flow-cli new_project '{"title":"FlowProject"}'` (atau minta user klik proyek yang diinginkan) lalu laporkan sisa `credits_remaining` akun baru tersebut!

2. **Saat User Login Manual Akun Baru di Remote Chrome & Ingin Menyimpan Cookies-nya**:
   - Jalankan `flow-cookie-export /home/user/flow-cookies-baru.json` (tidak pernah mencetak isi token ke stdout), lalu buka dengan `present_file` agar user bisa mengunduhnya ke Mac.

3. **Bila setelah import `flow-cli status` MASIH menampilkan halaman login Google (minta password)** = cookies **DITOLAK** Google (kedaluwarsa / tidak lengkap) — **jangan** mengulang import:
   - Minta user login **manual** lewat preview port `6080` (pastikan input noVNC sehat dulu — seksi **F**).
   - Setelah user masuk, jalankan `flow-cookie-export /home/user/flow-cookies-baru.json` lalu `present_file` — user menyimpan cookies **baru** untuk pemakaian berikutnya.
   - Laporkan penyebabnya ke user dengan jujur: file cookies lama sudah tidak berlaku, bukan kegagalan tool.

---

## C. Cara Memanggil 31 Tools Ekosistem Google Flow

- **MCP 1 (`flow-mcp` — 22 tools, Tab #1 `All media`)**: `flow-cli <method> ['{"json":"args"}']`
- **MCP 2 (`flow-tools-mcp` — 9 tools, Tab #2 `Tools`)**: `flow-tools-cli <tool_name> ['{"json":"args"}']`
- Selalu patuhi aturan orkestrasi di `/home/user/skills/google-flow-full-ecosystem/SKILL.md` (jangan jalankan `flow-cli` dan `flow-tools-cli` secara paralel di detik yang sama).

---

## D. Saat User Meminta "Resume Preview" Setelah Sesi Idle

1. Jalankan `/home/user/flow-mcp/start-services.sh` via `bash`.
2. Periksa proses hidup (`ps aux`, `ss -tlnp`), nyalakan ulang layanan yang mati lewat `start_process` (`0.0.0.0:8787` dan `0.0.0.0:6080`), serta jalankan `/home/user/tools/bin/launch-login-chrome.sh` jika Chrome belum aktif.

---

## E. Pipeline AI-Video + Remotion (Opsional)

**Kapan dijalankan:** brief memakai jalur *foto/gambar arsip → image-to-video (Flow) → komposit kinetic type (Remotion) + sinkron per kata (WhisperX)*. Jalur code-drawn (lemo-opuscar) **tidak** membutuhkan langkah ini — lewati seksi ini.

1. **Install idempoten** (boleh diulang kapan saja; lewati bila komponen sudah terpasang; `timeout: 900`):
   ```bash
   bash /home/user/arena-flow-bootstrap/bootstrap.sh --with-pipeline
   ```
   Atau satu per satu: `--with-remotion` / `--with-whisperx`.

2. **Verifikasi:**
   ```bash
   npx --prefix /home/user/remotion remotion versions
   whisperx --help >/dev/null && echo OK
   ```

3. **Aturan main di kotak RAM 2 GB:**
   - Render Remotion selalu: `cd /home/user/remotion && npx remotion render src/index.js Main out/clip.mp4 --concurrency=1 --image-format=jpeg`
   - Render pertama mengunduh Chrome Headless Shell (~150 MB, sekali saja, butuh jaringan).
   - WhisperX mengunduh model alignment saat pertama dipakai; torch sudah dikunci **CPU-only** (jangan hapus index `download.pytorch.org/whl/cpu`).

4. **Alur kerja:** brief → Flow (`start-frame` + motion prompt) → klip di `/home/user/flow-mcp-out/` → `whisperx` (word-timestamps) → Remotion (counter, pita diagonal, teks sinkron beat) → review.

Lokasi komponen: proyek Remotion = `/home/user/remotion/` · venv WhisperX = `/home/user/tools/whisperx-venv/` (wrapper CLI: `/home/user/tools/bin/whisperx`).

---

## F. Troubleshooting NoVNC (Layar Hitam / Klik-Ketik Mati)

### F1 — Layar hitam (preview terhubung tapi kosong)
1. `pgrep -af "Xvfb|x11vnc|websockify"` — pastikan ketiganya hidup.
2. `xdotool search --onlyvisible --class chromium | head -1` — **kosong** = Chrome belum jalan → jalankan `/home/user/tools/bin/launch-login-chrome.sh`, tunggu 2 dtk, ulangi. Masih kosong → `tail -20 /tmp/flow-chrome.log`.
3. Bila `/proc/loadavg` (1 menit) ≥2 → tunggu dulu sampai turun, ulangi langkah2.

### F2 — Klik/ketik tidak masuk (halaman tetap tampil/live)
1. **Client:** panel ⚙ noVNC → pastikan **View only = OFF**; tutup panel, klik sekali di area **halaman** (bukan sidebar noVNC) untuk ambil fokus, lalu uji.
2. **Server:** `pgrep -af x11vnc` → wajib **tanpa `-viewonly`**. Bila flag mencurigakan atau setelah restart masih mati:
   ```bash
   pkill x11vnc; sleep 1
   export PATH="/home/user/tools/bin:$PATH"
   x11vnc -display :99 -localhost -rfbport 5900 -forever -shared -nopw -xkb -noshm >/tmp/x11vnc.log 2>&1 &
   ```
   Lalu minta user refresh preview port `6080`.
3. **Bukti input diterima X** — agent **IZIN** mengirim klik/keyboard via `xdotool` ke jendela Chromium untuk verifikasi ini (**DILARANG** mengetik/mengirim password user — password hanya diketik user sendiri):
   ```bash
   W=$(xdotool search --onlyvisible --class chromium | head -1)
   xdotool windowactivate --sync "$W"
   xdotool key Escape        # bubble "Restore pages?" harus ikut tertutup
   ```
4. Bila langkah3 berhasil (X menerima input) tetapi klik user **tetap mati** di preview → gangguannya di jalur **preview Arena**, bukan VNC — laporkan apa adanya ke user; **jangan** melakukan restart membabi buta berulang kali.

### F3 — Infobar `--no-sandbox`
Peringatan `You are using an unsupported command-line flag: --no-sandbox` **normal di mode rootless** (chromium tidak bisa start tanpa flag itu di container tanpa root). Abaikan; **jangan** menghapus flag-nya. (Bubble "Restore pages?" sudah dihilangkan otomatis oleh `launch-login-chrome.sh` v1.2.1.)

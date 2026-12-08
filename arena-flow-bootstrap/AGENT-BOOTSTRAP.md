# AGENT-BOOTSTRAP.md — Instruksi Otomatis untuk AI Agent Arena.ai

Dokumen ini adalah SOP eksekusi otomatis bagi **AI Agent Arena.ai** setiap kali memulai sesi baru, memulihkan sesi yang terputus, atau menerima/mengganti akun cookies Google Flow. **Jalankan langkah yang sesuai secara langsung tanpa perlu bertanya ulang ke user.**

---

## A. Saat Sesi Baru Dimulai (Fresh Sandbox)

### Langkah 1 — Jalankan Installer Utama (`bash` tool)
Jalankan perintah berikut dengan `timeout: 600`:
```bash
bash /home/user/arena-flow-bootstrap/bootstrap.sh
```
*(Jika dijalankan dari repo GitHub, clone repo ke `/home/user/arena-flow-bootstrap` terlebih dahulu).*

### Langkah 2 — Nyalakan 4 Layanan Background (`start_process` tool)
Penting: Di Arena.ai, hanya port yang bind ke **`0.0.0.0`** yang muncul sebagai **Live Preview** untuk user. Jalankan keempat `start_process` berikut dengan konfigurasi persis ini:

1. **Layar Virtual X11 (`:99`)**:
   - `name`: `Virtual Display :99`
   - `command`: `Xvfb :99 -screen 0 1920x1080x24 -ac`
2. **VNC Backend Internal (`127.0.0.1:5900` — WAJIB pakai `-localhost` agar tidak membuat preview kosong)**:
   - `name`: `VNC backend (internal)`
   - `command`: `x11vnc -display :99 -localhost -rfbport 5900 -forever -shared -nopw -xkb -noshm`
3. **Live Preview #1 — Login Google Remote Chrome (`0.0.0.0:6080`)**:
   - `name`: `Login Google (Remote Chrome)`
   - `command`: `websockify --web=/home/user/tools/novnc 0.0.0.0:6080 127.0.0.1:5900`
4. **Live Preview #2 — Flow Studio (`0.0.0.0:8787`)**:
   - `name`: `Flow Studio`
   - `command`: `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" && export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib" && export DISPLAY=":99" && node /home/user/flow-mcp/dist/studio.js`

### Langkah 3 — Buka Chrome Murni di `:99` & Cek Apakah User Sekaligus Melampirkan File Cookies
1. Jalankan:
   ```bash
   /home/user/tools/bin/launch-login-chrome.sh
   ```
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

---

## C. Cara Memanggil 31 Tools Ekosistem Google Flow

- **MCP 1 (`flow-mcp` — 22 tools, Tab #1 `All media`)**: `flow-cli <method> ['{"json":"args"}']`
- **MCP 2 (`flow-tools-mcp` — 9 tools, Tab #2 `Tools`)**: `flow-tools-cli <tool_name> ['{"json":"args"}']`
- Selalu patuhi aturan orkestrasi di `/home/user/skills/google-flow-full-ecosystem/SKILL.md` (jangan jalankan `flow-cli` dan `flow-tools-cli` secara paralel di detik yang sama).

---

## D. Saat User Meminta "Resume Preview" Setelah Sesi Idle

1. Jalankan `/home/user/flow-mcp/start-services.sh` via `bash`.
2. Periksa proses hidup (`ps aux`, `ss -tlnp`), nyalakan ulang layanan yang mati lewat `start_process` (`0.0.0.0:8787` dan `0.0.0.0:6080`), serta jalankan `/home/user/tools/bin/launch-login-chrome.sh` jika Chrome belum aktif.

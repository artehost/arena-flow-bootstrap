# AGENT-BOOTSTRAP.md — Instruksi Otomatis untuk AI Agent Arena.ai (kit v1.3)

Dokumen ini adalah SOP eksekusi otomatis bagi **AI Agent Arena.ai** setiap kali memulai sesi baru, memulihkan sesi yang terputus, atau menerima/mengganti akun cookies Google Flow. **Jalankan langkah yang sesuai secara langsung tanpa perlu bertanya ulang ke user.**

---

## 0. ATURAN KERAS (baca dulu — semuanya berasal dari kegagalan nyata)

1. **Panel "Browser" Arena = READ-ONLY bagi user.** Live view tool `browser` disiarkan oleh `x11vnc -viewonly` milik Arena (display `:0`). User **tidak bisa** klik/ketik di sana. **JANGAN** pernah membuka halaman login Google / noVNC di tool `browser` lalu menyuruh user login di situ. Login user **hanya** lewat **panel Preview port `6080`** (atau URL tunnel, seksi F4). Bila agent memakai tool `browser` untuk verifikasi noVNC, **tutup tab-nya** sesudahnya.
2. **Sandbox Arena SUDAH punya Xvfb `:0`, x11vnc `:21211 -viewonly`, websockify `:21210` milik browser Arena.** Karena itu **DILARANG** `pkill`/`killall`/`pgrep` berdasarkan **nama** (`pkill x11vnc`, `pgrep -af x11vnc`, `pkill websockify`, `pkill chromium`). Selalu periksa berdasarkan **port/display**: `ss -ltnp 'sport = :5900'`, `ss -ltnp 'sport = :6080'`, `ls /tmp/.X11-unix/X99`. Flag `-viewonly` yang terlihat di `ps` itu **milik Arena, BUKAN bug kit** — jangan "diperbaiki".
3. **JANGAN mematikan Chrome Flow** (`pkill chromium`, kill port 9333) setelah user login — sesi Google rusak/hilang dan user harus login ulang (terjadi 9 Des 2026).
4. **URL `https://6080-<sandbox>.e2b.app` TIDAK bisa dibuka di tab biasa** — dijaga token (`403 … e2b-traffic-access-token is missing`). Arahkan user ke **panel Preview di UI Arena**, bukan menyalin URL. Butuh tab biasa → pakai tunnel (F4).
5. **Selama user login, hentikan pekerjaan berat** (npm install, apt, render Remotion, pip torch). RAM 2 GB + CPU penuh = input noVNC tertunda 5–30 dtk dan tab Chrome bisa crash (`Target crashed`) → kelihatan seperti "klik/ketik tidak berfungsi".
6. **Layanan latar WAJIB lewat `start_process`**, bukan `bash … &` — hanya proses dari `start_process` yang bind `0.0.0.0` di jendela startup yang didaftarkan sebagai Preview.
7. **Password Google hanya diketik user sendiri.** Agent boleh mengirim klik/tombol non-rahasia via `xdotool` hanya untuk diagnosis (F3).

---

## A. Saat Sesi Baru Dimulai (Fresh Sandbox)

### Langkah 1 — Installer utama (`bash`, `timeout: 900`; rootless pertama kali s/d `1200`)
```bash
[ -d /home/user/arena-flow-bootstrap/.git ] || git clone --depth 1 https://github.com/artehost/arena-flow-bootstrap.git /home/user/arena-flow-bootstrap
bash /home/user/arena-flow-bootstrap/bootstrap.sh
```
**Mode ROOTLESS otomatis:** bila `sudo -n true` gagal, paket sistem diunduh tanpa sudo ke `/home/user/tools/sysroot` + wrapper di `/home/user/tools/bin`. Banner akhir menulis `mode: ROOTLESS`.
**Sudah pernah bootstrap di workspace ini (reboot/sesi lanjutan)?** Tetap jalankan `bootstrap.sh` (idempoten; paket apt, binary Node, dan bit eksekusi **tidak** ikut snapshot) — atau minimal `bash /home/user/flow-mcp/start-services.sh`.

### Langkah 2 — Nyalakan 3 layanan latar (`start_process`), URUT:

| # | `name` | `command` | Port |
|---|---|---|---|
| 1 | `Login Google (Remote Chrome)` | `bash /home/user/tools/bin/start-desktop.sh` | `0.0.0.0:6080` (Preview) · `127.0.0.1:5900` |
| 2 | `Flow Studio` | `export PATH="/home/user/tools/bin:/usr/local/bin:$PATH" LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib" DISPLAY=":99" FLOW_MCP_CHROME="$(cat /home/user/.flow-mcp/chrome-path)" && node /home/user/flow-mcp/dist/studio.js` | `0.0.0.0:8787` (Preview) |

`start-desktop.sh` = Xvfb `:99` + **openbox** + x11vnc (`-localhost`) + websockify **`--heartbeat=10`** + supervisor auto-restart tiap 10 dtk (aman berdampingan dengan browser Arena — semua cek berbasis port/display). Jangan menyalakan Xvfb/x11vnc/websockify satu per satu lagi.

Lalu (`bash`) — Chrome login **murni** tanpa Playwright, terlepas (`setsid`) sehingga tidak ikut mati bila proses lain dihentikan:
```bash
/home/user/tools/bin/launch-login-chrome.sh
```
**Verifikasi wajib sebelum bilang "siap":**
```bash
ss -ltnH 'sport = :6080' | grep -q . && echo "noVNC OK"
curl -fsS http://127.0.0.1:9333/json/version >/dev/null && echo "Chrome CDP OK"
DISPLAY=:99 xdotool search --onlyvisible --class chromium | head -1    # harus mengembalikan ID jendela
```
Kosong → `tail -20 /tmp/flow-chrome.log` & cek `/proc/loadavg` (tunggu bila load ≥2). Infobar `--no-sandbox` di mode rootless = **normal**.

### Langkah 3 — Cookies atau login manual
1. **Periksa `/home/user/uploads/`.**
   - **Ada file cookies (`.json`/`.txt`)** → `flow-cookie-import "/home/user/uploads/<file>" --shred` lalu `flow-cli status`. `signedIn:true` + `inProject:false` → `flow-cli new_project '{"title":"Workspace"}'`.
   - **Tidak ada cookies** → **jangan** panggil `flow-cli status` dulu (membuka tab di atas halaman Sign-In). Verifikasi `flow-cli caption_setup && flow-tools-cli list`, baca `/home/user/skills/google-flow-full-ecosystem/SKILL.md`, lalu kirim ke user **template pesan login** di bawah.
2. **Template pesan login untuk user** (sesuaikan):
   > Buka **panel Preview → port 6080** di Arena (bukan panel Browser — itu hanya tontonan). **Klik sekali di layar** untuk memberi fokus, lalu login Google seperti biasa. Input bisa tertunda beberapa detik — tunggu, jangan klik berulang. Kalau panel macet di "Waking the sandbox…" lebih dari 30 dtk atau klik tidak masuk, bilang saja — saya siapkan link cadangan.
3. **Setelah user bilang sudah login:** `flow-cli status` → bila `inProject:false` buka/buat proyek. Lalu **WAJIB** simpan cookies baru agar sesi berikutnya tidak perlu login lagi (profil Chrome **tidak** ikut snapshot workspace):
   ```bash
   flow-cookie-export /home/user/flow-cookies-baru.json
   ```
   lalu `present_file` → minta user mengunduhnya ke Mac (dan menghapusnya dari workspace sesudahnya).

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

## D. Saat User Meminta "Resume Preview" / Setelah Idle atau Reboot

1. `bash /home/user/flow-mcp/start-services.sh` — memulihkan bit eksekusi, **binary Node v22** (hilang dari snapshot), symlink, swap, `node_modules`; melaporkan paket apt yang hilang (→ jalankan ulang `bootstrap.sh`).
2. Cek berbasis **port** (bukan nama proses):
   ```bash
   for p in 6080 5900 8787 9333; do printf "%s " $p; ss -ltnH "sport = :$p" | grep -q . && echo hidup || echo MATI; done
   ```
   - `6080`/`5900` mati → `start_process` `start-desktop.sh` (Langkah A2 #1). Bila proses lama masih tercatat, `stop_process` dulu.
   - `8787` mati → `start_process` Flow Studio (A2 #2).
   - `9333` mati → `/home/user/tools/bin/launch-login-chrome.sh`.
3. Profil Chrome kosong (`~/.flow-mcp/chrome-profile/Default/Cookies` tidak ada) → user perlu cookies atau login ulang (A3).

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
   - Render Remotion selalu: `cd /home/user/remotion && npx remotion render src/index.jsx Main out/clip.mp4 --concurrency=1 --image-format=jpeg`
   - Render pertama mengunduh Chrome Headless Shell (~150 MB, sekali saja, butuh jaringan).
   - WhisperX mengunduh model alignment saat pertama dipakai; torch sudah dikunci **CPU-only** (jangan hapus index `download.pytorch.org/whl/cpu`).

4. **Alur kerja:** brief → Flow (`start-frame` + motion prompt) → klip di `/home/user/flow-mcp-out/` → `whisperx` (word-timestamps) → Remotion (counter, pita diagonal, teks sinkron beat) → review.

Lokasi komponen: proyek Remotion = `/home/user/remotion/` · venv WhisperX = `/home/user/tools/whisperx-venv/` (wrapper CLI: `/home/user/tools/bin/whisperx`).

---

## F. Troubleshooting Login noVNC (Layar Hitam / "Waking the sandbox…" / Klik-Ketik Tidak Masuk)

> Hasil audit 9 Des 2026: stack di dalam sandbox (Xvfb, x11vnc, websockify, noVNC, Chromium) **terbukti menerima klik & ketik** — diuji end-to-end, baik konfigurasi lama maupun v1.3, juga lewat tunnel publik. Bila user tetap gagal, penyebabnya hampir selalu **di luar** stack: panel yang salah, proxy preview, atau beban CPU/RAM. Ikuti urutan ini, **jangan** restart membabi buta.

### F1 — User di panel yang benar?
Pastikan user membuka **panel Preview port 6080**, **bukan** panel Browser (read-only, aturan 0.1) dan **bukan** menyalin URL `6080-….e2b.app` ke tab baru (403, aturan 0.4).

### F2 — Kesehatan server (berbasis port)
```bash
for p in 6080 5900; do printf "%s " $p; ss -ltnpH "sport = :$p" | grep -o 'users:.*' || echo MATI; done
ls -l /tmp/.X11-unix/X99; DISPLAY=:99 xdotool search --onlyvisible --class chromium | head -1
tail -5 /tmp/desktop/*.log; cat /proc/loadavg; free -m | sed -n 2,3p
```
- Ada yang MATI → supervisor `start-desktop.sh` menyalakan ulang ≤10 dtk; bila proses `start_process`-nya sendiri mati → `start_process` lagi.
- Jendela Chrome kosong → `launch-login-chrome.sh`.
- Load ≥2 / swap penuh → hentikan pekerjaan berat (aturan 0.5), minta user menunggu lalu refresh.

### F3 — Bukti input sampai ke X (tanpa menyentuh password)
Uji ketik ke halaman kosong (bukan halaman login):
```bash
TID=$(curl -s -X PUT "http://127.0.0.1:9333/json/new?data:text/html,<input%20id=i%20autofocus%20style=font-size:60px>" | grep -o '"id": *"[^"]*"' | cut -d'"' -f4)
# minta user: klik kotak input di noVNC lalu ketik "tes"; kemudian baca nilainya:
node -e "const {chromium}=require('/home/user/flow-mcp/node_modules/playwright-core');(async()=>{const b=await chromium.connectOverCDP('http://127.0.0.1:9333');const p=b.contexts()[0].pages().find(x=>x.url().startsWith('data:'));console.log('nilai:',await p.evaluate(()=>document.getElementById('i').value));await b.close()})()"
curl -s -X PUT "http://127.0.0.1:9333/json/close/$TID"      # tutup tab uji
```
- Nilai **ada** → stack sehat; masalah di jalur preview user → **F4**.
- Nilai **kosong** dan server sehat → **F4** juga (bypass proxy), lalu laporkan apa adanya.

### F4 — Jalur cadangan: Cloudflare Quick Tunnel (dengan password VNC)
`start_process` name `Tunnel Login (cadangan)`, command `bash /home/user/tools/bin/start-tunnel.sh`. Output berisi URL `https://….trycloudflare.com/vnc.html?…` + **password VNC acak**. Kirim keduanya ke user; user membukanya di **tab browser biasa**, masukkan password VNC (bukan password Google), lalu login Google. **Segera setelah login:** `bash /home/user/tools/bin/start-tunnel.sh stop` + `stop_process` tunnel (URL publik — jangan dibiarkan hidup). Terbukti tembus 9 Des 2026; jeda input via tunnel ±3–6 dtk (normal).

### F5 — Infobar `--no-sandbox`
Normal di mode rootless — abaikan, jangan hapus flag-nya.

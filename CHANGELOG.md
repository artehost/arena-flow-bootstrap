# CHANGELOG

## v1.3 — 9 Des 2026 (audit klik/ketik noVNC + sesi baru)

Setiap temuan diuji di sandbox Arena nyata. Stack Xvfb/x11vnc/websockify/noVNC/Chromium **terbukti menerima klik & ketik**, baik dengan konfigurasi v1.2 maupun v1.3, termasuk lewat tunnel publik. Kegagalan login di sesi baru disebabkan hal-hal di bawah.

### Diperbaiki — penyebab langsung masalah login
- **SOP F2 menyesatkan agent.** `pgrep -af x11vnc` → "wajib tanpa `-viewonly`" → `pkill x11vnc`. Padahal setiap sandbox Arena punya `x11vnc -viewonly` **milik browser Arena** (display `:0`). Agent salah diagnosis lalu membunuh x11vnc yang salah. Seksi F ditulis ulang; semua cek kini berbasis port/display. Aturan keras 0.2 ditambahkan.
- **README Step 2 berisi instruksi yang sama** ("flag x11vnc tanpa -viewonly"), sehingga prompt user sendiri mengarahkan agent ke diagnosis yang keliru. Diperbarui.
- **Panel Browser Arena read-only** tidak pernah disebut. Kini menjadi aturan keras 0.1 dan masuk template pesan login.
- **URL `6080-….e2b.app` dijaga token** (403 bila dibuka di tab biasa). Kini didokumentasikan; jalur cadangannya tunnel.
- **websockify tanpa heartbeat** → kini `--heartbeat=10` (dari skill godotomo/arena-novnc).
- **Tanpa window manager** → kini openbox di `start-desktop.sh`.
- **Tanpa supervisor**: komponen yang mati tidak menyala lagi → kini supervisor 10 dtk.

### Baru
- `scripts/start-desktop.sh`: satu `start_process` menggantikan 3 layanan (Xvfb + openbox + x11vnc + websockify), aman berdampingan dengan browser Arena.
- `scripts/start-tunnel.sh`: Cloudflare Quick Tunnel dengan **password VNC acak wajib**, plus `stop` untuk menutupnya.
- Swap 2 GB otomatis (mode sudo), juga dipulihkan oleh `resume-services.sh`.

### Diperbaiki — bug lain
- **Binary Node v22 hilang dari snapshot** (folder pulih tanpa `bin/`/`lib/`) sehingga symlink menggantung dan `mcp-config` (`tools/bin/node`) rusak. `resume-services.sh` kini mengunduh ulang.
- **`chrome.ts` upstream tidak mengenal Chromium** ("Google Chrome not found" bila `FLOW_MCP_CHROME` kosong). `patch-flow-mcp.mjs` kini menambah jalur chromium. Bootstrap menulis `FLOW_MCP_CHROME` ke `.bashrc`, `mcp-config.json`, dan `~/.flow-mcp/chrome-path`. Klaim lama di AGENT-BOOTSTRAP ("sudah diset di mcp-config") memang tidak benar.
- **Scaffold Remotion rusak**: mengimpor `Text`, yang tidak diekspor paket `remotion` (render gagal, React error #130). Kini `.jsx` + `<div>`, dan scaffold lama dimigrasikan otomatis.
- **Blok env `.bashrc` tidak pernah diperbarui** (guard `grep tools/bin`). Kini blok bertanda yang ditulis ulang setiap bootstrap.
- `launch-login-chrome.sh`: hapus SingletonLock basi (dialog modal "profile in use" setelah reboot), `--password-store=basic` (dialog keyring), cek display `:99` dulu, membaca `chrome-path`.
- Bit eksekusi `tools/bin/*` hilang setelah reboot → `chmod` di resume.
- Cek novnc kini memakai `vnc.html` (bukan sekadar direktori). openbox dan xdotool dipasang di mode sudo maupun rootless.
- AGENT-BOOTSTRAP: Chrome tidak lagi dinyalakan dua kali (start_process dan launch-login). Kini hanya `launch-login-chrome.sh` (setsid).

### Catatan
- Skill `godotomo/arena-novnc` **tidak** disertakan mentah-mentah: skill itu mengasumsikan rootless, menyalakan Chrome kedua, dan memakai pola proses yang bentrok dengan browser Arena. Idenya (heartbeat, redirect, openbox, supervisor, tunnel) sudah diintegrasikan dan diuji di `start-desktop.sh` / `start-tunnel.sh`.
- Profil Chrome tetap **tidak** ikut snapshot workspace (ribuan file). Solusinya `flow-cookie-export` setelah login, lalu `flow-cookie-import --shred` di sesi berikutnya.

# Arena Flow Bootstrap Kit (`flow-mcp` + `flow-tools-mcp`)

Paket bootstrap otomatis **end-to-end** untuk menjalankan ekosistem penuh **Google Flow** di **Arena.ai Agent Mode** dalam satu perintah:

- **Engine Sistem**: Node.js `v22.23.5` LTS, Google Chrome Stable, FFmpeg & FFprobe, **Whisper.cpp prebuilt** (`whisper-cli` + VAD), Xvfb `:99`, `x11vnc`, `noVNC/websockify`, `zbar-tools`.
- **Core MCP (`GTAI-1/flow-mcp`)**: Otomatis tarik versi terbaru dari GitHub + auto-patch kompatibilitas Live Preview Arena (`0.0.0.0:8787`, `*.e2b.app`, `HEAD /`, Kokoro TTS CPU).
- **Sidecar MCP (`flow-tools-mcp`)**: Mengontrol Tab #2 menu **Tools** (34 Template Tools + 39+ Community Tools + Canvas Draw + 3D Orbit + Recipe Cache) tanpa mengganggu Tab #1 `All media`.
- **Login Fleksibel**: Live Preview **Remote Chrome (`6080`)** + helper **`flow-cookie-import --shred`** (inject sesi JSON dalam 5 detik tanpa tantangan QR IP cloud) + **`flow-scan-qr`**.
- **Orkestrasi AI**: Dilengkapi `AGENT-BOOTSTRAP.md` dan `skills/google-flow-full-ecosystem/SKILL.md`.

---

# Step-by-step — Sesi Baru sampai Brief

## Step 1 — Dapatkan kit (pilih salah satu)

**Opsi A — Via Repo GitHub (disarankan):**

```prompt
Clone https://github.com/artehost/arena-flow-bootstrap.git ke /home/user/arena-flow-bootstrap (timpa bila folder sudah ada), lalu baca dan jalankan seluruh instruksi di AGENT-BOOTSTRAP.md sampai siap pakai.
```

**Opsi B — Via Upload File `arena-flow-starter-kit.zip` (tanpa GitHub):**

```prompt
Ekstrak arena-flow-starter-kit.zip di /home/user/uploads ke /home/user/arena-flow-bootstrap (timpa bila folder sudah ada), lalu baca dan jalankan seluruh instruksi di AGENT-BOOTSTRAP.md sampai siap pakai.
```

> Opsional: lampirkan file cookies `.json` bersama pesan Step 1 bila sudah punya — agent menyuntik otomatis. Tanpa itu, lanjut login manual di Step 3.

## Step 2 — Siapkan pipeline & pastikan input noVNC sehat

```prompt
Brief saya memakai pipeline ai-video (Flow) + Remotion. Siapkan sekarang:

1. Jalankan: bash /home/user/arena-flow-bootstrap/bootstrap.sh --with-pipeline
   (timeout 900; idempoten; bila /proc/loadavg ≥2 tunggu dulu)

2. Verifikasi lalu laporkan hasilnya:
   npx --prefix /home/user/remotion remotion versions
   whisperx --help >/dev/null && echo OK

3. SEBELUM saya login, pastikan input noVNC sehat sesuai seksi F2
   (View only OFF, flag x11vnc tanpa -viewonly, uji xdotool). Bila gagal →
   perbaiki via seksi F dan kabari saya — jangan suruh saya login dulu.

4. Kabari saya bila siap untuk login — saya login manual lewat
   Live Preview port6080.
```

> Jalur `code-drawn (lemo-opuscar)` tidak membutuhkan Remotion/WhisperX — lewati langkah 1–2, langsung ke langkah 3.

## Step 3 — Login manual

Login Google/Flow lewat **Live Preview port 6080**, lalu kirim:

```prompt
sudah masuk
```

## Step 4 — Verifikasi sesi

```prompt
Check my Flow session
```

## Step 5 — Kirim brief

```prompt
- **Pipeline**: `ai-video (Flow) + Remotion`  atau  `code-drawn (lemo-opuscar)`
- **Brief**: …(isi)…
- **Referensi**: …(isi)…
- **Style**: slug dari `lemo-opuscar/styles/` — kunci aturannya dari `styles/<slug>/STYLE.md` contoh: Constructivist Montage `kino-montage`
- **Breakdown Adegan / Arahan Teknis / Note**: …(opsional)…
```

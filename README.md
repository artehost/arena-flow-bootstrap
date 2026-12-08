# Arena Flow Bootstrap Kit (`flow-mcp` + `flow-tools-mcp`)

Paket bootstrap otomatis **end-to-end** untuk menjalankan ekosistem penuh **Google Flow** di **Arena.ai Agent Mode** dalam satu perintah:

- **Engine Sistem**: Node.js `v22.23.5` LTS, Google Chrome Stable, FFmpeg & FFprobe, **Whisper.cpp prebuilt** (`whisper-cli` + VAD), Xvfb `:99`, `x11vnc`, `noVNC/websockify`, `zbar-tools`.
- **Core MCP (`GTAI-1/flow-mcp`)**: Otomatis tarik versi terbaru dari GitHub + auto-patch kompatibilitas Live Preview Arena (`0.0.0.0:8787`, `*.e2b.app`, `HEAD /`, Kokoro TTS CPU).
- **Sidecar MCP (`flow-tools-mcp`)**: Mengontrol Tab #2 menu **Tools** (34 Template Tools + 39+ Community Tools + Canvas Draw + 3D Orbit + Recipe Cache) tanpa mengganggu Tab #1 `All media`.
- **Login Fleksibel**: Live Preview **Remote Chrome (`6080`)** + helper **`flow-cookie-import --shred`** (inject sesi JSON dalam 5 detik tanpa tantangan QR IP cloud) + **`flow-scan-qr`**.
- **Orkestrasi AI**: Dilengkapi `AGENT-BOOTSTRAP.md` dan `skills/google-flow-full-ecosystem/SKILL.md`.

## Cara Pakai Cepat di Sesi Arena.ai Baru

### Opsi A — Via Repo GitHub (1 Prompt)
Upload/push isi folder ini ke repository GitHub Anda, lalu pada sesi Arena.ai baru cukup kirim prompt:

```text
Clone https://github.com/USERNAME_ANDA/arena-flow-bootstrap.git ke /home/user/arena-flow-bootstrap, baca AGENT-BOOTSTRAP.md, dan jalankan seluruh setup otomatisnya sampai Live Preview siap.
```

### Opsi B — Via Upload File `arena-flow-starter-kit.zip` (Tanpa GitHub)
Lampirkan file `arena-flow-starter-kit.zip` di pesan pertama sesi baru bersama kalimat:

```text
Ekstrak arena-flow-starter-kit.zip di /home/user/uploads ke /home/user/arena-flow-bootstrap, baca AGENT-BOOTSTRAP.md, dan jalankan seluruh setup otomatisnya sampai Live Preview siap.
```

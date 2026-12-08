---
name: google-flow-full-ecosystem
description: >
  Orkestrator lengkap ekosistem Google Flow dengan menggabungkan dua MCP:
  (1) 'flow' (~/flow-mcp) untuk Composer inti, Agent Batch, Edit/Extend Video,
  Characters, dan Download; serta (2) 'flow-tools' (flow-tools-mcp) untuk
  seluruh 34 Template Tools dan 39+ Community Tools pada menu Tools Google Flow.
version: "2.0.0"
---

# Aturan Emas Orkestrasi Google Flow

## 1. Pembagian Tugas Antar-MCP (JANGAN TERTUKAR)
- **Gunakan MCP `flow` (`GTAI-1/flow-mcp`)** untuk:
  - Memulai sesi & membuka Chrome: `flow_status`
  - Membuat gambar/video utama di composer: `flow_generate`, `flow_agent_images`
  - Edit/Extend/Continue video & karakter: `flow_edit`, `flow_extend`, `flow_continue`, `flow_character`, `flow_character_edit`
  - Mengunduh aset proyek atau merakit akhir: `flow_assets`, `flow_download`, `flow_assemble`, `flow_narrate`, `flow_captions`
- **Gunakan MCP `flow-tools` (`flow-tools-mcp`)** untuk:
  - **Semua 34 Template Tools** (`Simple Sketch`, `Scene Explorer`, `Mockup`, `Image Editor`, `Shot Explorer`, `Mask Magic`, `Converge`, `Grid Architect`, `Shader Effects`, `Type Overlays`, `pixelBento`, `Poster Designer`, `Video Sketch`, `Transition Machine`, `Weirdcore`, `Video Resizer`, `Stringout Creator`, `Video Granulator`, `Character X-Ray`, `Style Writer`, `Storyboard Studio`, `Prompt Tree`, `Story Sketch`, `Frame Deconstructor`, `Blob Tracking`, `DepthWarp 4D`, `Webcam Set`, `Datamosh`, `3D Model Visualizer`, `Scout360`, `Ribbit`, `Whisk`, `Pose Text`, `3D Face Swap`).
  - **Semua Community Tools & My Tools** (`Character Arc`, `Lucid Glass`, `Mondo Sónico`, `CaptionCast`, `ThumbnailForge`, dll.).

## 2. Protokol Eksekusi Wajib (Anti-Tabrakan & Anti-Error)
1. **Selalu pastikan Chrome terbuka lewat `flow`:** Jika `flow-tools` melaporkan Chrome belum aktif di port 9333, panggil `flow_status` (dari MCP `flow`) terlebih dahulu.
2. **Eksekusi Berurutan (JANGAN PARALEL antar-MCP):** Jangan memanggil `flow_generate` bersamaan dengan `flow_tools_act` di saat yang sama karena keduanya memakai jendela Chrome yang sama. Selesaikan satu langkah (`flow_wait` jika perlu) baru lanjut ke langkah berikutnya.
3. **Konfirmasi Kredit untuk Generative Tools:** Untuk tool dengan `runtime_type: "generative_ai"` / `"hybrid_ai_tracking"`, cek label kredit di UI (hasil `flow_tools_inspect`) dan patuhi batas kredit yang disetujui user. Untuk `client_side_realtime` (`shader_effects`, `type_overlays`, `video_resizer`, `pixel_bento`, `stringout_creator`, dll.), bisa langsung dieksekusi tanpa khawatir kuota kredit generatif.
4. **Validasi Payload (Untuk 34 Template Tools):** Sebelum mengeksekusi salah satu dari 34 Template Tools, panggil `flow_tools_validate` untuk memastikan semua parameter wajib sudah lengkap.

## 3. Alur Standar Menjalankan Tool di Tab `Tools`
1. **Cek Resep Tersimpan:** Panggil `flow_tools_recipe_list`. Jika `tool_id` sudah ada di daftar resep, coba jalankan lewat `flow_tools_recipe_run`.
2. **Jika Belum Ada Resep (Kalibrasi Pertama / UI Berubah):**
   - Panggil `flow_tools_open` (nama tool persis seperti di Flow, mis. `"Scene Explorer"`).
   - Panggil `flow_tools_inspect` untuk membaca struktur DOM asli (`aria_snapshot`, `canvases`, `sliders`, `frames`). **Dilarang menebak nama tombol atau selector.**
   - Jalankan interaksi menggunakan `flow_tools_act` (dan `flow_tools_draw` bila tool membutuhkan gambar coretan pada `<canvas>` atau geseran kamera 3D/360°).
   - Jika alur berhasil, simpan polanya dengan `flow_tools_recipe_save` memakai placeholder `{{...}}` agar pemakaian berikutnya instan.
3. **Ambil Output & Jembatan Antar-Tool:**
   - Panggil `flow_tools_collect` untuk menekan tombol `Save to Gallery` (agar aset masuk ke Flow Media Gallery dan langsung bisa dipanggil oleh `flow_generate` / `flow_edit` di MCP `flow`) dan/atau mengunduhnya ke `~/flow-mcp-out/tools/`.

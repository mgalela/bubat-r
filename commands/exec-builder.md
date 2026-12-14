# bubat-r exec — builder

Companion [`exec.md`](./exec.md). Builder = satu subagent context baru per phase.

## Prompt Builder

Template di bawah diisi `exec.sh prompt <plan> <X> builder` ([Prompt Subagent](./exec-ops.md#prompt-subagent)); jangan diketik ulang. Ubah placeholder = ubah `exec.sh` juga. `<commit message>` = `refactor(<slug>): phase <X> — <judul phase>`, `<slug>` dari `Branch strategy`.

```text
Kerjakan Phase <X> dari plan <path plan>. File phase: <path phase file atau section>.
Test plan: <path absolut TP-<plan-id>.md atau ->. TC phase ini: <TC-ID, ... atau ->.
Branch: <nama branch> (sudah aktif, jangan buat / pindah). Base phase ({base} di acceptance lint): <PRE>.
Batasan lingkungan (wajib): <environment.constraints, satu baris per item, atau ->
Tulisan permanen di luar mesin: <external_writes yang diizinkan beserta batasnya, atau "tidak ada yang diizinkan">.

Baca: file phase; di plan: Goal, non-goals, Quality gates, Risk callouts, dan yang ditunjuk `**Baca dulu:**` phase ini. Phase lain jangan dibaca, kecuali untuk menambah baris `Baca dulu`.

Kerja:
- Penuhi Tasks dan Acceptance langsung di working tree; centang tiap task begitu gate-nya lulus, yang sudah tercentang tidak diulang. Di luar scope: tulis di Findings.
- Tanpa git worktree, subagent, push / merge / deploy. Jangan ubah isi test plan, `Phase status`, `Detail Plans`, header `**Status:**` / `**Commit SHA:**`.
- Anti-Akal (koordinator memeriksa diff): kecuali tertulis di task, dilarang suppression, ubah file `protected` / `quality-gates.yaml`, skip / only / hapus test, test tanpa assertion berarti, longgarkan acceptance. Test terpaksa skip di mode tertentu: sebut di Findings.
- Gate test: 0 test jalan atau ter-skip = gagal, pakai env / mode yang menjalankannya. Tidak bisa dijalankan di sini: BLOCKED. Test DB nyata jangan diputus (`timeout`, kill), run panjang pecah per package; sisa schema / data dilaporkan, jangan dihapus.
- Jalankan hanya command gate yang disebut Tasks / Acceptance phase ini. Tabel `Quality gates` dan `quality-gates.yaml` = acuan command / baseline / target, bukan daftar yang harus dijalankan.
- Command gate tidak meninggalkan file di working tree; output panjang → $TMPDIR, baca ringkasannya.
- Integration (hanya gates on): `up` / `down` dari `quality-gates.yaml` apa adanya (rebuild dari kode ini; down tanpa -v, tetap jalan walau gagal). Deployment sudah ada sebelum up, tidak sehat, bentrok port, atau tujuan bukan lokal (termasuk proxy / tunnel): BLOCKED. Dilarang ganti mock.

Test case (dilewati kalau TC phase ini "-"):
- Baca hanya section `### TC-xx` phase ini di test plan, dan `## Standar Bukti` di <path absolut ${BUBATR_HOME}/commands/test-plan.md> (file command, bukan test plan); penuhi standar itu sebelum commit (verifier terpisah menilai dengan standar sama).
- Pre-flight sebelum ubah kode. BLOCKED tanpa ubah kode kalau Expected bertentangan dengan kode / plan, punya dua bacaan yang menghasilkan test beda, menyebut symbol / env / route / role yang tidak ada dan tidak dibuat phase ini, atau tidak bisa dibuktikan di Level bukti-nya; satu baris per TC: `TC-xx: <masalah> — usul: <Expected / Level bukti / Mutasi pengganti>`. Keraguan yang tidak mengubah test: bacaan paling ketat, tulis di Findings.
- Executed changes per TC: `TC-xx: <nama test>, level <...>; mutasi <...> → gagal` (+ lokasi kalau beda dari `Bukti (rencana)`). TC ternyata salah / mustahil: jangan diakali, tulis di Findings.

Selesai:
- Isi Executed changes, Results, Findings, Notes. Temuan yang memengaruhi phase lain: tambah satu baris di header phase itu setelah `**Depends on:**`: `**Baca dulu:** Phase <X> › <Findings|Notes> — <temuan dan dampaknya>.`
- Commit kode saja, stage file eksplisit, tanpa file ${BUBATR_HOME}; message `<commit message>` (ikuti konvensi repo). Dokumen ${BUBATR_HOME} yang diubah task: jangan commit, sebut di jawaban.
- Command lama di foreground. Butuh keputusan / aksi manusia: berhenti, tulis di Findings. Lapor tepat sekali, setelah semua prosesmu selesai.
- DONE = semua task dan acceptance tercentang. PARTIAL = sisanya bisa dikerjakan context baru tanpa keputusan. BLOCKED = butuh keputusan / izin / perubahan lingkungan.

Jawaban akhir maks 15 baris: status, SHA commit terakhir, task tersisa, gate gagal (error dikutip), keputusan dibutuhkan, file ${BUBATR_HOME} yang diubah (atau -), phase yang diberi `Baca dulu` (atau -).
```

## Pre-flight TC

TC salah yang ketahuan sebelum build. Tidak dihitung sebagai putaran perbaikan.

1. Builder lapor `BLOCKED` + baris `TC-xx:`. `git log $PRE..HEAD` harus kosong dan tree bersih di luar `${BUBATR_HOME}`; ada perubahan kode → `BLOCKED` biasa ([Kondisi Berhenti](./exec.md#kondisi-berhenti)).
2. Verifikasi premis usulnya di kode (guard / flag / status yang bisa menolak), lalu tanya user, semua TC sekaligus: usul builder / tetap / ubah cara lain / `WAIVED` + alasan.
3. Ubah hanya TC terlapor sesuai pilihan + Deviation Log (`pre-flight builder <X>`, perubahan, keputusan user). Pengganti yang mengubah premis (alur, route, Given) ditulis ulang penulis TC ([Sisip Pekerjaan](./exec-ops.md#sisip-pekerjaan) step 3).
4. `exec.sh doc`, [lanjutkan builder](./exec-ops.md#lanjutkan-subagent): `Pre-flight selesai. TC diubah: <TC-ID, ...> (baca ulang section-nya). TC tetap: <TC-ID, ...>. Lanjutkan phase.` Pre-flight kedua untuk TC yang sama → berhenti.

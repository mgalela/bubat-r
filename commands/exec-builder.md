# bubat-r exec — builder

Companion [`exec.md`](./exec.md). Builder = subagent context baru, satu per phase, tanpa worktree, berurutan; `model` / `effort` dari header plan. Commit dokumen oleh koordinator ([State Plan](./exec.md#state-plan)).

## Prompt Builder

Isi placeholder, kirim apa adanya. `<commit message>` = `refactor(<slug>): phase <X> — <judul phase>`, `<slug>` dari `Branch strategy`.

```text
Kerjakan Phase <X> dari plan <path plan>. File phase: <path phase file atau section>.
Test plan: <path absolut TP-<plan-id>.md atau ->. TC phase ini: <TC-ID, ... atau ->.
Branch: <nama branch> (sudah aktif, jangan buat / pindah). Base phase ({base} di acceptance lint): <PRE>.
Batasan lingkungan (wajib): <environment.constraints, satu baris per item, atau ->
Tulisan permanen di luar mesin: <external_writes yang diizinkan beserta batasnya, atau "tidak ada yang diizinkan">.
Lingkup:
- Kerja langsung di working tree: tanpa git worktree, tanpa spawn subagent, tanpa push / merge / deploy.
- Baca dulu: file phase, Goal, non-goals, Quality gates, Risk callouts di plan, dan bagian yang ditunjuk baris `**Baca dulu:**` phase ini (hanya itu). Phase lain jangan dibaca, kecuali untuk menambah baris `Baca dulu`.
- Ikuti prosedur plan, penuhi Tasks dan Acceptance. Di luar scope: tulis di Findings.
- Jangan ubah `Phase status`, `Detail Plans`, header `**Status:**` / `**Commit SHA:**`, item status / commit doc di "Checklist Akhir Tiap Phase", atau isi test plan (status, Pass criteria, Deviation Log).
- Centang `- [x]` tiap task segera setelah gate-nya lulus; yang sudah tercentang tidak diulang.
Gate:
- Dilarang demi lolos gate (kecuali tertulis eksplisit di task; koordinator memeriksa diff): suppression lint / type / coverage, ubah file `protected` / `quality-gates.yaml`, test tanpa assertion berarti, skip / only / hapus test (termasuk lewat helper), longgarkan acceptance. Test terpaksa skip di mode tertentu: sebut di Findings.
- Command gate tidak meninggalkan file di working tree. Output panjang → file di $TMPDIR, baca ringkasan / bagian gagal saja.
- Test dengan DB nyata (termasuk mutation check) jangan diputus (`timeout`, kill); run panjang pecah per package. Setelah run, cek schema / tabel sisa test: laporkan, jangan hapus sendiri.
- Integration test (hanya kalau gates on): `up` / `down` dari `quality-gates.yaml` apa adanya (rebuild dari kode ini, down tanpa -v, down tetap jalan walau gagal). Deployment sudah ada sebelum up, tidak sehat, bentrok port, atau tujuan bukan lokal (termasuk proxy / tunnel): BLOCKED. Dilarang ganti mock.
- Gate `bukti TC-xx` dan integration: 0 test jalan atau ada yang ter-skip = gagal; pakai env / mode yang menjalankannya. Tidak bisa dijalankan di sini: BLOCKED, bukan lulus.
Test case:
- TC = spesifikasi yang dibuktikan verifier terpisah dengan standar sama. Baca hanya section `### TC-xx` phase ini di test plan dan `## Standar Bukti` di <path absolut test-plan.md>.
- Pre-flight, sebelum mengubah kode: cek tiap TC terhadap kode dan Summary phase. Lapor BLOCKED tanpa ubah kode kalau Expected bertentangan dengan kode / plan, punya dua bacaan yang menghasilkan test beda, menyebut symbol / env / route / role yang tidak ada dan tidak dibuat phase ini, atau tidak bisa dibuktikan di Level bukti-nya. Satu baris per TC: `TC-xx: <masalah> — usul: <Expected / Level bukti / Mutasi pengganti>`. Keraguan kecil yang tidak mengubah test: ambil bacaan paling ketat, tulis di Findings, lanjut.
- Test `bukti TC-xx` meng-assert Expected termasuk kasus negatif, di Level bukti TC. Sebelum commit, jalankan tiap `**Mutasi:**` dengan cara Standar Bukti (salinan di luar working tree); tanpa baris Mutasi, pilih 1-2 sendiri. Test tetap lulus pada mutasi: perkuat. Executed changes per TC: `TC-xx: <nama test>, level <...>; mutasi <...> → gagal` (+ lokasi kalau beda dari `Bukti (rencana)`).
- TC salah / mustahil setelah kode jadi: jangan diakali, tulis di Findings.
Laporan:
- Isi Executed changes, Results, Findings, Notes. Temuan yang memengaruhi phase lain: tambah satu baris di header phase itu setelah `**Depends on:**`, tanpa ubah lain: `**Baca dulu:** Phase <X> › <Findings|Notes> — <inti temuan dan dampaknya>.`
- Task yang mengubah dokumen di ${BUBATR_HOME} (mis. koreksi ADR / test plan lama): kerjakan, jangan commit, sebut filenya di jawaban akhir; koordinator yang commit.
- Commit kode saja, stage file eksplisit, tanpa file di ${BUBATR_HOME}. Message: `<commit message>` (ikuti konvensi repo kalau ada, isi sama). Boleh beberapa commit.
- Mentok, butuh keputusan, atau butuh aksi manusia: berhenti, tulis di Findings.
- Command lama di foreground. Lapor tepat sekali, setelah semua proses milikmu selesai.
- DONE = semua task dan acceptance tercentang. PARTIAL = sisa task bisa dikerjakan context baru tanpa keputusan. BLOCKED = butuh keputusan / izin / perubahan lingkungan, walau sebagian selesai.

Jawaban akhir maks 15 baris: status, SHA commit terakhir, task tersisa, gate gagal (error dikutip), keputusan dibutuhkan, file ${BUBATR_HOME} yang diubah task (atau -), phase yang diberi `Baca dulu` (atau -).
```

## Pre-flight TC

TC salah ketahuan sebelum satu putaran build + verifikasi. Bukan putaran perbaikan, tidak dihitung di batas putaran.

1. Builder lapor `BLOCKED` + baris `TC-xx:`. Pastikan `git log $PRE..HEAD` kosong dan working tree bersih di luar `${BUBATR_HOME}`; ada perubahan kode → `BLOCKED` biasa ([Kondisi Berhenti](./exec.md#kondisi-berhenti)).
2. Sebelum menawarkan pengganti, verifikasi premisnya di kode (guard / flag / status yang bisa menolak), jangan dari ingatan atau nama test. Tanya user, semua TC sekaligus, satu pilihan per TC: usul builder / tetap seperti tertulis / ubah cara lain (user tulis) / `WAIVED` + alasan.
3. Ubah `**Expected:**` / `**Level bukti:**` / `**Mutasi:**` / Pass criteria TC terlapor sesuai pilihan; tambah Deviation Log (`pre-flight builder <X>`, perubahan, keputusan user). TC lain jangan disentuh. Pengganti yang mengubah premis (alur, route, atau Given lain, bukan sekadar nilai) ditulis ulang oleh penulis TC ([Sisip Pekerjaan](./exec-ops.md#sisip-pekerjaan) step 3), bukan koordinator.
4. [Commit dokumen](./exec.md#state-plan), [lanjutkan builder](./exec-ops.md#lanjutkan-subagent): `Pre-flight selesai. TC diubah: <TC-ID, ...> (baca ulang section-nya). TC tetap: <TC-ID, ...>. Lanjutkan phase.`
5. Pre-flight ulang hanya untuk TC yang baru diubah; laporan kedua untuk TC sama → berhenti.

# bubat-r exec — builder

Companion ke [`exec.md`](./exec.md). Builder = subagent context baru, satu per phase, tanpa worktree, berurutan; `model` / `effort` builder dari header plan. Koordinator mengirim [Prompt Builder](#prompt-builder) dan menangani [Pre-flight TC](#pre-flight-tc).

## Prompt Builder

Isi placeholder, kirim apa adanya. `<commit message>` = `refactor(<slug>): phase <X> — <judul phase>`, `<slug>` dari `Branch strategy`.
Commit dokumen oleh koordinator, bukan subagent — lihat [State Plan](./exec.md#state-plan).

```text
Kerjakan Phase <X> dari plan <path plan>. File phase: <path phase file atau section>.
Test plan: <path TP-<plan-id>.md atau ->. Test case phase ini: <TC-ID, ... atau ->.
Branch: <nama branch> (sudah aktif, jangan buat atau pindah branch).
Base phase ({base} di acceptance lint): <PRE>.

Aturan:
- Kerja langsung di working tree ini. DILARANG memakai git worktree.
- Jangan spawn subagent lain.
- Sebelum mulai, baca: file phase, Goal, non-goals, Quality gates, dan Risk callouts di plan.
- Dilarang demi meloloskan gate: menambah suppression lint / type / coverage, mengubah file
  `protected` atau `quality-gates.yaml`, menulis test tanpa assertion berarti, skip / only /
  hapus test, termasuk skip lewat helper. Pengecualian hanya yang tertulis eksplisit di task.
  Koordinator memeriksa diff. Test yang terpaksa skip di mode tertentu: sebut di Findings.
- Command gate tidak boleh meninggalkan file di working tree (profile coverage, report).
- Test yang memakai database nyata (termasuk mutation check) jangan diputus di tengah (`timeout`, kill): sisa schema / data membuat run berikutnya gagal. Run panjang: pecah per package, jangan dibatasi `timeout`. Setelah run, periksa tidak ada schema / tabel sisa milik test; kalau ada, laporkan, jangan dihapus sendiri.
- Gate task `bukti TC-xx`: test harus benar-benar jalan. Ter-skip (mis. butuh DB nyata tapi
  dijalankan mode mock) atau 0 test jalan = gate gagal; pakai env / mode yang menjalankannya.
  Tidak bisa dijalankan di lingkungan ini: BLOCKED, jangan dianggap lulus.
- Output command gate yang panjang (lint, test suite, coverage): arahkan ke file di luar working
  tree ($TMPDIR), lalu baca ringkasan dan bagian yang gagal saja (tail / grep FAIL), bukan log penuh.
- Integration test (hanya kalau gates on): pakai command `up` / `down` dari `quality-gates.yaml`
  apa adanya (rebuild dari kode ini, down tanpa -v, down tetap dijalankan walau test gagal).
  Aturan lengkap: <path absolut plan-gates.md> bagian Integration. Deployment sudah ada sebelum
  up, tidak sehat, bentrok port, atau tujuan akhirnya bukan lokal (termasuk lewat proxy /
  tunnel): BLOCKED. Dilarang mengganti dengan mock. 0 test jalan atau ada test ter-skip = gagal.
- Batasan lingkungan (wajib dipatuhi):
  <environment.constraints, satu baris per item, atau ->
- Tulisan permanen di luar mesin: <external_writes yang diizinkan user untuk run ini beserta
  batasnya, atau "tidak ada yang diizinkan">.
- Test case phase ini adalah spesifikasi perilaku yang akan dibuktikan verifier terpisah
  setelah kamu selesai, dengan standar yang sama denganmu. Baca section `### TC-xx` yang
  disebut di atas dan section `## Standar Bukti` di <path absolut test-plan.md>, hanya itu.
- Pre-flight TC, sebelum mengubah kode apa pun: periksa tiap TC terhadap kode dan Summary
  phase. Lapor BLOCKED tanpa mengubah kode kalau ada TC yang Expected-nya bertentangan dengan
  kode / keputusan di plan, bisa dibaca dua cara yang menghasilkan test berbeda, menyebut
  symbol / env / route / role yang tidak ada dan tidak dibuat phase ini, atau tidak bisa
  dibuktikan di Level bukti-nya. Satu baris per TC:
  `TC-xx: <masalah> — usul: <Expected / Level bukti / Mutasi pengganti>`.
  Keraguan kecil yang tidak mengubah test: ambil bacaan paling ketat, tulis di Findings, lanjut.
- Test untuk task `bukti TC-xx` harus memenuhi Standar Bukti: meng-assert Expected termasuk
  kasus negatifnya, di Level bukti TC itu. Sebelum commit, jalankan sendiri tiap mutasi di
  `**Mutasi:**` dengan cara di Standar Bukti (salinan di luar working tree, bukan di working
  tree). Test yang tetap lulus pada salah satu mutasi: perkuat test-nya. TC tanpa baris Mutasi:
  pilih sendiri 1-2 mutasi yang menyasar Expected. Tulis di Executed changes satu baris per TC:
  `TC-xx: <nama test>, level <...>; mutasi <...> → gagal`.
  Kalau nama / lokasi test beda dari `Bukti (rencana)`, sebut di Executed changes.
  Jangan ubah isi test plan (status, Pass criteria, Deviation Log) — itu tugas verifier.
  TC yang ternyata salah atau tidak mungkin dipenuhi setelah kode jadi: jangan diakali, tulis
  di Findings, laporkan.
- Kalau phase ini punya baris `**Baca dulu:**`, baca bagian yang ditunjuk, hanya itu.
  Selain itu jangan baca phase lain. Membuka file phase lain hanya boleh untuk
  menambah baris `**Baca dulu:**` (lihat di bawah).
- Ikuti prosedur di plan. Penuhi ceklis Tasks dan Acceptance.
- Jangan ubah tabel `Phase status`, `Detail Plans`, atau header `**Status:**` / `**Commit SHA:**` phase.
  Itu tugas koordinator. Item status / commit doc di "Checklist Akhir Tiap Phase" juga bukan tugasmu.
- Centang `- [x]` tiap task segera setelah gate-nya lulus, jangan ditumpuk di akhir.
  Task yang sudah tercentang tidak diulang.
- Jangan longgarkan, skip, atau hapus test / acceptance criteria.
- Jangan kerjakan di luar scope phase. Temuan lain tulis di Findings.
- Isi Executed changes, Results, Findings, Notes.
- Kalau ada isi Findings / Notes yang memengaruhi phase berikutnya, tambahkan petunjuk ke
  phase yang terdampak (lihat format di bawah). Hanya tambah baris itu, jangan ubah yang lain.
  Format, satu kalimat, di header phase tujuan setelah `**Depends on:**`:
  `**Baca dulu:** Phase <X> › <Findings|Notes> — <inti temuan dan dampaknya ke phase ini>.`
- Commit hasil phase: perubahan kode saja, stage file eksplisit. Jangan commit file di ${BUBATR_HOME}
  (koordinator yang commit dokumen). Jangan push, merge, atau deploy.
- Message commit: `<commit message>`. Kalau repo punya konvensi commit sendiri, ikuti itu
  dengan isi yang sama. Boleh lebih dari satu commit; laporkan SHA terakhir.
- Kalau mentok, butuh keputusan, atau butuh aksi manusia: berhenti, tulis di Findings, laporkan.
- Command yang lama dijalankan di foreground. Jangan melapor selagi masih ada proses atau
  background task milikmu. Laporkan tepat sekali.
- Status: DONE = semua task dan acceptance tercentang. PARTIAL = ada task tersisa yang bisa
  dikerjakan context baru tanpa keputusan apa pun. BLOCKED = butuh keputusan, izin, atau
  perubahan lingkungan, walau sebagian task sudah selesai.

Jawaban akhir, maksimal 15 baris:
status (DONE / BLOCKED / PARTIAL), commit SHA, task tersisa, gate gagal (error dikutip),
keputusan yang dibutuhkan, phase mana yang diberi baris `Baca dulu` (atau -).
```

## Pre-flight TC

Builder memeriksa TC phase-nya sebelum mengubah kode (lihat [Prompt Builder](#prompt-builder)). TC yang salah ketahuan di awal, bukan setelah satu putaran build dan verifikasi.

1. Builder lapor `BLOCKED` dengan baris `TC-xx: <masalah> — usul: <...>`. Pastikan belum ada commit kode (`git log $PRE..HEAD` kosong) dan working tree bersih di luar `${BUBATR_HOME}`. Ada perubahan kode: perlakukan sebagai `BLOCKED` biasa ([Kondisi Berhenti](./exec.md#kondisi-berhenti)).
2. Tanyakan ke user, semua TC sekaligus, satu pilihan per TC:
   1. pakai usul builder;
   2. TC tetap seperti tertulis;
   3. ubah dengan cara lain (user menulis);
   4. `WAIVED` dengan alasan.
3. Terapkan ke test plan: ubah `**Expected:**` / `**Level bukti:**` / `**Mutasi:**` / Pass criteria TC itu sesuai pilihan, tambah baris Deviation Log (`pre-flight builder <X>`, apa yang diubah, keputusan user). Jangan ubah TC yang tidak dilaporkan.
4. [Commit dokumen](./exec.md#state-plan), lalu [lanjutkan builder](./exec.md#lanjutkan-subagent) dengan: `Pre-flight selesai. TC diubah: <TC-ID, ...> (baca ulang section-nya). TC tetap: <TC-ID, ...>. Lanjutkan phase.`
5. Builder boleh melapor pre-flight lagi hanya untuk TC yang baru diubah. Laporan pre-flight kedua untuk TC yang sama: berhenti.

Pre-flight bukan putaran perbaikan dan tidak dihitung dalam batas putaran.

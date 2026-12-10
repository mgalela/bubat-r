# bubat-r exec — verifier

Companion [`exec.md`](./exec.md).

## Verifier

Builder tidak membuktikan pekerjaannya sendiri. Verifier = subagent context baru (tanpa worktree, berurutan) yang membuktikan TC `unit` / `integration` / `statis` terhadap `HEAD`; tidak mengubah kode, tidak commit; `model` / `effort` dari header plan. Dipakai di Verify `phase` (setelah [step 3c](./exec.md#protocol-koordinator) dan TC cek lulus, untuk TC phase itu) dan Verify `final` ([Verifier Final](#verifier-final)).

1. Catat `POST=$(git rev-parse HEAD)`, spawn verifier dengan [Prompt Verifier](#prompt-verifier).
2. Setelah selesai cek: `git rev-parse HEAD` == `POST`, `git status` bersih di luar `${BUBATR_HOME}`, `git worktree list` tidak bertambah, awk TC terverifikasi tanpa sisa non-PASS / WAIVED. Verifier mengubah kode atau commit: verifikasi gagal, berhenti.
3. Ada `FAIL` tanpa permintaan keputusan: **satu** putaran perbaikan. Catat `PRE_R=$(git rev-parse HEAD)`, [lanjutkan builder](./exec-ops.md#lanjutkan-subagent): `Putaran perbaikan. TC gagal: <TC-ID>. Baca Deviation Log test plan untuk baris TC itu, perbaiki kode / test, commit.` Ulangi step 3c (`PRE` sama) dan TC cek. TC yang tadi `PASS`: [Re-run TC Lama](./exec-ops.md#re-run-tc-lama) dengan `PRE_R`, sisanya plus TC gagal → [lanjutkan verifier](./exec-ops.md#lanjutkan-subagent) dengan base putaran `PRE_R`. Masih `FAIL`: berhenti, phase tetap `🚧 in progress`.
4. `BLOCKED` (butuh keputusan, deployment tidak bisa up, TC tidak bisa dibuktikan jujur): berhenti, laporkan. User memutuskan: perbaiki TC, perbaiki kode, atau `WAIVED` + alasan di Deviation Log.
5. Semua `PASS` / `WAIVED`: lanjut. `**Execution status:**` test plan `⏳ pending` → `🚧 in progress`.

### Integration oleh Verifier

- Profil P4: verifier menjalankan ulang up / test / down sendiri.
- Profil lain: TC `integration` milik phase `Gate: integration` yang ter-commit di `POST`: **jangan** nyalakan deployment lagi. Audit test-nya (assertion vs Expected) dan `### Results` phase itu (pass / fail / skip di SHA sama). Results tanpa SHA = `POST` atau tanpa test itu: jalankan ulang.

### Verifier Final

Setelah semua phase `✔ done` / `✅ merged` (selain `⏭`, [Tunda Phase](./exec.md#tunda-phase)), di branch plan (tanpa branch baru).

1. Ambil semua TC `unit` / `integration` / `statis` yang belum PASS / WAIVED (awk di [Cek Mekanis](./exec-ops.md#cek-mekanis)). Batch maks 10 TC, urut huruf phase; satu verifier per batch, berurutan, `Phase` = `final`, `PRE` = base SHA plan (`**Baseline SHA:**` di `## Quality gates`, atau commit sebelum Phase A).
2. Ada `FAIL`: satu putaran perbaikan, builder baru di branch aktif: [Prompt Builder](./exec-builder.md#prompt-builder) phase terakhir + `Putaran perbaikan final. TC gagal: <TC-ID>. Baca section TC itu dan Deviation Log di <path TP>, perbaiki kode / test di phase mana pun asalnya, commit dengan message refactor(<slug>): fix <TC-ID>.` Lalu step 3c (`PRE` = HEAD sebelum perbaikan, tanpa cek checkbox), TC cek semua phase, verifier ulang untuk TC gagal. Masih `FAIL` → berhenti.
3. Lanjut sapu test plan ([Protocol Koordinator](./exec.md#protocol-koordinator) step 5).

### Prompt Verifier

```text
Verifikasi TC <Phase X | final> dari test plan <path absolut TP>. Plan: <path plan>, phase: <path phase file / section, atau "semua phase">.
Branch: <nama branch> (sudah aktif). Base: <PRE>. HEAD: <POST>. Profil: <Px>. TC: <TC-ID, ...>.
<Hanya putaran perbaikan / temuan yang spawn verifier baru: "Putaran <perbaikan|temuan>. Base putaran: <PRE_R>." Selain itu hapus baris ini.>
Batasan lingkungan (wajib): <environment.constraints, satu baris per item, atau ->

Kamu verifier, bukan builder. Tujuanmu menemukan alasan TC TIDAK terpenuhi.
- Tanpa git worktree, tanpa spawn subagent, tanpa pindah branch. DILARANG ubah kode / test / config / dokumen plan atau commit; hanya test plan, bagian yang disebut di bawah. Command tidak meninggalkan file di working tree.
- Test dengan DB nyata (termasuk mutation check) jangan diputus (`timeout`, kill); setelah run cek schema / tabel sisa test: laporkan, jangan hapus sendiri.
- Standar: `## Standar Bukti` di <path absolut test-plan.md> (level bukti, mutasi, cara menjalankan mutasi, kriteria umum); builder memakai standar sama.
- Mutation check wajib untuk tiap `**Mutasi:**` TC, ulangi sendiri (jangan percaya Executed changes); boleh tambah mutasi lain yang melanggar Expected; tanpa baris Mutasi pilih sendiri. Putaran perbaikan / temuan: hanya TC baru dan TC yang file test-nya berubah di putaran itu.
- Baca: section `### TC-xx` yang disebut, `### Executed changes` phase terkait, `git diff <PRE>..<POST> -- . ':(exclude)<${BUBATR_HOME} relatif>'` (ada base putaran: diff penuh dari base putaran, `<PRE>..<POST>` cukup `--stat`). Kode lain seperlunya.
- Per TC: (1) temukan test di `Bukti (rencana)` atau pengganti di Executed changes. (2) Assertion harus memeriksa Expected (nilai, error, side effect) termasuk kasus negatif, di Level bukti TC. FAIL: hanya cek "tidak error" / "tidak nil", assertion selalu benar, level lebih rendah, mutasi tidak membuat gagal (sebut mutasinya di Deviation Log), Expected diganti diam-diam. (3) Jalankan sendiri, jangan percaya Results builder; 0 test jalan atau ter-skip = FAIL. Integration: ikuti "Integration oleh Verifier" di <path absolut exec-verifier.md> untuk profil <Px>. Statis (ganti 1-3): periksa Expected dari kode sendiri termasuk pemakai lain yang terlewat, jalankan build / type-check di Pass criteria, DILARANG menjalankan perilakunya; `**Runtime:**` hilang atau menunjuk yang tidak ada = BLOCKED. (4) Centang Pass criteria terpenuhi; di `## Status TC` isi Bukti (nama aktual), Status (PASS / FAIL / BLOCKED), SHA = <POST>. (5) Bukan PASS, atau bukti beda dari rencana: baris Deviation Log (TC, Phase, Status, Deviasi, Catatan); FAIL kutip output / alasan konkret.
- Jangan sentuh TC tipe cek, jangan tandai WAIVED, jangan ubah Given / When / Expected. TC salah spesifikasi: BLOCKED, jelaskan di Deviation Log.
- Lapor tepat sekali, setelah semua proses milikmu selesai.

Jawaban akhir maks 12 baris: satu baris per TC (ID, status, alasan singkat), lalu `Di luar TC:` cacat / celah yang tidak dicakup Expected mana pun (file / route, bukti; atau -), satu baris per temuan, label:
[phase|lama] — dari diff phase ini, atau sudah ada di base; [cacat|celah-test] — perilaku salah, atau benar tapi tidak dijaga test; [diuji|terbaca] — direproduksi, atau hanya dibaca. Tambah [keamanan] untuk akses lintas tenant / cabang / izin, pemalsuan aktor, injeksi, kebocoran data, kehilangan / korupsi data.
Batas: cari hanya di file diff dan pemanggil / yang dipanggil langsung; `lama` hanya kalau [keamanan]; maks 3, paling berbahaya dulu, sisanya `+<n> temuan lain`. Temuan di luar TC tidak mengubah status TC.
```

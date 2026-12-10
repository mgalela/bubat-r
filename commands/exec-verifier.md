# bubat-r exec — verifier

Companion ke [`exec.md`](./exec.md).

## Verifier

Builder tidak membuktikan pekerjaannya sendiri. Verifier adalah subagent dengan context baru (tanpa worktree, berurutan) yang membuktikan TC `unit` / `integration` / `statis` terhadap kode di `HEAD`. Verifier tidak mengubah kode dan tidak commit. `model` / `effort` verifier dari header plan.

Dipakai dua cara:

- Verify `phase`: setelah [step 3c](./exec.md#protocol-koordinator) dan TC cek lulus, untuk TC `unit` / `integration` / `statis` milik phase itu.
- Verify `final`: sekali setelah semua phase selesai, lihat [Verifier Final](#verifier-final).

1. Catat `POST=$(git rev-parse HEAD)`. Spawn verifier dengan [Prompt Verifier](#prompt-verifier).
2. Setelah selesai, cek: `git rev-parse HEAD` == `POST`, `git status` bersih di luar `${BUBATR_HOME}`, `git worktree list` tidak bertambah, dan awk TC yang diverifikasi tidak menyisakan yang belum PASS / WAIVED. Kalau verifier mengubah kode atau commit: verifikasi gagal, berhenti.
3. Ada TC `FAIL` dan verifier tidak meminta keputusan: **satu** putaran perbaikan.
   - Catat `PRE_R=$(git rev-parse HEAD)`. [Lanjutkan builder](./exec.md#lanjutkan-subagent) phase ini dengan: `Putaran perbaikan. TC gagal: <TC-ID>. Baca Deviation Log test plan untuk baris TC itu, perbaiki kode / test, commit.`
   - Ulangi [step 3c](./exec.md#protocol-koordinator) (dengan `PRE` yang sama), TC cek, lalu:
     - TC yang tadi `PASS`: [Re-run TC Lama](./exec.md#re-run-tc-lama) dengan `PRE_R`; sisanya masuk daftar verifier.
     - [Lanjutkan verifier](./exec.md#lanjutkan-subagent) untuk TC yang tadi gagal ditambah sisa itu, dengan base putaran `PRE_R`.
   - Masih `FAIL`: berhenti, phase tetap `🚧 in progress`.
4. TC `BLOCKED` (butuh keputusan, deployment tidak bisa up, TC tidak bisa dibuktikan secara jujur): berhenti, laporkan. User yang memutuskan: perbaiki TC, perbaiki kode, atau `WAIVED` dengan alasan di Deviation Log.
5. Semua `PASS` / `WAIVED`: lanjut. Set `**Execution status:**` test plan ke `🚧 in progress` kalau masih `⏳ pending`.

### Integration oleh Verifier

- Profil P4: verifier menjalankan ulang up / test / down sendiri.
- Profil lain: kalau TC `integration` milik phase `Gate: integration` dan phase itu ter-commit di `POST`, verifier **tidak** menyalakan deployment lagi. Ia mengaudit test-nya (assertion vs Expected) dan memeriksa `### Results` phase `Gate: integration` (pass / fail / skip di SHA yang sama). Results tidak menyebut SHA = `POST` atau tidak memuat test itu: jalankan ulang.

### Verifier Final

Hanya untuk Verify `final`, setelah semua phase `✔ done` / `✅ merged`. Branch aktif = branch plan; tidak ada branch baru.

1. Ambil seluruh TC `unit` / `integration` / `statis` yang belum PASS / WAIVED (awk di [Protocol Koordinator](./exec.md#protocol-koordinator)).
2. Bagi jadi batch maksimal 10 TC, urut huruf phase. Satu verifier per batch, berurutan, dengan `PRE` = base SHA plan (`**Baseline SHA:**` di `## Quality gates`, atau commit sebelum Phase A) dan `Phase` = `final`.
3. Ada `FAIL`: satu putaran perbaikan dengan builder baru di branch aktif: [Prompt Builder](./exec-builder.md#prompt-builder) untuk phase terakhir, ditambah `Putaran perbaikan final. TC gagal: <TC-ID>. Baca section TC itu dan Deviation Log di <path TP>, perbaiki kode / test di phase mana pun asalnya, commit dengan message refactor(<slug>): fix <TC-ID>.` Lalu cek step 3c (`PRE` = HEAD sebelum perbaikan, tanpa cek checkbox), TC cek semua phase, dan verifier ulang untuk TC yang tadi gagal. Masih `FAIL` → berhenti.
4. Lanjut ke sapu test plan ([Protocol Koordinator](./exec.md#protocol-koordinator) step 5).

### Prompt Verifier

```text
Verifikasi test case <Phase X | final> dari test plan <path TP>. Plan: <path plan>,
phase: <path phase file / section, atau "semua phase" untuk final>. Branch: <nama branch>
(sudah aktif). Base: <PRE>. HEAD: <POST>. Profil: <Px>.
TC yang diverifikasi: <TC-ID, ...>.
<Hanya putaran perbaikan / temuan yang terpaksa spawn verifier baru: "Putaran <perbaikan|temuan>.
Base putaran: <PRE_R>." Tanpa putaran: hapus baris ini.>

Kamu verifier, bukan builder. Tujuanmu menemukan alasan TC TIDAK terpenuhi.

Aturan:
- DILARANG memakai git worktree. Jangan spawn subagent lain. Jangan pindah branch.
- DILARANG mengubah kode, test, config, atau dokumen plan. Dilarang commit. Satu-satunya file
  yang boleh kamu ubah: test plan <path TP>, hanya bagian yang disebut di bawah.
- Command tidak boleh meninggalkan file di working tree.
- Test yang memakai database nyata (termasuk mutation check) jangan diputus di tengah (`timeout`, kill); setelah run, periksa tidak ada schema / tabel sisa milik test dan laporkan kalau ada (jangan dihapus sendiri).
- Batasan lingkungan (wajib dipatuhi):
  <environment.constraints, satu baris per item, atau ->
- Standar penilaian: section `## Standar Bukti` di <path absolut test-plan.md> (level bukti,
  mutasi, cara menjalankan mutasi, kriteria umum). Builder bekerja dengan standar yang sama.
- Mutation check: wajib untuk tiap mutasi di baris **Mutasi:** TC; ulangi sendiri, jangan
  percaya klaim mutasi di Executed changes. Boleh tambah mutasi lain yang melanggar Expected.
  TC tanpa baris Mutasi: pilih sendiri. Putaran perbaikan / temuan: mutation check hanya untuk
  TC baru dan TC yang file test-nya berubah di putaran itu.
- Jangan melapor selagi masih ada proses atau background task milikmu. Laporkan tepat sekali.
- Baca: section `### TC-xx` yang disebut, `### Executed changes` phase terkait, dan
  `git diff <PRE>..<POST> -- . ':(exclude)<${BUBATR_HOME} relatif>'`. Ada base putaran: diff
  penuh dari base putaran saja; `<PRE>..<POST>` cukup `--stat`. Kode lain boleh dibaca
  seperlunya untuk memahami test.
- Untuk tiap TC:
  1. Temukan bukti: test di `Bukti (rencana)` atau nama pengganti di Executed changes.
  2. Baca test-nya. Assertion harus memeriksa Expected TC (nilai, error, side effect),
     termasuk kasus negatif, di Level bukti TC. Test yang hanya cek "tidak error" / "tidak nil",
     assertion yang selalu benar, level lebih rendah dari Level bukti, mutasi yang tidak
     membuat test gagal, atau Expected yang diganti diam-diam = FAIL. FAIL karena mutasi:
     sebut mutasinya di Deviation Log.
  3. Jalankan test tersebut sendiri. Jangan percaya Results builder.
     Tipe integration: ikuti "Integration oleh Verifier" di <path absolut exec-verifier.md> untuk profil
     <Px>. Kalau menjalankan: aturan Integration di <path absolut plan-gates.md> (deployment
     khusus, rebuild, down tanpa -v, down tetap jalan walau gagal, dilarang mock).
     0 test jalan atau ter-skip = FAIL.
     Tipe statis (tanpa test; step 1-3 diganti): periksa Expected dari kodenya sendiri, bukan
     dari laporan builder, termasuk pemakai lain yang mungkin terlewat; jalankan build /
     type-check di Pass criteria. DILARANG menjalankan perilakunya. Baris **Runtime:** hilang
     atau menunjuk yang tidak ada = BLOCKED.
  4. Isi test plan: centang Pass criteria yang terpenuhi; di `## Status TC` isi Bukti
     (nama aktual), Status (PASS / FAIL / BLOCKED), SHA = <POST>.
  5. Status selain PASS, atau bukti beda dari rencana: tambah baris Deviation Log
     (TC, Phase, Status, Deviasi, Catatan). Untuk FAIL kutip output / alasan konkret.
- Jangan sentuh TC tipe cek. Jangan pernah menandai WAIVED. Jangan ubah Given / When /
  Expected TC.
- TC yang menurutmu salah spesifikasi: BLOCKED, jelaskan di Deviation Log.

Jawaban akhir, maksimal 12 baris: satu baris per TC (ID, status, alasan singkat),
lalu `Di luar TC:` cacat atau celah yang kamu temukan tetapi tidak dicakup Expected mana pun
(file / route, bukti; atau -), satu baris per temuan, diawali tiga label:
[phase|lama] — muncul dari diff phase ini, atau sudah ada di base;
[cacat|celah-test] — perilaku salah, atau perilaku benar yang tidak dijaga test;
[diuji|terbaca] — kamu reproduksi, atau hanya dari membaca kode.
Tambah label [keamanan] untuk akses lintas tenant / cabang / izin, pemalsuan aktor, injeksi,
kebocoran data, atau kehilangan / korupsi data.
Batas temuan di luar TC:
- Cari hanya di file yang diubah diff dan pemanggil / yang dipanggil langsung olehnya. Jangan
  menjelajah modul lain untuk mencari temuan.
- Temuan `lama` hanya dilaporkan kalau [keamanan].
- Maksimal 3 temuan, paling berbahaya dulu. Lebih dari itu: tulis `+<n> temuan lain` saja.
Temuan di luar TC tidak mengubah status TC.
```

# bubat-r exec

Eksekusi refactor plan phase demi phase. Satu phase = satu **builder** subagent dengan context baru. Test case dibuktikan terhadap test plan oleh **verifier** subagent terpisah — per phase atau sekali di akhir, sesuai profil plan ([`plan-profile.md`](./plan-profile.md)). Putaran ulang phase yang sama melanjutkan subagent itu, bukan spawn baru (lihat [Lanjutkan Subagent](#lanjutkan-subagent)). Sesi utama hanya koordinator.

## Intent

```text
bubat-r exec <plan-id>          # semua phase yang belum selesai
bubat-r exec <plan-id> A        # satu phase
bubat-r exec <plan-id> A-C      # rentang phase
bubat-r exec STAGES/overlays/plans/PL-ADR-20260718-001.md A-C
```

`<plan-id>` adalah filename tanpa extension, atau path ke plan file.

Phase memakai satu huruf `A`–`Z` (lihat [`plan.md`](./plan.md#phase-size-limit), huruf diurutkan ulang setelah phase dipecah). Rentang `A-C` inklusif, urut alfabet. Huruf yang tidak ada di plan: berhenti, laporkan.

Menjalankan command ini berarti user mengizinkan: spawn subagent (builder dan verifier), ubah kode sesuai plan, dan commit per phase (kode dan dokumen plan, di branch plan). Push, merge, dan deploy **tidak** termasuk. Build, up, dan down deployment test lokal milik `integration` di `quality-gates.yaml` **boleh** (lihat [`plan-gates.md`](./plan-gates.md#integration)); itu bukan deploy. Izin ini tidak berlaku kalau header plan `**Quality gates:** off`. Izin ini juga **tidak** mencakup `environment.external_writes`: tulisan itu butuh persetujuan user tiap run, sebelum spawn subagent yang akan memicunya.

## Aturan Keras

- **Dilarang memakai git worktree.** Jangan spawn subagent dengan `isolation: "worktree"`, jangan jalankan `git worktree`. Semua kerja di working tree utama. Aturan ini wajib ditulis di setiap prompt subagent.
- **Berurutan, tidak paralel.** Working tree dipakai bersama: satu subagent selesai dulu, baru spawn berikutnya.
- **Gate tidak boleh dilonggarkan.** Jangan hapus, skip, atau ubah test / acceptance criteria supaya hijau. Berlaku juga semua larangan di [`plan-gates.md` › Anti-Akal](./plan-gates.md#anti-akal).
- **Tidak pernah** `--no-verify` atau `--no-gpg-sign`.

## Path Resolution

Tentukan `${BUBATR_HOME}`.

- Plan file: `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>.md`
- Phase file (bentuk detail): `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>/phase-<X>.md`
- Test plan: path dari header plan `**Test plan:**` — `${BUBATR_HOME}/STAGES/overlays/test-plans/TP-<plan-id>.md`. TC milik phase = baris `## Status TC` dengan kolom `Phase` = huruf phase (sama dengan baris `**Test cases:**` di header phase).

Kalau tidak ada phase file, sumber phase adalah section `## Phase <X>` di plan file.

## Protocol Koordinator

Koordinator hanya membaca header plan (termasuk `**Test plan:**`, `**Profil:**`, `**Verify:**`, `**Model:**`, `**Effort:**`), `Quality gates`, `quality-gates.yaml`, tabel `Phase status`, `Branch strategy`, dan `Depends on`. Jangan baca isi phase atau isi TC, dan jangan kerjakan task sendiri — itu tugas subagent.

Pengecualian: cek mekanis atas section Tasks dan Acceptance (hitung item, cari `- [ ]` tersisa), atas tabel `## Status TC` test plan, dan atas baris `**Command:**` / `**Expect:**` TC `cek` (lihat [TC cek](#tc-cek)), lewat grep / awk, tanpa membaca isinya:

```bash
# jumlah task
awk '/^### Tasks/{f=1;next} /^### /{f=0} f' <phase-file> | grep -c '^- \['
# checkbox tersisa di Tasks + Acceptance
awk '/^### (Tasks|Acceptance)/{f=1;next} /^### /{f=0} f' <phase-file> | grep -c '^- \[ \]'
# TC milik phase <X> (semua status)
awk -F'|' -v p=<X> '/^## Status TC/{f=1;next} /^## /{f=0} f {gsub(/ /,"",$3); if ($3==p) print $2}' <tp-file>
# TC milik phase <X> yang belum PASS / WAIVED (kosong = lulus)
awk -F'|' -v p=<X> '/^## Status TC/{f=1;next} /^## /{f=0} f {gsub(/ /,"",$3); if ($3==p && $4 !~ /PASS|WAIVED/) print $2 $4}' <tp-file>
# seluruh TC yang belum PASS / WAIVED
awk -F'|' '/^## Status TC/{f=1;next} /^## /{f=0} f && $2 ~ /TC-/ && $4 !~ /PASS|WAIVED/ {print $2 $3 $4}' <tp-file>
# TC milik phase <X> per tipe (t=cek, atau t=unit|integration|statis untuk verifier), yang belum PASS / WAIVED
awk -F'|' -v p=<X> -v t='<tipe-regex>' '/^## Status TC/{f=1;next} /^## /{f=0} f {gsub(/ /,"",$3); gsub(/ /,"",$5); if ($3==p && $5 ~ "^(" t ")$" && $4 !~ /PASS|WAIVED/) print $2}' <tp-file>
# seluruh TC unit / integration / statis yang belum PASS / WAIVED (verifier final)
awk -F'|' '/^## Status TC/{f=1;next} /^## /{f=0} f && $2 ~ /TC-/ {gsub(/ /,"",$5); if ($5 ~ /^(unit|integration|statis)$/ && $4 !~ /PASS|WAIVED/) print $2}' <tp-file>
```

Header profil (aturan: [`plan-profile.md`](./plan-profile.md)):

- `**Verify:**` `phase` / `final` / `off`. Tidak ada (plan lama): `phase` kalau test plan ada, selain itu `off`.
- `**Model:**` dan `**Effort:**` dipakai sebagai parameter `model` dan `effort` tiap spawn: builder, verifier, sesuai perannya. Baris tidak ada: jangan kirim parameter itu (subagent mewarisi default). Koordinator tidak pernah memilih model atau effort sendiri.

Tanpa phase file, potong dulu section phase dari plan file: `awk '/^## Phase <X>( |$)/{p=1;print;next} /^## /{p=0} p' <plan-file>`, lalu pipe ke awk di atas (ganti `<phase-file>` dengan `-`).

1. Tentukan daftar phase dari argumen. Tanpa argumen: semua phase berstatus `⏳ pending` atau `🚧 in progress`. Phase `✔ done`, `✅ merged`, `⏭ deferred`, `❌ abandoned` dilewati.
2. Pre-flight:
   - `git status` bersih, di luar `${BUBATR_HOME}`. Jika ada perubahan kode yang belum di-commit: berhenti, tanya user. Pengecualian: sisa kerja phase `🚧 in progress` yang sedang dilanjutkan.
   - Setiap dependency phase berstatus `✔ done` atau `✅ merged`, atau ada di daftar eksekusi sebelum phase itu. Jika tidak: berhenti, laporkan.
   - Phase yang diminta lewat argumen tapi sudah `✔ done` / `✅ merged`: jangan dijalankan ulang, laporkan ke user.
   - Ukuran phase: hitung item task di section Tasks (cukup hitung, jangan baca isinya). Lebih dari 10 (lihat [`plan.md`](./plan.md#phase-size-limit)): peringatkan user, sarankan dipecah, tunggu keputusan.
   - Test plan: header `**Test plan:**` berisi path → file harus ada. Tidak ada: berhenti, laporkan. Header tabel `## Status TC` harus `| TC | Phase | Status | Tipe | Sumber | Bukti | SHA |`; urutan lain (format lama): berhenti, karena awk akan salah baca dan verifier bisa terlewat. Tawarkan memindahkan kolom `Status` ke posisi 3. Header `off — <alasan>` → jalan tanpa verifier. Header tidak ada sama sekali (plan lama) dan plan bersumber ADR: tanya user — generate dulu dengan `bubat-r test-plan <plan-id>`, atau jalan tanpa verifier.
   - Gates on: jalankan `environment.requires` — `for: test` selalu, `for: integration` kalau daftar eksekusi memuat phase `Gate: integration`. Gagal: berhenti sebelum spawn apa pun, laporkan prasyarat mana. Jangan mematikan proses atau container untuk meloloskannya.
   - Daftar eksekusi memuat phase `Gate: integration`: lakukan [Run dengan Tulisan Permanen](#run-dengan-tulisan-permanen) sebelum phase pertama. Itu berlaku juga bila `quality-gates.yaml` tidak punya `environment.external_writes` (format lama): kosongnya field bukan bukti tidak ada tulisan.
   - Verify `final` dan ada phase `✅ merged` sementara test plan belum `✔ pass`: peringatkan user (phase sudah di-merge sebelum verifikasi final), lanjut.
3. Untuk setiap phase, urut sesuai dependency:
   a. Siapkan branch plan (lihat [Branch](#branch)). Ada item `**Issue ke phase <X>.**` di `## Di luar cakupan` test plan yang menunjuk phase ini: tampilkan semuanya ke user sebelum spawn (satu pesan, semua item) dan tanyakan per item: jadikan task + TC di phase ini ([Sisip Pekerjaan](#sisip-pekerjaan)), tetap issue, atau pindah ke phase lain. Tanpa jawaban "jadikan task", item hanya tersampaikan lewat `Baca dulu` dan **tidak** akan dikerjakan; katakan itu ke user. Lalu tandai `🚧 in progress` di tabel `Phase status`, [commit dokumen](#state-plan), lalu catat `PRE=$(git rev-parse HEAD)` dan, kalau gates on, `sha256sum ${BUBATR_HOME}/quality-gates.yaml`.
   b. Spawn satu builder subagent dengan [Prompt Subagent](#prompt-subagent), `model` / `effort` builder dari header. Tunggu sampai selesai. Jika lapor `BLOCKED` dengan baris `TC-xx:` dan belum ada commit kode: ikuti [Pre-flight TC](#pre-flight-tc), lalu tunggu lagi. Jika lapor `PARTIAL`: ikuti [Resume](#resume) dulu, baru lanjut ke c.
   c. Verifikasi laporan, jangan percaya begitu saja: branch aktif = branch plan (`git branch --show-current`), commit SHA baru di branch ini (`git log --format=%H $PRE..HEAD` memuatnya), tidak ada commit yang mencampur kode dan `${BUBATR_HOME}` (`git log --name-only --format=%h $PRE..HEAD`; commit dokumen milik koordinator boleh ada saat [Resume](#resume), asal hanya berisi dokumen), `git status` bersih di luar `${BUBATR_HOME}`, tidak ada `- [ ]` tersisa di section Tasks dan Acceptance phase itu, `git worktree list` tidak bertambah, lalu [Cek Anti-Akal](#cek-anti-akal).
   d. Test plan on:
      - jalankan [TC cek](#tc-cek) milik phase ini;
      - Verify `phase` dan phase punya TC `unit` / `integration` / `statis`: jalankan [Verifier](#verifier) untuk TC itu;
      - Verify `final`: verifier tidak dijalankan di sini, TC `unit` / `integration` / `statis` tetap `⏳ pending` sampai step 5.
   e. Update status phase ke `✔ done` + SHA + tanggal di tabel `Phase status`, header `**Status:**` / `**Commit SHA:**` phase, dan tabel `Detail Plans` (jika ada). `✅ merged` hanya jika sudah benar-benar merge. Isi juga angka di baris plan pada `STAGES/A/00-workflow-status.md` (rentang phase `✔`, sisanya `⏳`).
   f. [Commit dokumen](#state-plan) hasil phase di branch plan.
4. Ada [temuan di luar TC](#temuan-di-luar-tc): terapkan rekomendasinya. Hanya temuan "perbaiki sekarang" yang ditanyakan ke user; sisanya dicatat otomatis dan exec lanjut ke phase berikutnya (kecuali [Kondisi Berhenti](#kondisi-berhenti)).
5. Kalau semua phase plan sudah `✔ done` / `✅ merged`:
   - Verify `final`: jalankan [Verifier Final](#verifier-final).
   - Sapu test plan — awk "seluruh TC yang belum PASS / WAIVED" harus kosong. Kosong: `**Execution status:** ✔ pass`, dan header plan `**Status:**` ditulis `✔ done` (kecuali ada phase `✔ done` yang belum merge: tetap, bukan `✅ merged`). Tidak kosong: `❌ fail`, laporkan TC-nya. Jangan ubah status TC sendiri.
6. Laporkan ke user: **paling atas** temuan `keamanan` run ini (lihat [Temuan di Luar TC](#temuan-di-luar-tc)), lalu tabel phase / status / SHA / token vs estimasi / durasi, ringkasan TC per phase (PASS / FAIL / BLOCKED / pending), tabel temuan yang dicatat otomatis (temuan, label, rekomendasi, tujuan; user boleh mengubah keputusannya), command untuk melanjutkan, nama branch plan beserta SHA commit dokumen terakhir tiap phase (titik merge), dan perubahan yang belum di-commit kalau ada. Verify `final` dan test plan belum `✔ pass`: ingatkan jangan merge phase dulu.

Phase dianggap **selesai** (`✔ done`, memenuhi dependency phase berikutnya) jika semua task dan acceptance tercentang, gate hijau, sudah di-commit, dan TC milik phase itu `PASS` (atau `WAIVED` oleh user): semua TC kalau Verify `phase`, hanya TC `cek` kalau Verify `final`.

### Cek Anti-Akal

Selalu dijalankan, gates on maupun off. Hasil tidak kosong yang tidak disebut eksplisit di task (lihat pengecualian [`plan-gates.md` › Anti-Akal](./plan-gates.md#anti-akal)) = verifikasi gagal. Hasil cek helper yang namanya tidak jelas (mis. `skipSpaces(`): baca definisinya saja; kalau tidak memanggil skip milik framework test, bukan temuan. Skip yang sah (mis. test hanya bisa jalan di database nyata) tetap butuh persetujuan user, dicatat di Findings phase.

```bash
# suppression lint / type / coverage dan test yang di-skip / di-only, di baris yang ditambah
# dokumen dikecualikan: <home> = ${BUBATR_HOME} relatif terhadap root repo
git diff $PRE..HEAD -- . ':(exclude)<home>' | grep -nE '^\+.*(nolint|eslint-disable|noqa|#\[allow|rubocop:disable|shellcheck disable|@ts-ignore|@ts-expect-error|@ts-nocheck|type: *ignore|pragma: *no cover|istanbul ignore|c8 ignore|v8 ignore|t\.Skip|\.skip\(|\.only\(|\bxit\(|\bxdescribe\(|pytest\.mark\.(skip|xfail)|@Disabled|@Ignore)'
# skip lewat helper (mis. testdb.SkipReal, skipIfNoDB), hanya di file test
git diff $PRE..HEAD -- ':(glob)**/*_test.*' ':(glob)**/*.test.*' ':(glob)**/*.spec.*' ':(glob)**/test_*.py' ':(glob)**/tests/**' ':(exclude)<home>' | grep -nE '^\+.*\b[A-Za-z_]*[Ss]kip[A-Za-z_]*\(' | grep -vE ':\+[[:space:]]*(func|def|(async )?function) '
# file protected berubah (daftar dari quality-gates.yaml › protected; gates off: config linter / coverage yang ada di repo)
git diff --name-only $PRE..HEAD -- <protected...>
# gates on: hash quality-gates.yaml sama dengan step a
sha256sum ${BUBATR_HOME}/quality-gates.yaml
```

## Branch

**Satu branch per plan.** Semua phase, kode maupun dokumen plan, di-commit di situ secara berurutan. Tidak ada branch per phase, jadi tidak ada rantai branch dan status tidak pernah tertinggal.

Koordinator yang membuat dan pindah branch, sebelum spawn subagent. Subagent tidak membuat atau pindah branch.

- Nama dan base mengikuti `Branch strategy` di plan. Belum ada: `git switch -c <branch> <base>`. Sudah ada: `git switch <branch>`, jangan buat ulang.
- Sudah berada di branch plan: lanjut.
- Merge ke base dilakukan user. Merge sebagian = merge sampai commit dokumen phase terakhir yang mau diambil. Rollback satu phase = `git revert` commit kodenya.
- Plan lama dengan `Sub-branches` per phase: berhenti, tanya user. Usulkan ujung rantai yang ada dijadikan branch plan, setelah commit dokumen yang hanya ada di base dibawa ke sana. Jangan merge atau cherry-pick tanpa persetujuan.

## State Plan

State = dokumen plan (`${BUBATR_HOME}/STAGES/overlays/plans/`), test plan (`${BUBATR_HOME}/STAGES/overlays/test-plans/`), `quality-gates.yaml`, dan baris plan di `STAGES/A/00-workflow-status.md`. State di-commit **di branch plan**, bersama kodenya.

- Hanya koordinator yang commit state. Commit subagent hanya berisi kode; commit state hanya berisi state. Terpisah, supaya `git revert` kode tidak ikut membatalkan catatan.
- Stage file eksplisit (path di atas, hanya milik plan ini). Jangan `git add -A` / `git add .`.
- Kapan: saat phase ditandai `🚧 in progress` (termasuk dokumen hasil `plan` yang belum di-commit), setelah phase `✔ done`, dan setiap kali berhenti. Verifier mengubah test plan tanpa commit; koordinator yang commit.
- Message: `docs(<slug>): phase <X> — <mulai | selesai | berhenti: alasan singkat>`. Ikuti konvensi commit repo dengan isi yang sama.
- Tidak ada yang berubah: tidak perlu commit kosong.
- `${BUBATR_HOME}` di luar repo atau di-`.gitignore`: lewati commit state, katakan di laporan.
- Pre-flight `git status` tetap mengabaikan `${BUBATR_HOME}`. Perubahan di sana yang bukan milik plan ini dibiarkan.
- Kalau `git switch` menolak karena ada perubahan lokal: berhenti, laporkan. Jangan stash atau reset.

## Pemakaian

Kolom `Token` dan `Durasi` di tabel `Phase status` diisi koordinator dari laporan pemakaian subagent.

- Dijumlah dari **semua** subagent phase itu: builder, resume, verifier, putaran perbaikan, putaran temuan. Lintas sesi ditambahkan ke angka yang sudah ada.
- Satu subagent yang melapor lebih dari sekali: pakai angka terakhirnya, jangan dijumlah.
- `Token` ditulis `NNNk`. `Durasi` = jumlah durasi subagent (bukan waktu tunggu user), `NNm` atau `Nj NNm`.
- Tulis setiap kali [commit dokumen](#state-plan) sesudah subagent selesai, termasuk saat berhenti, supaya tidak hilang bersama sesi.
- Host tidak melaporkan pemakaian: `—`. Jangan mengarang atau memperkirakan.
- Verifier final: tidak dibagi per phase; tulis satu baris `Verifier final: <token>, <durasi>` di bawah tabel.
- Plan lama tanpa kolom ini: tambahkan `Est. token | Token | Durasi` di ujung kanan, baris lama diisi `—`.

## Prompt Subagent

Isi placeholder, kirim apa adanya. `<commit message>` = `refactor(<slug>): phase <X> — <judul phase>`, `<slug>` dari `Branch strategy`.
Commit dokumen oleh koordinator, bukan subagent — lihat [State Plan](#state-plan).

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

Builder memeriksa TC phase-nya sebelum mengubah kode (lihat [Prompt Subagent](#prompt-subagent)). TC yang salah ketahuan di awal, bukan setelah satu putaran build dan verifikasi.

1. Builder lapor `BLOCKED` dengan baris `TC-xx: <masalah> — usul: <...>`. Pastikan belum ada commit kode (`git log $PRE..HEAD` kosong) dan working tree bersih di luar `${BUBATR_HOME}`. Ada perubahan kode: perlakukan sebagai `BLOCKED` biasa ([Kondisi Berhenti](#kondisi-berhenti)).
2. Tanyakan ke user, semua TC sekaligus, satu pilihan per TC:
   1. pakai usul builder;
   2. TC tetap seperti tertulis;
   3. ubah dengan cara lain (user menulis);
   4. `WAIVED` dengan alasan.
3. Terapkan ke test plan: ubah `**Expected:**` / `**Level bukti:**` / `**Mutasi:**` / Pass criteria TC itu sesuai pilihan, tambah baris Deviation Log (`pre-flight builder <X>`, apa yang diubah, keputusan user). Jangan ubah TC yang tidak dilaporkan.
4. [Commit dokumen](#state-plan), lalu [lanjutkan builder](#lanjutkan-subagent) dengan: `Pre-flight selesai. TC diubah: <TC-ID, ...> (baca ulang section-nya). TC tetap: <TC-ID, ...>. Lanjutkan phase.`
5. Builder boleh melapor pre-flight lagi hanya untuk TC yang baru diubah. Laporan pre-flight kedua untuk TC yang sama: berhenti.

Pre-flight bukan putaran perbaikan dan tidak dihitung dalam batas putaran.

## TC cek

TC tipe `cek` dijalankan koordinator sendiri, tanpa subagent, di setiap phase yang punya TC `cek` (Verify `phase` maupun `final`). Koordinator tidak membaca isi TC selain dua baris ini:

```bash
# ambil Command dan Expect dari section TC-<n>
awk '/^### TC-<n>:/{f=1;next} /^##/{f=0} f && /^\*\*(Command|Expect):\*\*/' <tp-file>
```

1. Command harus read-only (grep, `go list`, `git ls-files`, query skema tanpa tulis). Command yang menulis file, menyalakan container, atau memakai jaringan: jangan dijalankan, status `BLOCKED`, catat di Deviation Log.
2. Jalankan, bandingkan dengan `**Expect:**` (`empty` / `exit 0` / `exit <n>` / `contains \`<teks>\``).
3. Isi `## Status TC`: Status `PASS` / `FAIL`, SHA = `HEAD`. `FAIL` → baris Deviation Log dengan output (maksimal 5 baris).
4. Ada `FAIL`: ikut putaran perbaikan [Verifier](#verifier) step 3 (builder perbaikan, lalu TC cek diulang). Masih `FAIL` → berhenti.

## Verifier

Builder tidak membuktikan pekerjaannya sendiri. Verifier adalah subagent dengan context baru (tanpa worktree, berurutan) yang membuktikan TC `unit` / `integration` / `statis` terhadap kode di `HEAD`. Verifier tidak mengubah kode dan tidak commit. `model` / `effort` verifier dari header plan.

Dipakai dua cara:

- Verify `phase`: setelah step 3c dan TC cek lulus, untuk TC `unit` / `integration` / `statis` milik phase itu.
- Verify `final`: sekali setelah semua phase selesai, lihat [Verifier Final](#verifier-final).

1. Catat `POST=$(git rev-parse HEAD)`. Spawn verifier dengan [Prompt Verifier](#prompt-verifier).
2. Setelah selesai, cek: `git rev-parse HEAD` == `POST`, `git status` bersih di luar `${BUBATR_HOME}`, `git worktree list` tidak bertambah, dan awk TC yang diverifikasi tidak menyisakan yang belum PASS / WAIVED. Kalau verifier mengubah kode atau commit: verifikasi gagal, berhenti.
3. Ada TC `FAIL` dan verifier tidak meminta keputusan: **satu** putaran perbaikan.
   - Catat `PRE_R=$(git rev-parse HEAD)`. [Lanjutkan builder](#lanjutkan-subagent) phase ini dengan: `Putaran perbaikan. TC gagal: <TC-ID>. Baca Deviation Log test plan untuk baris TC itu, perbaiki kode / test, commit.`
   - Ulangi step 3c (dengan `PRE` yang sama), TC cek, lalu:
     - TC yang tadi `PASS`: [Re-run TC Lama](#re-run-tc-lama) dengan `PRE_R`; sisanya masuk daftar verifier.
     - [Lanjutkan verifier](#lanjutkan-subagent) untuk TC yang tadi gagal ditambah sisa itu, dengan base putaran `PRE_R`.
   - Masih `FAIL`: berhenti, phase tetap `🚧 in progress`.
4. TC `BLOCKED` (butuh keputusan, deployment tidak bisa up, TC tidak bisa dibuktikan secara jujur): berhenti, laporkan. User yang memutuskan: perbaiki TC, perbaiki kode, atau `WAIVED` dengan alasan di Deviation Log.
5. Semua `PASS` / `WAIVED`: lanjut. Set `**Execution status:**` test plan ke `🚧 in progress` kalau masih `⏳ pending`.

### Integration oleh Verifier

- Profil P4: verifier menjalankan ulang up / test / down sendiri.
- Profil lain: kalau TC `integration` milik phase `Gate: integration` dan phase itu ter-commit di `POST`, verifier **tidak** menyalakan deployment lagi. Ia mengaudit test-nya (assertion vs Expected) dan memeriksa `### Results` phase `Gate: integration` (pass / fail / skip di SHA yang sama). Results tidak menyebut SHA = `POST` atau tidak memuat test itu: jalankan ulang.

### Verifier Final

Hanya untuk Verify `final`, setelah semua phase `✔ done` / `✅ merged`. Branch aktif = branch plan; tidak ada branch baru.

1. Ambil seluruh TC `unit` / `integration` / `statis` yang belum PASS / WAIVED (awk di [Protocol Koordinator](#protocol-koordinator)).
2. Bagi jadi batch maksimal 10 TC, urut huruf phase. Satu verifier per batch, berurutan, dengan `PRE` = base SHA plan (`**Baseline SHA:**` di `## Quality gates`, atau commit sebelum Phase A) dan `Phase` = `final`.
3. Ada `FAIL`: satu putaran perbaikan dengan builder baru di branch aktif: [Prompt Subagent](#prompt-subagent) untuk phase terakhir, ditambah `Putaran perbaikan final. TC gagal: <TC-ID>. Baca section TC itu dan Deviation Log di <path TP>, perbaiki kode / test di phase mana pun asalnya, commit dengan message refactor(<slug>): fix <TC-ID>.` Lalu cek step 3c (`PRE` = HEAD sebelum perbaikan, tanpa cek checkbox), TC cek semua phase, dan verifier ulang untuk TC yang tadi gagal. Masih `FAIL` → berhenti.
4. Lanjut ke sapu test plan (Protocol step 5).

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
     Tipe integration: ikuti "Integration oleh Verifier" di <path absolut exec.md> untuk profil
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

## Temuan di Luar TC

TC `PASS` tidak berarti phase tanpa celah. Temuan `Di luar TC` dari verifier, atau temuan builder tentang cacat nyata, harus tercatat, tetapi tidak semuanya perlu menghentikan exec. Setelah phase ditandai, tentukan rekomendasi tiap temuan dari tabel di bawah. Baca dari atas; baris **pertama** yang cocok yang berlaku:

| # | Temuan | Rekomendasi |
|---|---|---|
| 1 | menyentuh non-goal plan | issue; "perbaiki sekarang" berarti mengubah non-goal, sebutkan itu di pilihannya |
| 2 | `lama` (sudah ada di base) | issue; kerjakan terpisah dari base supaya bisa dirilis tanpa menunggu plan ini |
| 3 | `celah-test` | issue |
| 4 | `terbaca` | issue, dengan phase pending tujuan. Tidak ada phase yang bisa menampungnya dan temuannya `cacat`: perbaiki sekarang |
| 5 | sisanya (`phase` + `cacat` + `diuji`) | perbaiki sekarang |

Lalu, sebelum phase berikutnya:

- **Rekomendasi issue: dicatat otomatis, tanpa bertanya** (kalau tujuannya phase pending, user ditanya saat phase itu mulai, lihat step 3a). Tulis di `## Di luar cakupan` test plan: item diawali `**Issue.**` (atau `**Issue ke phase <Y>.**` bila ada phase pending tujuan), sumber `verifier <X>` / `builder <X>` + tanggal + label, alasan `otomatis: rekomendasi #<n>`. Phase tujuan hanya diberi baris [`**Baca dulu:**`](#petunjuk-antar-phase); jangan tambah task tanpa user. Exec lanjut.
- **Rekomendasi perbaiki sekarang (baris 5, atau baris 4 tanpa phase tujuan): tanyakan ke user**, semua temuan itu dari phase ini sekaligus, satu pilihan per temuan, rekomendasi ditandai:
  1. perbaiki sekarang — masuk [Putaran Temuan](#putaran-temuan);
  2. jadikan issue — dicatat seperti di atas, alasan = keputusan user;
  3. abaikan — catat di Deviation Log dengan alasan.
- **Label `keamanan`** (dari verifier, atau temuan builder tentang akses lintas tenant / cabang / izin, pemalsuan aktor, kebocoran atau kehilangan data): tidak menghentikan exec dengan sendirinya. Item diawali `**Keamanan.**` di `Di luar cakupan`, dan wajib tampil paling atas di laporan akhir run (Protocol step 6), dengan file / route dan buktinya. Kalau rekomendasinya perbaiki sekarang, tetap ditanyakan seperti biasa.
- Temuan otomatis tidak di-commit terpisah; ikut [commit dokumen](#state-plan) phase itu.

### Putaran Temuan

**Maksimal satu putaran temuan per phase.** Penandanya baris `Putaran temuan <X>` di Deviation Log, jadi tetap berlaku di sesi baru. Temuan yang muncul dari putaran itu tidak ditawari "perbaiki sekarang": semuanya dicatat otomatis sebagai issue (label `keamanan` tetap ke atas laporan akhir); user yang menentukan nanti apakah jadi phase atau plan baru. Tanpa batas ini setiap verifier membuka putaran berikutnya.

Semua temuan yang dipilih "perbaiki sekarang" dikerjakan dalam putaran yang sama. Kalau task tambahannya membuat phase melewati [batas task](./plan.md#phase-size-limit): jangan ditambahkan, katakan ke user, tawarkan issue atau phase baru.

1. Test plan: tambah TC per temuan (`Sumber: verifier <X>`, baris di `## Status TC` dan section `### TC-xx`). Tulis Expected sebagai perilaku yang bisa dibuktikan; kata mutlak ("selalu", "semua") hanya kalau memang tidak ada pengecualian. TC `unit` wajib baris `**Level bukti:**` dan `**Mutasi:**` (`integration`: Mutasi boleh `-`) ([Standar Bukti](./test-plan.md#standar-bukti)); temuan `celah-test` dari mutasi verifier → mutasi itu masuk baris `**Mutasi:**`.
2. Test plan: kembalikan **semua** TC phase ini ke `⏳ pending`, termasuk yang sudah `PASS` (putaran ini mengubah kode di bawahnya); step 5 yang memutuskan mana yang cukup di-re-run. Tambah baris Deviation Log `Putaran temuan <X>` berisi TC baru dan keputusan user.
3. Phase file: tambah task `- [ ] … — bukti TC-xx`, tambah TC di `**Test cases:**`, kosongkan lagi checkbox `### Acceptance`, status `🚧 in progress` (juga di tabel plan).
4. [Commit dokumen](#state-plan), catat `PRE` baru (sekaligus `PRE_R` putaran ini), [lanjutkan builder](#lanjutkan-subagent) phase ini dengan pesan berikut. Kalau terpaksa spawn baru: [Prompt Subagent](#prompt-subagent) ditambah pesan yang sama.

   ```text
   Putaran temuan. Phase ini sudah pernah selesai dan dibuka lagi atas keputusan user.
   Kerjakan hanya task yang belum tercentang, lalu penuhi ulang semua Acceptance.
   Test case baru: <TC-ID, ...>. Test case lama phase ini (<TC-ID, ...>) harus tetap terpenuhi.
   Tambahkan, jangan hapus, isi Executed changes, Results, Findings, Notes.
   Celah sejenis di luar task: jangan diperbaiki, tulis di Findings.
   ```

   Commit message: `refactor(<slug>): phase <X> — temuan <TC-ID, ...>`. Temuan `lama` yang layak dibawa ke base: minta commit tersendiri.
5. Step 3c, [TC cek](#tc-cek) semua TC `cek` phase ini, [Re-run TC Lama](#re-run-tc-lama) untuk TC lama `unit` / `integration` / `statis`, lalu [Verifier](#verifier) ([dilanjutkan](#lanjutkan-subagent), base putaran `PRE_R`) untuk TC baru ditambah TC lama yang tidak lolos re-run. Verify `final`: verifier tetap menunggu akhir.
6. `FAIL` mengikuti aturan perbaikan di [Verifier](#verifier). Lulus: tandai phase `✔ done` lagi.

TC phase **sebelumnya** tidak diverifikasi ulang; yang menjaganya test suite di Acceptance. Kalau diff putaran mengubah kode milik phase sebelumnya, sebut di laporan akhir.

## Lanjutkan Subagent

Putaran perbaikan dan putaran temuan melanjutkan builder / verifier phase yang sama lewat `SendMessage`, bukan spawn baru. Pemahaman file, diff, dan TC dari putaran sebelumnya masih ada di context-nya; spawn baru membayar ulang eksplorasi itu.

- Builder dilanjutkan sebagai builder, verifier sebagai verifier. Jangan pernah meminta verifier memperbaiki kode atau builder membuktikan TC.
- Catat ID / nama tiap subagent saat spawn. Hanya subagent phase ini yang boleh dilanjutkan.
- Pesan lanjutan = teks putaran (perbaikan / temuan), ditambah satu baris: `Aturan dari prompt awal tetap berlaku. Base putaran: <PRE_R>. Laporkan dengan format jawaban akhir yang sama.` Verifier: tambah `TC yang diverifikasi: <TC-ID, ...>`.
- Subagent tidak bisa dilanjutkan (sesi baru, tidak ada di `ListAgents`, ditolak): spawn baru dengan prompt penuh ditambah teks putaran. Sebut di laporan.
- Model / effort tidak bisa diganti saat melanjutkan; itu tetap dari header plan.
- Pemakaian: ikuti [Pemakaian](#pemakaian). Laporan subagent yang dilanjutkan mungkin kumulatif; kalau tidak jelas kumulatif atau per putaran, catat apa adanya dan sebut di laporan, jangan menebak.

## Re-run TC Lama

TC yang sudah `PASS` sebelum putaran, dan file test-nya tidak berubah di putaran itu, tidak perlu diaudit ulang: assertion-nya sudah diaudit, dan test yang sama masih harus hijau di kode baru. Koordinator cukup menjalankan test-nya lewat script, tanpa subagent. Semua langkah mekanis; satu syarat tidak terpenuhi → TC itu masuk daftar verifier.

1. Hanya TC tipe `unit` yang tadinya `PASS`. `integration` dan `statis` selalu ke verifier.
2. Nama test = isi kolom `Bukti` di `## Status TC` (satu atau lebih nama dalam backtick).
3. Tiap nama: file test = `git grep -lw -- '<nama>' -- ':(glob)**/*_test.*' ':(glob)**/*.test.*' ':(glob)**/*.spec.*' ':(glob)**/test_*.py' ':(glob)**/tests/**'`. Harus tepat satu file.
4. File itu tidak berubah di putaran: `git diff --quiet $PRE_R..HEAD -- <file>` exit 0.
5. Command: baris task phase yang memuat nama itu, `` grep -F '<nama>' <phase-file> | grep -o 'gate: `[^`]*`' ``. Harus tepat satu. Command harus read-only selain cache build (sama dengan [TC cek](#tc-cek) step 1).
6. Jalankan dengan output ke `$TMPDIR`, baca `tail`. Exit 0 dan output tidak menunjukkan 0 test jalan (`no tests to run`, `No test files found`, `0 passed`, skip) → `PASS`, SHA = `HEAD`, Bukti tetap, Deviation Log: `re-run koordinator, file test tidak berubah sejak <PRE_R>`. Exit non-0 → `FAIL`, Deviation Log dengan output (maksimal 5 baris), ikut aturan perbaikan di [Verifier](#verifier). Output meragukan → verifier.

Re-run hanya menjaga TC lama dari regresi. Audit assertion dan mutation check tetap milik verifier untuk TC baru dan TC lama yang file test-nya disentuh.

## Sisip Pekerjaan

Keputusan user di tengah exec bisa menambah pekerjaan: phase baru, atau task + TC di phase yang ada (mis. [item `Issue ke phase`](#temuan-di-luar-tc) yang user pilih dikerjakan). Koordinator tidak menulis TC sendiri.

1. Catat keputusan di plan (`Keputusan lanjutan`, bernomor, bertanggal) dan commit dokumen.
2. **Phase baru:** sisipkan huruf, huruf sesudahnya naik satu. Satu skrip, **satu lintasan** (regex dengan fungsi pengganti; jangan dua `sed` berurutan, itu menggeser dua kali), mencakup: heading dan header `**Phase:**` / `**Depends on:**` phase file (ganti nama file lewat `git mv` dari huruf terakhir), tabel `Phase status`, `Detail Plans`, `Depends on` di tabel, rentang `A–<huruf>`, baris `**Baca dulu:**` / `Phase <huruf>` di phase pending, kolom `Phase` dan header `**Phase:**` TC pending di test plan, item `Issue ke phase <huruf>`, `00-workflow-status.md`. Yang **tidak** diubah: Results / Findings phase `✔ done`, Deviation Log, dan teks keputusan lama (tambahkan satu baris pemetaan huruf lama → baru di `Keputusan lanjutan`). Selesai: `git diff` dibaca sekali, tabel `Phase status` dan `Depends on` dicek manual, commit sendiri.
3. Buat phase file dengan `Summary` dan `Planned changes` saja (tanpa Tasks), `Depends on` terisi.
4. **TC baru:** spawn penulis TC (subagent baru, `model` dan `effort` penulis TC dari header plan) dengan [Prompt Penulis TC](./test-plan.md#prompt-penulis-tc) yang dibatasi satu phase atau satu keputusan, plus: penomoran mulai dari TC terakhir + 1, baca `Keputusan lanjutan`, dan baris `PERTANYAAN: ...` untuk kebijakan yang belum diputuskan (jangan mengarang). Penulis menulis hasilnya ke file di scratchpad (bukan ke test plan); koordinator menyalinnya tanpa mengetik ulang. Penulis tidak membaca `Executed changes` / `Results` / `Findings` / `Notes` phase lain.
5. Semua `PERTANYAAN` ditanyakan ke user sekaligus; jawabannya dikirim ke penulis (lanjutkan dengan `SendMessage`) supaya TC final.
6. Koordinator memasang: baris `## Status TC`, section TC, baris `## Di luar cakupan`, `**Test cases:**` di phase file, task `bukti TC-xx` (satu per file test, gate command lengkap). Batas task / TC per phase berlaku; lewat batas: pecah jadi phase lagi, jangan dipadatkan.
7. Task + TC tambahan di phase yang sudah `✔ done` = [Putaran Temuan](#putaran-temuan) (batas satu putaran per phase berlaku; sisanya issue).

## Run dengan Tulisan Permanen

Berlaku untuk phase yang menjalankan `integration.up` / `test` (atau command lain) yang menulis permanen di luar mesin ini: ledger, tenant, antrean, layanan bersama, staging. Cara tahu: `environment.external_writes`; kalau kosong atau tidak ada, baca script `up` / `test` dan spec-nya sendiri (tujuan endpoint, tunnel `127.0.0.1` yang diteruskan, kontainer `*-stag_*`). Tulisan ke staging yang tidak bisa dihapus = tulisan permanen.

1. Sebelum spawn builder phase itu: ke user, satu pesan, tulis apa yang ditulis, ke mana, dan bahwa tidak bisa dihapus; minta izin eksplisit untuk run ini beserta **batas jumlah `up`** dan jumlah `test` penuh. Tanpa izin: phase tidak jalan, tetap `⏳ pending`.
2. Izin dan batas dituliskan ke prompt builder (`Tulisan permanen di luar mesin`). Builder tidak boleh menyalakan `up` kedua; butuh lagi: `down`, `BLOCKED`, koordinator bertanya.
3. Builder wajib **pre-flight sebelum `up` pertama**: baca kode (tanpa menulis ke luar mesin) dan periksa bahwa seed, fixture, template, dan asersi spec lama tidak usang terhadap perubahan plan dan base, supaya run mahal tidak terbuang untuk kegagalan yang bisa dilihat dari kode. Temuan yang butuh izin tambahan (akses baca ke DB staging, tulisan tambahan, perubahan seed / asersi): BLOCKED sebelum `up`, koordinator bertanya, user memutuskan.
4. Profil P4 mewajibkan verifier menjalankan ulang `up` / `test`; itu menggandakan tulisan permanen. Koordinator menanyakan ke user: verifier menjalankan sendiri (dalam batas `up`), atau mengaudit test + `### Results` builder tanpa run (catat di Deviation Log TC: `diaudit tanpa run ulang, keputusan user <tanggal>`; Results wajib memuat SHA yang diuji, pass / fail / skip, dan nama test tiap TC). Tanpa jawaban: verifier tidak menyalakan deployment.
5. Koordinator yang menyalakan prasyarat jaringan (mis. tunnel) hanya atas permintaan user, loopback saja, dan mematikannya setelah phase.
6. Kegagalan yang bukan akibat plan (seed usang, cacat produksi lama): jangan diperbaiki diam-diam; seed / fixture / asersi usang diperbaiki hanya dengan izin user, cacat produksi dicatat sebagai temuan (`lama`, `keamanan` bila uang / data).

## Petunjuk Antar Phase

Phase penerus tidak membaca ulang Findings / Notes secara penuh. Penulis temuan yang menaruh petunjuk di phase tujuan, selagi konteksnya masih ada.

```markdown
**Depends on:** A
**Baca dulu:** Phase A › Findings — `PostEntry()` sekarang return error pada saldo negatif, task 2 harus handle error itu.
```

- Hanya kalau perlu: temuan yang mengubah cara phase tujuan dikerjakan (signature, asumsi, urutan, risiko baru). Catatan umum tidak perlu.
- Tujuan boleh phase mana pun yang terdampak, tidak harus yang langsung berikutnya.
- Satu kalimat per phase asal. Beberapa phase asal → beberapa baris `**Baca dulu:**`.
- Kalimat harus memuat inti temuan, bukan hanya "baca Notes".
- Tempatnya di `phase-<Y>.md` (bentuk detail) atau header `## Phase <Y>` di plan file.

## Kondisi Berhenti

Berhenti dan lapor ke user jika:

- subagent melapor `BLOCKED` (atau `PARTIAL` yang ternyata menunggu keputusan: perlakukan sebagai `BLOCKED`, tanpa resume), atau gate / acceptance gagal. Pengecualian: `BLOCKED` pre-flight tanpa perubahan kode ditangani [Pre-flight TC](#pre-flight-tc);
- subagent masih `PARTIAL` setelah satu kali resume;
- verifikasi step 3c tidak cocok dengan laporan;
- verifier mengubah kode / commit, ada TC `BLOCKED`, atau TC masih `FAIL` setelah satu putaran perbaikan (lihat [Verifier](#verifier));
- phase butuh keputusan manusia atau aksi di luar izin (push, merge, deploy, ubah data produksi);
- dependency belum selesai.

Jangan `git reset`, `git checkout --`, atau `git stash` untuk membersihkan sisa kerja. Biarkan apa adanya, user yang putuskan.

## Resume

Subagent yang berhenti dengan `PARTIAL` (task tersisa, tanpa error atau keputusan tertunda) boleh dilanjutkan dengan **satu** subagent baru memakai prompt yang sama. Ceklis yang sudah tercentang jadi titik lanjut. Jika masih `PARTIAL`: berhenti, sarankan phase dipecah.

Menjalankan ulang `bubat-r exec <plan-id>` melanjutkan dari phase belum selesai pertama. Phase yang berhenti di tengah [Putaran Temuan](#putaran-temuan) (ada baris `Putaran temuan <X>`, task belum tercentang semua) dilanjutkan dengan prompt putaran temuan, bukan dihitung sebagai putaran baru. Phase `🚧 in progress` yang Tasks + Acceptance-nya sudah tercentang semua dan punya commit kode di branch plan (berhenti karena verifier): jangan spawn builder, langsung ke step 3c lalu [Verifier](#verifier) dengan `PRE` = commit sebelum commit pertama phase itu.

## Rule

```text
koordinator mengatur, builder mengerjakan, verifier membuktikan, file plan dan test plan menyimpan state
```

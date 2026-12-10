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
   b. Spawn satu builder subagent dengan [Prompt Builder](./exec-builder.md#prompt-builder), `model` / `effort` builder dari header. Tunggu sampai selesai. Jika lapor `BLOCKED` dengan baris `TC-xx:` dan belum ada commit kode: ikuti [Pre-flight TC](./exec-builder.md#pre-flight-tc), lalu tunggu lagi. Jika lapor `PARTIAL`: ikuti [Resume](#resume) dulu, baru lanjut ke c.
   c. Verifikasi laporan, jangan percaya begitu saja: branch aktif = branch plan (`git branch --show-current`), commit SHA baru di branch ini (`git log --format=%H $PRE..HEAD` memuatnya), tidak ada commit yang mencampur kode dan `${BUBATR_HOME}` (`git log --name-only --format=%h $PRE..HEAD`; commit dokumen milik koordinator boleh ada saat [Resume](#resume), asal hanya berisi dokumen), `git status` bersih di luar `${BUBATR_HOME}`, tidak ada `- [ ]` tersisa di section Tasks dan Acceptance phase itu, `git worktree list` tidak bertambah, lalu [Cek Anti-Akal](#cek-anti-akal).
   d. Test plan on:
      - jalankan [TC cek](#tc-cek) milik phase ini;
      - Verify `phase` dan phase punya TC `unit` / `integration` / `statis`: jalankan [Verifier](./exec-verifier.md#verifier) untuk TC itu;
      - Verify `final`: verifier tidak dijalankan di sini, TC `unit` / `integration` / `statis` tetap `⏳ pending` sampai step 5.
   e. Update status phase ke `✔ done` + SHA + tanggal di tabel `Phase status`, header `**Status:**` / `**Commit SHA:**` phase, dan tabel `Detail Plans` (jika ada). `✅ merged` hanya jika sudah benar-benar merge. Isi juga angka di baris plan pada `STAGES/A/00-workflow-status.md` (rentang phase `✔`, sisanya `⏳`).
   f. [Commit dokumen](#state-plan) hasil phase di branch plan.
4. Ada [temuan di luar TC](#temuan-di-luar-tc): terapkan rekomendasinya. Hanya temuan "perbaiki sekarang" yang ditanyakan ke user; sisanya dicatat otomatis dan exec lanjut ke phase berikutnya (kecuali [Kondisi Berhenti](#kondisi-berhenti)).
5. Kalau semua phase plan sudah `✔ done` / `✅ merged`:
   - Verify `final`: jalankan [Verifier Final](./exec-verifier.md#verifier-final).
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

## Builder

Spawn builder: baca dan ikuti [`exec-builder.md`](./exec-builder.md) — [Prompt Builder](./exec-builder.md#prompt-builder) (isi placeholder, kirim apa adanya) dan [Pre-flight TC](./exec-builder.md#pre-flight-tc) (builder lapor `BLOCKED` dengan baris `TC-xx:` tanpa commit kode).

## TC cek

TC tipe `cek` dijalankan koordinator sendiri, tanpa subagent, di setiap phase yang punya TC `cek` (Verify `phase` maupun `final`). Koordinator tidak membaca isi TC selain dua baris ini:

```bash
# ambil Command dan Expect dari section TC-<n>
awk '/^### TC-<n>:/{f=1;next} /^##/{f=0} f && /^\*\*(Command|Expect):\*\*/' <tp-file>
```

1. Command harus read-only (grep, `go list`, `git ls-files`, query skema tanpa tulis). Command yang menulis file, menyalakan container, atau memakai jaringan: jangan dijalankan, status `BLOCKED`, catat di Deviation Log.
2. Jalankan, bandingkan dengan `**Expect:**` (`empty` / `exit 0` / `exit <n>` / `contains \`<teks>\``).
3. Isi `## Status TC`: Status `PASS` / `FAIL`, SHA = `HEAD`. `FAIL` → baris Deviation Log dengan output (maksimal 5 baris).
4. Ada `FAIL`: ikut putaran perbaikan [Verifier](./exec-verifier.md#verifier) step 3 (builder perbaikan, lalu TC cek diulang). Masih `FAIL` → berhenti.

## Verifier

Spawn verifier: baca dan ikuti [`exec-verifier.md`](./exec-verifier.md) — langkah koordinator per phase, putaran perbaikan, [Integration oleh Verifier](./exec-verifier.md#integration-oleh-verifier), [Verifier Final](./exec-verifier.md#verifier-final), dan [Prompt Verifier](./exec-verifier.md#prompt-verifier).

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
4. [Commit dokumen](#state-plan), catat `PRE` baru (sekaligus `PRE_R` putaran ini), [lanjutkan builder](#lanjutkan-subagent) phase ini dengan pesan berikut. Kalau terpaksa spawn baru: [Prompt Builder](./exec-builder.md#prompt-builder) ditambah pesan yang sama.

   ```text
   Putaran temuan. Phase ini sudah pernah selesai dan dibuka lagi atas keputusan user.
   Kerjakan hanya task yang belum tercentang, lalu penuhi ulang semua Acceptance.
   Test case baru: <TC-ID, ...>. Test case lama phase ini (<TC-ID, ...>) harus tetap terpenuhi.
   Tambahkan, jangan hapus, isi Executed changes, Results, Findings, Notes.
   Celah sejenis di luar task: jangan diperbaiki, tulis di Findings.
   ```

   Commit message: `refactor(<slug>): phase <X> — temuan <TC-ID, ...>`. Temuan `lama` yang layak dibawa ke base: minta commit tersendiri.
5. Step 3c, [TC cek](#tc-cek) semua TC `cek` phase ini, [Re-run TC Lama](#re-run-tc-lama) untuk TC lama `unit` / `integration` / `statis`, lalu [Verifier](./exec-verifier.md#verifier) ([dilanjutkan](#lanjutkan-subagent), base putaran `PRE_R`) untuk TC baru ditambah TC lama yang tidak lolos re-run. Verify `final`: verifier tetap menunggu akhir.
6. `FAIL` mengikuti aturan perbaikan di [Verifier](./exec-verifier.md#verifier). Lulus: tandai phase `✔ done` lagi.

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
6. Jalankan dengan output ke `$TMPDIR`, baca `tail`. Exit 0 dan output tidak menunjukkan 0 test jalan (`no tests to run`, `No test files found`, `0 passed`, skip) → `PASS`, SHA = `HEAD`, Bukti tetap, Deviation Log: `re-run koordinator, file test tidak berubah sejak <PRE_R>`. Exit non-0 → `FAIL`, Deviation Log dengan output (maksimal 5 baris), ikut aturan perbaikan di [Verifier](./exec-verifier.md#verifier). Output meragukan → verifier.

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

- subagent melapor `BLOCKED` (atau `PARTIAL` yang ternyata menunggu keputusan: perlakukan sebagai `BLOCKED`, tanpa resume), atau gate / acceptance gagal. Pengecualian: `BLOCKED` pre-flight tanpa perubahan kode ditangani [Pre-flight TC](./exec-builder.md#pre-flight-tc);
- subagent masih `PARTIAL` setelah satu kali resume;
- verifikasi step 3c tidak cocok dengan laporan;
- verifier mengubah kode / commit, ada TC `BLOCKED`, atau TC masih `FAIL` setelah satu putaran perbaikan (lihat [Verifier](./exec-verifier.md#verifier));
- phase butuh keputusan manusia atau aksi di luar izin (push, merge, deploy, ubah data produksi);
- dependency belum selesai.

Jangan `git reset`, `git checkout --`, atau `git stash` untuk membersihkan sisa kerja. Biarkan apa adanya, user yang putuskan.

## Resume

Subagent yang berhenti dengan `PARTIAL` (task tersisa, tanpa error atau keputusan tertunda) boleh dilanjutkan dengan **satu** subagent baru memakai prompt yang sama. Ceklis yang sudah tercentang jadi titik lanjut. Jika masih `PARTIAL`: berhenti, sarankan phase dipecah.

Menjalankan ulang `bubat-r exec <plan-id>` melanjutkan dari phase belum selesai pertama. Phase yang berhenti di tengah [Putaran Temuan](#putaran-temuan) (ada baris `Putaran temuan <X>`, task belum tercentang semua) dilanjutkan dengan prompt putaran temuan, bukan dihitung sebagai putaran baru. Phase `🚧 in progress` yang Tasks + Acceptance-nya sudah tercentang semua dan punya commit kode di branch plan (berhenti karena verifier): jangan spawn builder, langsung ke step 3c lalu [Verifier](./exec-verifier.md#verifier) dengan `PRE` = commit sebelum commit pertama phase itu.

## Rule

```text
koordinator mengatur, builder mengerjakan, verifier membuktikan, file plan dan test plan menyimpan state
```

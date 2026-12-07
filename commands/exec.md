# bubat-r exec

Eksekusi refactor plan phase demi phase. Satu phase = satu **builder** subagent dengan context baru, lalu satu **verifier** subagent dengan context baru yang membuktikan test case phase itu terhadap test plan. Sesi utama hanya koordinator.

## Intent

```text
bubat-r exec <plan-id>          # semua phase yang belum selesai
bubat-r exec <plan-id> A        # satu phase
bubat-r exec <plan-id> A-C      # rentang phase
bubat-r exec STAGES/overlays/plans/PL-ADR-20260718-001.md A-C
```

`<plan-id>` adalah filename tanpa extension, atau path ke plan file.

Phase memakai satu huruf `A`–`Z` (lihat [`plan.md`](./plan.md#phase-size-limit), huruf diurutkan ulang setelah phase dipecah). Rentang `A-C` inklusif, urut alfabet. Huruf yang tidak ada di plan: berhenti, laporkan.

Menjalankan command ini berarti user mengizinkan: spawn subagent (builder dan verifier), ubah kode sesuai plan, dan commit per phase. Push, merge, dan deploy **tidak** termasuk. Build, up, dan down container test lokal milik compose project `integration.project` di `quality-gates.yaml` **boleh** (lihat [`plan-gates.md`](./plan-gates.md#integration)); itu bukan deploy. Izin ini tidak berlaku kalau header plan `**Quality gates:** off`.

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

Koordinator hanya membaca header plan (termasuk `**Test plan:**`), `Quality gates`, tabel `Phase status`, `Branch strategy`, dan `Depends on`. Jangan baca isi phase atau isi TC, dan jangan kerjakan task sendiri — itu tugas subagent.

Pengecualian: cek mekanis atas section Tasks dan Acceptance (hitung item, cari `- [ ]` tersisa) dan atas tabel `## Status TC` test plan, lewat grep / awk, tanpa membaca isinya:

```bash
# jumlah task
awk '/^### Tasks/{f=1;next} /^### /{f=0} f' <phase-file> | grep -c '^- \['
# checkbox tersisa di Tasks + Acceptance
awk '/^### (Tasks|Acceptance)/{f=1;next} /^### /{f=0} f' <phase-file> | grep -c '^- \[ \]'
# TC milik phase <X> (semua status)
awk -F'|' -v p=<X> '/^## Status TC/{f=1;next} /^## /{f=0} f {gsub(/ /,"",$3); if ($3==p) print $2}' <tp-file>
# TC milik phase <X> yang belum PASS / WAIVED (kosong = lulus)
awk -F'|' -v p=<X> '/^## Status TC/{f=1;next} /^## /{f=0} f {gsub(/ /,"",$3); if ($3==p && $7 !~ /PASS|WAIVED/) print $2 $7}' <tp-file>
# seluruh TC yang belum PASS / WAIVED
awk -F'|' '/^## Status TC/{f=1;next} /^## /{f=0} f && $2 ~ /TC-/ && $7 !~ /PASS|WAIVED/ {print $2 $3 $7}' <tp-file>
```

Tanpa phase file, potong dulu section phase dari plan file: `awk '/^## Phase <X>( |$)/{p=1;print;next} /^## /{p=0} p' <plan-file>`, lalu pipe ke awk di atas (ganti `<phase-file>` dengan `-`).

1. Tentukan daftar phase dari argumen. Tanpa argumen: semua phase berstatus `⏳ pending` atau `🚧 in progress`. Phase `✔ done`, `✅ merged`, `⏭ deferred`, `❌ abandoned` dilewati.
2. Pre-flight:
   - `git status` bersih, di luar `${BUBATR_HOME}`. Jika ada perubahan kode yang belum di-commit: berhenti, tanya user. Pengecualian: sisa kerja phase `🚧 in progress` yang sedang dilanjutkan.
   - Setiap dependency phase berstatus `✔ done` atau `✅ merged`, atau ada di daftar eksekusi sebelum phase itu. Jika tidak: berhenti, laporkan.
   - Phase yang diminta lewat argumen tapi sudah `✔ done` / `✅ merged`: jangan dijalankan ulang, laporkan ke user.
   - Ukuran phase: hitung item task di section Tasks (cukup hitung, jangan baca isinya). Lebih dari 10 (lihat [`plan.md`](./plan.md#phase-size-limit)): peringatkan user, sarankan dipecah, tunggu keputusan.
   - Test plan: header `**Test plan:**` berisi path → file harus ada. Tidak ada: berhenti, laporkan. Header `off — <alasan>` → jalan tanpa verifier. Header tidak ada sama sekali (plan lama) dan plan bersumber ADR: tanya user — generate dulu dengan `bubat-r test-plan <plan-id>`, atau jalan tanpa verifier.
3. Untuk setiap phase, urut sesuai dependency:
   a. Siapkan branch (lihat [Branch](#branch)), lalu catat `PRE=$(git rev-parse HEAD)` dan, kalau gates on, `sha256sum ${BUBATR_HOME}/quality-gates.yaml`. Tandai `🚧 in progress` di tabel `Phase status`.
   b. Spawn satu builder subagent dengan [Prompt Subagent](#prompt-subagent). Tunggu sampai selesai. Jika lapor `PARTIAL`: ikuti [Resume](#resume) dulu, baru lanjut ke c.
   c. Verifikasi laporan, jangan percaya begitu saja: branch aktif = branch phase (`git branch --show-current`), commit SHA baru di branch ini (`git log --format=%H $PRE..HEAD` memuatnya), tidak ada commit yang menyentuh `${BUBATR_HOME}` (`git diff --stat $PRE..HEAD -- ${BUBATR_HOME}` kosong), `git status` bersih di luar `${BUBATR_HOME}`, tidak ada `- [ ]` tersisa di section Tasks dan Acceptance phase itu, `git worktree list` tidak bertambah, lalu [Cek Anti-Akal](#cek-anti-akal).
   d. Phase punya TC (awk di atas tidak kosong): jalankan [Verifier](#verifier). Tanpa TC atau test plan off: lewati.
   e. Update status phase ke `✔ done` + SHA + tanggal di tabel `Phase status`, header `**Status:**` / `**Commit SHA:**` phase, dan tabel `Detail Plans` (jika ada). `✅ merged` hanya jika sudah benar-benar merge.
   f. Jangan commit dokumen plan maupun test plan. Lihat [State Plan](#state-plan).
4. Berhenti (lihat [Kondisi Berhenti](#kondisi-berhenti)) atau lanjut ke phase berikutnya.
5. Kalau semua phase plan sudah `✔ done` / `✅ merged`: sapu test plan — awk "seluruh TC yang belum PASS / WAIVED" harus kosong. Kosong: `**Execution status:** ✔ pass`. Tidak kosong: `❌ fail`, laporkan TC-nya. Jangan ubah status TC sendiri.
6. Laporkan ke user: tabel phase / status / SHA, ringkasan TC per phase (PASS / FAIL / BLOCKED), temuan penting, command untuk melanjutkan, dan pengingat bahwa perubahan dokumen plan dan test plan belum di-commit (lihat [State Plan](#state-plan)).

Phase dianggap **selesai** (`✔ done`, memenuhi dependency phase berikutnya) jika semua task dan acceptance tercentang, gate hijau, sudah di-commit, dan semua TC milik phase itu `PASS` (atau `WAIVED` oleh user).

### Cek Anti-Akal

Selalu dijalankan, gates on maupun off. Hasil tidak kosong yang tidak disebut eksplisit di task (lihat pengecualian [`plan-gates.md` › Anti-Akal](./plan-gates.md#anti-akal)) = verifikasi gagal.

```bash
# suppression lint / type / coverage dan test yang di-skip / di-only, di baris yang ditambah
git diff $PRE..HEAD | grep -nE '^\+.*(nolint|eslint-disable|noqa|#\[allow|rubocop:disable|shellcheck disable|@ts-ignore|@ts-expect-error|@ts-nocheck|type: *ignore|pragma: *no cover|istanbul ignore|c8 ignore|v8 ignore|t\.Skip|\.skip\(|\.only\(|\bxit\(|\bxdescribe\(|pytest\.mark\.(skip|xfail)|@Disabled|@Ignore)'
# file protected berubah (daftar dari quality-gates.yaml › protected; gates off: config linter / coverage yang ada di repo)
git diff --name-only $PRE..HEAD -- <protected...>
# gates on: hash quality-gates.yaml sama dengan step a
sha256sum ${BUBATR_HOME}/quality-gates.yaml
```

## Branch

Koordinator yang membuat dan pindah ke branch phase, sebelum spawn subagent. Subagent tidak membuat atau pindah branch.

- Nama dan base mengikuti `Branch strategy` di plan. Pakai `git switch` / `git switch -c` biasa.
- Branch sudah ada (melanjutkan phase `🚧 in progress`): `git switch <branch>`, jangan buat ulang.
- Semua dependency sudah `✅ merged` atau tanpa dependency: buat dari base.
- Tepat satu dependency belum merge: buat dari branch phase tersebut.
- Lebih dari satu dependency belum merge: kalau branch-branch itu satu rantai (yang satu turunan yang lain, cek `git merge-base --is-ancestor`), buat dari ujung rantai. Kalau tidak: berhenti, minta user merge dulu atau tentukan base. Jangan merge sendiri.

## State Plan

Dokumen plan (`${BUBATR_HOME}/STAGES/overlays/plans/`) dan test plan (`${BUBATR_HOME}/STAGES/overlays/test-plans/`) adalah state bersama semua phase; aturan di bawah berlaku untuk keduanya. Kalau di-commit per branch phase, state pecah: branch phase B yang dibuat dari base tidak melihat centang, SHA, dan `Baca dulu` milik phase A.

- Selama `exec`, dokumen plan **tidak di-commit** di branch mana pun, oleh koordinator maupun subagent. Perubahannya tetap di working tree dan ikut terbawa saat `git switch`.
- Commit subagent hanya berisi perubahan kode. Stage file eksplisit; jangan `git add -A` / `git add .`.
- Selesai `exec` (atau berhenti), laporkan bahwa dokumen plan belum di-commit. User yang commit di base branch, biasanya setelah merge, dengan message `docs: update <slug> phase <X> results`.
- Pre-flight `git status` mengabaikan `${BUBATR_HOME}`, jadi sisa perubahan plan dari run sebelumnya tidak memblok run berikutnya.
- Kalau `git switch` menolak karena dokumen plan berbeda antar branch: berhenti, laporkan. Jangan stash atau reset.

## Prompt Subagent

Isi placeholder, kirim apa adanya. `<commit message>` = `refactor(<slug>): phase <X> — <judul phase>`, `<slug>` dari `Branch strategy`.
Commit dokumen plan (oleh user, setelah exec) memakai `docs: update <slug> phase <X> results` — lihat [State Plan](#state-plan).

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
  hapus test. Pengecualian hanya yang tertulis eksplisit di task. Koordinator memeriksa diff.
- Command gate tidak boleh meninggalkan file di working tree (profile coverage, report).
- Integration test (hanya kalau gates on): pakai command `up` / `down` dari `quality-gates.yaml`
  apa adanya (compose project khusus, rebuild dari kode ini, down tanpa -v, down tetap
  dijalankan walau test gagal). Project itu sudah punya container sebelum up, container tidak
  sehat, bentrok port, atau endpoint bukan lokal: BLOCKED. Dilarang mengganti dengan mock.
  0 test jalan atau ada test ter-skip = gagal.
- Test case phase ini adalah spesifikasi perilaku yang akan dibuktikan verifier terpisah
  setelah kamu selesai. Baca section `### TC-xx` yang disebut di atas, hanya itu. Test yang
  kamu tulis untuk task `bukti TC-xx` harus meng-assert Expected TC tersebut, termasuk kasus
  negatifnya. Kalau nama / lokasi test beda dari `Bukti (rencana)`, sebut di Executed changes.
  Jangan ubah isi test plan (status, Pass criteria, Deviation Log) — itu tugas verifier.
  TC yang menurutmu salah atau tidak mungkin dipenuhi: jangan diakali, tulis di Findings, laporkan.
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
  (dokumen plan dibiarkan ter-ubah di working tree). Jangan push, merge, atau deploy.
- Message commit: `<commit message>`. Kalau repo punya konvensi commit sendiri, ikuti itu
  dengan isi yang sama. Boleh lebih dari satu commit; laporkan SHA terakhir.
- Kalau mentok, butuh keputusan, atau butuh aksi manusia: berhenti, tulis di Findings, laporkan.

Jawaban akhir, maksimal 15 baris:
status (DONE / BLOCKED / PARTIAL), commit SHA, task tersisa, gate gagal (error dikutip),
keputusan yang dibutuhkan, phase mana yang diberi baris `Baca dulu` (atau -).
```

## Verifier

Builder tidak membuktikan pekerjaannya sendiri. Setelah step 3c lulus, koordinator spawn **satu verifier subagent** dengan context baru (tanpa worktree, berurutan). Verifier tidak mengubah kode dan tidak commit; tugasnya membuktikan setiap TC phase terhadap kode di `HEAD`.

1. Catat `POST=$(git rev-parse HEAD)`. Spawn verifier dengan [Prompt Verifier](#prompt-verifier).
2. Setelah selesai, cek: `git rev-parse HEAD` == `POST`, `git status` bersih di luar `${BUBATR_HOME}`, `git worktree list` tidak bertambah, dan awk "TC milik phase <X> yang belum PASS / WAIVED" kosong. Kalau verifier mengubah kode atau commit: verifikasi gagal, berhenti.
3. Ada TC `FAIL` dan verifier tidak meminta keputusan: **satu** putaran perbaikan.
   - Spawn builder baru dengan prompt yang sama, ditambah: `Putaran perbaikan. TC gagal: <TC-ID>. Baca Deviation Log test plan untuk baris TC itu, perbaiki kode / test, commit.`
   - Ulangi step 3c (dengan `PRE` yang sama), lalu verifier lagi untuk semua TC phase.
   - Masih `FAIL`: berhenti, phase tetap `🚧 in progress`.
4. TC `BLOCKED` (butuh keputusan, deployment tidak bisa up, TC tidak bisa dibuktikan secara jujur): berhenti, laporkan. User yang memutuskan: perbaiki TC, perbaiki kode, atau `WAIVED` dengan alasan di Deviation Log.
5. Semua `PASS` / `WAIVED`: lanjut ke step 3e. Set `**Execution status:**` test plan ke `🚧 in progress` kalau masih `⏳ pending`.

### Prompt Verifier

```text
Verifikasi test case Phase <X> dari test plan <path TP>. Plan: <path plan>, phase: <path phase
file atau section>. Branch: <nama branch> (sudah aktif). Base phase: <PRE>. HEAD: <POST>.
TC yang diverifikasi: <TC-ID, ...>.

Kamu verifier, bukan builder. Tujuanmu menemukan alasan TC TIDAK terpenuhi.

Aturan:
- DILARANG memakai git worktree. Jangan spawn subagent lain. Jangan pindah branch.
- DILARANG mengubah kode, test, config, atau dokumen plan. Dilarang commit. Satu-satunya file
  yang boleh kamu ubah: test plan <path TP>, hanya bagian yang disebut di bawah.
- Command tidak boleh meninggalkan file di working tree.
- Baca: section `### TC-xx` yang disebut, `### Executed changes` phase ini, dan
  `git diff <PRE>..<POST>`. Kode lain boleh dibaca seperlunya untuk memahami test.
- Untuk tiap TC:
  1. Temukan bukti: test di `Bukti (rencana)` atau nama pengganti di Executed changes.
     Tipe `cek`: command di Pass criteria.
  2. Baca test-nya. Assertion harus memeriksa Expected TC (nilai, error, side effect),
     termasuk kasus negatif. Test yang hanya cek "tidak error" / "tidak nil", assertion
     yang selalu benar, atau Expected yang diganti diam-diam = FAIL.
  3. Jalankan test / command tersebut sendiri. Jangan percaya Results builder.
     Tipe integration: ikuti aturan Integration di commands/plan-gates.md (compose project
     khusus, up --build, down tanpa -v, down tetap jalan walau gagal, dilarang mock).
     0 test jalan atau ter-skip = FAIL.
  4. Isi test plan: centang Pass criteria yang terpenuhi; di `## Status TC` isi Bukti
     (nama aktual), Status (PASS / FAIL / BLOCKED), SHA = <POST>.
  5. Status selain PASS, atau bukti beda dari rencana: tambah baris Deviation Log
     (TC, Phase, Status, Deviasi, Catatan). Untuk FAIL kutip output / alasan konkret.
- Jangan pernah menandai WAIVED. Jangan ubah Given / When / Expected TC.
- TC yang menurutmu salah spesifikasi: BLOCKED, jelaskan di Deviation Log.

Jawaban akhir, maksimal 10 baris: satu baris per TC (ID, status, alasan singkat),
lalu keputusan yang dibutuhkan (atau -).
```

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

- subagent melapor `BLOCKED`, atau gate / acceptance gagal;
- subagent masih `PARTIAL` setelah satu kali resume;
- verifikasi step 3c tidak cocok dengan laporan;
- verifier mengubah kode / commit, ada TC `BLOCKED`, atau TC masih `FAIL` setelah satu putaran perbaikan (lihat [Verifier](#verifier));
- phase butuh keputusan manusia atau aksi di luar izin (push, merge, deploy, ubah data produksi);
- dependency belum selesai.

Jangan `git reset`, `git checkout --`, atau `git stash` untuk membersihkan sisa kerja. Biarkan apa adanya, user yang putuskan.

## Resume

Subagent yang berhenti dengan `PARTIAL` (task tersisa, tanpa error atau keputusan tertunda) boleh dilanjutkan dengan **satu** subagent baru memakai prompt yang sama. Ceklis yang sudah tercentang jadi titik lanjut. Jika masih `PARTIAL`: berhenti, sarankan phase dipecah.

Menjalankan ulang `bubat-r exec <plan-id>` melanjutkan dari phase belum selesai pertama. Phase `🚧 in progress` yang Tasks + Acceptance-nya sudah tercentang semua dan punya commit di branch phase (berhenti karena verifier): jangan spawn builder, langsung ke step 3c lalu [Verifier](#verifier) dengan `PRE` = commit sebelum commit pertama phase itu.

## Rule

```text
koordinator mengatur, builder mengerjakan, verifier membuktikan, file plan dan test plan menyimpan state
```

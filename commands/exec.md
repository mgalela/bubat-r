# bubat-r exec

Eksekusi refactor plan phase demi phase. Koordinator (sesi utama) hanya mengatur; satu **builder** subagent per phase ([`exec-builder.md`](./exec-builder.md)); TC dibuktikan **verifier** terpisah per phase ([`exec-verifier.md`](./exec-verifier.md)). Mekanika koordinator (script, anti-akal, TC cek, temuan, putaran, pemakaian): [`exec-ops.md`](./exec-ops.md).

## Intent

`bubat-r exec <plan-id> [A | A-C]` — `<plan-id>` = filename tanpa extension atau path plan; tanpa phase = semua yang belum selesai (maks 3 per sesi, [Batas Sesi](#batas-sesi)). Phase = satu huruf `A`–`Z` ([`plan.md`](./plan.md#phase-size-limit)), rentang inklusif urut alfabet; huruf tidak ada di plan: berhenti. Izin dari command ini: spawn builder / verifier, ubah kode sesuai plan, commit per phase (kode + dokumen, di branch plan), build / up / down deployment test lokal `integration` di `quality-gates.yaml` (bukan deploy). **Tidak** termasuk: push, merge, deploy, dan `environment.external_writes` (izin user tiap run, [Tulisan Permanen](./exec-ops.md#run-dengan-tulisan-permanen)). Header `**Quality gates:** off`: izin ini tidak berlaku.

Path: plan `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>.md`; phase file `…/plans/<plan-id>/phase-<X>.md` (tidak ada: section `## Phase <X>` di plan); test plan dari header `**Test plan:**` (`…/test-plans/TP-<plan-id>.md`). TC milik phase = baris `## Status TC` dengan `Phase` = huruf itu.

## Aturan Keras

- **Dilarang git worktree**: tanpa `isolation: "worktree"`, tanpa `git worktree`; tulis di setiap prompt subagent. **Berurutan**: satu subagent selesai dulu, baru spawn berikutnya.
- **Gate tidak dilonggarkan** (termasuk [Anti-Akal](./plan-gates.md#anti-akal)). Tidak pernah `--no-verify` / `--no-gpg-sign`, dan jangan `git reset`, `git checkout --`, atau `git stash` untuk membersihkan sisa kerja; user yang putuskan.

## Protocol Koordinator

Koordinator hanya membaca header plan (`**Test plan:**`, `**Profil:**`, `**Verify:**`, `**Model:**`, `**Effort:**`), `Quality gates`, `quality-gates.yaml`, `Phase status`, `Branch strategy`, `Depends on`. Isi phase / TC hanya lewat [`exec.sh`](./exec-ops.md#script); task tidak dikerjakan sendiri. `**Verify:**` = `phase` / `off` (tidak ada: `phase` kalau test plan ada, selain itu `off`; plan lama `final` = `phase`). `**Model:**` / `**Effort:**` = parameter spawn per peran; tidak ada: jangan kirim. Koordinator tidak pernah memilih sendiri.

Cek mekanis, stempel status, dan commit dokumen dilakukan [`exec.sh`](./exec-ops.md#script), jangan ditulis ulang manual. Langkah yang tidak butuh keputusan digabung dalam satu Bash call (mis. `verified … && done … && start <phase berikut>`).

1. Daftar phase dari argumen (tanpa argumen: `⏳ pending` / `🚧 in progress`).
2. Pre-flight (gagal: berhenti, laporkan):
   - Dependency `✔ done` / `✅ merged` atau lebih dulu di daftar. Phase diminta yang sudah selesai: jangan ulang, laporkan. (`git status`, Tasks > 10, dan item `Issue ke phase` dicek `exec.sh start`.)
   - Test plan: path di header harus ada. Header `## Status TC` harus `| TC | Phase | Status | Tipe | Sumber | Bukti | SHA |` (lain: berhenti, tawarkan pindah `Status` ke kolom 3). `off — <alasan>` → tanpa verifier. Header tidak ada dan plan dari ADR: tanya — `bubat-r test-plan <plan-id>` dulu, atau tanpa verifier.
   - `quality-gates.yaml` tanpa `environment`: susun `constraints` / `external_writes` dari komentar config dan `Risk callouts`, sebut di laporan. Gate yang dijanjikan `## Quality gates` tanpa phase yang menjalankannya: sebut di laporan, jangan dijalankan sendiri.
   - Gates on: jalankan `environment.requires` (`for: test` selalu, `for: integration` kalau ada phase `Gate: integration`). Gagal: berhenti sebelum spawn; jangan matikan proses / container. Ada phase `Gate: integration`: [Tulisan Permanen](./exec-ops.md#run-dengan-tulisan-permanen) dulu, juga kalau `external_writes` kosong / tidak ada.
3. Per phase, urut dependency:
   a. [Branch](#branch), lalu `exec.sh start <plan> <X>` (tandai `🚧`, commit dokumen, catat `PRE`). Exit 3 (belum ada yang diubah): tanya user. Item `**Issue ke phase <X>.**`: tampilkan semua sekaligus, per item — jadikan task + TC ([Sisip Pekerjaan](./exec-ops.md#sisip-pekerjaan)), tetap issue, atau pindah phase; tanpa "jadikan task" item hanya sampai lewat `Baca dulu` dan tidak dikerjakan (katakan). Tasks > 10 ([batas](./plan.md#phase-size-limit)): sarankan pecah. Sesudah keputusan: ulangi dengan `--lanjut`.
   b. `exec.sh prompt <plan> <X> builder`, spawn builder dengan path itu ([Prompt Subagent](./exec-ops.md#prompt-subagent)), tunggu. `BLOCKED` + baris `TC-xx:` tanpa commit kode: [Pre-flight TC](./exec-builder.md#pre-flight-tc). `PARTIAL`: [Resume](#resume) dulu.
   c. `exec.sh check <plan> <X>`. SHA di laporan builder harus ada di daftar commit. `CHECK FAIL`: verifikasi gagal, kecuali hit anti-akal / protected yang disebut eksplisit di task ([Cek Anti-Akal](./exec-ops.md#cek-anti-akal)).
   d. Test plan on: [TC cek](./exec-ops.md#tc-cek) dari output `check`. Verify `phase` + `TC verifier` tidak kosong: [Verifier](./exec-verifier.md#verifier).
   e. Phase selesai (`✔ done`, memenuhi dependency) = task + acceptance tercentang, gate hijau, ter-commit, TC phase `PASS` / `WAIVED` oleh user. Perbarui rentang `✔` / sisa `⏳` di baris plan `STAGES/A/00-workflow-status.md`, lalu `exec.sh done <plan> <X> --token <n> --durasi <n>` (stempel `✔ done` + SHA + tanggal di `Phase status`, header phase, `Detail Plans`; commit dokumen). `✅ merged` hanya kalau benar sudah merge.
4. [Temuan di luar TC](./exec-ops.md#temuan-di-luar-tc): hanya "perbaiki sekarang" ditanyakan; sisanya dicatat otomatis, lanjut.
5. Semua phase selesai (ada yang `⏭`: [Tunda Phase](#tunda-phase); sapu hanya TC phase lain, jangan tulis `❌ fail` karena TC phase `⏭`): Sapu test plan: daftar TC `exec.sh sisa <plan>` kosong → `**Execution status:** ✔ pass` dan header plan `**Status:** ✔ done` (bukan `✅ merged` selama ada phase belum merge); tidak kosong → `❌ fail`, laporkan TC-nya. Jangan ubah status TC sendiri.
6. Lapor: **paling atas** temuan `keamanan` (termasuk dari sesi sebelumnya, `exec.sh sisa`); tabel phase / status / SHA / token vs estimasi / durasi; TC per phase (PASS / FAIL / BLOCKED / pending); temuan otomatis (temuan, label, rekomendasi, tujuan; user boleh ubah); command lanjut; branch plan + SHA commit dokumen terakhir tiap phase (titik merge); perubahan belum di-commit.

## Branch

Satu branch per plan; semua commit phase berurutan di sana. Koordinator yang buat / pindah, sebelum spawn. Nama + base dari `Branch strategy`: belum ada `git switch -c <branch> <base>`, sudah ada `git switch <branch>`. Merge ke base oleh user (sebagian = sampai commit dokumen phase terakhir yang diambil; rollback phase = `git revert` commit kodenya). Plan lama dengan `Sub-branches`: berhenti, usulkan ujung rantai jadi branch plan (bawa commit dokumen yang hanya ada di base); jangan merge / cherry-pick tanpa izin.

## Batas Sesi

Context koordinator menumpuk tiap phase. **Maks 3 phase per sesi** (resume dan putaran tidak dihitung). Phase ketiga selesai dan masih ada sisa: jangan `start` berikutnya. Pastikan keputusan user yang baru ada di chat sudah tercatat di plan (`## Keputusan lanjutan`) atau Deviation Log, `exec.sh doc` kalau ada perubahan, lapor (step 6, tanpa sapu test plan), lalu minta user membuka sesi baru (`/clear`) dan menjalankan `bubat-r exec <plan-id> [sisa phase]`. Lanjut di sesi yang sama hanya kalau user memintanya.

## State Plan

State = plan, test plan, `quality-gates.yaml`, baris plan di `STAGES/A/00-workflow-status.md`; di-commit di branch plan **hanya oleh koordinator**, terpisah dari commit kode (supaya `git revert` kode tidak membatalkan catatan). Stage eksplisit file milik plan ini (termasuk dokumen `${BUBATR_HOME}` yang diubah task phase), jangan `git add -A` / `.`. Kapan: `exec.sh start` (termasuk dokumen `plan` yang belum di-commit), `exec.sh done`, tiap berhenti (`exec.sh doc <plan> "<message>" [file...]`). Verifier mengubah test plan tanpa commit. Message: `docs(<slug>): phase <X> — <mulai | selesai | berhenti: alasan>` (konvensi repo lain: `--msg`; trailer: env `BUBATR_TRAILER`). `${BUBATR_HOME}` di luar repo / di-ignore: script melewati commit, sebut di laporan. Perubahan lain di `${BUBATR_HOME}` dibiarkan. `git switch` ditolak karena perubahan lokal: berhenti, jangan stash / reset.

## Kondisi Berhenti

Berhenti dan lapor kalau: subagent `BLOCKED` (atau `PARTIAL` menunggu keputusan, tanpa resume; kecuali [Pre-flight TC](./exec-builder.md#pre-flight-tc) tanpa perubahan kode) atau gate / acceptance gagal; masih `PARTIAL` setelah satu resume; step 3c tidak cocok dengan laporan; verifier ubah kode / commit, ada TC `BLOCKED`, atau `FAIL` setelah satu putaran perbaikan; butuh keputusan atau aksi di luar izin (push, merge, deploy, data produksi); dependency belum selesai.

## Tunda Phase

Phase yang berhenti boleh ditunda **hanya atas keputusan user**: status `⏭ deferred` (tabel + header phase), alasan di plan `## Keputusan lanjutan`. TC-nya tetap `⏳ pending` + baris Deviation Log; tidak ditandai `WAIVED`. Phase lain yang `Depends on` phase itu: tanya apakah jalan tanpanya; ya → ubah `Depends on` (`… (<X> ⏭, Keputusan #n)`). Selama ada phase `⏭`: `**Execution status:**` tetap `🚧 in progress`, header plan bukan `✔ done`, laporan menyebut TC yang tertinggal dan mengingatkan soal merge.

## Resume

`PARTIAL` (task tersisa, tanpa error / keputusan): **satu** subagent baru, prompt sama, ceklis tercentang jadi titik lanjut; masih `PARTIAL`: berhenti, sarankan pecah phase. Exec ulang mulai dari phase belum selesai pertama. Phase di tengah [Putaran Temuan](./exec-ops.md#putaran-temuan) (ada `Putaran temuan <X>`, task belum tercentang) lanjut dengan prompt putaran temuan, bukan putaran baru. Phase `🚧` dengan Tasks + Acceptance tercentang dan commit kode ada (berhenti di verifier): tanpa builder, langsung step 3c lalu [Verifier](./exec-verifier.md#verifier). `PRE` tersimpan di `.git/bubat-r-exec/`; tidak ada: `check --pre <commit sebelum commit pertama phase itu>`.

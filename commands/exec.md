# bubat-r exec

Eksekusi refactor plan phase demi phase. Koordinator (sesi utama) hanya mengatur; satu **builder** subagent per phase ([`exec-builder.md`](./exec-builder.md)); TC dibuktikan **verifier** terpisah, per phase atau sekali di akhir sesuai profil ([`exec-verifier.md`](./exec-verifier.md), [`plan-profile.md`](./plan-profile.md)). Mekanika koordinator (cek mekanis, anti-akal, TC cek, temuan, putaran, pemakaian): [`exec-ops.md`](./exec-ops.md).

## Intent

`bubat-r exec <plan-id> [A | A-C]` — `<plan-id>` = filename tanpa extension atau path plan; tanpa phase = semua yang belum selesai. Phase = satu huruf `A`–`Z` ([`plan.md`](./plan.md#phase-size-limit)), rentang inklusif urut alfabet; huruf tidak ada di plan: berhenti. Izin dari command ini: spawn builder / verifier, ubah kode sesuai plan, commit per phase (kode + dokumen, di branch plan), build / up / down deployment test lokal `integration` di `quality-gates.yaml` (bukan deploy). **Tidak** termasuk: push, merge, deploy, dan `environment.external_writes` (izin user tiap run, [Tulisan Permanen](./exec-ops.md#run-dengan-tulisan-permanen)). Header `**Quality gates:** off`: izin ini tidak berlaku.

Path: plan `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>.md`; phase file `…/plans/<plan-id>/phase-<X>.md` (tidak ada: section `## Phase <X>` di plan); test plan dari header `**Test plan:**` (`…/test-plans/TP-<plan-id>.md`). TC milik phase = baris `## Status TC` dengan `Phase` = huruf itu.

## Aturan Keras

- **Dilarang git worktree**: tanpa `isolation: "worktree"`, tanpa `git worktree`; tulis di setiap prompt subagent. **Berurutan**: satu subagent selesai dulu, baru spawn berikutnya.
- **Gate tidak dilonggarkan** (termasuk [Anti-Akal](./plan-gates.md#anti-akal)). Tidak pernah `--no-verify` / `--no-gpg-sign`, dan jangan `git reset`, `git checkout --`, atau `git stash` untuk membersihkan sisa kerja; user yang putuskan.

## Protocol Koordinator

Koordinator hanya membaca header plan (`**Test plan:**`, `**Profil:**`, `**Verify:**`, `**Model:**`, `**Effort:**`), `Quality gates`, `quality-gates.yaml`, `Phase status`, `Branch strategy`, `Depends on`. Isi phase / TC hanya lewat [cek mekanis](./exec-ops.md#cek-mekanis); task tidak dikerjakan sendiri. `**Verify:**` = `phase` / `final` / `off` (tidak ada: `phase` kalau test plan ada, selain itu `off`). `**Model:**` / `**Effort:**` = parameter spawn per peran; tidak ada: jangan kirim. Koordinator tidak pernah memilih sendiri.

1. Daftar phase dari argumen (tanpa argumen: `⏳ pending` / `🚧 in progress`).
2. Pre-flight (gagal: berhenti, laporkan):
   - `git status` bersih di luar `${BUBATR_HOME}` (kecuali sisa phase `🚧` yang dilanjutkan). Dependency `✔ done` / `✅ merged` atau lebih dulu di daftar. Phase diminta yang sudah selesai: jangan ulang, laporkan. Tasks > 10 ([batas](./plan.md#phase-size-limit), hitung saja): peringatkan, sarankan pecah, tunggu keputusan.
   - Test plan: path di header harus ada. Header `## Status TC` harus `| TC | Phase | Status | Tipe | Sumber | Bukti | SHA |` (lain: berhenti, tawarkan pindah `Status` ke kolom 3). `off — <alasan>` → tanpa verifier. Header tidak ada dan plan dari ADR: tanya — `bubat-r test-plan <plan-id>` dulu, atau tanpa verifier.
   - `quality-gates.yaml` tanpa `environment`: susun `constraints` / `external_writes` dari komentar config dan `Risk callouts`, sebut di laporan. Gate yang dijanjikan `## Quality gates` tanpa phase yang menjalankannya: sebut di laporan, jangan dijalankan sendiri.
   - Gates on: jalankan `environment.requires` (`for: test` selalu, `for: integration` kalau ada phase `Gate: integration`). Gagal: berhenti sebelum spawn; jangan matikan proses / container. Ada phase `Gate: integration`: [Tulisan Permanen](./exec-ops.md#run-dengan-tulisan-permanen) dulu, juga kalau `external_writes` kosong / tidak ada. Verify `final`, ada phase `✅ merged`, test plan belum `✔ pass`: peringatkan, lanjut.
3. Per phase, urut dependency:
   a. [Branch](#branch). Item `**Issue ke phase <X>.**` di `## Di luar cakupan` test plan: tampilkan semua sekaligus, tanya per item — jadikan task + TC ([Sisip Pekerjaan](./exec-ops.md#sisip-pekerjaan)), tetap issue, atau pindah phase; tanpa "jadikan task" item hanya sampai lewat `Baca dulu` dan tidak dikerjakan (katakan). Tandai `🚧 in progress`, [commit dokumen](#state-plan), catat `PRE=$(git rev-parse HEAD)` dan (gates on) `sha256sum ${BUBATR_HOME}/quality-gates.yaml`.
   b. Spawn builder ([Prompt Builder](./exec-builder.md#prompt-builder)), tunggu. `BLOCKED` + baris `TC-xx:` tanpa commit kode: [Pre-flight TC](./exec-builder.md#pre-flight-tc). `PARTIAL`: [Resume](#resume) dulu.
   c. Verifikasi laporan: branch aktif = branch plan; SHA baru ada di `git log --format=%H $PRE..HEAD`; tidak ada commit campur kode + `${BUBATR_HOME}` (`git log --name-only --format=%h $PRE..HEAD`; commit dokumen koordinator saat Resume boleh); `git status` bersih di luar `${BUBATR_HOME}`; tidak ada `- [ ]` di Tasks / Acceptance; `git worktree list` tidak bertambah; [Cek Anti-Akal](./exec-ops.md#cek-anti-akal).
   d. Test plan on: [TC cek](./exec-ops.md#tc-cek) phase ini. Verify `phase` + ada TC `unit` / `integration` / `statis`: [Verifier](./exec-verifier.md#verifier). Verify `final`: TC itu tetap `⏳ pending` sampai step 5.
   e. Phase selesai (`✔ done`, memenuhi dependency) = task + acceptance tercentang, gate hijau, ter-commit, TC phase `PASS` / `WAIVED` oleh user (Verify `final`: hanya TC `cek`). Tulis `✔ done` + SHA + tanggal di `Phase status`, header `**Status:**` / `**Commit SHA:**` phase, `Detail Plans` (jika ada), baris plan di `STAGES/A/00-workflow-status.md` (rentang `✔`, sisa `⏳`). `✅ merged` hanya kalau benar sudah merge. [Commit dokumen](#state-plan).
4. [Temuan di luar TC](./exec-ops.md#temuan-di-luar-tc): hanya "perbaiki sekarang" ditanyakan; sisanya dicatat otomatis, lanjut.
5. Semua phase selesai (ada yang `⏭`: [Tunda Phase](#tunda-phase); sapu hanya TC phase lain, jangan tulis `❌ fail` karena TC phase `⏭`): Verify `final` → [Verifier Final](./exec-verifier.md#verifier-final). Sapu test plan: awk "seluruh TC belum PASS / WAIVED" kosong → `**Execution status:** ✔ pass` dan header plan `**Status:** ✔ done` (bukan `✅ merged` selama ada phase belum merge); tidak kosong → `❌ fail`, laporkan TC-nya. Jangan ubah status TC sendiri.
6. Lapor: **paling atas** temuan `keamanan`; tabel phase / status / SHA / token vs estimasi / durasi; TC per phase (PASS / FAIL / BLOCKED / pending); temuan otomatis (temuan, label, rekomendasi, tujuan; user boleh ubah); command lanjut; branch plan + SHA commit dokumen terakhir tiap phase (titik merge); perubahan belum di-commit. Verify `final` dan test plan belum `✔ pass`: ingatkan jangan merge.

## Branch

Satu branch per plan; semua commit phase berurutan di sana. Koordinator yang buat / pindah, sebelum spawn. Nama + base dari `Branch strategy`: belum ada `git switch -c <branch> <base>`, sudah ada `git switch <branch>`. Merge ke base oleh user (sebagian = sampai commit dokumen phase terakhir yang diambil; rollback phase = `git revert` commit kodenya). Plan lama dengan `Sub-branches`: berhenti, usulkan ujung rantai jadi branch plan (bawa commit dokumen yang hanya ada di base); jangan merge / cherry-pick tanpa izin.

## State Plan

State = plan, test plan, `quality-gates.yaml`, baris plan di `STAGES/A/00-workflow-status.md`; di-commit di branch plan **hanya oleh koordinator**, terpisah dari commit kode (supaya `git revert` kode tidak membatalkan catatan). Stage eksplisit file milik plan ini (termasuk dokumen `${BUBATR_HOME}` yang diubah task phase), jangan `git add -A` / `.`. Kapan: saat `🚧 in progress` (termasuk dokumen `plan` yang belum di-commit), setelah `✔ done`, tiap berhenti; tanpa perubahan: tanpa commit. Verifier mengubah test plan tanpa commit. Message: `docs(<slug>): phase <X> — <mulai | selesai | berhenti: alasan>` (ikuti konvensi repo). `${BUBATR_HOME}` di luar repo / di-ignore: lewati, sebut di laporan. Perubahan lain di `${BUBATR_HOME}` dibiarkan. `git switch` ditolak karena perubahan lokal: berhenti, jangan stash / reset.

## Kondisi Berhenti

Berhenti dan lapor kalau: subagent `BLOCKED` (atau `PARTIAL` menunggu keputusan, tanpa resume; kecuali [Pre-flight TC](./exec-builder.md#pre-flight-tc) tanpa perubahan kode) atau gate / acceptance gagal; masih `PARTIAL` setelah satu resume; step 3c tidak cocok dengan laporan; verifier ubah kode / commit, ada TC `BLOCKED`, atau `FAIL` setelah satu putaran perbaikan; butuh keputusan atau aksi di luar izin (push, merge, deploy, data produksi); dependency belum selesai.

## Tunda Phase

Phase yang berhenti boleh ditunda **hanya atas keputusan user**: status `⏭ deferred` (tabel + header phase), alasan di plan `## Keputusan lanjutan`. TC-nya tetap `⏳ pending` + baris Deviation Log; tidak ditandai `WAIVED`. Phase lain yang `Depends on` phase itu: tanya apakah jalan tanpanya; ya → ubah `Depends on` (`… (<X> ⏭, Keputusan #n)`). Selama ada phase `⏭`: `**Execution status:**` tetap `🚧 in progress`, header plan bukan `✔ done`, laporan menyebut TC yang tertinggal dan mengingatkan soal merge.

## Resume

`PARTIAL` (task tersisa, tanpa error / keputusan): **satu** subagent baru, prompt sama, ceklis tercentang jadi titik lanjut; masih `PARTIAL`: berhenti, sarankan pecah phase. Exec ulang mulai dari phase belum selesai pertama. Phase di tengah [Putaran Temuan](./exec-ops.md#putaran-temuan) (ada `Putaran temuan <X>`, task belum tercentang) lanjut dengan prompt putaran temuan, bukan putaran baru. Phase `🚧` dengan Tasks + Acceptance tercentang dan commit kode ada (berhenti di verifier): tanpa builder, langsung step 3c lalu [Verifier](./exec-verifier.md#verifier), `PRE` = commit sebelum commit pertama phase itu.

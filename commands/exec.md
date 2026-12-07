# bubat-r exec

Eksekusi refactor plan phase demi phase. Satu phase = satu subagent dengan context baru. Sesi utama hanya koordinator.

## Intent

```text
bubat-r exec <plan-id>          # semua phase yang belum selesai
bubat-r exec <plan-id> A        # satu phase
bubat-r exec <plan-id> A-C      # rentang phase
bubat-r exec STAGES/overlays/plans/PL-ADR-20260718-001.md A-C
```

`<plan-id>` adalah filename tanpa extension, atau path ke plan file.

Menjalankan command ini berarti user mengizinkan: spawn subagent, ubah kode sesuai plan, dan commit per phase. Push, merge, dan deploy **tidak** termasuk.

## Aturan Keras

- **Dilarang memakai git worktree.** Jangan spawn subagent dengan `isolation: "worktree"`, jangan jalankan `git worktree`. Semua kerja di working tree utama. Aturan ini wajib ditulis di setiap prompt subagent.
- **Berurutan, tidak paralel.** Working tree dipakai bersama: satu subagent selesai dulu, baru spawn berikutnya.
- **Gate tidak boleh dilonggarkan.** Jangan hapus, skip, atau ubah test / acceptance criteria supaya hijau.
- **Tidak pernah** `--no-verify` atau `--no-gpg-sign`.

## Path Resolution

Tentukan `${BUBATR_HOME}`.

- Plan file: `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>.md`
- Phase file (bentuk detail): `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>/phase-<X>.md`
- Test plan (opsional): `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>/test-plan-phase-<X>.md` — jika ada, ikut dibaca subagent

Kalau tidak ada phase file, sumber phase adalah section `## Phase <X>` di plan file.

## Protocol Koordinator

Koordinator hanya membaca header plan, tabel `Phase status`, `Branch strategy`, dan `Depends on`. Jangan baca isi phase dan jangan kerjakan task sendiri — itu tugas subagent.

1. Tentukan daftar phase dari argumen. Tanpa argumen: semua phase yang belum `✅ merged`, `⏭ deferred`, atau `❌ abandoned`.
2. Pre-flight:
   - `git status` bersih, di luar `${BUBATR_HOME}`. Jika ada perubahan kode yang belum di-commit: berhenti, tanya user. Pengecualian: sisa kerja phase `🚧 in progress` yang sedang dilanjutkan.
   - Setiap dependency phase sudah selesai, atau ada di daftar eksekusi sebelum phase itu. Jika tidak: berhenti, laporkan.
   - Ukuran phase: hitung item task di section Tasks (cukup hitung, jangan baca isinya). Lebih dari 10 (lihat [`plan.md`](./plan.md#phase-size-limit)): peringatkan user, sarankan dipecah, tunggu keputusan.
3. Untuk setiap phase, urut sesuai dependency:
   a. Tandai `🚧 in progress` di tabel `Phase status`.
   b. Spawn satu subagent dengan [Prompt Subagent](#prompt-subagent). Tunggu sampai selesai.
   c. Verifikasi laporan, jangan percaya begitu saja: commit SHA ada (`git log`), `git status` bersih di luar `${BUBATR_HOME}`, tidak ada `- [ ]` tersisa di section Tasks dan Acceptance phase itu, `git worktree list` tidak bertambah.
   d. Update tabel `Phase status`: SHA + tanggal. `✅ merged` hanya jika sudah benar-benar merge; selain itu tetap `🚧 in progress` dengan catatan `selesai, menunggu merge`.
   e. Commit update dokumen plan jika plan ada di dalam repo.
4. Berhenti (lihat [Kondisi Berhenti](#kondisi-berhenti)) atau lanjut ke phase berikutnya.
5. Laporkan ke user: tabel phase / status / SHA, temuan penting, dan command untuk melanjutkan.

Phase dianggap **selesai** (memenuhi dependency phase berikutnya) jika semua task dan acceptance tercentang, gate hijau, dan sudah di-commit.

Branch mengikuti `Branch strategy` di plan, dibuat dengan `git switch` biasa. Jika phase bergantung pada phase yang belum merge, buat branch-nya dari branch phase tersebut.

## Prompt Subagent

Isi placeholder, kirim apa adanya:

```text
Kerjakan Phase <X> dari plan <path plan>. File phase: <path phase file atau section>.
Test plan: <path atau ->.
Branch: <nama branch>.

Aturan:
- Kerja langsung di working tree ini. DILARANG memakai git worktree.
- Jangan spawn subagent lain.
- Baca dulu: file phase, Goal, non-goals, dan Risk callouts di plan.
- Kalau phase ini punya baris `**Baca dulu:**`, baca bagian yang ditunjuk, hanya itu.
  Selain itu jangan baca phase lain.
- Ikuti prosedur di plan. Penuhi semua ceklis.
- Centang `- [x]` tiap task segera setelah gate-nya lulus, jangan ditumpuk di akhir.
  Task yang sudah tercentang tidak diulang.
- Jangan longgarkan, skip, atau hapus test / acceptance criteria.
- Jangan kerjakan di luar scope phase. Temuan lain tulis di Findings.
- Isi Executed changes, Results, Findings, Notes.
- Kalau ada isi Findings / Notes yang memengaruhi phase berikutnya, tambahkan petunjuk ke
  phase yang terdampak (lihat format di bawah). Hanya tambah baris itu, jangan ubah yang lain.
  Format, satu kalimat, di header phase tujuan setelah `**Depends on:**`:
  `**Baca dulu:** Phase <X> › <Findings|Notes> — <inti temuan dan dampaknya ke phase ini>.`
- Commit hasil phase. Jangan push, merge, atau deploy.
- Kalau mentok, butuh keputusan, atau butuh aksi manusia: berhenti, tulis di Findings, laporkan.

Jawaban akhir, maksimal 15 baris:
status (DONE / BLOCKED / PARTIAL), commit SHA, task tersisa, gate gagal (error dikutip),
keputusan yang dibutuhkan, phase mana yang diberi baris `Baca dulu` (atau -).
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
- verifikasi step 3c tidak cocok dengan laporan;
- phase butuh keputusan manusia atau aksi di luar izin (push, merge, deploy, ubah data produksi);
- dependency belum selesai.

Jangan `git reset`, `git checkout --`, atau `git stash` untuk membersihkan sisa kerja. Biarkan apa adanya, user yang putuskan.

## Resume

Subagent yang berhenti dengan `PARTIAL` (task tersisa, tanpa error atau keputusan tertunda) boleh dilanjutkan dengan **satu** subagent baru memakai prompt yang sama. Ceklis yang sudah tercentang jadi titik lanjut. Jika masih `PARTIAL`: berhenti, sarankan phase dipecah.

Menjalankan ulang `bubat-r exec <plan-id>` melanjutkan dari phase belum selesai pertama.

## Rule

```text
koordinator mengatur, subagent mengerjakan, file plan menyimpan state
```

# bubat-r exec — verifier

Companion [`exec.md`](./exec.md).

## Verifier

Subagent context baru yang membuktikan TC `unit` / `integration` / `statis` terhadap `HEAD`, setelah [step 3c](./exec.md#protocol-koordinator) dan TC cek lulus.

1. `exec.sh prompt <plan> <X> verifier` (sesudah `check`), spawn dengan path itu ([Prompt Subagent](./exec-ops.md#prompt-subagent)).
2. `exec.sh verified <plan> <X>`. Verifier mengubah kode atau commit: berhenti.
3. `FAIL` tanpa permintaan keputusan: **satu** putaran perbaikan. `PRE_R` = `HEAD` sekarang, [lanjutkan builder](./exec-ops.md#lanjutkan-subagent): `Putaran perbaikan. TC gagal: <TC-ID>. Baca Deviation Log test plan untuk TC itu, perbaiki kode / test, commit.` Ulangi `exec.sh check` dan TC cek. TC yang tadi `PASS`: [Re-run TC Lama](./exec-ops.md#re-run-tc-lama); sisanya + TC gagal → [lanjutkan verifier](./exec-ops.md#lanjutkan-subagent) dengan base `PRE_R`. Masih `FAIL`: berhenti, phase tetap `🚧 in progress`.
4. `BLOCKED`: berhenti, laporkan; user memilih perbaiki TC, perbaiki kode, atau `WAIVED` + alasan di Deviation Log.
5. Semua `PASS` / `WAIVED`: `**Execution status:**` test plan `⏳ pending` → `🚧 in progress`.

### Prompt Verifier

Template di bawah diisi `exec.sh prompt`; ubah placeholder = ubah `exec.sh` juga. Baris `Integration:` dipilih script sesuai profil, dihapus kalau TC phase tanpa `integration`:

- P4: `jalankan up / test / down sendiri.`
- Lain: `jangan up ulang; audit assertion terhadap Expected dan ### Results phase Gate: integration (pass / fail / skip). Results tidak di SHA = HEAD atau tanpa test itu: jalankan.`

```text
Verifikasi TC Phase <X> dari test plan <path absolut TP>. Plan: <path plan>, phase: <path phase file / section>.
Branch: <nama branch> (sudah aktif). Base: <PRE>. HEAD: <POST>. TC: <TC-ID, ...>.
<Hanya putaran perbaikan / temuan yang spawn verifier baru: "Putaran <perbaikan|temuan>. Base putaran: <PRE_R>." Selain itu hapus baris ini.>
Integration: <baris sesuai profil>
Batasan lingkungan (wajib): <environment.constraints, satu baris per item, atau ->

Kamu verifier, bukan builder: cari alasan TC TIDAK terpenuhi.
- Tanpa git worktree, subagent, pindah branch, atau commit. Satu-satunya file yang boleh diubah: test plan. Command tidak meninggalkan file di working tree.
- Nilai dengan `## Standar Bukti` di <path absolut ${BUBATR_HOME}/commands/test-plan.md> (file command, bukan test plan).
- Baca: section `### TC-xx` yang disebut, `### Executed changes` phase, `git diff <PRE>..<POST> -- . ':(exclude)<${BUBATR_HOME} relatif>'` (ada base putaran: diff dari base putaran, `<PRE>..<POST>` cukup `--stat`). Kode lain seperlunya.
- Test: `Bukti (rencana)` atau penggantinya di Executed changes. Jalankan test dan tiap Mutasi sendiri, jangan percaya Executed changes / Results; 0 test jalan atau ter-skip = FAIL. Putaran: mutasi hanya untuk TC baru dan TC yang file test-nya berubah.
- TC statis: periksa Expected dari kode, termasuk pemakai lain; jalankan build / type-check di Pass criteria, jangan jalankan perilakunya. `**Runtime:**` hilang / menunjuk yang tidak ada = BLOCKED.
- Tulis per TC: centang Pass criteria terpenuhi; `## Status TC` isi Bukti (nama aktual), Status (PASS / FAIL / BLOCKED), SHA = <POST>. Bukan PASS, atau bukti beda dari rencana: baris Deviation Log; FAIL kutip output / mutasi yang lolos.
- Jangan sentuh TC cek, tandai WAIVED, atau ubah Given / When / Expected. TC salah spesifikasi: BLOCKED, jelaskan di Deviation Log.
- Lapor tepat sekali, setelah semua prosesmu selesai.

Jawaban akhir maks 12 baris: satu baris per TC (ID, status, alasan singkat), lalu `Di luar TC:` cacat / celah di luar semua Expected (file / route, bukti; atau -), satu baris per temuan, berlabel:
[phase|lama] dari diff ini atau sudah ada di base; [cacat|celah-test] perilaku salah, atau benar tapi tidak dijaga test; [diuji|terbaca] direproduksi atau hanya dibaca; [keamanan] bila akses lintas tenant / cabang / izin, pemalsuan aktor, injeksi, kebocoran, kehilangan / korupsi data.
Cari hanya di file diff dan pemanggil / yang dipanggil langsung; `lama` hanya kalau [keamanan]; maks 3, paling berbahaya dulu, sisanya `+<n> temuan lain`. Temuan di luar TC tidak mengubah status TC.
```

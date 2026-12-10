# bubat-r exec — operasi koordinator

Companion [`exec.md`](./exec.md): langkah mekanis koordinator, putaran, dan temuan.

## Cek Mekanis

Isi phase / test plan hanya disentuh lewat awk ini dan [TC cek](#tc-cek), tanpa membaca isinya. Tanpa phase file: `awk '/^## Phase <X>( |$)/{p=1;print;next} /^## /{p=0} p' <plan-file> | …` (ganti `<phase-file>` dengan `-`).

```bash
# jumlah task
awk '/^### Tasks/{f=1;next} /^### /{f=0} f' <phase-file> | grep -c '^- \['
# checkbox tersisa di Tasks + Acceptance
awk '/^### (Tasks|Acceptance)/{f=1;next} /^### /{f=0} f' <phase-file> | grep -c '^- \[ \]'
# seluruh TC yang belum PASS / WAIVED
awk -F'|' '/^## Status TC/{f=1;next} /^## /{f=0} f && $2 ~ /TC-/ && $4 !~ /PASS|WAIVED/ {print $2 $3 $4}' <tp-file>
# TC phase <X> belum PASS / WAIVED, per tipe (t=cek | unit|integration|statis | .* semua; kosong = lulus)
awk -F'|' -v p=<X> -v t='<tipe-regex>' '/^## Status TC/{f=1;next} /^## /{f=0} f {gsub(/ /,"",$3); gsub(/ /,"",$5); if ($3==p && $5 ~ "^(" t ")$" && $4 !~ /PASS|WAIVED/) print $2}' <tp-file>
# seluruh TC unit / integration / statis belum PASS / WAIVED (verifier final)
awk -F'|' '/^## Status TC/{f=1;next} /^## /{f=0} f && $2 ~ /TC-/ {gsub(/ /,"",$5); if ($5 ~ /^(unit|integration|statis)$/ && $4 !~ /PASS|WAIVED/) print $2}' <tp-file>
```

## Cek Anti-Akal

Selalu, gates on maupun off. Hasil tidak kosong yang tidak disebut eksplisit di task ([pengecualian](./plan-gates.md#anti-akal)) = verifikasi gagal. Helper bernama samar (mis. `skipSpaces(`): baca definisinya saja; tidak memanggil skip framework test = bukan temuan. Skip sah (mis. butuh DB nyata) tetap butuh persetujuan user, dicatat di Findings.

```bash
# <home> = ${BUBATR_HOME} relatif terhadap root repo
git diff $PRE..HEAD -- . ':(exclude)<home>' | grep -nE '^\+.*(nolint|eslint-disable|noqa|#\[allow|rubocop:disable|shellcheck disable|@ts-ignore|@ts-expect-error|@ts-nocheck|type: *ignore|pragma: *no cover|istanbul ignore|c8 ignore|v8 ignore|t\.Skip|\.skip\(|\.only\(|\bxit\(|\bxdescribe\(|pytest\.mark\.(skip|xfail)|@Disabled|@Ignore)'
# skip lewat helper, hanya file test
git diff $PRE..HEAD -- ':(glob)**/*_test.*' ':(glob)**/*.test.*' ':(glob)**/*.spec.*' ':(glob)**/test_*.py' ':(glob)**/tests/**' ':(exclude)<home>' | grep -nE '^\+.*\b[A-Za-z_]*[Ss]kip[A-Za-z_]*\(' | grep -vE ':\+[[:space:]]*(func|def|(async )?function) '
# file protected berubah (quality-gates.yaml › protected; gates off: config linter / coverage repo)
git diff --name-only $PRE..HEAD -- <protected...>
# gates on: hash sama dengan step 3a
sha256sum ${BUBATR_HOME}/quality-gates.yaml
```

## TC cek

TC `cek` dijalankan koordinator sendiri, tanpa subagent, di tiap phase yang punya (Verify `phase` maupun `final`). Yang dibaca hanya: `awk '/^### TC-<n>:/{f=1;next} /^##/{f=0} f && /^\*\*(Command|Expect):\*\*/' <tp-file>`.

1. Command harus read-only (grep, `go list`, `git ls-files`, query skema tanpa tulis). Menulis file, menyalakan container, atau pakai jaringan: jangan jalankan, `BLOCKED`, catat di Deviation Log.
2. Jalankan, bandingkan dengan `**Expect:**` (`empty` / `exit 0` / `exit <n>` / `contains \`<teks>\``).
3. `## Status TC`: `PASS` / `FAIL`, SHA = `HEAD`. `FAIL` → Deviation Log dengan output (maks 5 baris), ikut putaran perbaikan [Verifier](./exec-verifier.md#verifier) step 3. Masih `FAIL` → berhenti.

## Pemakaian

Kolom `Token` / `Durasi` di `Phase status` diisi koordinator dari laporan pemakaian **semua** subagent phase itu (builder, resume, verifier, putaran perbaikan / temuan), ditambahkan lintas sesi. Subagent yang lapor lebih dari sekali: token angka terakhir (kumulatif), durasi dijumlahkan (per laporan). Format `NNNk`, `NNm` / `Nj NNm` (durasi subagent, bukan tunggu user). Tulis tiap [commit dokumen](./exec.md#state-plan) sesudah subagent selesai. Host tidak melapor: `—`, jangan menebak. Verifier final: satu baris `Verifier final: <token>, <durasi>` di bawah tabel. Plan lama: tambah kolom `Est. token | Token | Durasi` di kanan, baris lama `—`.

## Temuan di Luar TC

Temuan `Di luar TC` verifier, atau cacat nyata dari builder, wajib tercatat. Setelah phase ditandai, rekomendasi = baris **pertama** yang cocok:

| # | Temuan | Rekomendasi |
|---|---|---|
| 1 | menyentuh non-goal plan | issue; "perbaiki sekarang" = mengubah non-goal, sebut di pilihannya |
| 2 | `lama` (sudah ada di base) | issue; kerjakan terpisah dari base agar bisa rilis tanpa menunggu plan |
| 3 | `celah-test` | issue |
| 4 | `terbaca` | issue ke phase pending tujuan; tidak ada yang bisa menampung dan `cacat`: perbaiki sekarang |
| 5 | sisanya (`phase` + `cacat` + `diuji`) | perbaiki sekarang |

- **Issue: otomatis, tanpa bertanya.** Item di `## Di luar cakupan` test plan diawali `**Issue.**` / `**Issue ke phase <Y>.**`, sumber `verifier <X>` / `builder <X>` + tanggal + label, alasan `otomatis: rekomendasi #<n>`. Phase tujuan hanya diberi baris `**Baca dulu:**` (format di [Prompt Builder](./exec-builder.md#prompt-builder)); user ditanya saat phase itu mulai; jangan tambah task tanpa user. Ikut [commit dokumen](./exec.md#state-plan) phase itu.
- **Perbaiki sekarang: tanya user**, semua temuan phase ini sekaligus, rekomendasi ditandai: perbaiki sekarang ([Putaran Temuan](#putaran-temuan)) / jadikan issue (alasan = keputusan user) / abaikan (Deviation Log + alasan).
- **`keamanan`** (verifier, atau builder: akses lintas tenant / cabang / izin, pemalsuan aktor, kebocoran / kehilangan data): tidak menghentikan exec; item diawali `**Keamanan.**`, wajib paling atas di laporan akhir dengan file / route dan bukti.

## Putaran Temuan

**Maks satu per phase**, ditandai baris `Putaran temuan <X>` di Deviation Log (berlaku lintas sesi). Temuan dari putaran itu otomatis jadi issue (`keamanan` tetap ke atas laporan). Task tambahan melewati [batas task](./plan.md#phase-size-limit): jangan tambah, tawarkan issue / phase baru.

1. Test plan: TC baru per temuan (`Sumber: verifier <X>`, baris `## Status TC` + section `### TC-xx`). Expected = perilaku yang bisa dibuktikan; kata mutlak hanya kalau tanpa pengecualian. `unit` wajib `**Level bukti:**` dan `**Mutasi:**` (`integration`: Mutasi boleh `-`) ([Standar Bukti](./test-plan.md#standar-bukti)); `celah-test` dari mutasi verifier → mutasi itu masuk `**Mutasi:**`.
2. Semua TC phase ini kembali `⏳ pending` (termasuk yang `PASS`). Deviation Log `Putaran temuan <X>`: TC baru + keputusan user.
3. Phase file: task `- [ ] … — bukti TC-xx`, TC di `**Test cases:**`, kosongkan checkbox `### Acceptance`, status `🚧 in progress` (juga di tabel plan).
4. [Commit dokumen](./exec.md#state-plan), catat `PRE` baru (= `PRE_R`), [lanjutkan builder](#lanjutkan-subagent) (terpaksa spawn baru: [Prompt Builder](./exec-builder.md#prompt-builder) + pesan sama). Commit message `refactor(<slug>): phase <X> — temuan <TC-ID, ...>`; temuan `lama` yang layak dibawa ke base: commit tersendiri.

   ```text
   Putaran temuan. Phase ini sudah pernah selesai dan dibuka lagi atas keputusan user.
   Kerjakan hanya task yang belum tercentang, lalu penuhi ulang semua Acceptance.
   Test case baru: <TC-ID, ...>. Test case lama phase ini (<TC-ID, ...>) harus tetap terpenuhi.
   Tambahkan, jangan hapus, isi Executed changes, Results, Findings, Notes.
   Celah sejenis di luar task: jangan diperbaiki, tulis di Findings.
   ```

5. Step 3c, [TC cek](#tc-cek) semua TC `cek` phase ini, [Re-run TC Lama](#re-run-tc-lama) untuk TC lama, lalu [Verifier](./exec-verifier.md#verifier) (dilanjutkan, base `PRE_R`) untuk TC baru + yang tidak lolos re-run. Verify `final`: verifier tetap di akhir. `FAIL`: aturan perbaikan Verifier. Lulus: `✔ done` lagi.

TC phase sebelumnya tidak diverifikasi ulang (dijaga test suite di Acceptance); diff putaran menyentuh kode phase sebelumnya: sebut di laporan akhir.

## Lanjutkan Subagent

Putaran perbaikan / temuan melanjutkan builder / verifier phase yang sama lewat `SendMessage` (context masih ada); peran tidak ditukar. Catat ID / nama tiap subagent saat spawn; hanya subagent phase ini yang dilanjutkan. Pesan = teks putaran + `Aturan dari prompt awal tetap berlaku. Base putaran: <PRE_R>. Laporkan dengan format jawaban akhir yang sama.` (verifier: + `TC yang diverifikasi: <TC-ID, ...>`). Tidak bisa dilanjutkan (sesi baru, tidak ada di `ListAgents`, ditolak): spawn baru, prompt penuh + teks putaran, sebut di laporan. Model / effort tetap dari header. Pemakaian laporan lanjutan bisa kumulatif: tidak jelas → catat apa adanya, sebut di laporan.

## Re-run TC Lama

TC `unit` yang `PASS` sebelum putaran dan file test-nya tidak berubah cukup dijalankan ulang oleh koordinator, tanpa audit. Satu syarat gagal → masuk daftar verifier. `integration` / `statis` selalu ke verifier.

1. Nama test = isi kolom `Bukti` (backtick). File = `git grep -lw -- '<nama>' -- ':(glob)**/*_test.*' ':(glob)**/*.test.*' ':(glob)**/*.spec.*' ':(glob)**/test_*.py' ':(glob)**/tests/**'`, tepat satu, dan `git diff --quiet $PRE_R..HEAD -- <file>` exit 0.
2. Command = `` grep -F '<nama>' <phase-file> | grep -o 'gate: `[^`]*`' ``, tepat satu, read-only selain cache build.
3. Jalankan, output ke `$TMPDIR`, baca `tail`. Exit 0 tanpa tanda 0 test jalan (`no tests to run`, `No test files found`, `0 passed`, skip) → `PASS`, SHA = `HEAD`, Deviation Log `re-run koordinator, file test tidak berubah sejak <PRE_R>`. Exit non-0 → `FAIL` + output (maks 5 baris), aturan perbaikan [Verifier](./exec-verifier.md#verifier). Meragukan → verifier.

## Sisip Pekerjaan

Keputusan user bisa menambah phase baru atau task + TC di phase yang ada. Koordinator tidak menulis TC sendiri.

1. Catat di plan (`Keputusan lanjutan`, bernomor, bertanggal), commit dokumen.
2. **Phase baru:** sisipkan huruf, huruf sesudahnya naik satu, dalam satu skrip **satu lintasan** (regex dengan fungsi pengganti, bukan dua `sed`): heading + `**Phase:**` / `**Depends on:**` phase file (`git mv` dari huruf terakhir), `Phase status`, `Detail Plans`, `Depends on`, rentang `A–<huruf>`, `**Baca dulu:**` / `Phase <huruf>` di phase pending, kolom `Phase` + `**Phase:**` TC pending, `Issue ke phase <huruf>`, `00-workflow-status.md`. Tidak diubah: Results / Findings phase `✔ done`, Deviation Log, teks keputusan lama (tambah satu baris pemetaan huruf lama → baru). `git diff` dibaca sekali, `Phase status` + `Depends on` dicek manual, commit sendiri. Phase file baru: `Summary` + `Planned changes` saja, `Depends on` terisi.
3. **TC baru:** spawn penulis TC (`model` / `effort` dari header) dengan [Prompt Penulis TC](./test-plan.md#prompt-penulis-tc) dibatasi satu phase / keputusan, plus: nomor mulai TC terakhir + 1, baca `Keputusan lanjutan`, baris `PERTANYAAN: ...` untuk kebijakan belum diputuskan. Hasil ke file scratchpad, disalin koordinator tanpa ketik ulang. Penulis tidak membaca `Executed changes` / `Results` / `Findings` / `Notes` phase lain. `PERTANYAAN` ditanyakan ke user sekaligus, jawaban dikirim ke penulis (`SendMessage`).
4. Koordinator memasang: baris `## Status TC`, section TC, `## Di luar cakupan`, `**Test cases:**`, task `bukti TC-xx` (satu per file test, gate command lengkap). Lewat batas task / TC: pecah phase lagi.
5. Task + TC di phase `✔ done` = [Putaran Temuan](#putaran-temuan) (batas satu; sisanya issue).

## Run dengan Tulisan Permanen

Phase yang `integration.up` / `test` (atau command lain) menulis permanen di luar mesin: ledger, tenant, antrean, layanan bersama, staging. Sumber: `environment.external_writes`; kosong / tidak ada: baca script `up` / `test` dan spec-nya (endpoint, tunnel `127.0.0.1` yang diteruskan, kontainer `*-stag_*`). Tulisan staging yang tidak bisa dihapus = permanen.

1. Sebelum spawn builder: satu pesan ke user — apa, ke mana, tidak bisa dihapus; minta izin eksplisit untuk run ini plus **batas jumlah `up`** dan `test` penuh. Tanpa izin: phase tetap `⏳ pending`.
2. Izin + batas masuk prompt builder (`Tulisan permanen di luar mesin`). `up` kedua dilarang; butuh lagi: `down`, `BLOCKED`, koordinator bertanya.
3. Builder **pre-flight sebelum `up` pertama**: baca kode (tanpa tulis ke luar) dan pastikan seed, fixture, template, asersi spec lama tidak usang terhadap plan dan base. Butuh izin tambahan (baca DB staging, tulisan tambahan, ubah seed / asersi): BLOCKED sebelum `up`.
4. Profil P4 (verifier run ulang = tulisan ganda): tanya user — verifier run sendiri (dalam batas `up`), atau audit test + `### Results` tanpa run (Deviation Log TC: `diaudit tanpa run ulang, keputusan user <tanggal>`; Results wajib SHA, pass / fail / skip, nama test tiap TC). Tanpa jawaban: verifier tidak menyalakan deployment.
5. Prasyarat jaringan (mis. tunnel) dinyalakan koordinator hanya atas permintaan user, loopback saja, dimatikan setelah phase. Gagal bukan karena plan (seed usang, cacat produksi lama): jangan diperbaiki diam-diam; seed / fixture / asersi hanya dengan izin user, cacat produksi jadi temuan (`lama`, `keamanan` bila uang / data).

# bubat-r test-plan

Generate test plan: spesifikasi perilaku yang **independen** dari plan. Plan menjawab *bagaimana mengubah kode*; test plan menjawab *bagaimana tahu hasilnya benar*. Builder (subagent `exec`) bekerja dari plan, verifier (subagent terpisah) memeriksa hasilnya terhadap test plan.

Test plan hanya berguna kalau tidak mewarisi titik buta plan. Karena itu TC diturunkan dari ADR dan kode, **bukan** dari task / gate / acceptance plan. Hal yang sudah dijaga [`plan-gates.md`](./plan-gates.md) (build clean, lint, angka coverage, integration hijau) tidak diulang di sini. Test plan menentukan **perilaku apa** yang harus terbukti, bukan berapa persen.

## Intent

```text
bubat-r test-plan <plan-id>
bubat-r test-plan STAGES/overlays/plans/PL-ADR-20260718-001.md
```

Normalnya tidak perlu dipanggil manual: `bubat-r plan` menjalankannya otomatis (lihat [`plan.md`](./plan.md#test-plan)). Panggil manual untuk plan lama yang belum punya test plan.

## Kapan Berlaku

| Plan | Test plan |
|---|---|
| Mode ADR, ADR + `--issues` | wajib |
| Issue-only | tidak dibuat — perilaku tidak berubah, dijaga test suite + `Gate: lint`. Header plan: `**Test plan:** off — issue-only` |
| `--no-test-plan "<alasan>"` | tidak dibuat. Alasan wajib; kalau kosong, tanya user. Jangan matikan atas inisiatif sendiri. Header: `**Test plan:** off — <alasan>` |

Quality gates off tidak mematikan test plan; hanya tipe TC yang dibatasi (lihat [Tipe TC](#tipe-tc)).

## Path Resolution

Tentukan `${BUBATR_HOME}`.

- Plan: `${BUBATR_HOME}/STAGES/overlays/plans/<plan-id>.md` (+ `<plan-id>/phase-<X>.md` kalau bentuk detail)
- ADR: dari header `**Companion to:**` plan
- Output: `${BUBATR_HOME}/STAGES/overlays/test-plans/TP-<plan-id>.md` — satu file per plan, setiap TC dipetakan ke satu phase

## Batas Baca (independensi)

Penulis test plan **boleh** membaca:

- ADR: `Keputusan`, `Konsekuensi`, `Shape Implementasi`, `BUBAT-R Evidence Source`, `Migration Plan`
- plan: header, `## Goal`, `### Inventory being replaced / added`, `### Explicit non-goals`, `## Risk callouts`, `## Quality gates` (untuk tahu gates on / off), tabel `Phase status`, dan per phase hanya judul, `Depends on`, `### Summary`, `### Planned changes`
- kode: signature, contract, dan test yang sudah ada pada symbol di Inventory / Planned changes

**Dilarang** membaca `### Tasks`, `### Acceptance`, `### Executed changes`, `### Results`, `### Findings`, dan `### Notes` plan saat menurunkan TC. Itu jalan pikir builder; kalau ikut dibaca, test plan jadi salinan plan.

Saat dipanggil dari `bubat-r plan`, derivasi dijalankan oleh **subagent dengan context baru** (lihat [Protocol](#protocol) step 3), karena sesi `plan` baru saja menulis task.

## Derivasi TC

| Sumber | Jadi TC |
|---|---|
| Tiap poin `Keputusan` ADR | perilaku positif yang harus benar setelah refactor |
| Tiap item `Inventory` yang diganti | ekuivalensi: perilaku yang bisa diamati sama dengan yang lama (input → output, error, side effect) |
| Tiap `Risk callout` | minimal satu TC negatif / regresi yang membuktikan mitigasinya bekerja |
| Tiap `Konsekuensi (Negatif)` | TC batas: apa yang boleh berubah, apa yang tidak |
| Contract di kode (error yang di-return, invariant, idempotency, urutan) | TC kasus tepi: nil / kosong / duplikat / konkuren / gagal sebagian |
| Guard / dependency yang dipasang lewat wiring (setter, DI, registrasi route / middleware) | TC yang membuktikannya lewat rakitan produksi: mencabut pemasangannya harus menggagalkan test |
| Aturan yang ditegakkan pada satu route / pintu masuk | TC untuk pintu masuk lain yang mencapai efek yang sama (cari pemanggil lain dari operasi yang dijaga) |
| `Explicit non-goals` | TC "tidak berubah" bila non-goal itu bisa diamati (mis. format output API lama tetap) |

Tiap risk callout dan tiap poin Keputusan **wajib** punya TC, atau masuk `## Di luar cakupan` dengan alasan konkret (mis. "butuh data produksi", "hanya terbukti lewat load test"). Diam-diam terlewat tidak diterima.

Satu TC = satu perilaku. Expected ditulis sebagai fakta yang bisa di-assert, bukan "berjalan dengan benar".

### Lingkup per Profil

Profil dari header plan `**Profil:**` (aturan: [`plan-profile.md`](./plan-profile.md#efek-profil)):

- **P2:** hanya sumber Inventory (ekuivalensi + `cek`) dan Risk callout. Keputusan, Konsekuensi, contract tepi, dan non-goals tidak wajib.
- **P3 / P4:** semua sumber di tabel di atas.
- Batas TC `unit` / `integration` / `statis` per phase kerja: P2 = 3, P3 = 5, P4 = 5. TC `cek` tidak dihitung. Terlampaui → prioritas Risk callout, lalu kasus negatif; sisanya ke `## Di luar cakupan` dengan alasan `batas profil <Px>`.
- Plan lama tanpa baris `**Profil:**`: perlakukan sebagai P3.

### Tipe TC

| Tipe | Bukti | Kapan |
|---|---|---|
| `unit` | test otomatis di suite biasa | default |
| `integration` | test di suite integration, dijalankan dengan `up` / `down` dari `quality-gates.yaml` | perilaku yang hanya nyata terhadap service sungguhan. Hanya kalau gates on; selalu dipetakan ke phase `Gate: integration` |
| `statis` | verifier membaca kode dan menjalankan build / type-check / validasi config; tidak menjalankan perilakunya | artefak yang perilakunya baru bisa dibuktikan di `Gate: integration`: script e2e, seed, fixture, config yang hanya dibaca deployment |
| `cek` | command non-test (grep, `go list`, query skema) dengan output yang ditentukan | struktur, bukan perilaku (mis. symbol lama hilang, dependency tidak lagi diimport) |

TC `statis` wajib punya baris `**Runtime:**` yang menyebut TC `integration` atau phase `Gate:` tempat perilakunya dibuktikan nanti; Expected hanya memuat yang bisa dinilai tanpa menjalankannya. Perilaku yang bisa dijadikan test di suite biasa bukan `statis`.

```markdown
**Tipe:** statis
**Runtime:** TC-04 (phase F — Gate: integration)
```

TC `cek` dijalankan koordinator `exec` secara mekanis, tanpa subagent. Karena itu wajib punya dua baris persis ini:

```markdown
**Command:** `grep -rn 'legacyPost' --include=*.go .`
**Expect:** empty
```

Command `cek` harus bisa gagal. Path yang disebut harus memang tempat hal itu berada (periksa dulu, jangan menebak dari nama). Lihat [Protocol](#protocol) step 4.

`**Expect:**` hanya salah satu dari: `empty` (stdout kosong), `exit 0`, `exit <n>`, `contains \`<teks>\``. Command harus read-only, tidak menulis file, dan tidak menyalakan container. Yang tidak bisa memenuhi ini bukan `cek`; jadikan `unit`.

Gates off: tanpa tipe `integration`. Skenario yang butuh deployment masuk `## Di luar cakupan`; TC `statis` tetap boleh, dengan `**Runtime:** tidak dibuktikan — gates off`.

### Pemetaan ke Phase

- `Phase` = phase **pertama** di mana TC itu bisa dibuktikan (perilaku sudah ada di kode). Bukan phase terakhir yang menyentuhnya.
- Phase A additive: TC ekuivalensi biasanya belum bisa di A, kecuali untuk komponen baru yang ditambah di A.
- TC `integration` → phase `Gate: integration`.
- TC yang perilakunya baru lengkap setelah beberapa phase → phase paling akhir dari rangkaian itu.
- Phase yang sudah `✔ done` / `✅ merged` (test plan untuk plan lama): jangan dipetakan ke sana. Pakai phase pending terdekat sesudahnya; TC itu jadi bukti regresi.

## Standar Bukti

Satu standar untuk builder dan verifier: builder memenuhinya sebelum commit, verifier menilai dengannya. Kriteria verifier yang tidak tertulis di section ini atau di TC tidak boleh menjadi alasan `FAIL`, kecuali mutasi tambahan (lihat di bawah).

TC `unit` wajib punya dua baris setelah `**Expected:**`. TC `integration` juga, tetapi `**Mutasi:** -` boleh: mutasi di sana berarti rebuild deployment, verifier cukup mengaudit assertion.

```markdown
**Level bukti:** rakitan, DB nyata
**Mutasi:** cabut `SetSubjectGuard` di `buildApp`; predikat `decidable` menerima DRAFT
```

### Level bukti

| Level | Artinya |
|---|---|
| `fungsi` | function / method dipanggil langsung |
| `handler` | HTTP handler / server action dengan dependency tiruan |
| `rakitan` | aplikasi dirakit dengan wiring produksi (mis. `buildApp`), diuji lewat HTTP |
| `render` | halaman / komponen dirender; assertion pada yang tampil dan pada isi form yang terkirim |
| `DB nyata` | database sungguhan, bukan memori / mock; ter-skip = gagal |
| `deployment` | server dan service nyata lewat `up` / `down` dari `quality-gates.yaml`; hanya TC `integration` |

Satu TC boleh butuh lebih dari satu level. Pilih level terendah yang tetap gagal saat perilakunya salah:

- Expected tentang yang tampil atau terkirim dari UI → `render`. Hasil action / `load` saja tidak cukup.
- Guard / dependency yang dipasang lewat wiring → `rakitan`.
- Lock, transaksi, constraint, query → `DB nyata`.

### Mutasi

1–3 perubahan kecil pada kode yang membuat perilaku di Expected salah. Test bukti harus **gagal** pada tiap mutasi.

- Sebut target konkret: symbol, kondisi, baris wiring, field. Bukan "rusak guard-nya".
- Prioritas: guard / wiring dicabut, kondisi / filter dibalik atau dibuang, lock / transaksi dihapus, field yang dirender / dikirim dihapus.
- Kasus negatif di Expected: minimal satu mutasi menyasarnya.
- Symbol yang belum ada (dibuat phase itu): sebut perannya, mis. "guard status di route start dicabut".

Test yang memakai database nyata jangan diputus di tengah (`timeout`, kill): schema / data sisa membuat run berikutnya gagal. Setelah run, periksa tidak ada sisa milik test dan laporkan kalau ada.

Cara menjalankan (builder dan verifier sama): salin repo ke direktori sementara di luar working tree (`cp`, bukan worktree), seperlunya untuk build / test package itu; dependency besar (`node_modules`, vendor, cache build) di-symlink. Ubah kode di salinan, jalankan test bukti, hapus salinan. **Jangan** mutasi di working tree.

### Kriteria umum

Berlaku untuk semua TC `unit` / `integration`, tanpa ditulis ulang di TC:

- assertion memeriksa nilai, error, dan side effect di Expected, termasuk kasus negatif; bukan hanya "tidak error" / "tidak nil";
- test jalan di level dan mode yang ditulis, 0 skip;
- tiap mutasi di `**Mutasi:**` membuat test gagal;
- Expected tidak dipersempit diam-diam.

Verifier boleh mencoba mutasi lain. Test yang lolos pada mutasi tambahan yang melanggar Expected tetap `FAIL`; mutasinya ditulis di Deviation Log.

TC lama tanpa `**Level bukti:**` / `**Mutasi:**`: builder dan verifier memakai kriteria umum; verifier memilih mutasi sendiri.

## Protocol

1. Baca plan header. Plan issue-only atau `**Test plan:** off` → berhenti, laporkan. `TP-<plan-id>.md` sudah ada → berhenti, laporkan (test plan yang berjalan tidak ditimpa; tambah TC manual kalau perlu).
2. Validasi: plan punya ADR companion yang bisa dibaca. Tidak ada → berhenti, laporkan.
3. Turunkan TC sesuai [Batas Baca](#batas-baca-independensi) dan [Derivasi TC](#derivasi-tc).
   - Dipanggil dari `bubat-r plan`: spawn **satu** subagent (tanpa worktree) dengan [Prompt Penulis TC](#prompt-penulis-tc), `model` dari header `**Model:**` dan `effort` = effort penulis TC di header `**Effort:**` (P2 medium, P3 / P4 high). Sesi `plan` tidak menulis TC sendiri.
   - Dipanggil manual (`bubat-r test-plan`): kerjakan langsung, patuhi Batas Baca.
4. Tulis `TP-<plan-id>.md` dengan [format](#format-output). Buat direktori `test-plans/` jika belum ada. Lalu uji setiap TC `cek` di kode saat ini (read-only):
   - TC yang mendeteksi perubahan: harus **gagal** sekarang. Lulus sebelum ada perubahan → command salah.
   - TC penjaga "tidak berubah": lulus sekarang. Buktikan command bisa gagal: tiap path ada (`git ls-files <path>` tidak kosong) dan pola dengan target yang diperiksa memang cocok dengan isi saat ini.
   - Command yang tidak memenuhi: perbaiki, atau jadikan `unit`. Laporkan yang diubah.

   Lalu cek rujukan tiap TC (semua tipe): setiap nama env, key config, flag, atau path file yang disebut Given / Expected dan dianggap **sudah** ada harus terbaca oleh kode non-test: `git grep -F '<nama>' -- . ':(exclude)*_test.*' ':(exclude)*.test.*' ':(exclude)*.spec.*'` tidak kosong. Nama yang baru akan dibuat plan (tertulis di task plan) dikecualikan. Kosong → spesifikasi salah: perbaiki TC; kalau asalnya dari ADR, tulis di `## Di luar cakupan` sebagai `**ADR salah.**` dan laporkan ke user.
5. Sambungkan ke plan (ini yang membuat test plan dipakai):
   - Header plan: `**Test plan:** \`STAGES/overlays/test-plans/TP-<plan-id>.md\``.
   - Header tiap phase yang punya TC, setelah `**Depends on:**`: `**Test cases:** TC-03, TC-07`. Bentuk detail: tulis di `phase-<X>.md`.
   - Tiap phase **kerja** yang punya TC `unit`: tambah task penulisan test, satu task per file test (boleh mencakup beberapa TC): `- [ ] tulis test \`<TestName>\` di \`<path_test>\` — bukti TC-03, TC-04 — gate: \`<test cmd> -run <TestName>\` pass`. `<test cmd>` harus lengkap bisa dijalankan, termasuk env sesuai `environment.constraints`, dan dalam mode yang benar-benar menjalankan test itu: test yang butuh DB / service nyata memakai command mode nyata (mis. DSN test DB), bukan mode mock yang membuatnya ter-skip. Gate: pass, 0 skip. Builder boleh memakai nama lain asal disebut di Executed changes.
   - Phase `Gate: integration`: tambah task skenario untuk tiap TC `integration`.
   - TC `cek`: tidak perlu task; koordinator `exec` menjalankan command-nya.
   - TC `statis`: tidak perlu task test; pastikan phase `Gate: integration` punya task yang menjalankan hal di `**Runtime:**`.
6. Task tambahan tunduk pada [Phase Size Limit](./plan.md#phase-size-limit).
   - Dari `bubat-r plan`: split phase dijalankan sesudah step ini, jadi aman. Setelah huruf phase diurutkan ulang, kolom `Phase` dan header TC di test plan **wajib** ikut diganti.
   - Manual: phase yang jadi lebih dari 10 task → jangan pecah sendiri, laporkan ke user dan sarankan dipecah.
7. Update `${BUBATR_HOME}/STAGES/A/00-workflow-status.md` › `## Active Refactoring Cycles`: kolom `Test Plan` = path TP (tambah kolom kalau belum ada, baris lain diisi `—`).
8. Laporkan: jumlah TC per tipe, per phase, jumlah risk callout yang tercakup, dan isi `## Di luar cakupan`.

## Prompt Penulis TC

```text
Tulis test case untuk plan <path plan>, ADR <path ADR>. Output: kembalikan isi
section `## Test Cases` dan `## Di luar cakupan` sesuai <path absolut test-plan.md>
(format TC dan aturan Derivasi TC). Jangan tulis file. Baca hanya file command itu,
jangan versi lain yang terpasang di project.

Aturan:
- DILARANG memakai git worktree. Jangan spawn subagent lain. Jangan ubah file apa pun.
- Boleh dibaca: ADR (Keputusan, Konsekuensi, Shape Implementasi, BUBAT-R Evidence Source,
  Migration Plan); plan (header, Goal, Inventory, non-goals, Risk callouts, Quality gates,
  tabel Phase status, dan per phase hanya judul, Depends on, Summary, Planned changes);
  kode pada symbol di Inventory / Planned changes.
- DILARANG membaca `### Tasks`, `### Acceptance`, `### Executed changes`, `### Results`, `### Findings`, dan `### Notes` plan. Jangan buka file plan / phase
  langsung (Read, cat); baca hanya lewat filter ini:
  `awk '/^### (Tasks|Acceptance|Executed changes|Results|Findings|Notes)/{s=1;next} /^##/{s=0} !s' <file>`
  (Executed changes / Results / Findings / Notes ikut disembunyikan: isinya jalan pikir builder dan hasil run, bukan spesifikasi.)
- Tujuanmu menemukan perilaku yang bisa salah, bukan meringkas plan. Utamakan kasus negatif,
  kasus tepi, dan ekuivalensi perilaku lama vs baru.
- Tiap risk callout dan tiap poin Keputusan: minimal satu TC, atau masuk Di luar cakupan
  dengan alasan konkret.
- Gates <on|off>. Off: tanpa tipe integration.
- Profil <P2|P3|P4>: lingkup dan batas TC per phase sesuai "Lingkup per Profil".
- Tipe statis hanya untuk yang tidak bisa dijalankan sebelum Gate: integration, wajib baris **Runtime:**.
- TC unit wajib baris **Level bukti:** dan **Mutasi:**; TC integration wajib **Level bukti:**,
  **Mutasi:** boleh `-`. Aturannya di section "Standar Bukti".
  Mutasi menyebut symbol yang sudah kamu baca di kode, atau peran symbol yang dibuat
  Planned changes. Builder dan verifier memakai dua baris itu apa adanya.
- TC tipe cek wajib punya baris **Command:** dan **Expect:** sesuai format di file command itu,
  dan path di Command sudah kamu periksa keberadaannya.
- Petakan tiap TC ke satu phase sesuai aturan Pemetaan ke Phase.
- Perilaku yang tidak bisa ditentukan dari ADR / keputusan / kode: jangan mengarang Expected. Tulis baris terpisah `PERTANYAAN: <apa> — usul: <jawaban>` setelah dua section.
- Dipanggil untuk satu phase atau keputusan tambahan (lihat [`exec.md` › Sisip Pekerjaan](./exec.md#sisip-pekerjaan)): hanya itu yang ditulis; penomoran dan format ikut test plan yang ada.

Jawaban akhir: isi dua section itu saja, lalu satu baris ringkasan jumlah TC per phase.
```

## Format Output

```markdown
# Test Plan: <plan-id>

**Companion to:** `STAGES/overlays/plans/<plan-id>.md`
**ADR:** `STAGES/overlays/adrs/<adr-file>.md`
**Generated by:** `bubat-r test-plan`
**Date:** YYYY-MM-DD
**Execution status:** ⏳ pending

## Status TC

| TC | Phase | Status | Tipe | Sumber | Bukti | SHA |
|---|---|---|---|---|---|---|
| TC-01 | B | ⏳ pending | unit | Keputusan #1 | `TestLedger_PostEntry` | — |
| TC-02 | B | ⏳ pending | unit | Risk: saldo negatif | `TestLedger_RejectNegative` | — |
| TC-03 | C | ⏳ pending | cek | Inventory: `legacyPost()` | `grep -rn 'legacyPost' .` kosong | — |
| TC-04 | F | ⏳ pending | integration | Risk: koneksi DWH putus | `TestDWH_Reconnect` | — |

## Test Cases

### TC-01: <perilaku, satu kalimat>

**Phase:** B — <judul>
**Tipe:** unit
**Sumber:** ADR › Keputusan #1
**Given:** <state awal konkret>
**When:** <aksi / input konkret>
**Expected:** <hasil yang di-assert: nilai, error, side effect>
**Level bukti:** fungsi, DB nyata
**Mutasi:** hapus cek saldo di `Ledger.PostEntry`; `PostEntry` tidak menulis baris jurnal
**Bukti (rencana):** `TestLedger_PostEntry` di `ledger/post_test.go`
**Pass criteria:**

- [ ] test ada dan assertion-nya memeriksa Expected di atas (bukan hanya "tidak error")
- [ ] test jalan di Level bukti, tiap Mutasi membuat test gagal
- [ ] `go test ./ledger -run TestLedger_PostEntry` pass

### TC-03: `legacyPost()` tidak lagi dipakai

**Phase:** C — <judul>
**Tipe:** cek
**Sumber:** Inventory › `legacyPost()`
**Command:** `grep -rn 'legacyPost' --include=*.go .`
**Expect:** empty

## Di luar cakupan

| Item | Sumber | Alasan |
|---|---|---|

## Deviation Log

| TC | Phase | Status | Deviasi | Catatan |
|---|---|---|---|---|
```

- Urutan kolom `## Status TC` tetap: `exec` membacanya berdasarkan posisi (`Status` kolom ke-3). Kolom `Phase` hanya huruf phase. Kolom `Status`: `⏳ pending`, `PASS`, `FAIL`, `BLOCKED`, `WAIVED`.
- Status `PASS` / `FAIL` / `BLOCKED` hanya diisi verifier (lihat [`exec.md` › Verifier](./exec.md#verifier)), kecuali TC `cek` yang diisi koordinator (lihat [`exec.md` › TC cek](./exec.md#tc-cek)). `WAIVED` hanya atas keputusan user, alasannya ditulis di Deviation Log.
- `**Execution status:**`: `⏳ pending` → `🚧 in progress` (TC pertama diverifikasi) → `✔ pass` (semua `PASS` / `WAIVED`) atau `❌ fail`. Diisi koordinator `exec`.

## Rule

```text
plan bilang cara membangun, test plan bilang cara membuktikan. Yang membangun bukan yang membuktikan,
tapi keduanya memakai standar bukti yang sama.
```

Setiap TC wajib punya Expected yang bisa di-assert dan Pass criteria yang terukur.

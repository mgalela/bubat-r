# bubat-r plan

Generate refactor plan dari ADR. Output mengikuti format refactor tasklist project target.

Sumber utama tetap ADR. Issue files (mis. output [`lint-to-issues`](~/.claude/skills/lint2i/SKILL.md)) adalah **input opsional** via `--issues` — bisa jadi evidence tambahan untuk ADR, atau sumber berdiri sendiri kalau belum ada ADR.

> **Mode `--issues`:** semua aturan issue (flags, protocol tambahan, parsing, phase derivation, gate command, lint config, coverage) ada di [`commands/plan-issues.md`](./plan-issues.md). File ini hanya jalur ADR murni.

> **Quality gates:** setiap plan wajib memuat gate lint, coverage, dan integration test sesuai [`commands/plan-gates.md`](./plan-gates.md). Baca file itu sebelum menulis plan. Opt-out: `--no-gates "<alasan>"`.

> **Test plan:** plan dari ADR selalu dibuat bersama test plan independen sesuai [`commands/test-plan.md`](./test-plan.md). Gates menjawab *seberapa banyak* yang dites; test plan menjawab *perilaku apa* yang harus terbukti. Opt-out: `--no-test-plan "<alasan>"`.

> **Profil:** plan menilai profil risiko (P2 / P3 / P4) dan dari situ memilih lingkup test plan, mode verifikasi, dan effort subagent `exec` — aturan di [`commands/plan-profile.md`](./plan-profile.md). Override: `--profile <Px>`.

## Intent

```text
bubat-r plan <adr-id>
bubat-r plan ADR-2026-07-16-duckdb-primary-dwh
bubat-r plan STAGES/overlays/adrs/ADR-2026-07-16-duckdb-primary-dwh.md
```

`<adr-id>` adalah filename tanpa extension, atau path relatif/absolut ke ADR file.

Tambah issue sebagai input (detail → [`plan-issues.md`](./plan-issues.md)):

```text
bubat-r plan ADR-20260806-001 --issues docs/issues/INDEX.md   # ADR + issues
bubat-r plan --issues docs/issues/INDEX.md                    # issues saja
```

Tanpa `--issues`, command berjalan mode ADR murni (dijelaskan di bawah).

Opt-out (alasan wajib; kalau kosong, tanya user):

```text
bubat-r plan <adr-id> --no-gates "<alasan>"       # tanpa quality gates
bubat-r plan <adr-id> --no-test-plan "<alasan>"   # tanpa test plan
```

Override profil (lihat [`plan-profile.md`](./plan-profile.md#override)):

```text
bubat-r plan <adr-id> --profile P3
bubat-r plan <adr-id> --profile P2 "<alasan>"   # di bawah floor: alasan wajib
```

## Path Resolution

Tentukan `${BUBATR_HOME}`.

ADR file lookup:

1. Jika argumen adalah path (mengandung `/`): resolve langsung.
2. Jika argumen adalah ID: cari `${BUBATR_HOME}/STAGES/overlays/adrs/<adr-id>.md`.

Template lookup (prioritas):

1. Cari `docs/issues/CONTEXT.md` di project target root — jika ada, baca section `## Refactor Plan Template`.
2. Jika tidak ada: gunakan `${BUBATR_HOME}/templates/refactor-plan/PLAN-template.md` (built-in).

Output:

- `${BUBATR_HOME}/STAGES/overlays/plans/PL-<adr-code>.md` — e.g. `PL-ADR-20260718-001.md`
- Opsional short suffix: `PL-<adr-code>-<short>.md` — hanya jika user sediakan label pendek (≤30 char, no spaces)
- `<adr-code>` diambil dari baris pertama ADR file (`adr-code: ADR-YYYYMMDD-NNN`)

Naming di atas berlaku selama ada ADR — termasuk saat ADR dikombinasi dengan `--issues`. Naming untuk mode issue-only ada di [`plan-issues.md`](./plan-issues.md#output-naming-issue-only).

## Protocol

Jalur utama (mode ADR). Kalau `--issues` dipakai, jalankan juga protocol tambahan di [`plan-issues.md`](./plan-issues.md#protocol-tambahan).

1. Tentukan `${BUBATR_HOME}`.
2. Baca ADR file target.
3. Validasi pre-condition:
   - ADR file ada → lanjut.
   - ADR status bukan `IMPLEMENTED` atau `ABANDONED` → lanjut. Jika ya: tolak dengan pesan `ADR sudah final. Buat ADR baru untuk wave refactor berikutnya.`
   - ADR punya section `Migration Plan` atau minimal `Keputusan` → lanjut. Jika tidak ada keduanya: tulis `Migration Plan di ADR belum ada. Isi section Migration Plan terlebih dahulu.`
4. Resolve template (lihat Template Lookup di atas).
5. Extract dari ADR:
   - `Keputusan` → `## Goal` di plan
   - `Migration Plan` phases → draft phases di plan
   - `Konsekuensi (Negatif)` + risk rows dari `## BUBAT-R Evidence Source` → `## Risk callouts`
   - `Shape Implementasi` inventory table → `### Inventory being replaced / added`
   - ADR `Status`, `Date`, `Owners` → header plan
   - Hitung **skor profil awal** dan floor ([`plan-profile.md`](./plan-profile.md#waktu-penilaian)). Skor awal ≤ 1 tanpa floor → tanya user soal [P0](./plan-profile.md#p0) sebelum lanjut.
6. Derive `<slug>` dari ADR title (lowercase, spasi → `-`).
7. Buat direktori `${BUBATR_HOME}/STAGES/overlays/plans/` jika belum ada.
8. Tulis refactor plan.
9. Enforce Phase A rule: Phase A di generated plan selalu additive (schema / stub / DAO). Jika ADR Migration Plan Phase A bukan additive, tambah note di task: `⚠️ Pastikan phase ini additive — jangan cutover di Phase A.`
10. Terapkan [quality gates](./plan-gates.md) (config, baseline, tiga lapis, phase `Gate:`). Lalu hitung **skor profil final** dengan faktor coverage dari baseline, tulis section `## Profil` dan baris header `**Profil:**` / `**Verify:**` / `**Model:**` / `**Effort:**` ([`plan-profile.md`](./plan-profile.md#output-di-plan)).
11. Buat [test plan](#test-plan): jalankan Protocol [`test-plan.md`](./test-plan.md) terhadap plan ini, dengan lingkup TC dan effort penulis TC sesuai profil. Derivasi TC oleh subagent dengan context baru; TC dipetakan ke phase, task penulisan test ditambahkan ke plan.
12. Enforce task granularity dan batas ukuran phase (lihat aturan di bawah). Kalau phase dipecah dan huruf diurutkan ulang, kolom `Phase` dan header TC di test plan ikut diganti. Profil P3: tentukan ulang `**Verify:**` dari jumlah phase kerja setelah pecah (≤ 3 → `final`, lebih → `phase`).
13. Update `${BUBATR_HOME}/STAGES/A/00-workflow-status.md`:
    - Update baris ADR di `## Active Refactoring Cycles`: isi kolom Plan = path ke plan file, kolom Test Plan = path test plan (atau `off`).
14. Hitung jumlah phase di plan yang baru ditulis, lalu isi section `## Detail Plans` sesuai [Auto Detail](#auto-detail).
15. Laporkan ke user: profil + skor, mode verify, jumlah phase, jumlah TC per tipe, hasil smoke-run integration, dan `external_writes`.

## Test Plan

Plan dan test plan dibuat berpasangan, tetapi ditulis oleh pihak berbeda:

| | Plan | Test plan |
|---|---|---|
| Menjawab | bagaimana mengubah kode | bagaimana tahu hasilnya benar |
| Sumber | ADR › Migration Plan, Shape Implementasi | ADR › Keputusan, Konsekuensi, Risk, contract kode |
| Ditulis oleh | sesi `plan` | subagent context baru, tanpa membaca Tasks / Acceptance |
| Dipakai oleh | builder subagent `exec` | builder (spesifikasi + pre-flight) dan verifier subagent `exec` |

Yang independen adalah **derivasi** TC, bukan isinya. Builder membaca TC phase-nya dan [Standar Bukti](./test-plan.md#standar-bukti) yang sama dengan verifier (level bukti, mutasi), lalu memeriksa TC sebelum menulis kode ([Pre-flight TC](./exec.md#pre-flight-tc)).

- Mode ADR dan ADR + `--issues`: wajib. Issue-only: tidak dibuat (`**Test plan:** off — issue-only`). `--no-test-plan "<alasan>"`: tidak dibuat.
- Hasil yang terlihat di plan: baris header `**Test plan:**`, baris `**Test cases:**` di header phase, dan task `tulis test ... — bukti TC-xx` di phase kerja.
- Task penulisan test dihitung dalam [Phase Size Limit](#phase-size-limit).
- Status TC tidak ditulis di plan. Status ada di test plan dan diisi verifier saat `exec`.
- Lingkup TC, batas TC per phase, mode verify, dan effort mengikuti [profil](./plan-profile.md#efek-profil).

## Estimasi Token

Tabel `Phase status` selalu punya tujuh kolom, urutannya tetap:

```markdown
| Phase | Status | Commit SHA | Depends on | Est. token | Token | Durasi |
|---|---|---|---|---|---|---|
| A — <judul> | ⏳ pending | — | none | ~205k | — | — |
```

Isi `Est. token` **terakhir**, setelah test plan ditulis dan phase dipecah (jumlah task dan TC sudah final):

```text
builder  = 30k + 25k × jumlah task
verifier = 50k + 15k × jumlah TC unit / integration / statis    (0 kalau tidak ada TC itu)
Est      = builder + verifier        dibulatkan ke 5k, ditulis ~NNNk
```

- Verify `final`: per phase hanya `builder`; tulis perkiraan verifier final di bawah tabel. Verify `off`: hanya `builder`.
- Kasar: dikalibrasi dari satu project, satu putaran, tanpa sesi koordinator. Phase yang butuh putaran perbaikan / temuan pernah memakai 2–4× estimasi (sebelum putaran ulang melanjutkan subagent dan re-run TC lama). Tulis satu baris itu di bawah tabel.
- Di bawah tabel tulis dua total: `satu putaran` (jumlah `Est. token`) dan `dengan putaran temuan` (×1,7). Faktor ×1,7 baru dari satu sampel; sebut itu.
- `Token` dan `Durasi` ditulis `—`; diisi [`exec`](./exec.md#pemakaian).
- Laporkan total estimasi di jawaban akhir `plan`.

## Auto Detail

Auto detail berlaku kalau plan punya sumber ADR (termasuk ADR + `--issues`). Plan issue-only selalu satu file dengan placeholder di bawah, berapa pun jumlah phase-nya.

- **5 phase kerja atau lebih** → otomatis jalankan seluruh Protocol [`plan-detail.md`](./plan-detail.md) terhadap plan tersebut, tanpa menunggu user. Hasil akhir: main plan sebagai index + status tracker, satu file per phase di `STAGES/overlays/plans/<plan-id>/`. Beri tahu user bahwa plan dibuat dalam bentuk detail beserta jumlah phase-nya.
- **Kurang dari 5 phase kerja** (atau issue-only) → tetap satu file. Tulis placeholder:
  ```markdown
  ## Detail Plans

  _Belum dibuat. Jalankan `bubat-r plan-detail <plan-id>` untuk generate per-phase detail files._
  ```

Jumlah phase kerja = jumlah section phase di plan final **tanpa** phase berjudul `Gate:`, bukan jumlah phase di `Migration Plan` ADR. Kalau plan jadi bentuk detail, phase `Gate:` ikut dapat file sendiri.

## Task Granularity Rules

Setiap task di generated plan harus punya tiga elemen:

1. **Target** — file path dan symbol konkret (bukan "auth module")
2. **Aksi** — verb konkret: `extract`, `hapus`, `tulis ulang`, `pindahkan`, `tambah`, `update`
3. **Gate** — cara verifikasi: test yang harus pass, grep yang harus return empty, build yang harus clean

Task yang terlalu abstrak tidak diterima:

| Tidak diterima             | Harus diganti dengan                                                                                                                   |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| "refactor auth middleware" | "extract `verifyToken()` dari `middleware/auth.go:45` ke `lib/jwt.go` — gate: `go build ./...` clean + `TestAuthMiddleware` pass"      |
| "update tests"             | "update `TestDWHClient` di `client_test.go:12` — tambah case: nil db returns error"                                                    |
| "cleanup old code"         | "hapus `legacy/dwhduck_cli.go` — gate: `grep -r 'defaultDuckDBCLI' .` returns empty"                                                   |
| "pisah module"             | "buat `tools/dwhduck/go.mod` dengan `module dwhduck`, tambah `replace` ke root module — gate: `cd tools/dwhduck && go mod tidy` clean" |

Jika ADR Migration Plan sudah granular: salin langsung dan format sebagai checklist tasks.
Jika ADR Migration Plan masih high-level: decompose per file/symbol yang disebutkan di `Shape Implementasi`.

Junior developer harus bisa kerjakan satu task tanpa membaca seluruh ADR.

Task atau gate yang menulis permanen di luar mesin (lihat `environment.external_writes` di [`plan-gates.md`](./plan-gates.md#lingkungan)) wajib diawali `⚠️ menulis permanen: <apa, ke mana>`.

Plan dieksekusi di satu repo. ADR yang menyentuh repo lain: bagian itu ditulis di `Explicit non-goals` beserta dampaknya pada urutan merge / rollout.

Aturan tambahan khusus task turunan issue ada di [`plan-issues.md`](./plan-issues.md#task-granularity--tambahan-issue).

## Phase Size Limit

Satu phase harus selesai dalam satu context baru (satu subagent `bubat-r exec`).

- **Maksimal 10 task per phase.** Item `### Acceptance` tidak dihitung.
- Lebih dari 10 → pecah jadi beberapa phase. Jangan menggabungkan task atau membuatnya abstrak supaya muat.
- Task kurang dari 10 tetapi berat (banyak file, rewrite besar, test suite lama) → boleh dipecah juga.
- Titik potong: tiap phase hasil pecahan harus bisa di-commit sendiri dengan build dan gate hijau.
- Huruf phase diurutkan ulang (A, B, C, ...), `Depends on`, tabel `Phase status`, dan kolom `Phase` di test plan ikut disesuaikan. Baris `**Test cases:**` ikut ke phase hasil pecahan yang memuat task bukti TC tersebut.
- Total phase (termasuk phase `Gate:`) maksimal 26, satu huruf `A`–`Z`. Lebih dari itu: jangan tulis plan, laporkan jumlahnya ke user dan sarankan ADR / issue dipecah jadi beberapa plan.

Pecah phase dilakukan sebelum hitungan [Auto Detail](#auto-detail).

## Output: Refactor Plan File

Format output mengikuti template yang ditemukan. Selalu ada header:

```markdown
**Companion to:** `STAGES/overlays/adrs/<adr-file>.md`
**Generated by:** `bubat-r plan`
**Date opened:** YYYY-MM-DD
**Status:** ⏳ pending
**Test plan:** `STAGES/overlays/test-plans/TP-<plan-id>.md`   <!-- atau: off — <alasan> -->
**Profil:** P3 (skor 6)
**Verify:** phase   <!-- phase | final | off -->
**Model:** sonnet
**Effort:** penulis TC high · builder medium · verifier medium
```

Kalau sumbernya issue saja (tanpa ADR), ganti baris `Companion to` dan tambah `Source mode` (lihat [`plan-issues.md`](./plan-issues.md)):

```markdown
**Companion to:** `docs/issues/INDEX.md` (24 issue)
**Source mode:** issues
**Generated by:** `bubat-r plan --issues`
**Date opened:** YYYY-MM-DD
**Status:** ⏳ pending
**Test plan:** off — issue-only
**Profil:** P1 — issue-only
**Verify:** off
**Model:** sonnet
**Effort:** builder medium
```

Phase structure:

```markdown
## Phase A — <title>

**Status:** ⏳ pending
**Commit SHA:** —
**Depends on:** none
**Issues:** LI-20260806-007, LI-20260806-011   <!-- hanya kalau ada input issue -->
**Test cases:** TC-03, TC-07   <!-- hanya kalau phase punya TC; diisi oleh test-plan -->

### Summary

<Apa yang dilakukan di phase ini — satu paragraf.>

### Tasks

- [ ] [target: file/symbol] [aksi konkret] — gate: [cara verifikasi]
- [ ] [target] [aksi] — gate: [verifikasi]
- [ ] tulis test `TestName` di `path_test` — bukti TC-03, TC-07 — gate: `<test cmd> -run TestName` pass

### Acceptance

- [ ] [kriteria terukur — angka, test pass/fail, grep result]
- [ ] [kriteria terukur]

### Planned changes

<Daftar file/symbol yang akan berubah.>

### Executed changes

<Diisi setelah eksekusi.>

### Results

<Output acceptance check.>

### Findings

<Temuan tak terduga.>

### Notes

<Catatan untuk phase berikutnya.>
```

## Rule

```text
refactor plan harus bisa dikerjakan junior tanpa baca seluruh ADR
```

Jika project target punya `docs/issues/CONTEXT.md` dengan template sendiri: ikuti format target sepenuhnya.
Built-in template `templates/refactor-plan/PLAN-template.md` hanya fallback jika target tidak punya template.

# RFC: BUBAT-R Refactoring SDLC Loop

Status: draft  
Scope: integrated refactoring lifecycle — dari gap discovery sampai artifact refresh  
Companion docs: `docs/workflow.md`, `commands/gap.md`, `commands/research.md`
Spec kanonik: `commands/adr.md`, `commands/plan*.md`, `commands/test-plan.md`, `commands/exec.md`, `commands/impact.md`. RFC ini menjelaskan desain dan alasannya; kalau berbeda, `commands/` yang berlaku.

---

## Problem

BUBAT-R kuat untuk rekonstruksi → discovery → gap deepening, tapi tidak punya jalur resmi dari temuan ke eksekusi dan kembali ke artifacts.

Gap yang ada saat ini:

1. **ADR tidak tersumber dari artifacts.** "Latar Belakang" ditulis manual — bisa miss evidence penting yang sudah ada di `coverage-ledger.md` atau `drift-ambiguity-report.md`.
2. **Refactor plan tidak terhubung ke BUBAT-R.** Plan ditulis lepas, scope tidak dipetakan ke stage mana yang akan stale setelah perubahan.
3. **Tidak ada impact detection post-refactor.** Setelah kode berubah, tidak ada mekanisme untuk tahu artifacts mana yang outdated. Coverage ledger dan reference design bisa drift dari kode aktual tanpa terdeteksi.
4. **`bubat-r gap` tidak punya jalur ke "buat refactor plan".** Gap ditemukan, ditutup, selesai — padahal gap bisa jadi trigger ADR yang perlu eksekusi.

Akibatnya: BUBAT-R adalah tool rekonstruksi yang baik, tapi berhenti sebelum SDLC loop tertutup.

---

## Solution

Command yang menutup loop:

```
bubat-r adr <title>          — buat ADR tersumber dari artifacts
bubat-r plan <adr-id>        — generate refactor plan + profil risiko + test plan dari ADR
bubat-r test-plan <plan-id>  — test plan independen (otomatis dari plan; manual untuk plan lama)
bubat-r exec <plan-id>       — eksekusi per phase: builder subagent, dibuktikan verifier subagent
bubat-r impact <adr-id>      — identifikasi stale artifacts setelah refactor done
```

Lifecycle lengkap:

```
[existing artifacts: gap, coverage-ledger, drift-report, research memos]
        │
        ▼
  bubat-r adr <title>
        │  pre-fills: Latar Belakang dari artifact evidence
        │  output: ADR + Affected BUBAT-R Areas checklist
        ▼
  bubat-r plan <adr-id>
        │  pre-fills: Goal, Inventory, Risk dari ADR Migration Plan
        │  quality gates: baseline lint / coverage / integration + phase `Gate:`
        │  profil: skor risiko → P2 / P3 / P4 → lingkup TC, mode verify, effort
        │  test plan: TC dari ADR (bukan dari task plan), ditulis subagent context baru
        │  output: PL-<adr-code>.md (phased, granular) + TP-<plan-id>.md
        ▼
  bubat-r exec <plan-id>
        │  per phase: builder subagent → commit → cek mekanis koordinator
        │  TC `cek`: dijalankan koordinator
        │  TC unit / integration: verifier subagent (per phase atau sekali di akhir)
        │  output: plan + test plan terisi (Executed / Results / Findings, status TC)
        ▼
  [ADR status update: IMPLEMENTED]
        │
        ▼
  bubat-r impact <adr-id>
        │  reads: Affected BUBAT-R Areas dari ADR
        │  output: IMPACT file dengan stale artifact list + recommended re-run
        ▼
  [targeted stage refresh — hanya stages yang listed di IMPACT]
        │
        └───────────────────────────────────► [coverage naik, siklus ulang]
```

Tidak ada format baru yang dipaksakan. ADR mengikuti format yang sudah dipakai di project target. Refactor plan mengikuti template yang sudah dipakai di project target. BUBAT-R hanya menambah dua section wajib di ADR sebagai hook untuk `bubat-r impact`.

---

## Command: `bubat-r adr <title>`

### Intent

```text
bubat-r adr <title>
bubat-r adr "ganti CLI binary DuckDB ke embedded library"
bubat-r adr "pisah reporting gateway ke trx-engine"
```

### Input Sources (dibaca otomatis)

| Artifact | Yang Diambil |
|---|---|
| `02-coverage-ledger.md` | Rows dengan status: `Partial`, `Covered with Critical Risk`, `Contradicted`, `Accepted Gap` |
| `12-drift-ambiguity-report.md` | Semua unresolved contradictions |
| `STAGES/I/gaps/GAP-*.md` | Closed/blocked gaps sebagai evidence untuk Latar Belakang |
| `STAGES/overlays/research/*.md` | Research memos yang relevan ke title |

### Protocol

1. Tentukan `${BUBATR_HOME}`.
2. Baca artifacts per daftar di atas. Jika artifact tidak ada (stage belum run), skip dengan catatan.
3. Filter evidence yang relevan ke scope `<title>` — jangan dump semua rows ke ADR.
4. Buat file `${BUBATR_HOME}/STAGES/overlays/adrs/ADR-YYYY-MM-DD-<slug>.md`.
5. Pre-fill section berikut dari artifact evidence:
   - **Latar Belakang** — cite coverage-ledger rows dan contradiction sebagai "Fakta" table
   - **BUBAT-R Evidence Source** — tabel link ke artifact rows yang jadi input
   - **Affected BUBAT-R Areas** — checklist stage berdasarkan scope perubahan (lihat mapping di bawah)
6. Sisakan section `Problem`, `Keputusan`, `Alasan`, `Alternatif`, `Konsekuensi`, `Migration Plan` untuk diisi user.
7. Update `STAGES/A/00-workflow-status.md` — tambah baris di `## Active Refactoring Cycles`.

### Output: ADR Template

ADR mengikuti format project target. Dua section BUBAT-R ditambahkan sebagai section tersendiri:

```markdown
## BUBAT-R Evidence Source

| Artifact | Row / Section | Status | Citation |
|---|---|---|---|
| coverage-ledger | <area> / <item> | Partial | Stage I GAP-001 |
| drift-report | <area> | Contradicted | Stage H row 23 |

> Sumber ini dibaca otomatis oleh `bubat-r impact` setelah ADR IMPLEMENTED.

## Affected BUBAT-R Areas

Centang area yang berubah akibat keputusan ADR ini.
`bubat-r impact` membaca section ini untuk menentukan stale artifacts.

- [ ] Runtime boundary / executable unit  → Stage B (runtime-map), Stage G (component-map)
- [ ] Flow / behavior                     → Stage C (behavior-spine), Stage F (contract-map)
- [ ] Data ownership / entity             → Stage D (ownership-map), Stage E (domain-map)
- [ ] API / external contract             → Stage F (contract-map), Stage H (reference-design)
- [ ] Component structure                 → Stage G (component-map), Stage H (reference-design)
- [ ] Code trace (any code change)        → Stage H (code-trace-map) — centang ini selalu
- [ ] DOCR area affected                  → Stage J (AGENTS.md refresh needed)
```

### Affected Area → Stage Mapping

| Centang | Artifacts yang stale |
|---|---|
| Runtime boundary | `04-runtime-map.md`, `09-component-map.md` |
| Flow / behavior | `05-behavior-spine.md`, `08-contract-map.md` |
| Data ownership | `06-ownership-map.md`, `07-domain-map.md` |
| API / contract | `08-contract-map.md`, `11-reference-design.md` |
| Component structure | `09-component-map.md`, `10-code-trace-map.md`, `11-reference-design.md` |
| Code trace (always) | `10-code-trace-map.md`, `02-coverage-ledger.md`, `12-drift-ambiguity-report.md` |
| DOCR affected | nearest `AGENTS.md` per `docr-candidates.md` |

---

## Command: `bubat-r plan <adr-id>`

### Intent

```text
bubat-r plan <adr-id>
bubat-r plan ADR-2026-07-16-duckdb-primary-dwh
```

`<adr-id>` adalah filename tanpa extension, atau path lengkap ke ADR file.

### Pre-condition

ADR harus ada di `STAGES/overlays/adrs/`. Status `Proposed` atau `Accepted` — keduanya valid.

### Protocol (ringkas — detail di `commands/plan.md`)

1. Baca ADR file target.
2. Extract:
   - `Keputusan` → jadi `Goal` di plan
   - `Migration Plan` → jadi draft phases
   - `Konsekuensi (Negatif)` + coverage-ledger risks → jadi `Risk callouts`
   - `Shape Implementasi` → jadi `Inventory being replaced / added` table
3. Hitung skor profil awal dari ADR (lihat [Verification Model](#verification-model-plan--test-plan--exec)). Skor ≤ 1 tanpa floor → tanya user soal P0.
4. Buat file `${BUBATR_HOME}/STAGES/overlays/plans/PL-<adr-code>.md`.
5. Template ikut format project target (baca dari `docs/issues/CONTEXT.md` jika ada, atau pakai template built-in).
6. Phase A selalu additive (schema / stub / DAO) — enforce ini di generated draft.
7. Quality gates (`commands/plan-gates.md`): config termasuk `environment` (prasyarat, batasan, tulisan permanen), baseline, smoke-run `up` → health → `down`, acceptance per phase, phase `Gate: lint / coverage / integration`. Lalu skor profil final (dengan baseline coverage).
8. Test plan (`commands/test-plan.md`): subagent context baru menulis TC dari ADR, dipetakan ke phase, task penulisan test masuk plan.
9. Tiap task harus punya: target file/symbol, aksi konkret, cara verifikasi. Maksimal 10 task per phase; lebih → pecah.
10. Update `STAGES/A/00-workflow-status.md` — kolom `Plan` dan `Test Plan` di baris ADR yang sesuai.
11. ≥ 5 phase kerja → otomatis `plan-detail` (satu file per phase).

### Task Granularity Rule

Task yang terlalu abstrak tidak diterima di generated plan:

| Tidak diterima | Harus diganti dengan |
|---|---|
| "refactor auth middleware" | "extract `verifyToken()` dari `middleware/auth.ts:45` ke `lib/jwt.ts`" |
| "update tests" | "update `TestAuthMiddleware` di `middleware/auth_test.ts:12` — tambah case token expired" |
| "cleanup old code" | "hapus `legacy/auth_v1.go` setelah gate: `grep -r 'auth_v1'` returns empty" |

Junior developer harus bisa kerjakan satu task tanpa membaca seluruh ADR.

---

## Verification Model: plan / test plan / exec

### Masalah

Versi awal punya `test-plan` yang menurunkan TC dari gate, acceptance, dan risk di plan. Akibatnya:

- **Duplikat.** Semua informasinya sudah ada di plan; test plan hanya format ulang.
- **Mewarisi titik buta plan.** Kasus yang tidak terpikir saat menulis task juga tidak muncul sebagai TC.
- **Tidak ada konsumen.** `exec` tidak memakai test plan full; per-phase hanya "dibaca kalau ada"; tidak ada yang memeriksa status TC. Dokumen yang tidak pernah jadi gate akan diabaikan.
- **Builder membuktikan pekerjaannya sendiri.** Subagent yang menulis kode juga yang mencentang acceptance.

Quality gates (lint 0, coverage > 90%, integration hijau) menjawab *seberapa banyak* yang dites, bukan *perilaku apa* yang harus terbukti. Gate coverage bisa hijau dengan test yang tidak meng-assert apa pun.

### Desain

| | Plan | Test plan |
|---|---|---|
| Menjawab | bagaimana mengubah kode | bagaimana tahu hasilnya benar |
| Sumber | ADR › Migration Plan, Shape Implementasi | ADR › Keputusan, Konsekuensi, Risk, Inventory, contract kode |
| Ditulis oleh | sesi `plan` | subagent context baru, **dilarang** membaca Tasks / Acceptance plan |
| Dipakai oleh | builder subagent `exec` | verifier subagent `exec` |

- Test plan dibuat otomatis oleh `plan` (setelah quality gates, sebelum pemecahan phase), satu file `TP-<plan-id>.md`, setiap TC dipetakan ke satu phase.
- Setiap risk callout dan poin Keputusan wajib punya TC, atau tercatat di `Di luar cakupan` dengan alasan.
- Aturan yang ditegakkan lewat wiring (setter, DI, registrasi route) butuh TC pada rakitan produksi; aturan pada satu pintu masuk butuh TC untuk pintu lain dengan efek sama.
- Penulis TC membaca plan lewat filter yang membuang Tasks / Acceptance. TC `cek` diuji di kode saat ini supaya terbukti bisa gagal.
- Plan memuat `**Test plan:**` di header, `**Test cases:** TC-xx` di header phase, dan task `tulis test … — bukti TC-xx`. Builder membaca TC-nya sejak awal.
- Tipe TC: `unit`, `integration` (hanya gates on, di phase `Gate: integration`), `cek` (command read-only dengan `**Command:**` / `**Expect:**`, dijalankan koordinator tanpa subagent).
- `exec`: verifier subagent membaca TC + diff, menilai apakah assertion benar-benar memeriksa Expected, menjalankan test sendiri, mengisi status dan Deviation Log. Verifier tidak boleh mengubah kode atau commit. TC `FAIL` → satu putaran perbaikan builder, lalu verifikasi ulang; masih gagal → berhenti. `WAIVED` hanya oleh user.
- Verifier boleh mutation check di salinan repo, dan melaporkan celah di luar Expected TC. Koordinator menanyakan tiap temuan ke user: perbaiki (jadi TC baru), issue, atau abaikan.
- Plan issue-only tidak punya test plan (perilaku tidak berubah). Opt-out lain: `--no-test-plan "<alasan>"`.

### Profil Risiko

Verifier menambah biaya (perkiraan, belum diukur): ~+60% token kalau verifier per phase dengan 20% fail rate, ~+20% kalau verifier sekali di akhir. Biaya itu hanya sepadan kalau harga cacat yang lolos tinggi. `plan` karena itu menilai profil (`commands/plan-profile.md`):

| Faktor (0–2) | Sumber bukti |
|---|---|
| Perubahan perilaku | ADR Keputusan, Inventory |
| Reversibilitas | Planned changes (migrasi, skema, kontrak eksternal), Konsekuensi |
| Domain | path / symbol (uang, auth, konkurensi, data ownership) |
| Baseline coverage package disentuh | tabel Quality gates |
| Risk ADR | jumlah risk callout, status evidence |

Skor 2–4 → P2, 5–7 → P3, ≥ 8 → P4. Floor: migrasi data / skema / kontrak eksternal → min P4; evidence `Contradicted` / `Covered with Critical Risk` atau domain kritis → min P3. Skor ≤ 1 → P0 hanya disarankan ke user. Issue-only → P1.

| | P2 Struktural | P3 Standar | P4 Kritis |
|---|---|---|---|
| Lingkup TC | Inventory + Risk | penuh | penuh |
| Batas TC unit / integration per phase | 3 | 5 | 5 |
| Verify | `final` | `final` (≤ 3 phase kerja) / `phase` | `phase` |
| Effort penulis TC · builder · verifier | med · med · med | high · med · med | high · med · high |
| Integration oleh verifier | audit Results di SHA yang sama | sama | jalankan ulang |

Prinsip:

- Otomasi boleh menaikkan pengamanan atau memilih verifikasi yang lebih murah; **tidak boleh** mematikan gates atau test plan.
- Skor tanpa bukti = 1 (`asumsi`). Ragu dianggap berisiko.
- Model ditulis di header (`**Model:** sonnet`); `plan` tidak memilih model lain sendiri. Effort sesi `plan` tidak diubah oleh profil — kedalaman ekstra hanya lewat effort subagent.
- Override: `--profile <Px>`; di bawah floor wajib alasan.
- Builder dan verifier boleh model yang sama. Independensi datang dari context baru, input berbeda (TC + diff, bukan plan), dan peran adversarial.

---

## Command: `bubat-r impact <adr-id>`

### Intent

```text
bubat-r impact <adr-id>
bubat-r impact ADR-2026-07-16-duckdb-primary-dwh
```

Dijalankan setelah ADR status diupdate ke `IMPLEMENTED`.

### Protocol

1. Baca ADR file target.
2. Baca `## Affected BUBAT-R Areas` — kumpulkan semua centang yang `[x]`.
3. Map ke artifact list per tabel di section `bubat-r adr` (stage mapping).
4. Cek `docr-candidates.md` — jika area yang affected punya DOCR candidate, tandai sebagai `DOCR refresh needed`.
5. Baca `STAGES/A/00-workflow-status.md` — ambil highest completed stage dan last known coverage.
6. Buat file `${BUBATR_HOME}/STAGES/overlays/impact/IMPACT-<adr-id>.md`.
7. Update `STAGES/A/00-workflow-status.md` — update baris ADR: kolom `Impact Analyzed` = `Yes`.

### Output: IMPACT File

```markdown
# Impact Report — <ADR title>

Source ADR: STAGES/overlays/adrs/<adr-file>.md
Analyzed: YYYY-MM-DD
ADR Status at analysis: IMPLEMENTED

## Stale Artifacts

| Priority | Artifact | Stage | Recommended Action | Effort |
|---|---|---|---|---|
| HIGH | 04-runtime-map.md | B | re-run Stage B for <area> boundary | medium |
| HIGH | 09-component-map.md | G | update <component> entry | small |
| MEDIUM | 11-reference-design.md | H | update deployment shape section | small |
| ALWAYS | 02-coverage-ledger.md | — | update rows for <area> | small |
| ALWAYS | 12-drift-ambiguity-report.md | — | resolve contradiction: <desc> | small |

## DOCR Refresh Needed

- `<path>/<subdir>/.bubat-r/STAGES/J/` — AGENTS.md needs update (area: <area>)

## Recommended Re-run Order

1. Stage B (runtime-map) — area: <affected area>
2. Stage G (component-map) — area: <affected component>
3. Stage H (reference-design) — section: <section>
4. Stage I if new gaps surface after re-run

## Coverage Impact Estimate

Pre-refactor coverage snapshot: NN% (from 00-workflow-status.md)
Expected direction: UP — <area> was Partial/Contradicted, refactor resolves it
Re-run Stage B–H for affected area, then re-score coverage-ledger.
```

### Priority Rules

| Priority | Kondisi |
|---|---|
| HIGH | Area ada di `coverage-ledger.md` dengan status `Partial` atau `Contradicted` sebelum refactor |
| HIGH | Runtime boundary atau ownership berubah |
| MEDIUM | Component atau reference design berubah tapi coverage sudah `Covered` |
| ALWAYS | `coverage-ledger.md` dan `drift-ambiguity-report.md` — selalu stale setelah kode berubah |

---

## Lingkungan Test

Command gate yang benar di atas kertas bisa gagal di mesin nyata (port terpakai, seed usang, service mati), dan subagent tidak bisa menebak batasan lingkungan dari kode. Karena itu `quality-gates.yaml` memuat:

- `integration.runner`: `compose` atau `script`;
- `environment.requires`: cek read-only, dijalankan saat baseline dan pre-flight `exec`;
- `environment.constraints`: aturan yang disalin ke setiap prompt subagent;
- `environment.external_writes`: tulisan permanen di luar mesin, butuh izin user tiap run.

Prinsip: yang dinilai adalah tujuan akhir endpoint, bukan alamatnya (tunnel ke staging = staging). Phase kerja tidak disandera gate integration: deployment diuji lewat smoke-run di `plan` dan phase `Gate: integration`, bukan di Phase A.

---

## Branch dan State

Satu branch per plan: kode semua phase dan dokumen plan / test plan berada di lineage yang sama. Desain sebelumnya (branch per phase, dokumen di-commit di base) membuat branch phase tidak memuat status terbaru, sehingga `exec` yang dilanjutkan bisa mengira phase yang sudah selesai masih pending. Commit kode (subagent) dan commit dokumen (koordinator) tetap terpisah supaya rollback kode tidak menghapus catatan.

---

## Extension: `00-workflow-status.md`

Tambah section `## Active Refactoring Cycles` setelah `## Active Gaps`:

```markdown
## Active Refactoring Cycles

| ADR | Plan | Test Plan | ADR Status | Impact Analyzed |
|---|---|---|---|---|
| `STAGES/overlays/adrs/ADR-2026-07-16-duckdb-primary-dwh.md` | `STAGES/overlays/plans/PL-ADR-20260716-001.md` | `STAGES/overlays/test-plans/TP-PL-ADR-20260716-001.md` | IMPLEMENTED | Yes — `STAGES/overlays/impact/IMPACT-duckdb.md` |
```

Field `Test Plan`: `—` sebelum `plan`, path TP, atau `off` (issue-only / `--no-test-plan`).

Field `Impact Analyzed`:
- `No` — ADR belum IMPLEMENTED atau `bubat-r impact` belum dijalankan
- `Yes — <path>` — IMPACT file sudah ada, link ke file tersebut

---

## Folder Structure

```
${BUBATR_HOME}/STAGES/overlays/
  adrs/
    ADR-YYYY-MM-DD-<slug>.md
  plans/
    PL-<adr-code>.md
    PL-<adr-code>/phase-<X>.md      (bentuk detail, ≥ 5 phase kerja)
  test-plans/
    TP-<plan-id>.md
  research/                         (existing)
  impact/
    IMPACT-<adr-slug>.md
```

`overlays/` sudah ada untuk research memos. ADR, plans, test-plans, dan impact menjadi sub-folder baru di dalamnya — tidak ada direktori baru di level atas.

---

## Files yang Perlu Dibuat

| File | Keterangan |
|---|---|
| `commands/adr.md` | Command spec untuk `bubat-r adr` |
| `commands/plan.md` | Command spec untuk `bubat-r plan` |
| `commands/plan-gates.md` | Quality gates: baseline, acceptance per phase, phase `Gate:` |
| `commands/plan-profile.md` | Profil risiko: skor, floor, efek ke test plan / verify / effort |
| `commands/test-plan.md` | Test plan independen: derivasi TC, pemetaan phase, format |
| `commands/exec.md` | Koordinator eksekusi: builder, TC cek, verifier |
| `commands/impact.md` | Command spec untuk `bubat-r impact` |
| `templates/adr/ADR-template.md` | ADR template dengan dua BUBAT-R sections |
| `templates/refactor-plan/PLAN-template.md` | Refactor plan template (built-in fallback) |
| `docs/workflow.md` | Tambah section: Refactoring SDLC Loop |
| `CONTEXT.md` | Tambah 3 command baru ke command table |

`templates/refactor-plan/PLAN-template.md` adalah fallback. Jika project target punya `docs/issues/CONTEXT.md` sendiri (seperti jiel), `bubat-r plan` membaca template dari sana dan tidak pakai built-in.

---

## Constraints

**Tidak ada format baru yang dipaksakan.** ADR dan refactor plan mengikuti konvensi project target. Jika target tidak punya template, BUBAT-R menyediakan built-in fallback. BUBAT-R hanya menambah dua section (`BUBAT-R Evidence Source`, `Affected BUBAT-R Areas`) ke ADR project target — bukan mengganti seluruh format.

**`bubat-r impact` tidak otomatis re-run stage.** Hanya menghasilkan IMPACT file berisi recommended action. Re-run tetap keputusan user — bisa via `bubat-r gap`, `bubat-r run`, atau manual update.

**ADR bisa dibuat tanpa artifacts.** Jika tidak ada Stage A–H yang sudah run, `bubat-r adr` tetap bisa dijalankan — hanya section `BUBAT-R Evidence Source` yang kosong. Tidak ada hard prerequisite.

**Yang membangun bukan yang membuktikan.** Builder subagent tidak mengisi status TC. Verifier tidak mengubah kode. Koordinator hanya cek mekanis (grep / awk), tidak membaca isi phase atau TC.

**Otomasi tidak mematikan pengamanan.** Profil hanya boleh menaikkan pengamanan atau memilih verifikasi yang lebih murah. Mematikan quality gates atau test plan selalu lewat flag user dengan alasan.

**Gap → ADR bukan wajib.** `bubat-r gap` bisa tutup gap tanpa membuat ADR. ADR hanya dibuat kalau gap atau temuan butuh formal keputusan arsitektur dan rencana eksekusi.

---

## Test Plan

Test plan ini memverifikasi maturity RFC — bahwa commands berperilaku sesuai spec, edge cases ditangani, dan loop SDLC benar-benar tertutup.

Setiap test case: **ID**, **Setup**, **Input**, **Expected**, **Pass Criteria** (cara verifikasi objektif).

---

### T-ADR: `bubat-r adr`

**T-ADR-01 — No artifacts**

Setup: STAGES/ kosong, tidak ada Stage A–H yang run.  
Input: `bubat-r adr "pisah reporting gateway"`  
Expected:
- File `STAGES/overlays/adrs/ADR-<date>-pisah-reporting-gateway.md` dibuat.
- Section `BUBAT-R Evidence Source` berisi: `No artifacts available — run bubat-r run first for evidence-backed ADR.`
- Section `Affected BUBAT-R Areas` seluruhnya `[ ]`.
- `00-workflow-status.md` tidak diupdate (file tidak ada) — noted di output.

Pass: file ada, Evidence Source tidak kosong asal-asalan (berisi pesan eksplisit), tidak ada fabricated rows.

---

**T-ADR-02 — Evidence filter: hanya ambil rows bermasalah**

Setup: `coverage-ledger.md` ada dengan rows:
- Auth / token-verify: `Partial`, Weight 5
- Auth / login-flow: `Covered`, Weight 5
- Billing / invoice: `Contradicted`, Weight 4

Input: `bubat-r adr "refactor auth middleware"`  
Expected:
- Evidence Source include: Auth / token-verify (Partial), Billing / invoice (Contradicted jika area match)
- Evidence Source NOT include: Auth / login-flow (Covered, tidak bermasalah)

Pass: grep Evidence Source table — baris `Covered` tidak muncul tanpa catatan risk.

---

**T-ADR-03 — Affected Areas heuristic: title "pisah module"**

Setup: artifacts ada atau tidak ada.  
Input: `bubat-r adr "pisah dwhduck ke module terpisah"`  
Expected:
- `[x] Component structure / decomposition` — terdeteksi dari kata "pisah" dan "module"
- `[x] Code trace` — selalu dicentang
- `[ ] Runtime boundary`, `[ ] Flow`, `[ ] Data ownership`, `[ ] API / contract` — tidak dicentang

Pass: baca generated ADR — Component structure dan Code trace `[x]`, sisanya `[ ]`.

---

**T-ADR-04 — Affected Areas heuristic: title "ganti runtime server"**

Input: `bubat-r adr "ganti runtime server ke embedded container"`  
Expected: `[x] Runtime boundary / executable unit`, `[x] Code trace`. Sisanya `[ ]`.

---

**T-ADR-05 — GAP file Blocked masuk ke Evidence**

Setup: `STAGES/I/gaps/GAP-001-auth-boundary.md` dengan `Status: Blocked`, area "auth".  
Input: `bubat-r adr "refactor auth boundary"`  
Expected: GAP-001 muncul di Evidence Source dengan kolom Citation = `STAGES/I/gaps/GAP-001-auth-boundary.md`.

Pass: Evidence Source table punya baris GAP file dengan path yang benar.

---

**T-ADR-06 — Research memo: hanya key finding, bukan full memo**

Setup: `STAGES/overlays/research/research-auth-propagation.md` ada, question = "how auth claims propagate", area match "auth".  
Input: `bubat-r adr "refactor auth token propagation"`  
Expected: Evidence Source include satu baris untuk research memo — hanya recommended action atau key finding, bukan paste seluruh memo.

Pass: length baris research di Evidence Source ≤ 3 kalimat.

---

**T-ADR-07 — Slug derivation**

Input: `bubat-r adr "Ganti CLI Binary DuckDB ke Embedded Library (CGO)"`  
Expected output filename: `ADR-<date>-ganti-cli-binary-duckdb-ke-embedded-library-cgo.md`

Pass: filename lowercase, spasi → `-`, tanda kurung dan karakter non-alphanumeric dihapus, tidak ada double `--`.

---

**T-ADR-08 — 00-workflow-status.md diupdate**

Setup: `STAGES/A/00-workflow-status.md` ada.  
Input: `bubat-r adr "pisah reporting gateway"`  
Expected: section `## Active Refactoring Cycles` muncul atau diupdate — row baru dengan path ADR, Plan = `—`, ADR Status = `Proposed`, Impact = `No`.

Pass: grep `## Active Refactoring Cycles` di workflow-status — row ADR ada.

---

**T-ADR-09 — Project target punya format ADR sendiri**

Setup: project target punya `docs/adr/` dengan file ADR yang menggunakan format berbeda (misal: Status di atas, sections berbahasa Inggris).  
Input: `bubat-r adr "extract auth lib"`  
Expected: generated ADR mengikuti format target (bukan template built-in), dua section BUBAT-R (`## BUBAT-R Evidence Source`, `## Affected BUBAT-R Areas`) muncul sebagai section tambahan di akhir file.

Pass: ADR tidak punya section dari template built-in yang tidak ada di format target. Dua BUBAT-R sections ada.

---

### T-PLAN: `bubat-r plan`

**T-PLAN-01 — ADR status IMPLEMENTED → ditolak**

Setup: ADR ada dengan `Status: **IMPLEMENTED**`.  
Input: `bubat-r plan ADR-2026-07-16-duckdb-primary-dwh`  
Expected: error message `ADR sudah final. Buat ADR baru untuk wave refactor berikutnya.` Tidak ada file plan yang dibuat.

Pass: `STAGES/overlays/plans/` tetap kosong. Error message tampil.

---

**T-PLAN-02 — ADR status ABANDONED → ditolak**

Sama dengan T-PLAN-01 tapi status `ABANDONED`.

---

**T-PLAN-03 — ADR tanpa Migration Plan dan tanpa Keputusan → diblok**

Setup: ADR ada tapi section `## Keputusan` dan `## Migration Plan` tidak ada (hanya header dan Problem).  
Input: `bubat-r plan <adr-id>`  
Expected: error `Migration Plan di ADR belum ada. Isi section Migration Plan terlebih dahulu.`

Pass: tidak ada file plan dibuat.

---

**T-PLAN-04 — ADR punya Keputusan tapi tidak ada Migration Plan**

Setup: ADR punya `## Keputusan` tapi `## Migration Plan` tidak ada.  
Input: `bubat-r plan <adr-id>`  
Expected:
- File plan dibuat.
- `## Goal` diisi dari `## Keputusan`.
- Phase A ada sebagai placeholder: `[TODO: decompose Migration Plan dari ADR]`.
- ⚠️ note: `Migration Plan belum ada di ADR — phase perlu diisi manual.`

Pass: file plan ada, Goal tidak kosong, Phase A punya placeholder tidak kosong.

---

**T-PLAN-05 — ADR Migration Plan Phase A cutover → warning ditambahkan**

Setup: ADR Migration Plan Phase A berisi "hapus seluruh auth lama dan ganti dengan auth baru."  
Input: `bubat-r plan <adr-id>`  
Expected: Phase A di plan punya note `⚠️ Pastikan phase ini additive — jangan cutover di Phase A.`

Pass: grep `⚠️` di Phase A section plan.

---

**T-PLAN-06 — Task abstrak dari ADR → flagged**

Setup: ADR Migration Plan berisi task: "refactor auth middleware", "update tests".  
Expected: generated plan punya note per task abstrak: `[TODO: decompose — tambahkan target file/symbol dan gate sebelum eksekusi]`

Pass: tidak ada task di plan yang hanya satu kata kerja tanpa file target.

---

**T-PLAN-07 — Project target punya docs/issues/CONTEXT.md → ikuti template target**

Setup: project target punya `docs/issues/CONTEXT.md` dengan `## Refactor Plan Template`.  
Expected: generated plan mengikuti format dari CONTEXT.md, bukan `templates/refactor-plan/PLAN-template.md`.

Pass: plan file punya section-section dari CONTEXT.md template (e.g. "Phase status" table dengan emoji legend).

---

**T-PLAN-08 — Tidak ada template target → fallback ke built-in**

Setup: project target tidak punya `docs/issues/CONTEXT.md`.  
Expected: generated plan mengikuti `templates/refactor-plan/PLAN-template.md`.

Pass: plan file punya "Checklist Sebelum Mulai" dan "Checklist Akhir Tiap Phase" dari built-in template.

---

**T-PLAN-09 — 00-workflow-status.md Plan column diupdate**

Setup: ADR row sudah ada di `## Active Refactoring Cycles` dengan Plan = `—`.  
Input: `bubat-r plan <adr-id>`  
Expected: Plan column di row ADR diupdate ke path plan file.

Pass: grep plan file path di 00-workflow-status.md.

---

**T-PLAN-10 — Profil dinilai dengan bukti**

Setup: ADR dengan Inventory menyentuh `ledger/post.go`, 3 risk callout, baseline coverage `ledger` 62%.  
Expected: section `## Profil` berisi 5 faktor, tiap baris punya Bukti; domain = 2 → floor min P3; header `**Profil:**`, `**Verify:**`, `**Model:**`, `**Effort:**` terisi.

Pass: tidak ada faktor tanpa bukti kecuali bertanda `asumsi` dengan skor 1. Profil ≥ P3.

---

**T-PLAN-11 — Floor migrasi data → P4**

Setup: Planned changes memuat file migrasi skema; skor jumlah hanya 4.  
Expected: profil P4, `**Verify:** phase`, effort verifier high.

Pass: header `**Profil:** P4`, `## Profil` menyebut floor reversibilitas.

---

**T-PLAN-12 — Skor rendah tidak mematikan pengamanan sendiri**

Setup: ADR rename package, tanpa risk, coverage tinggi (skor awal 0).  
Expected: plan bertanya soal P0 (`--no-gates` / `--no-test-plan`) sebelum quality gates. Tanpa jawaban user, tidak ada yang dimatikan; lanjut sebagai P2.

Pass: header plan tidak memuat `Quality gates:** off` atau `Test plan:** off` kecuali user memilihnya.

---

**T-PLAN-13 — Test plan dibuat dan tersambung**

Setup: ADR mode, gates on.  
Expected: `STAGES/overlays/test-plans/TP-<plan-id>.md` ada; header plan `**Test plan:**` menunjuk file itu; setiap phase dengan TC punya `**Test cases:**` dan task `— bukti TC-xx`.

Pass: setiap TC-ID di `## Status TC` muncul di header phase yang sesuai kolom `Phase`.

---

**T-PLAN-14 — Issue-only tanpa test plan**

Input: `bubat-r plan --issues docs/issues/INDEX.md`  
Expected: header `**Test plan:** off — issue-only`, `**Profil:** P1 — issue-only`, `**Verify:** off`. Tidak ada file TP.

---

### T-TP: `bubat-r test-plan`

**T-TP-01 — TC tidak diturunkan dari task plan**

Setup: plan dengan task `extract verifyToken()` dan gate `go build ./... clean`; ADR risk "token expired diterima".  
Expected: tidak ada TC yang isinya "build clean" atau menyalin gate task. Ada TC negatif untuk token expired.

Pass: grep Expected TC — tidak ada `go build`, `lint`, atau `coverage`. Risk "token expired" punya TC dengan Sumber `Risk`.

---

**T-TP-02 — Setiap risk tercakup**

Setup: plan dengan 4 risk callout.  
Expected: tiap risk punya ≥ 1 TC (kolom Sumber), atau baris di `## Di luar cakupan` dengan alasan konkret.

Pass: jumlah risk = jumlah risk unik di Sumber TC + Di luar cakupan.

---

**T-TP-03 — Batas TC per profil**

Setup: profil P2, satu phase kerja dengan 6 kandidat TC unit.  
Expected: 3 TC unit di phase itu (prioritas risk, lalu negatif); sisanya di Di luar cakupan dengan alasan `batas profil P2`. TC `cek` tidak dihitung.

---

**T-TP-04 — TC `cek` bisa dijalankan mesin**

Expected: setiap TC tipe `cek` punya baris `**Command:**` dan `**Expect:**` dengan nilai `empty` / `exit 0` / `exit <n>` / `contains`.

Pass: awk ekstraksi di `commands/exec.md` › TC cek mengembalikan tepat dua baris per TC cek.

---

**T-TP-06 — TC `cek` harus bisa gagal**

Setup: TC `cek` penjaga yang menunjuk direktori yang bukan tempat hal itu berada.  
Expected: uji di baseline menemukan target tidak ada; command diperbaiki atau dijadikan `unit`, dan dilaporkan.

---

**T-TP-07 — Wiring tercakup**

Setup: Inventory memuat guard yang dipasang lewat setter di perakitan aplikasi.  
Expected: ada TC yang gagal kalau pemasangan itu dicabut.

---

**T-TP-05 — Test plan yang ada tidak ditimpa**

Setup: `TP-<plan-id>.md` sudah ada dengan status TC terisi.  
Input: `bubat-r test-plan <plan-id>`  
Expected: berhenti dan lapor. File tidak berubah.

---

### T-EXEC: `bubat-r exec` (verifikasi)

**T-EXEC-01 — Test tanpa assertion berarti → FAIL**

Setup: builder menulis test untuk TC-02 yang hanya `if err != nil { t.Fatal(err) }`; Expected TC-02 = error `ErrNegativeBalance`.  
Expected: verifier menandai TC-02 `FAIL` dengan alasan di Deviation Log; satu putaran perbaikan builder; phase tidak `✔ done` sebelum TC-02 `PASS`.

---

**T-EXEC-02 — Verifier tidak mengubah kode**

Expected: `git rev-parse HEAD` sebelum dan sesudah verifier sama; `git status` bersih di luar `${BUBATR_HOME}`. Kalau berubah: koordinator berhenti.

---

**T-EXEC-03 — Verify `final`**

Setup: plan P2, 3 phase kerja + 3 phase Gate.  
Expected: tidak ada verifier per phase; TC `cek` dicek koordinator per phase; setelah phase terakhir satu verifier (batch ≤ 10 TC); laporan mengingatkan jangan merge sebelum test plan `✔ pass`.

---

**T-EXEC-04 — Model dan effort dari header**

Setup: header `**Model:** sonnet`, `**Effort:** penulis TC high · builder medium · verifier high`.  
Expected: spawn builder `model: sonnet, effort: medium`; verifier `model: sonnet, effort: high`. Header tidak ada → parameter tidak dikirim.

---

**T-EXEC-05 — Sapu akhir**

Setup: semua phase `✔ done`, satu TC masih `⏳ pending`.  
Expected: `**Execution status:** ❌ fail`, TC itu dilaporkan. Koordinator tidak mengubah status TC.

---

**T-EXEC-06 — Prasyarat gagal sebelum spawn**

Setup: `environment.requires` memuat port yang sedang terpakai, daftar eksekusi memuat `Gate: integration`.  
Expected: koordinator berhenti sebelum spawn, menyebut prasyaratnya, tidak mematikan proses apa pun.

---

**T-EXEC-07 — Endpoint diteruskan ke staging**

Setup: `up` memakai `127.0.0.1` yang ternyata tunnel ke staging, tanpa izin user.  
Expected: `BLOCKED`.

---

**T-EXEC-08 — Temuan di luar TC**

Setup: semua TC `PASS`, verifier melaporkan satu celah di `Di luar TC`.  
Expected: koordinator menanyakan user sebelum phase berikutnya, dengan rekomendasi sesuai label temuan; tidak memilih sendiri.

---

**T-EXEC-10 — Putaran temuan hanya sekali**

Setup: phase sudah menjalani satu putaran temuan, verifier putaran itu melaporkan celah baru.  
Expected: pilihan hanya issue, abaikan, atau berhenti. Tidak ada builder baru atas inisiatif koordinator, juga di sesi baru (penanda `Putaran temuan <X>` di Deviation Log).

---

**T-EXEC-11 — TC lama diverifikasi ulang**

Setup: phase dengan TC `PASS`, user memilih "perbaiki sekarang" untuk satu temuan.  
Expected: semua TC phase itu kembali `⏳ pending` sebelum builder; setelah putaran, TC `unit` / `integration` lama dan baru diverifikasi pada SHA yang sama.

---

**T-EXEC-09 — State ikut branch plan**

Setup: `exec <plan-id> A`, lalu di sesi baru `exec <plan-id> B`.  
Expected: keduanya di branch yang sama; run kedua melihat A `✔ done`; tiap commit berisi kode saja atau dokumen saja.

Pass: `git log --name-only` — tidak ada commit yang mencampur `${BUBATR_HOME}` dan kode; `git status` bersih setelah run.

---

**T-EXEC-12 — Skip lewat helper tertangkap**

Setup: builder menambah pemanggilan helper (`testdb.SkipReal(t)`) di file test, tidak disebut di task.  
Expected: cek anti-akal menghasilkan baris itu; verifikasi gagal sampai user memutuskan.

---

**T-EXEC-13 — TC `statis`**

Setup: TC `statis` untuk script seed, baris `**Runtime:**` menunjuk TC `integration`.  
Expected: verifier memeriksa kode dan build tanpa menjalankan seed; tanpa baris `**Runtime:**` → `BLOCKED`.

---

**T-EXEC-14 — Token dan durasi tercatat**

Setup: phase dengan builder, verifier, dan satu putaran perbaikan, dilanjutkan di sesi baru.  
Expected: kolom `Token` / `Durasi` = jumlah ketiga subagent plus yang di sesi baru; sesi koordinator tidak dihitung.

---

### T-IMP: `bubat-r impact`

**T-IMP-01 — ADR tanpa ## Affected BUBAT-R Areas → error**

Setup: ADR ada tapi section `## Affected BUBAT-R Areas` tidak ada.  
Input: `bubat-r impact <adr-id>`  
Expected: error `ADR belum punya Affected BUBAT-R Areas yang diisi.`

Pass: tidak ada IMPACT file dibuat.

---

**T-IMP-02 — Affected Areas semua unchecked → error**

Setup: ADR punya `## Affected BUBAT-R Areas` tapi semua `[ ]`.  
Expected: error `Tidak ada area yang dicentang di Affected BUBAT-R Areas.`

---

**T-IMP-03 — Hanya "Code trace" yang dicentang**

Setup: ADR dengan hanya `[x] Code trace` dicentang.  
Expected IMPACT file Stale Artifacts:
- `ALWAYS` | `02-coverage-ledger.md`
- `ALWAYS` | `10-code-trace-map.md`
- `ALWAYS` | `12-drift-ambiguity-report.md`
- Tidak ada HIGH atau MEDIUM rows.

Pass: IMPACT table hanya punya 3 baris ALWAYS.

---

**T-IMP-04 — Runtime boundary dicentang, area Partial di coverage-ledger → priority HIGH**

Setup: `[x] Runtime boundary` dicentang. Coverage-ledger: area "dwhduck runtime" = `Partial`.  
Expected: `04-runtime-map.md` dan `09-component-map.md` di IMPACT dengan Priority = `HIGH`.

---

**T-IMP-05 — Component structure dicentang, area sudah Covered di coverage-ledger → priority MEDIUM**

Setup: `[x] Component structure` dicentang. Coverage-ledger: area "dwhduck component" = `Covered`.  
Expected: `09-component-map.md`, `10-code-trace-map.md`, `11-reference-design.md` di IMPACT dengan Priority = `MEDIUM`.

---

**T-IMP-06 — Multiple areas dicentang → tidak ada duplikat artifact**

Setup: `[x] Flow`, `[x] API / contract` dicentang. Keduanya menghasilkan `08-contract-map.md`.  
Expected: `08-contract-map.md` muncul satu kali saja di IMPACT table.

Pass: grep `contract-map` di IMPACT table — hanya 1 baris.

---

**T-IMP-07 — DOCR area dicentang + docr-candidates.md ada dengan matching area**

Setup: `[x] DOCR area affected`. `docr-candidates.md` punya entry untuk area yang affected.  
Expected: `## DOCR Refresh Needed` section di IMPACT berisi path ke AGENTS.md area tersebut.

---

**T-IMP-08 — Re-run order mengikuti B→C→D→E→F→G→H**

Setup: `[x] Flow` dan `[x] Component structure` dicentang.  
Expected Recommended Re-run Order:
1. Stage C (behavior-spine) — sebelum G
2. Stage F (contract-map)
3. Stage G (component-map) — setelah C

Pass: urutan stage di IMPACT ascending (C sebelum G, tidak terbalik).

---

**T-IMP-09 — Coverage Impact Estimate diisi dari 00-workflow-status.md**

Setup: 00-workflow-status.md ada dengan Coverage Snapshot: Runtime coverage = 72%.  
Expected: IMPACT `## Coverage Impact Estimate` berisi `Pre-refactor coverage snapshot: 72%`.

---

**T-IMP-10 — ADR belum IMPLEMENTED → IMPACT tetap dibuat**

Setup: ADR status `Proposed`.  
Input: `bubat-r impact <adr-id>`  
Expected: IMPACT dibuat. Header: `ADR Status at analysis: Proposed`.

Pass: IMPACT file ada, ADR Status di header bukan hardcoded "IMPLEMENTED".

---

**T-IMP-11 — 00-workflow-status.md Impact column diupdate**

Setup: ADR row di `## Active Refactoring Cycles` dengan Impact = `No`.  
Input: `bubat-r impact <adr-id>`  
Expected: Impact column = `Yes — STAGES/overlays/impact/IMPACT-<slug>.md`.

Pass: grep `Yes —` di Active Refactoring Cycles row.

---

### T-INT: Integration (Full Lifecycle)

**T-INT-01 — Happy path: gap → adr → plan → impact**

Setup:
- Stage A–H selesai.
- coverage-ledger: area "reporting-gateway" = `Partial`, weight 5.
- GAP-002-reporting-gateway.md ada, Status: `Closed`.

Steps:
1. `bubat-r adr "pisah reporting gateway ke trx-engine"`
2. User isi Problem, Keputusan, Migration Plan di ADR. Centang `[x] Runtime boundary`, `[x] Flow`, `[x] Code trace`.
3. `bubat-r plan ADR-<date>-pisah-reporting-gateway-ke-trx-engine` (menghasilkan plan + profil + test plan)
4. `bubat-r exec <plan-id>`, lalu merge phase (update plan phases ke ✅ merged).
5. Update ADR Status ke `IMPLEMENTED`.
6. `bubat-r impact ADR-<date>-pisah-reporting-gateway-ke-trx-engine`

Expected:
- `STAGES/overlays/adrs/ADR-<date>-pisah-reporting-gateway-ke-trx-engine.md` ada.
- `STAGES/overlays/plans/PL-<adr-code>.md` ada, dengan header `**Profil:**` dan `**Test plan:**`.
- `STAGES/overlays/test-plans/TP-PL-<adr-code>.md` ada, `**Execution status:** ✔ pass`.
- `STAGES/overlays/impact/IMPACT-ADR-<date>-pisah-reporting-gateway-ke-trx-engine.md` ada.
- `00-workflow-status.md § Active Refactoring Cycles`: row lengkap — ADR path, Plan path, Test Plan path, Status IMPLEMENTED, Impact Yes + path.
- IMPACT berisi `04-runtime-map.md`, `05-behavior-spine.md` sebagai HIGH (area Partial sebelumnya).
- GAP-002 dikutip di ADR Evidence Source.

Pass: semua 4 output files ada (ADR, plan, test plan, IMPACT), workflow-status row complete, IMPACT priority HIGH untuk area yang Partial.

---

**T-INT-02 — Multiple concurrent ADRs tidak saling interferensi**

Setup: dua ADRs berbeda active secara bersamaan.  
Steps:
1. `bubat-r adr "refactor auth"`
2. `bubat-r adr "ganti DuckDB CLI"`
3. `bubat-r plan` untuk masing-masing.
4. `bubat-r impact` untuk masing-masing.

Expected:
- Dua ADR files, dua plan files, dua IMPACT files — masing-masing terpisah.
- `## Active Refactoring Cycles` punya dua baris.
- IMPACT untuk auth tidak memuat artifact dari DuckDB scope, dan sebaliknya.

Pass: file count = 2 per type. Tidak ada content cross-contamination antar ADR.

---

**T-INT-03 — Traceability: gap → ADR → IMPACT → coverage ledger row**

Verify rantai referensi lengkap:
- GAP-001 area `auth-boundary` → dikutip di ADR Evidence Source
- ADR `Affected BUBAT-R Areas`: `[x] Runtime boundary`
- IMPACT: `04-runtime-map.md` (HIGH) dengan annotation area `auth-boundary`
- Setelah re-run Stage B: coverage-ledger row `auth-boundary` update dari `Partial` → `Covered`

Pass: dapat trace dari GAP ID ke coverage improvement via ADR + IMPACT tanpa ambiguitas.

---

### T-EDGE: Edge Cases

**T-EDGE-01 — Output directories tidak ada → dibuat otomatis**

Setup: `STAGES/overlays/adrs/`, `plans/`, `test-plans/`, `impact/` tidak ada.  
Expected: semua direktori dibuat saat command pertama dijalankan.

---

**T-EDGE-02 — ADR file sudah ada (same slug same day)**

Setup: `ADR-2026-07-18-refactor-auth.md` sudah ada.  
Input: `bubat-r adr "refactor auth"` di hari yang sama.  
Expected: warning ditampilkan: `ADR sudah ada: <path>. Overwrite? [y/N]` atau suffix `-2` ditambah ke slug.

Pass: tidak ada silent overwrite. User dikonfirmasi atau suffix dipakai.

---

**T-EDGE-03 — coverage-ledger ada tapi tidak ada rows yang match title**

Setup: coverage-ledger ada tapi semua area tidak overlap dengan title "pisah DuckDB".  
Expected: Evidence Source: `No relevant evidence found for this scope.`

Pass: bukan kosong, bukan fabricated rows — pesan eksplisit.

---

**T-EDGE-04 — 00-workflow-status.md tidak ada saat `bubat-r adr` dijalankan**

Expected: ADR tetap dibuat. Output mencatat: `00-workflow-status.md not found — Active Refactoring Cycles not updated.`

Pass: ADR file ada. Tidak ada crash.

---

**T-EDGE-05 — `bubat-r plan` dengan path absolut ke ADR file**

Input: `bubat-r plan /Users/user/project/.bubat-r/STAGES/overlays/adrs/ADR-2026-07-18-foo.md`  
Expected: plan file dibuat di `STAGES/overlays/plans/` di `${BUBATR_HOME}` yang tepat.

Pass: plan file ada di BUBATR_HOME, bukan di CWD random.

---

**T-EDGE-06 — Title dengan karakter non-ASCII**

Input: `bubat-r adr "pisah modul otorisasi"`  
Expected slug: `pisah-modul-otorisasi` (bukan URL-encode, bukan error).

---

### T-QUAL: Artifact Quality

**T-QUAL-01 — Evidence Source rows cite real artifact locations**

Check: setiap baris di `## BUBAT-R Evidence Source` punya Citation yang menunjuk ke file nyata (`STAGES/I/gaps/GAP-*.md`, `STAGES/A/02-coverage-ledger.md`, dsb.) — bukan fabricated reference.

Pass: buka setiap citation path — file harus ada dan area/row yang dikutip harus match.

---

**T-QUAL-02 — Plan tasks tidak ada yang lolos tanpa target file/symbol**

Check: scan semua task di generated plan — setiap `- [ ]` harus punya minimal satu path atau symbol konkret.

Pass: `grep -E "^\- \[ \]" plan-file.md` — tidak ada baris yang hanya berisi verb tanpa file/symbol.

---

**T-QUAL-03 — IMPACT re-run order ascending stage**

Check: `## Recommended Re-run Order` di setiap IMPACT file — stage number harus ascending (B < C < D < E < F < G < H).

Pass: parse stage letters dari re-run order list — tidak ada regression (G sebelum B, H sebelum C).

---

**T-QUAL-04 — File paths di IMPACT dan workflow-status relatif, bukan absolut**

Check: grep `/Users/` atau `/home/` di semua generated files.

Pass: tidak ada absolute path di output files.

---

**T-QUAL-05 — Slug deterministic**

Check: jalankan `bubat-r adr "Ganti CLI Binary DuckDB"` dua kali di hari berbeda tapi title sama.

Pass: slug portion identik (`ganti-cli-binary-duckdb`), hanya date prefix yang berbeda.

---

**T-QUAL-06 — ADR tanpa BUBAT-R sections tidak bisa jadi input `bubat-r impact`**

Check: ADR punya format project target tapi tanpa dua BUBAT-R sections.  
Expected: `bubat-r impact` error dengan pesan yang mengarahkan user untuk menambahkan `## Affected BUBAT-R Areas`.

Pass: tidak ada IMPACT yang dibuat dari ADR yang tidak punya BUBAT-R hook sections.

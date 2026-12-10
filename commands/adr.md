# bubat-r adr

Buat ADR tersumber dari BUBAT-R artifacts untuk keputusan arsitektur yang butuh eksekusi refactor.

## Intent

```text
bubat-r adr <title>
bubat-r adr "ganti CLI binary DuckDB ke embedded library"
bubat-r adr "pisah reporting gateway ke trx-engine"
bubat-r adr "extract auth middleware ke shared lib"
```

## Path Resolution

Tentukan `${BUBATR_HOME}` — direktori yang berisi `.bubat-r/` atau direktori rekonstruksi.

Artifact resolution:
- `02-coverage-ledger.md`: selalu `STAGES/A/` (satu-satunya ledger)
- `12-drift-ambiguity-report.md`: cek `STAGES/I/` → `STAGES/H/`
- `STAGES/I/gaps/GAP-*.md`: semua file di folder `gaps/`
- `STAGES/overlays/research/*.md`: semua research memos

Output:
- `${BUBATR_HOME}/STAGES/overlays/adrs/ADR-YYYYMMDD-NNN-<slug>.md`

`NNN` = 3-digit counter, dimulai dari `001`. Derive dengan scan file yang ada di `overlays/adrs/` — ambil ADR dengan date prefix sama (YYYYMMDD), ambil counter tertinggi, tambah 1. Jika tidak ada ADR hari ini, mulai dari `001`.

## Protocol

1. Tentukan `${BUBATR_HOME}`.
2. Derive `<slug>` dari `<title>`: lowercase, spasi → `-`, hapus karakter non-alphanumeric kecuali `-`, tidak ada double `--`.
3. Tentukan tanggal: `YYYYMMDD` hari ini.
4. Tentukan `NNN`: scan `overlays/adrs/ADR-YYYYMMDD-*.md`, ambil counter tertinggi + 1. Default `001`.
5. Derive `adr-code` = `ADR-YYYYMMDD-NNN` (e.g. `ADR-20260718-001`).
6. Baca artifacts per resolution path di atas. Jika artifact tidak ada, skip dengan catatan.
7. Filter evidence relevan ke scope `<title>` — jangan dump semua rows. Ikuti aturan di `overlays/refactor-lifecycle.md § 4. Evidence Relevance Filter`.
8. **Cross-check kuantitatif:** jika ADR berisi file count, line count, atau method count yang juga disebutkan di research memo `## Canonical Summary` — verifikasi angkanya identik. Jika berbeda: gunakan angka yang punya kalkulasi eksplisit (research memo), dan catat perbedaannya. Jangan tulis angka baru tanpa kalkulasi yang dikutip.
   - **Config environment nyata:** keputusan yang bergantung pada perilaku environment yang sudah berjalan (staging, sandbox) harus mencocokkan premisnya dengan config efektif: mode auth, feature flag, endpoint. Baca file env repo dan, bila bisa, instance yang berjalan: read-only, hanya key yang relevan, jangan cetak secret. Tulis nilai + sumbernya di `## BUBAT-R Evidence Source`; tidak terbaca: `Unknown`, jangan diasumsikan.
9. Buat direktori `${BUBATR_HOME}/STAGES/overlays/adrs/` jika belum ada.
10. Tulis file ADR dari template di `templates/adr/ADR-template.md`.
   - Baris pertama dokumen (sebelum `# ADR —`): `adr-code: <adr-code>`
   - Pre-fill `## BUBAT-R Evidence Source` dari evidence yang ditemukan.
   - Pre-fill `## Affected BUBAT-R Areas` dengan heuristic awal dari title — tandai sebagai **draft** (lihat Pre-fill Rules).
   - Sisakan semua section lain untuk diisi user.
11. Update `${BUBATR_HOME}/STAGES/A/00-workflow-status.md`:
    - Tambah section `## Active Refactoring Cycles` jika belum ada.
    - Tambah row baru: `adr-code`, ADR path, Plan = `—`, Test Plan = `—`, ADR Status = `Proposed`, Impact = `No`.

## Pre-fill Rules

### `## BUBAT-R Evidence Source`

Include dari coverage-ledger:
- Rows dengan `Status` = `Partial`, `Contradicted`, `Covered with Critical Risk`, `Accepted Gap`
- Filter: `Area` atau `Item` mengandung keyword dari `<title>`

Include dari drift-report:
- Semua unresolved contradictions

Include dari GAP files:
- Gap `Status: Closed` tanpa ADR — resolved tapi belum diformalkan
- Gap `Status: Blocked`
- Gap area overlap dengan title

Include dari research memos:
- **Baca `## Canonical Summary` section** (jika ada) — ini sumber truth, bukan seluruh memo.
- Jika `## Canonical Summary` tidak ada: baca `## Recommendation` section.
- Jangan baca intermediate per-depth tables sebagai sumber truth — bisa stale.

Jika tidak ada evidence relevan: tulis `No relevant evidence found — run bubat-r run first for evidence-backed ADR.`

### `## Affected BUBAT-R Areas`

Section ini two-phase:

**Phase 1 — heuristic dari title (diisi saat `bubat-r adr` dijalankan):**
- Title mengandung "runtime", "server", "container", "deploy", "service" → centang Runtime boundary
- Title mengandung "flow", "behavior", "settlement", "orchestrat", "pipeline" → centang Flow
- Title mengandung "ownership", "entity", "table", "schema", "migration" → centang Data ownership
- Title mengandung "API", "contract", "endpoint", "client", "gateway" → centang API / contract
- Title mengandung "component", "module", "package", "extract", "split", "pisah" → centang Component
- "Code trace" selalu dicentang — setiap refactor mengubah kode

Tambahkan comment di atas checklist: `<!-- Draft: heuristic dari title. Update setelah Problem + Keputusan diisi. -->`

**Phase 2 — update manual setelah Problem + Keputusan diisi:**
User wajib review dan koreksi checklist ini setelah section `## Problem`, `## Keputusan`, dan `## Shape Implementasi` selesai ditulis. Heuristic title bisa miss area yang baru terlihat jelas setelah scope keputusan diketahui.

## Output: ADR File

Gunakan template `templates/adr/ADR-template.md`. Jika project target punya format ADR sendiri (deteksi dari `docs/adr/` di project target), ikuti format target dan append dua BUBAT-R sections di akhir file.

Filename: `ADR-YYYYMMDD-NNN-<slug>.md`  
Baris pertama file: `adr-code: ADR-YYYYMMDD-NNN`

## Migration Step Citation Rule

Setiap step di `## Migration Plan` harus bisa di-trace ke source:

- Jika step berasal dari research memo recommendation: tambah inline `(→ research: <section>)`.
- Jika step adalah kesimpulan ADR sendiri (bukan dari research): tandai `(→ ADR reasoning)`.
- Jika tidak ada source yang jelas: tandai `[needs citation]` — jangan hapus stepnya, tapi flag.

Ini mencegah scope drift antara research recommendation dan ADR migration steps.

## Rule

```text
ADR tanpa artifact citation adalah opini.
Jika tidak ada artifacts: tulis itu secara eksplisit di Evidence Source section.
```

```text
Research memo bisa punya banyak tabel — baca Canonical Summary, bukan per-depth tables.
Jika Canonical Summary tidak ada di research memo: minta user update dulu sebelum ADR dibuat.
```

Canonical ADR status ada di file ADR itu sendiri, bukan di `00-workflow-status.md`.
`00-workflow-status.md` hanya index pointer — bukan truth.

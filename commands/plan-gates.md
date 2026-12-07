# bubat-r plan — quality gates

Companion ke [`commands/plan.md`](./plan.md). Berlaku untuk **setiap** plan (mode ADR, ADR + `--issues`, issue-only), termasuk yang memakai template milik project target. Hanya mati lewat `--no-gates`.

## Target

| Gate | Target akhir |
|---|---|
| Lint | 0 temuan di seluruh repo, warning ikut dihitung |
| Coverage | package yang disentuh plan **> 90%**; total repo tidak turun dari baseline |
| Integration | test jalan terhadap deployment container nyata, 0 gagal, 0 skip |

"Package yang disentuh plan" = package (atau direktori modul) yang berisi file kode yang diubah / ditambah oleh plan.

## Opt-out

```text
bubat-r plan <adr-id> --no-gates "<alasan>"
```

Untuk plan kecil atau docs-only. Alasan wajib; kalau kosong, tanya user. Jangan matikan gate atas inisiatif sendiri. Header plan:

```markdown
**Quality gates:** off — <alasan>
```

## Config

`${BUBATR_HOME}/quality-gates.yaml`, milik project, dipakai semua plan. Format: [`templates/refactor-plan/quality-gates.yaml`](../templates/refactor-plan/quality-gates.yaml).

- File ada → pakai apa adanya.
- File belum ada → deteksi dari repo (`Makefile`, `package.json`, `CONTEXT.md`, config linter, compose file), tulis file-nya, tunjukkan isinya ke user.
- Command atau compose file tidak bisa dipastikan → tanya user. Jangan mengarang command. Gate yang tidak bisa dijalankan tidak diterima.

### Repo tanpa config linter

Tawarkan template dari `${BUBATR_HOME}/templates/lint/`; salin hanya kalau user setuju, sebelum baseline diukur:

| Stack | File |
|---|---|
| Go | `.golangci.yml` — ganti `CHANGE_ME_MODULE`, sesuaikan glob depguard |
| TypeScript | `eslint.config.mjs` + `package.linter-snippet.json` (dependency) — sesuaikan layer boundaries; bukan Svelte: buang blok Svelte (petunjuk di header file) |

Config linter yang sudah ada di repo tidak pernah ditimpa.

## Baseline

Saat membuat plan, jalankan command lint dan coverage dari config (tidak mengubah kode, tidak menyalakan container). Catat di plan, setelah `## Goal`:

```markdown
## Quality gates

**Config:** `quality-gates.yaml`

| Gate | Command | Baseline | Target |
|---|---|---|---|
| Lint | `<cmd>` | 26 temuan | 0 |
| Coverage `<package>` | `<cmd>` | 62.4% | > 90% |
| Coverage total repo | `<cmd>` | 71.0% | >= 71.0% |
| Integration | `<up cmd>` + `<test cmd>` | belum dijalankan | 0 gagal, 0 skip |
```

Command gagal jalan → tulis `tidak terukur — <error>` dan jadikan perbaikannya task Phase A.

## Tiga Lapis

### 1. Phase A — baseline

Tambahan task Phase A, tanpa perbaikan kode:

- jalankan lint dan coverage — gate: angka == tabel `## Quality gates`;
- nyalakan deployment, tunggu health check, matikan — gate: health check lulus.

### 2. Tiap phase kerja

Masuk `### Acceptance` setiap phase kerja:

- lint pada file yang disentuh phase: 0 temuan. Mode issues: rule yang digarap phase itu 0 dan tidak ada temuan baru (sisanya jatah phase lain);
- build clean, test suite pass;
- coverage package yang disentuh dan total repo tidak di bawah baseline.

### 3. Phase penutup

Setelah semua phase kerja, urut. Judul wajib diawali `Gate:`.

| Urutan | Heading | Isi | Acceptance |
|---|---|---|---|
| 1 | `## Phase <X> — Gate: lint` | bereskan sisa temuan | `<lint cmd>` exit 0, 0 temuan |
| 2 | `## Phase <Y> — Gate: coverage` | tambah test | package yang disentuh > 90%, total >= baseline |
| 3 | `## Phase <Z> — Gate: integration` | tulis / lengkapi integration test, jalankan | lihat [Integration](#integration) |

- Urutan ini wajib: perbaikan lint mengubah kode, integration menguji kode final.
- `Depends on`: lint → semua phase kerja; coverage → lint; integration → coverage.
- Tetap tunduk pada [Phase Size Limit](./plan.md#phase-size-limit) dan [Task Granularity](./plan.md#task-granularity-rules). Terlalu besar → pecah per package (`Gate: coverage (api)`, `Gate: coverage (worker)`). Dilarang task "naikkan coverage" tanpa daftar file / fungsi.
- Daftar file diambil dari baseline dan `Planned changes`. Acceptance tetap diukur dari command, jadi file yang muncul belakangan ikut kena.
- Temuan di phase coverage / integration yang mengubah kode: lint harus tetap 0 dan coverage tetap memenuhi target. Masukkan keduanya ke acceptance phase tersebut.
- Gate sudah terpenuhi di baseline → phase tetap ada, berisi verifikasi saja.
- Mode issues: `Gate: lint` **menggantikan** phase "enforce gate" di [`plan-issues.md`](./plan-issues.md#phase-derivation) (CI lint blocking, hapus baseline / suppression sementara ikut masuk). Jangan buat dua.

## Integration

- Image / service di-build ulang dari kode branch aktif sebelum test. Container lama = menguji kode lama.
- Urutan: up → health check (dengan timeout) → test → down.
- Hanya deployment test lokal yang ditunjuk config. Endpoint mengarah ke staging / produksi → `BLOCKED`.
- Hanya matikan container yang dinyalakan sendiri. Jangan hapus volume. Container sudah jalan sebelumnya → rebuild kalau perlu, biarkan tetap jalan.
- Container tidak bisa up atau health check gagal → `BLOCKED`. Dilarang fallback ke mock, fake, atau in-memory.
- 0 test dijalankan atau ada test ter-skip → gate gagal.
- Tulis output ringkas di `### Results`: jumlah pass / fail / skip.

## Anti-Akal

Dilarang demi meloloskan gate:

- menambah suppression (`//nolint`, `eslint-disable`, `# noqa`, `#[allow]`, dst.), kecuali disebut `## Saran perbaikan` issue, dengan alasan tertulis di task;
- mengubah config linter atau coverage: rule, severity, path ignore / exclude;
- mengubah `quality-gates.yaml`;
- menulis test tanpa assertion yang berarti, hanya untuk menaikkan angka;
- skip, hapus, atau melonggarkan test.

Target tidak bisa dicapai secara jujur → berhenti `BLOCKED`, tulis angka dan sebabnya di Findings. User yang memutuskan.

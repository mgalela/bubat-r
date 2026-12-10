# bubat-r plan — quality gates

Companion ke [`commands/plan.md`](./plan.md). Berlaku untuk **setiap** plan, kecuali `--no-gates`.

## Target

- Lint: 0 temuan
- Coverage: package disentuh **> 90%** (`min_percent`); package lain dan total repo >= baseline
- Integration: test di deployment nyata (compose / runner script), 0 gagal, 0 skip
- **Phase kerja** = semua phase yang judulnya tidak diawali `Gate:` (termasuk Phase A). **Package disentuh** = package dengan kode non-test yang diubah/ditambah phase kerja, dikurangi `coverage.exclude`.

## Opt-out

`bubat-r plan <adr-id> --no-gates "<alasan>"` atau `bubat-r plan --issues <path> --no-gates "<alasan>"`. Alasan kosong → tanya user. Header: `**Quality gates:** off — <alasan>`. Tanpa `## Quality gates`, tanpa tiga lapis, tanpa phase `Gate:`.

## Config

`${BUBATR_HOME}/quality-gates.yaml`, milik project, format [`templates/refactor-plan/quality-gates.yaml`](../templates/refactor-plan/quality-gates.yaml).
- Ada → pakai apa adanya. Belum ada → deteksi dari repo (`Makefile`, `package.json`, `CONTEXT.md`, config linter/coverage, compose), tulis, tunjukkan ke user. Tidak pasti → tanya user.
- `coverage.per_package` → satu angka per package; `coverage.total` → satu angka.
- Command tidak menulis ke working tree: arahkan output ke `${TMPDIR:-/tmp}` atau path ter-`.gitignore`.
- Repo tanpa config linter: tawarkan template `${BUBATR_HOME}/templates/lint/` (Go: `.golangci.yml`, ganti `CHANGE_ME_MODULE`, sesuaikan depguard; TS: `eslint.config.mjs` + `package.linter-snippet.json`, sesuaikan layer boundaries). Salin hanya atas persetujuan, sebelum baseline. Config yang ada tidak pernah ditimpa.

## Baseline

Saat `plan`: jalankan `environment.requires`, `lint.command`, `coverage.per_package`, `coverage.total` (tanpa ubah kode), lalu smoke-run. Catat setelah `## Goal`:

```markdown
## Quality gates

**Config:** `quality-gates.yaml` · **Baseline SHA:** `<git rev-parse HEAD>`

| Gate | Command | Baseline | Target |
|---|---|---|---|
| Lint | `<lint.command>` | 26 temuan | 0 |
| Coverage `<package disentuh / baru>` | `<coverage.per_package>` | 62.4% / baru | > 90% |
| Coverage total repo | `<coverage.total>` | 71.0% | >= 71.0% |
| Integration | `<up>` + `<test>` | `up` terbukti @<sha> / belum terbukti — <sebab> | 0 gagal, 0 skip |
```

- Baris package dari `Planned changes` phase kerja; angka package lain di `### Results` Phase A.
- Command gagal → `tidak terukur — <error>`, perbaikannya task Phase A.
- **Smoke-run:** `up` → health check → `down` (tanpa `test`). `external_writes` tidak kosong atau `up` menyentuh layanan luar mesin → tanya user; ditolak → `belum terbukti`. Gagal → catat sebab, perbaikannya task `Gate: integration`, laporkan ke user.
- **Lint besar** (mode ADR, > 50 temuan atau `Gate: lint` > 2 phase): sebelum menulis plan, beri tahu angka + perkiraan phase, tawarkan (1) 0 temuan seluruh repo (default) atau (2) utang lama ke plan issue-only (`lint-to-issues` → `plan --issues`), gate hanya package disentuh — header `**Quality gates:** on — lint scope: package disentuh (<alasan>)`. Jangan memilih sendiri.

## Tiga Lapis

### 1. Phase A — baseline

Task tambahan: jalankan lint + coverage, angka == tabel. Beda → catat di Findings, update tabel, lanjut.

### 2. Tiap phase kerja

Masuk `### Acceptance`, `{base}` = commit sebelum phase (`PRE`): `lint.new_command` dengan `{base}` → 0 temuan (temuan lama jatah `Gate: lint`); coverage package lama disentuh >= baseline (package baru dikejar di `Gate: coverage`); total >= baseline − `total_tolerance`.

### 3. Phase penutup

1. `Gate: lint`: bereskan sisa temuan, hapus suppression sementara; `<lint.command>` exit 0, 0 temuan (atau scope lint besar).
2. `Gate: coverage`: tambah test; disentuh > `min_percent`, lain >= baseline, total >= baseline (tanpa toleransi).
3. `Gate: integration`: tulis dan jalankan integration test.

Urut setelah phase kerja, judul wajib diawali `Gate:` (`## Phase <X> — Gate: lint`). Patuhi [Phase Size Limit](./plan.md#phase-size-limit) dan [Task Granularity](./plan.md#task-granularity-rules); terlalu besar → pecah per package (`Gate: coverage (api)`). Task wajib sebut file / fungsi. Perubahan kode di gate coverage / integration: lint tetap 0, coverage tetap memenuhi.

## Anti-Akal

Dilarang demi lolos gate: tambah suppression (`//nolint`, `eslint-disable`, `# noqa`, `#[allow]`, `@ts-ignore`, `@ts-expect-error`, `# type: ignore`, `pragma: no cover`, `istanbul/c8/v8 ignore`, dst.); ubah file `protected` (rule, severity, ignore/exclude, threshold); ubah `quality-gates.yaml` (builder/verifier tidak pernah; koordinator hanya atas keputusan user, dicatat di Findings); test tanpa assertion berarti; skip/hapus/`.only`/longgarkan test (`t.Skip`, `it.skip`, `xit`, `pytest.mark.skip`, `@Disabled`, dst., termasuk lewat helper).

Pengecualian, tertulis eksplisit di task (file, baris/pola, alasan): (1) suppression yang disebut `## Saran perbaikan` issue; (2) mode issues Phase A: suppression/ignore **sementara** agar CI lint non-blocking bisa dipasang — didaftar di `### Planned changes` Phase A, wajib dihapus di `Gate: lint` (acceptance: daftar kosong). Ignore permanen hanya untuk non-sumber (`dist/`, `.svelte-kit/`, generated).

Target tidak bisa dicapai jujur → `BLOCKED`, tulis angka + sebab di Findings. User yang memutuskan.

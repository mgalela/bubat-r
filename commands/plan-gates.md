# bubat-r plan — quality gates

Companion ke [`commands/plan.md`](./plan.md). Berlaku untuk **setiap** plan (mode ADR, ADR + `--issues`, issue-only), termasuk yang memakai template milik project target. Hanya mati lewat `--no-gates`.

## Target

| Gate | Target akhir |
|---|---|
| Lint | 0 temuan di seluruh repo, warning ikut dihitung |
| Coverage | package yang disentuh phase kerja **> 90%** (`min_percent`); package lain tidak turun dari baseline; total repo tidak turun dari baseline |
| Integration | test jalan terhadap deployment test nyata (compose atau runner script), 0 gagal, 0 skip |

**Package yang disentuh** = package (atau direktori modul) berisi file kode non-test yang diubah / ditambah oleh **phase kerja**, dikurangi `coverage.exclude`. Tidak termasuk:

- perubahan dari phase `Gate:` (fix lint, test, integration);
- plan **issue-only**: phase kerjanya perbaikan lint, jadi tidak ada package dengan target > 90%. Coverage cukup tidak turun dari baseline (per package dan total).

Phase kerja = semua phase yang judulnya tidak diawali `Gate:`, termasuk Phase A.

## Opt-out

```text
bubat-r plan <adr-id> --no-gates "<alasan>"
bubat-r plan --issues <path> --no-gates "<alasan>"
```

Untuk plan kecil atau docs-only. Alasan wajib; kalau kosong, tanya user. Jangan matikan gate atas inisiatif sendiri. Header plan:

```markdown
**Quality gates:** off — <alasan>
```

Plan gates off: tanpa section `## Quality gates`, tanpa tiga lapis di bawah, tanpa phase `Gate:`. [Anti-Akal](#anti-akal) tetap berlaku untuk gate apa pun yang ada di plan.

## Config

`${BUBATR_HOME}/quality-gates.yaml`, milik project, dipakai semua plan. Format: [`templates/refactor-plan/quality-gates.yaml`](../templates/refactor-plan/quality-gates.yaml).

- File ada → pakai apa adanya.
- File belum ada → deteksi dari repo (`Makefile`, `package.json`, `CONTEXT.md`, config linter, config coverage, compose file), tulis file-nya, tunjukkan isinya ke user.
- Command atau compose file tidak bisa dipastikan → tanya user. Jangan mengarang command. Gate yang tidak bisa dijalankan tidak diterima.
- `coverage.per_package` harus menghasilkan satu angka per package; `coverage.total` satu angka total. Satu command yang hanya memberi angka per fungsi tidak cukup.
- Command tidak boleh menulis file ke working tree (coverage profile, report). Arahkan ke `${TMPDIR:-/tmp}` atau path yang sudah di-`.gitignore`. Kalau tidak, `git status` exec tidak bersih.
- `protected` = config linter, config coverage (`.coveragerc`, `.nycrc*`, `vitest.config.*` / `jest.config.*`, `codecov.yml`, dst.), dan compose file test yang **benar-benar ada** di repo.
- `integration.runner`: `compose` (default) atau `script`. `compose`: `project` wajib diisi dan semua command `up` / `down` memakai `-p <project>`. `script`: runner milik repo (proses lokal); `down` hanya mematikan yang dinyalakan `up`. Pakai `script` hanya kalau repo sudah punya runner itu dan user setuju.
- Lebih dari satu stack (mis. Go + web): satu command boleh menggabungkan stack, asal tiap package dan tiap total tetap tercetak. Tulis satu baris total per stack di tabel `## Quality gates`; toleransi berlaku per stack.

### Lingkungan

Section `environment` memuat hal yang tidak bisa ditebak subagent dari kode. Diisi saat config dibuat; kosong ditulis `[]`, jangan dihapus.

| Field | Isi | Dipakai |
|---|---|---|
| `requires` | cek read-only per prasyarat (port kosong, service hidup, container / role DB ada), masing-masing dengan `for: test` atau `for: integration` | baseline `plan`, pre-flight `exec` |
| `constraints` | aturan teks, mis. cara mengambil env test, target yang dilarang disentuh | disalin apa adanya ke setiap prompt subagent |
| `external_writes` | tulisan di luar working tree dan deployment test sekali pakai (ledger, tenant, antrean, layanan bersama): apa, ke mana, bisa dihapus atau tidak | smoke-run, izin `exec` |

Periksa **tujuan** tiap endpoint yang dipakai `up` / `test` (baca script, env, proxy, tunnel, port-forward). Alamat `127.0.0.1` yang diteruskan ke staging adalah staging.

`external_writes` kosong atau section `environment` tidak ada (config lama) **bukan** bukti tidak ada tulisan permanen: periksa sendiri, dan `exec` memperlakukannya seperti [Run dengan Tulisan Permanen](./exec.md#run-dengan-tulisan-permanen). Isi field ini saat config dibuat atau diperbarui, termasuk apa yang spec / seed tulis (bukan hanya `up`), dan database staging yang dibaca test.

### Repo tanpa config linter

Tawarkan template dari `${BUBATR_HOME}/templates/lint/`; salin hanya kalau user setuju, sebelum baseline diukur:

| Stack | File |
|---|---|
| Go | `.golangci.yml` — ganti `CHANGE_ME_MODULE`, sesuaikan glob depguard |
| TypeScript | `eslint.config.mjs` + `package.linter-snippet.json` (dependency) — sesuaikan layer boundaries; bukan Svelte: buang blok Svelte (petunjuk di header file) |

Config linter yang sudah ada di repo tidak pernah ditimpa.

## Baseline

Saat membuat plan, jalankan `environment.requires`, `lint.command`, `coverage.per_package`, dan `coverage.total` (tidak mengubah kode). Lalu [Smoke-run](#smoke-run). Catat di plan, setelah `## Goal`:

```markdown
## Quality gates

**Config:** `quality-gates.yaml`
**Baseline SHA:** `<git rev-parse HEAD saat baseline>`

| Gate | Command | Baseline | Target |
|---|---|---|---|
| Lint | `<lint.command>` | 26 temuan | 0 |
| Coverage `<package disentuh>` | `<coverage.per_package>` | 62.4% | > 90% |
| Coverage `<package baru>` | `<coverage.per_package>` | baru | > 90% |
| Coverage total repo | `<coverage.total>` | 71.0% | >= 71.0% |
| Integration | `<up>` + `<test>` | `up` terbukti jalan @<sha> / belum terbukti — <sebab> | 0 gagal, 0 skip |
```

Baris package diambil dari `Planned changes` phase kerja. Angka per package lainnya cukup disimpan di `### Results` Phase A (dipakai untuk cek "tidak turun").

Command gagal jalan → tulis `tidak terukur — <error>` dan jadikan perbaikannya task Phase A.

Test gagal karena service tidak tersedia: jangan diam-diam di-skip atau dikeluarkan. Tanya user; kalau dikeluarkan dari ukuran, tulis pola dan alasannya di bawah tabel.

### Smoke-run

Command integration yang belum pernah dijalankan belum bisa dipercaya. Saat `plan`, jalankan sekali `up` → health check → `down` (tanpa `test`).

- `external_writes` tidak kosong, atau `up` menyentuh layanan di luar mesin ini: tanya user dulu. Ditolak → `belum terbukti`.
- Gagal → catat sebab di tabel dan jadikan perbaikannya task phase `Gate: integration`, bukan Phase A. Beri tahu user di laporan plan.

### Baseline lint besar

Mode ADR, baseline lint > 50 temuan atau `Gate: lint` butuh lebih dari 2 phase setelah dipecah: sebelum menulis plan, beri tahu user angka dan perkiraan jumlah phase. Tawarkan:

1. tetap 0 temuan di seluruh repo (default);
2. utang lint lama dipisah ke plan issue-only (`lint-to-issues` → `bubat-r plan --issues`), dan `Gate: lint` plan ini hanya menuntut 0 temuan di package yang disentuh phase kerja.

Pilihan 2 dicatat di header: `**Quality gates:** on — lint scope: package disentuh (<alasan>)`. Jangan memilih sendiri.

## Tiga Lapis

### 1. Phase A — baseline

Tambahan task Phase A, tanpa perbaikan kode:

- jalankan lint dan coverage — gate: angka == tabel `## Quality gates`. Beda → base sudah bergeser sejak plan dibuat: catat angka baru di Findings, update tabel, lanjut.

Phase A tidak menyalakan deployment: gate integration tidak boleh menyandera phase kerja. Itu urusan [Smoke-run](#smoke-run) dan phase `Gate: integration`.

### 2. Tiap phase kerja

Masuk `### Acceptance` setiap phase kerja. `{base}` = commit sebelum phase dimulai (`PRE` di exec).

- **lint tidak bertambah:** `lint.new_command` dengan `{base}` → 0 temuan. Tanpa `new_command`: jumlah temuan di setiap file yang disentuh phase tidak lebih banyak dari di `{base}`. Temuan lama di file yang sama tidak wajib dibereskan di sini — itu jatah `Gate: lint`;
- mode issues: rule yang digarap phase itu 0 temuan di scope phase;
- build clean, test suite pass;
- coverage package lama yang disentuh: tidak turun dari baseline. Package baru: belum ada target, dikejar di `Gate: coverage`;
- coverage total: tidak lebih rendah dari baseline − `total_tolerance`.

### 3. Phase penutup

Setelah semua phase kerja, urut. Judul wajib diawali `Gate:`.

| Urutan | Heading | Isi | Acceptance |
|---|---|---|---|
| 1 | `## Phase <X> — Gate: lint` | bereskan sisa temuan, hapus suppression / ignore sementara | `<lint.command>` exit 0, 0 temuan (atau scope dari [Baseline lint besar](#baseline-lint-besar)) |
| 2 | `## Phase <Y> — Gate: coverage` | tambah test | package disentuh > `min_percent`, package lain >= baseline, total >= baseline (tanpa toleransi) |
| 3 | `## Phase <Z> — Gate: integration` | tulis / lengkapi integration test, jalankan | lihat [Integration](#integration) |

- Urutan ini wajib: perbaikan lint mengubah kode, integration menguji kode final.
- `Depends on`: lint → semua phase kerja; coverage → lint; integration → coverage.
- Tetap tunduk pada [Phase Size Limit](./plan.md#phase-size-limit) dan [Task Granularity](./plan.md#task-granularity-rules). Terlalu besar → pecah per package (`Gate: coverage (api)`, `Gate: coverage (worker)`). Dilarang task "naikkan coverage" tanpa daftar file / fungsi.
- Daftar file diambil dari baseline dan `Planned changes`. Acceptance tetap diukur dari command, jadi file yang muncul belakangan ikut kena.
- Temuan di phase coverage / integration yang mengubah kode: lint harus tetap 0 dan coverage tetap memenuhi target. Masukkan keduanya ke acceptance phase tersebut.
- Gate sudah terpenuhi di baseline → phase tetap ada, berisi verifikasi saja.
- Mode issues: `Gate: lint` **menggantikan** phase "enforce gate" di [`plan-issues.md`](./plan-issues.md#phase-derivation) (CI lint blocking, hapus suppression / ignore sementara Phase A ikut masuk). Jangan buat dua.

## Integration

- Runner `compose`: semua `up` / `down` memakai compose project khusus (`integration.project`). Container di luar project itu tidak disentuh. Sebelum `up`: `docker compose -p <project> ps -q` tidak kosong → container itu bukan milik run ini: `BLOCKED`, tanya user. Jangan dimatikan.
- Runner `script`: proses, port, atau database yang dipakai sudah ada dan bukan milik run ini → `BLOCKED`, tanya user.
- Service di-build ulang dari kode branch aktif sebelum test (compose: `up --build`). Proses atau container lama = menguji kode lama.
- Urutan: up → health check (dengan `health_timeout_seconds`) → test → down. `down` tetap dijalankan walau test gagal.
- Hanya deployment test lokal yang ditunjuk config. Tujuan akhir staging / produksi → `BLOCKED`, termasuk lewat proxy / tunnel di `127.0.0.1`. Satu-satunya pengecualian: user mengizinkan eksplisit untuk run ini, setelah diberi tahu apa yang ditulis dan apakah bisa dihapus; batasi jumlah `up`.
- Jangan hapus volume (`down` tanpa `-v`).
- Container tidak bisa up (termasuk bentrok port) atau health check gagal → `BLOCKED`. Dilarang fallback ke mock, fake, atau in-memory.
- 0 test dijalankan atau ada test ter-skip → gate gagal.
- Tulis output ringkas di `### Results`: jumlah pass / fail / skip.

## Anti-Akal

Dilarang demi meloloskan gate:

- menambah suppression lint / type / coverage (`//nolint`, `eslint-disable`, `# noqa`, `#[allow]`, `@ts-ignore`, `@ts-expect-error`, `# type: ignore`, `pragma: no cover`, `istanbul ignore`, `c8 ignore`, `v8 ignore`, dst.);
- mengubah file `protected`: rule, severity, path ignore / exclude, threshold;
- mengubah `quality-gates.yaml` (builder / verifier tidak pernah; koordinator hanya atas keputusan user, dicatat di Findings phase);
- menulis test tanpa assertion yang berarti, hanya untuk menaikkan angka;
- skip, hapus, `.only`, atau melonggarkan test (`t.Skip`, `it.skip`, `xit`, `pytest.mark.skip`, `@Disabled`, dst.), termasuk lewat helper buatan sendiri yang memanggilnya.

Pengecualian hanya dua, dan harus tertulis eksplisit di task (file, baris / pola, alasan):

1. suppression yang disebut `## Saran perbaikan` issue;
2. mode issues, Phase A: suppression / allowlist / ignore **sementara** supaya CI lint non-blocking bisa dipasang. Semuanya didaftar di `### Planned changes` Phase A dan wajib dihapus di `Gate: lint` (acceptance: daftar itu kosong). Ignore permanen hanya untuk path bukan kode sumber (`dist/`, `.svelte-kit/`, kode generated).

Cek mekanis ada di [`exec.md` › Cek Anti-Akal](./exec.md#cek-anti-akal).

Target tidak bisa dicapai secara jujur → berhenti `BLOCKED`, tulis angka dan sebabnya di Findings. User yang memutuskan.

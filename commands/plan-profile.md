# bubat-r plan — profil

Companion ke [`commands/plan.md`](./plan.md). `plan` menilai profil risiko setiap plan, lalu memilih lingkup test plan, mode verifikasi, dan effort subagent secara otomatis. `exec` hanya membaca hasilnya di header plan.

Tujuannya: biaya verifikasi sebanding dengan harga cacat yang lolos. Rename package tidak perlu verifier per phase; cutover data perlu.

## Prinsip

- Otomasi boleh **menaikkan** pengamanan dan memilih cara verifikasi yang lebih murah. Otomasi **tidak boleh mematikan** quality gates atau test plan — itu hanya lewat flag user (`--no-gates`, `--no-test-plan`).
- Ragu = berisiko. Faktor tanpa bukti diberi skor 1 dan ditandai `asumsi`, bukan 0.
- Setiap skor wajib menyebut bukti (section ADR, path, angka baseline), supaya user bisa mengoreksi.

## Faktor

| Faktor | 0 | 1 | 2 |
|---|---|---|---|
| Perubahan perilaku | tidak ada (rename, move, hapus dead code) | ekuivalensi: implementasi baru, perilaku sama | perilaku sengaja berubah |
| Reversibilitas | `git revert` cukup | ada state / config yang ikut berubah | migrasi data / skema, kontrak eksternal (API publik, format file, event) |
| Domain | tooling, docs, build | logika bisnis biasa | uang, auth / izin, konkurensi, data ownership |
| Baseline coverage package disentuh | semua > 80% | terendah 50–80% | terendah < 50%, package baru tanpa test, atau tidak terukur |
| Risk ADR | ≤ 1 risk callout ringan | 2–3 risk callout | ≥ 4 risk callout, atau evidence `Contradicted` / `Covered with Critical Risk` |

Sumber bukti:

- Perubahan perilaku: ADR `Keputusan`, kolom Replacement di Inventory.
- Reversibilitas: `Planned changes` (file migrasi, skema, `*.proto`, `openapi*`, handler API publik), ADR `Konsekuensi`.
- Domain: path dan symbol di Inventory / Planned changes, ADR `Affected BUBAT-R Areas`.
- Coverage: tabel `## Quality gates` (baseline). Gates off → skor 1 `asumsi`.
- Risk: jumlah `## Risk callouts`, status di `## BUBAT-R Evidence Source`.

## Skor → Profil

| Skor (0–10) | Profil |
|---|---|
| 0–1 | **P0 Ringan** — disarankan, bukan otomatis (lihat bawah) |
| 2–4 | **P2 Struktural** |
| 5–7 | **P3 Standar** |
| ≥ 8 | **P4 Kritis** |

`P1` dipakai khusus plan issue-only (lihat [`plan-issues.md`](./plan-issues.md)), tidak dari skor.

### Floor

Floor menang atas jumlah skor:

- Reversibilitas = 2 (migrasi data / skema / kontrak eksternal) → minimal **P4**.
- Evidence `Contradicted` atau `Covered with Critical Risk` → minimal **P3**.
- Domain = 2 → minimal **P3**.

Gates off → profil maksimal **P3**, karena verifikasi P4 butuh integration. Kalau skor / floor menuntut P4: tulis peringatan di `## Profil` dan laporkan ke user.

### P0

Skor awal ≤ 1 (lihat [Waktu Penilaian](#waktu-penilaian)) dan tanpa floor: sebelum quality gates diterapkan, tanya user:

```text
Profil P0 (skor <n>): perubahan ini tampak tanpa risiko perilaku. Jalankan ulang dengan
--no-gates "<alasan>" --no-test-plan "<alasan>", atau lanjut sebagai P2?
```

Lanjut → profil P2. Jangan matikan apa pun tanpa jawaban user.

## Efek Profil

| | P2 Struktural | P3 Standar | P4 Kritis |
|---|---|---|---|
| Lingkup TC | Inventory (ekuivalensi + `cek`) dan Risk callout | penuh ([Derivasi TC](./test-plan.md#derivasi-tc)) | penuh |
| Batas TC tipe `unit` / `integration` / `statis` per phase kerja | 3 | 5 | 5 |
| Verify | `final` | `final` kalau ≤ 3 phase kerja, selain itu `phase` | `phase` |
| Effort penulis TC | medium | high | high |
| Effort builder | medium | medium | medium |
| Effort verifier | medium | medium | high |
| Integration oleh verifier | audit test + Results `Gate: integration` di SHA yang sama, tanpa up ulang | sama dengan P2 | up / test / down ulang |

- TC `cek` tidak dihitung dalam batas dan tidak butuh subagent: koordinator `exec` yang menjalankan (lihat [`exec.md` › TC cek](./exec.md#tc-cek)).
- Batas TC terlampaui: prioritaskan TC dari Risk callout, lalu kasus negatif. Sisanya masuk `## Di luar cakupan` dengan alasan `batas profil <Px>`. TC yang ditambah dari [temuan di luar TC](./exec.md#temuan-di-luar-tc) saat `exec` tidak dihitung.
- P4 dan P3 sama batasnya. P4 dibedakan oleh verifikasi: selalu per phase, effort verifier high, integration dijalankan ulang.
- Model semua subagent: baris `**Model:**` di header plan. Default `sonnet`. `plan` tidak pernah memilih model lain sendiri; user boleh mengubah baris itu.

### Mode Verify

| Mode | Arti |
|---|---|
| `phase` | verifier subagent setelah setiap phase yang punya TC `unit` / `integration` / `statis`. Phase baru `✔ done` kalau TC-nya `PASS` |
| `final` | builder jalan tanpa verifier per phase (TC `cek` tetap dicek koordinator per phase). Setelah phase terakhir selesai, verifier memeriksa semua TC `unit` / `integration` / `statis` sekaligus. Phase jangan di-merge sebelum test plan `✔ pass` |
| `off` | test plan off. Tanpa verifier |

`final` lebih murah (satu verifier, bukan satu per phase), tapi cacat di phase awal baru ketahuan di akhir. Builder tetap membaca TC sejak awal, jadi test yang ditulis sudah terarah.

## Waktu Penilaian

1. **Skor awal** — setelah ekstraksi ADR (Protocol step 5): empat faktor tanpa coverage. Dipakai untuk keputusan [P0](#p0) dan floor.
2. **Skor final** — setelah baseline quality gates (step 10): tambah faktor coverage. Profil final menentukan step 11 (test plan) dan header.

## Effort Sesi Plan

Profil tidak mengubah effort sesi `plan` itu sendiri. Sesi plan selesai dengan effort apa pun ia berjalan; jangan sarankan menjalankan ulang plan karena effort. Kebutuhan berpikir lebih dalam pada profil tinggi sudah ditangani lewat effort penulis TC (high mulai P3) dan verifier (high di P4).

## Override

```text
bubat-r plan <adr-id> --profile P3
bubat-r plan <adr-id> --profile P2 "<alasan>"   # di bawah floor: alasan wajib
```

- Skor tetap dihitung dan ditulis. Profil ditandai `override user`.
- Override di bawah floor tanpa alasan → tanya user.
- Header boleh diedit manual sebelum `exec`; `exec` hanya membaca header.

## Output di Plan

Header, setelah `**Test plan:**`:

```markdown
**Profil:** P3 (skor 6)
**Verify:** phase
**Model:** sonnet
**Effort:** penulis TC high · builder medium · verifier medium
```

Section `## Profil`, setelah `## Quality gates`:

```markdown
## Profil

**Profil:** P3 — skor 6, floor: domain = 2 → min P3
**Penilaian:** otomatis   <!-- atau: override user — <alasan> -->

| Faktor | Skor | Bukti |
|---|---|---|
| Perubahan perilaku | 1 | ADR › Keputusan #2: implementasi baru, output sama |
| Reversibilitas | 1 | Planned changes: `config/dwh.yaml` |
| Domain | 2 | Inventory: `ledger/post.go` (posting saldo) |
| Baseline coverage | 1 | `ledger` 62.4% |
| Risk ADR | 1 | 3 risk callout, tanpa Contradicted |
```

Issue-only:

```markdown
**Profil:** P1 — issue-only
**Verify:** off
```

Plan yang `**Test plan:** off` (flag user): profil tetap dinilai dan ditulis, `**Verify:** off`.

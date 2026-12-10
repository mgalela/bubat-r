# bubat-r plan

Generate refactor plan dari ADR, format mengikuti refactor tasklist project target.

- **Quality gates:** tiap plan wajib gate lint, coverage, integration — [`plan-gates.md`](./plan-gates.md), baca sebelum menulis plan.
- **Test plan:** plan dari ADR selalu dibuat bersama test plan independen — [`test-plan.md`](./test-plan.md). Gates: *seberapa banyak* dites; test plan: *perilaku apa* terbukti.
- **Profil:** risiko P2 / P3 / P4 memilih lingkup test plan, mode verify, effort subagent `exec` — [`plan-profile.md`](./plan-profile.md).

## Intent

```text
bubat-r plan <adr-id | path-adr>
bubat-r plan <adr-id> --no-gates "<alasan>"       # tanpa quality gates
bubat-r plan <adr-id> --no-test-plan "<alasan>"   # tanpa test plan
bubat-r plan <adr-id> --profile P3                # override, lihat plan-profile.md#override
bubat-r plan <adr-id> --profile P2 "<alasan>"     # di bawah floor: alasan wajib
```

Alasan opt-out kosong → tanya user.

## Path Resolution

- ADR: path → langsung; ID → `${BUBATR_HOME}/STAGES/overlays/adrs/<adr-id>.md`.
- Template: `docs/issues/CONTEXT.md` project target kalau punya template sendiri (ikuti sepenuhnya); fallback [`templates/refactor-plan/PLAN-template.md`](../templates/refactor-plan/PLAN-template.md) — header, section, struktur phase, phase `Gate:`, checklist.
- Output: `${BUBATR_HOME}/STAGES/overlays/plans/PL-<adr-code>.md`; `<adr-code>` dari baris 1 ADR (`adr-code: ADR-YYYYMMDD-NNN`), mis. `PL-ADR-20260718-001.md`.

## Protocol

1. Tentukan `${BUBATR_HOME}`.
2. Baca ADR.
3. Validasi: ADR ada; status `IMPLEMENTED` / `ABANDONED` → tolak `ADR sudah final. Buat ADR baru untuk wave refactor berikutnya.`; tanpa `Migration Plan` maupun `Keputusan` → `Migration Plan di ADR belum ada. Isi section Migration Plan terlebih dahulu.`
4. Resolve template.
5. Extract: `Keputusan` → `## Goal`; phases `Migration Plan` → draft phase; `Konsekuensi (Negatif)` + risk `## BUBAT-R Evidence Source` → `## Risk callouts`; inventory `Shape Implementasi` → `### Inventory being replaced / added`; `Status`, `Date`, `Owners` → header. Hitung **skor profil awal** + floor ([waktu penilaian](./plan-profile.md#waktu-penilaian)); ≤ 1 tanpa floor → tanya user soal [P0](./plan-profile.md#p0).
   Phase yang menarget environment berjalan: cek ulang premis config-nya ([`adr.md`](./adr.md#protocol) › Config environment nyata). Berbeda dari ADR → berhenti, laporkan; `Unknown` → `## Risk callouts`.
6. `<slug>` dari judul ADR (lowercase, spasi → `-`).
7. Buat `${BUBATR_HOME}/STAGES/overlays/plans/` bila belum ada.
8. Tulis plan.
9. Phase A selalu additive (schema / stub / DAO). Phase A ADR bukan additive → note di task: `⚠️ Pastikan phase ini additive — jangan cutover di Phase A.`
10. Terapkan [quality gates](./plan-gates.md) (config, baseline, tiga lapis, phase `Gate:`). Hitung **skor profil final** (+ coverage baseline), tulis `## Profil` dan header `**Profil:**` / `**Verify:**` / `**Model:**` / `**Effort:**` ([output](./plan-profile.md#output-di-plan)).
11. Buat test plan: Protocol [`test-plan.md`](./test-plan.md) terhadap plan ini, lingkup TC + effort penulis TC sesuai profil. Derivasi oleh subagent context baru; TC dipetakan ke phase, task penulisan test ditambahkan.
12. Enforce [Task Granularity](#task-granularity-rules) dan [Phase Size Limit](#phase-size-limit). Huruf phase berubah → kolom `Phase` dan header TC test plan ikut. P3: tentukan ulang `**Verify:**` dari jumlah phase kerja setelah pecah (≤ 3 → `final`, lebih → `phase`).
13. `${BUBATR_HOME}/STAGES/A/00-workflow-status.md` › `## Active Refactoring Cycles`, baris ADR: kolom Plan = path plan, Test Plan = path TP (atau `off`).
14. Isi `## Detail Plans` sesuai [Auto Detail](#auto-detail), lalu `Est. token` ([Estimasi Token](#estimasi-token)).
15. Laporkan: profil + skor, mode verify, jumlah phase, TC per tipe, hasil smoke-run integration, `external_writes`, total estimasi token.

## Estimasi Token

Tabel `Phase status` tujuh kolom, urutan tetap (lihat template): `Phase | Status | Commit SHA | Depends on | Est. token | Token | Durasi`. Isi `Est. token` **terakhir**, setelah test plan ditulis dan phase dipecah:

```text
builder  = 30k + 25k × jumlah task
verifier = 50k + 15k × jumlah TC unit / integration / statis    (0 kalau tidak ada)
Est      = builder + verifier        dibulatkan ke 5k, ditulis ~NNNk
```

- Verify `final`: per phase hanya `builder`, perkiraan verifier final di bawah tabel. Verify `off`: hanya `builder`.
- Di bawah tabel: catatan kasar (kalibrasi satu project, satu putaran, tanpa sesi koordinator; phase dengan putaran perbaikan pernah 2–4×), dan dua total: `satu putaran` dan `dengan putaran temuan` (×1,7, dari satu sampel — sebut itu).
- `Token` dan `Durasi` = `—`, diisi [`exec`](./exec-ops.md#pemakaian).

## Auto Detail

Hanya plan bersumber ADR. **Phase kerja** = section phase di plan final tanpa judul `Gate:` (bukan jumlah phase `Migration Plan`), dihitung setelah pecah phase.

- **≥ 5 phase kerja** → otomatis jalankan Protocol [`plan-detail.md`](./plan-detail.md) tanpa menunggu user: main plan jadi index + status tracker, satu file per phase (termasuk `Gate:`) di `STAGES/overlays/plans/<plan-id>/`. Beri tahu user + jumlah phase.
- **< 5** → satu file, placeholder: `## Detail Plans` + `_Belum dibuat. Jalankan \`bubat-r plan-detail <plan-id>\` untuk generate per-phase detail files._`

## Task Granularity Rules

Tiap task wajib: **Target** (file path + symbol konkret, bukan "auth module"), **Aksi** (verb konkret: `extract`, `hapus`, `tulis ulang`, `pindahkan`, `tambah`, `update`), **Gate** (test pass, grep empty, build clean).

| Tidak diterima | Ganti dengan |
|---|---|
| "refactor auth middleware" | "extract `verifyToken()` dari `middleware/auth.go:45` ke `lib/jwt.go` — gate: `go build ./...` clean + `TestAuthMiddleware` pass" |
| "update tests" | "update `TestDWHClient` di `client_test.go:12` — tambah case: nil db returns error" |
| "cleanup old code" | "hapus `legacy/dwhduck_cli.go` — gate: `grep -r 'defaultDuckDBCLI' .` returns empty" |
| "pisah module" | "buat `tools/dwhduck/go.mod` dengan `module dwhduck`, tambah `replace` ke root — gate: `cd tools/dwhduck && go mod tidy` clean" |

- Migration Plan ADR sudah granular → salin jadi checklist; masih high-level → decompose per file / symbol di `Shape Implementasi`. Junior harus bisa kerjakan satu task tanpa baca seluruh ADR.
- Task / gate yang menulis permanen di luar mesin (`environment.external_writes`, [`plan-gates.md`](./plan-gates.md#config)) diawali `⚠️ menulis permanen: <apa, ke mana>`.
- Satu plan = satu repo. Bagian ADR di repo lain → `Explicit non-goals` + dampak ke urutan merge / rollout.

## Phase Size Limit

Satu phase selesai dalam satu context baru (satu subagent `bubat-r exec`).

- **Maks 10 task per phase** (`### Acceptance` tidak dihitung). Lebih → pecah; jangan gabung / abstrakkan task supaya muat. Kurang dari 10 tapi berat (banyak file, rewrite besar, suite lama) → boleh pecah.
- Tiap pecahan bisa di-commit sendiri dengan build dan gate hijau. Huruf diurutkan ulang (A, B, C, ...); `Depends on`, tabel `Phase status`, kolom `Phase` test plan ikut; `**Test cases:**` ikut ke pecahan yang memuat task bukti TC itu.
- Total phase (termasuk `Gate:`) maks 10 (`A`–`J`). Lebih → pecah, laporkan jumlahnya dan sarankan ADR.

**Rule:** refactor plan harus bisa dikerjakan junior tanpa baca seluruh ADR.

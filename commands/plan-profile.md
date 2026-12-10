# bubat-r plan — profil
- Companion ke [`commands/plan.md`](./plan.md). `plan` menilai profil risiko tiap plan, lalu otomatis memilih lingkup test plan, mode verifikasi, dan effort subagent; `exec` hanya membaca header plan. Tujuan: biaya verifikasi sebanding harga cacat yang lolos (rename package tidak perlu verifier per phase; cutover data perlu).
- **Prinsip:** otomasi boleh **menaikkan** pengamanan dan memilih verifikasi lebih murah, tapi **tidak boleh mematikan** quality gates / test plan (hanya flag user `--no-gates`, `--no-test-plan`). Ragu = berisiko: faktor tanpa bukti skor 1, tandai `asumsi`. Tiap skor wajib sebut bukti (section ADR, path, angka baseline).
## Faktor
| Faktor | 0 | 1 | 2 | Bukti dari |
|---|---|---|---|---|
| Perubahan perilaku | tidak ada (rename, move, hapus dead code) | ekuivalensi: implementasi baru, perilaku sama | sengaja berubah | ADR `Keputusan`, kolom Replacement Inventory |
| Reversibilitas | `git revert` cukup | state / config ikut berubah | migrasi data / skema, kontrak eksternal (API publik, format file, event) | `Planned changes` (migrasi, skema, `*.proto`, `openapi*`, handler publik), ADR `Konsekuensi` |
| Domain | tooling, docs, build | logika bisnis biasa | uang, auth / izin, konkurensi, data ownership | path / symbol Inventory / Planned changes, ADR `Affected BUBAT-R Areas` |
| Baseline coverage package disentuh | semua > 80% | terendah 50–80% | < 50%, package baru tanpa test, tidak terukur | tabel `## Quality gates`; gates off → 1 `asumsi` |
| Risk ADR | ≤ 1 risk callout ringan | 2–3 | ≥ 4, atau evidence `Contradicted` / `Covered with Critical Risk` | `## Risk callouts`, `## BUBAT-R Evidence Source` |

**Skor → profil:** 0–1 **P0 Ringan** (disarankan, lihat [P0](#p0)) · 2–4 **P2 Struktural** · 5–7 **P3 Standar** · ≥ 8 **P4 Kritis**. `P1` khusus issue-only ([`plan-issues.md`](./plan-issues.md)), bukan dari skor.
**Floor** (menang atas skor): Reversibilitas = 2 → min **P4**; evidence `Contradicted` / `Covered with Critical Risk` → min **P3**; Domain = 2 → min **P3**. Gates off → maks **P3** (P4 butuh integration); skor / floor menuntut P4 → peringatan di `## Profil`, laporkan user.

### P0
Skor awal ≤ 1 dan tanpa floor: sebelum quality gates diterapkan, tanya user — `Profil P0 (skor <n>): perubahan ini tampak tanpa risiko perilaku. Jalankan ulang dengan --no-gates "<alasan>" --no-test-plan "<alasan>", atau lanjut sebagai P2?` Lanjut → P2. Jangan matikan apa pun tanpa jawaban user.

## Waktu Penilaian
1. **Skor awal** — setelah ekstraksi ADR (Protocol step 5): empat faktor tanpa coverage. Untuk keputusan P0 dan floor.
2. **Skor final** — setelah baseline quality gates (step 10): tambah coverage. Menentukan step 11 (test plan) dan header.

## Efek Profil
| | P2 Struktural | P3 Standar | P4 Kritis |
|---|---|---|---|
| Lingkup TC | Inventory (ekuivalensi + `cek`) dan Risk callout | penuh ([Derivasi TC](./test-plan.md#derivasi-tc)) | penuh |
| Batas TC `unit` / `integration` / `statis` per phase kerja | 3 | 5 | 5 |
| Verify | `final` | `final` bila ≤ 3 phase kerja, selain itu `phase` | `phase` |
| Effort penulis TC · builder · verifier | medium · medium · medium | high · medium · medium | high · medium · high |
| Integration oleh verifier | audit test + Results `Gate: integration` di SHA sama, tanpa up ulang | sama P2 | up / test / down ulang |

- TC `cek` tidak dihitung batas, tanpa subagent: koordinator `exec` menjalankan ([`exec.md` › TC cek](./exec-ops.md#tc-cek)). Batas terlampaui → prioritas Risk callout, lalu negatif; sisanya `## Di luar cakupan`, alasan `batas profil <Px>`. TC dari [temuan di luar TC](./exec-ops.md#temuan-di-luar-tc) tidak dihitung.
- Model semua subagent: header `**Model:**`, default `sonnet`; `plan` tidak memilih model lain sendiri, user boleh ubah.
- **Verify** `phase`: verifier setelah tiap phase ber-TC `unit` / `integration` / `statis`; phase `✔ done` bila TC-nya `PASS`. `final`: tanpa verifier per phase (`cek` tetap per phase oleh koordinator); setelah phase terakhir, verifier periksa semua TC sekaligus; jangan merge phase sebelum test plan `✔ pass`. Lebih murah, tapi cacat awal ketahuan di akhir. `off`: test plan off, tanpa verifier.
- Profil tidak mengubah effort sesi `plan`; jangan sarankan plan ulang karena effort (kedalaman ditangani effort penulis TC / verifier).

## Override
`bubat-r plan <adr-id> --profile P3`, atau di bawah floor: `--profile P2 "<alasan>"` (alasan wajib; kosong → tanya user). Skor tetap dihitung dan ditulis, profil ditandai `override user`. Header boleh diedit manual sebelum `exec`.

## Output di Plan
Header setelah `**Test plan:**` — `**Profil:** P3 (skor 6)`, `**Verify:** phase`, `**Model:** sonnet`, `**Effort:** penulis TC high · builder medium · verifier medium` (satu baris masing-masing). Issue-only: `**Profil:** P1 — issue-only` + `**Verify:** off`. `**Test plan:** off` (flag user): profil tetap dinilai, `**Verify:** off`. Section setelah `## Quality gates`:

```markdown
## Profil
**Profil:** P3 — skor 6, floor: domain = 2 → min P3
**Penilaian:** otomatis   <!-- atau: override user — <alasan> -->
| Faktor | Skor | Bukti |
|---|---|---|
| Domain | 2 | Inventory: `ledger/post.go` (posting saldo) |
```

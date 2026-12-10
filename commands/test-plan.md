# bubat-r test-plan
Test plan = spesifikasi perilaku **independen** dari plan. Plan: *cara mengubah kode*; test plan: *cara tahu hasilnya benar*. Builder (subagent `exec`) kerja dari plan, verifier (subagent terpisah) menilai terhadap test plan. TC diturunkan dari ADR dan kode, **bukan** dari task / gate / acceptance plan. Test plan menentukan **perilaku apa** yang terbukti, bukan berapa persen. Panggil: `bubat-r test-plan <plan-id | path plan>`.

## Kapan Berlaku
Wajib untuk mode ADR. Tidak dibuat untuk `--no-test-plan "<alasan>"` (alasan wajib). Gates off hanya membatasi [tipe TC](#tipe-tc). Path (`${BUBATR_HOME}`): plan `STAGES/overlays/plans/<plan-id>.md` (+ `<plan-id>/phase-<X>.md`); ADR dari header `**Companion to:**`; output `STAGES/overlays/test-plans/TP-<plan-id>.md`, satu per plan, tiap TC dipetakan ke satu phase.

## Batas Baca (independensi)
- **Boleh:** ADR (`Keputusan`, `Konsekuensi`, `Shape Implementasi`, `BUBAT-R Evidence Source`, `Migration Plan`); plan (header, `## Goal`, `### Inventory being replaced / added`, `### Explicit non-goals`, `## Risk callouts`, `## Quality gates`, tabel `Phase status`, per phase hanya judul, `Depends on`, `### Summary`, `### Planned changes`); kode (signature, contract, test yang ada) pada symbol di Inventory / Planned changes.
- **Dilarang:** `### Tasks`, `### Acceptance`, `### Executed changes`, `### Results`, `### Findings`, `### Notes` — jalan pikir builder; dibaca = test plan jadi salinan plan. Dari `bubat-r plan`, derivasi dijalankan **subagent context baru** ([Protocol](#protocol) step 3).

## Derivasi TC
| Sumber | Jadi TC |
|---|---|
| Poin `Keputusan` ADR | perilaku positif setelah refactor |
| Item `Inventory` yang diganti | ekuivalensi perilaku teramati (input → output, error, side effect) |
| `Risk callout` | min. satu TC negatif / regresi yang membuktikan mitigasi |
| `Konsekuensi (Negatif)` | batas: apa boleh berubah, apa tidak |
| Contract kode (error, invariant, idempotency, urutan) | kasus tepi: nil / kosong / duplikat / konkuren / gagal sebagian |
| Guard / dependency lewat wiring (setter, DI, route / middleware) | bukti lewat rakitan produksi: cabut pemasangan → test gagal |
| Aturan di satu route / pintu masuk | pintu masuk lain yang mencapai efek sama (cari pemanggil lain) |
| `Explicit non-goals` teramati | "tidak berubah" (mis. format output API lama) |

Tiap risk callout dan poin Keputusan **wajib** punya TC atau masuk `## Di luar cakupan` dengan alasan konkret. Satu TC = satu perilaku; Expected = fakta yang bisa di-assert. **Profil** (header `**Profil:**`, [`plan-profile.md`](./plan-profile.md#efek-profil); tanpa baris = P3): P2 hanya Inventory (ekuivalensi + `cek`) dan Risk callout; P3 / P4 semua sumber. Batas TC `unit` / `integration` / `statis` per phase kerja: P2 = 3, P3 / P4 = 5 (`cek` tidak dihitung). Lebih → prioritas Risk callout, lalu negatif; sisanya `## Di luar cakupan`, alasan `batas profil <Px>`.

### Tipe TC
| Tipe | Bukti | Kapan |
|---|---|---|
| `unit` | test otomatis suite biasa | default |
| `integration` | suite integration, `up` / `down` dari `quality-gates.yaml` | hanya nyata terhadap service sungguhan; hanya gates on; selalu phase `Gate: integration` |
| `statis` | verifier baca kode + build / type-check / validasi config, tanpa menjalankan perilaku | artefak yang baru terbukti di `Gate: integration` (script e2e, seed, fixture, config deployment) |
| `cek` | command non-test dengan output ditentukan, dijalankan koordinator `exec` tanpa subagent | struktur, bukan perilaku (symbol lama hilang, import hilang) |

- `statis`: wajib `**Runtime:** TC-04 (phase F — Gate: integration)` (tempat perilaku dibuktikan); Expected hanya yang bisa dinilai tanpa menjalankan. Bisa jadi test suite biasa → bukan `statis`. Gates off: tanpa `integration`; skenario deployment → `## Di luar cakupan`; `statis` boleh dengan `**Runtime:** tidak dibuktikan — gates off`.
- `cek`: wajib persis `**Command:** \`<cmd>\`` dan `**Expect:**` salah satu `empty` / `exit 0` / `exit <n>` / `contains \`<teks>\``. Read-only, tanpa tulis file / container, harus bisa gagal, path diperiksa (jangan tebak dari nama). Tidak memenuhi → jadikan `unit`.

**Pemetaan ke Phase:** `Phase` = phase **pertama** di mana perilaku sudah ada di kode (rangkaian beberapa phase → phase terakhirnya). Phase A additive: ekuivalensi biasanya belum bisa, kecuali komponen baru di A. `integration` → `Gate: integration`. Phase sudah `✔ done` / `✅ merged` → phase pending terdekat sesudahnya (jadi bukti regresi).

## Standar Bukti
Satu standar untuk builder (dipenuhi sebelum commit) dan verifier (dinilai). Kriteria yang tidak tertulis di sini atau di TC bukan alasan `FAIL`, kecuali mutasi tambahan. TC `unit` wajib `**Level bukti:**` dan `**Mutasi:**` setelah `**Expected:**`; TC `integration` juga, tapi `**Mutasi:** -` boleh (verifier cukup audit assertion).

**Level bukti** — pilih terendah yang tetap gagal saat perilaku salah; boleh lebih dari satu: `fungsi` (panggil langsung) · `handler` (handler / server action, dependency tiruan) · `rakitan` (wiring produksi mis. `buildApp`, lewat HTTP; wajib untuk guard / dependency via wiring) · `render` (komponen dirender, assert yang tampil + isi form terkirim; wajib untuk Expected UI — hasil action / `load` saja tidak cukup) · `DB nyata` (bukan memori / mock, ter-skip = gagal; wajib untuk lock, transaksi, constraint, query) · `deployment` (`up` / `down`, hanya `integration`).

**Mutasi** — 1–3 perubahan kecil yang membuat Expected salah; test **gagal** di tiap mutasi. Target konkret (symbol, kondisi, baris wiring, field), bukan "rusak guard-nya"; symbol belum ada → sebut perannya. Prioritas: guard / wiring dicabut, kondisi / filter dibalik / dibuang, lock / transaksi dihapus, field render / kirim dihapus. Min. satu mutasi menyasar kasus negatif. Cara jalan (builder = verifier): salin repo (`cp`, bukan worktree) ke direktori sementara di luar working tree, symlink dependency besar (`node_modules`, vendor, cache), mutasi di salinan, jalankan test, hapus salinan. **Jangan** mutasi di working tree. Test DB nyata jangan diputus (`timeout`, kill); setelah run cek dan laporkan data / schema sisa.

**Kriteria umum** (semua `unit` / `integration`, tidak ditulis ulang): assertion memeriksa nilai, error, side effect di Expected termasuk negatif (bukan "tidak error / nil"); jalan di level dan mode tertulis, 0 skip; tiap mutasi menggagalkan test; Expected tidak dipersempit diam-diam. Verifier boleh coba mutasi lain: lolos pada mutasi yang melanggar Expected → `FAIL`, tulis di Deviation Log. TC lama tanpa Level bukti / Mutasi: pakai kriteria umum, verifier pilih mutasi.

## Protocol
1. ADR companion tidak terbaca → berhenti, laporkan.
2. Turunkan TC ([Batas Baca](#batas-baca-independensi), [Derivasi TC](#derivasi-tc)). Dari `bubat-r plan`: spawn **satu** subagent (tanpa worktree) dengan [Prompt Penulis TC](#prompt-penulis-tc), `model` dari `**Model:**`, `effort` penulis TC dari `**Effort:**` (P2 medium, P3 / P4 high); sesi `plan` tidak menulis TC. Manual: kerjakan langsung, patuhi Batas Baca; sesi yang sudah melihat section terlarang (termasuk plan yang terlampir di context) wajib spawn penulis TC seperti dari `plan`. `PERTANYAAN` penulis ditanyakan ke user sekaligus; jawabannya dicatat di plan `## Keputusan lanjutan` (bernomor, bertanggal), lalu dikirim ke penulis (`SendMessage`). Penulis boleh menulis hasil ke satu file scratchpad supaya koordinator menyalin tanpa ketik ulang. Klaim penulis "tidak ada X" (API, route) diverifikasi dengan pencarian di kode sebelum ditanyakan; komentar kode bukan bukti.
3. Tulis TP ([format](#format-output), buat `test-plans/` bila perlu). Uji tiap `cek` read-only: pendeteksi perubahan harus **gagal** sekarang; penjaga "tidak berubah" lulus sekarang dan terbukti bisa gagal (path ada di `git ls-files`, pola cocok isi saat ini). Gagal syarat → perbaiki atau jadikan `unit`, laporkan. Lalu tiap env / key config / flag / path yang disebut Given / Expected sebagai sudah ada harus terbaca kode non-test: `git grep -F '<nama>' -- . ':(exclude)*_test.*' ':(exclude)*.test.*' ':(exclude)*.spec.*'` tidak kosong (nama yang dibuat task plan dikecualikan). Kosong → perbaiki TC; asal dari ADR → `## Di luar cakupan` sebagai `**ADR salah.**`, laporkan user. Terakhir **prasyarat runtime**: tiap route / aksi di Given / Expected dibaca handler-nya, harus bisa berhasil (atau gagal persis seperti Expected) dengan feature flag, mode auth, role, dan status subjek yang disebut Given. Route yang cuma ada tetapi dijawab 503 / 409 di kondisi itu = TC mustahil.
4. Sambungkan ke plan: header `**Test plan:** \`STAGES/overlays/test-plans/TP-<plan-id>.md\``; header phase ber-TC setelah `**Depends on:**`: `**Test cases:** TC-03, TC-07` (bentuk detail: di `phase-<X>.md`). Phase kerja dengan TC `unit`: satu task per file test — `- [ ] tulis test \`<TestName>\` di \`<path_test>\` — bukti TC-03, TC-04 — gate: \`<test cmd> -run <TestName>\` pass`; `<test cmd>` lengkap (env sesuai `environment.constraints`, mode nyata untuk DB / service, bukan mock yang membuatnya skip), gate pass + 0 skip; builder boleh ganti nama asal disebut di Executed changes. `Gate: integration`: task skenario per TC `integration`, dan task yang menjalankan `**Runtime:**` tiap `statis`. `cek`: tanpa task.
5. Task tambahan tunduk [Phase Size Limit](./plan.md#phase-size-limit). Dari `plan`: split terjadi sesudahnya; huruf phase berubah → kolom `Phase` dan header TC wajib ikut. Manual: phase > 10 task → jangan pecah, laporkan dan sarankan.
6. `${BUBATR_HOME}/STAGES/A/00-workflow-status.md` › `## Active Refactoring Cycles`: kolom `Test Plan` = path TP (tambah kolom bila belum ada, baris lain `—`).
7. Laporkan: jumlah TC per tipe dan per phase, risk callout tercakup, isi `## Di luar cakupan`.

## Prompt Penulis TC
```text
Tulis test case untuk plan <path plan>, ADR <path ADR>. Kembalikan isi `## Test Cases` dan `## Di luar cakupan` sesuai
<path absolut test-plan.md> (seluruh aturannya); baca hanya file command itu. DILARANG git worktree, spawn subagent, ubah file.
- Baca hanya yang diizinkan "Batas Baca". Plan / phase hanya lewat filter ini, jangan Read / cat:
  awk '/^### (Tasks|Acceptance|Executed changes|Results|Findings|Notes)/{s=1;next} /^##/{s=0} !s' <file>
- Tiap route / aksi di Given / Expected: baca handler-nya; pastikan jalan dengan feature flag, mode auth, role, dan status subjek di Given. Tidak bisa dibuktikan: jangan ditulis, jadikan PERTANYAAN. Komentar kode bukan bukti "tidak ada".
- Cari perilaku yang bisa salah, bukan meringkas plan: utamakan negatif, tepi, ekuivalensi lama vs baru. Tiap risk callout dan poin Keputusan: min. satu TC, atau Di luar cakupan dengan alasan konkret.
- Gates <on|off> (off: tanpa integration). Profil <P2|P3|P4>: lingkup dan batas per "Profil". Mutasi menyebut symbol yang sudah kamu baca, atau peran symbol dari Planned changes. Path Command cek sudah diperiksa.
- Expected tidak bisa ditentukan dari ADR / kode: jangan mengarang; setelah dua section tulis `PERTANYAAN: <apa> — usul: <jawaban>`. Dipanggil untuk satu phase / keputusan tambahan (exec.md › Sisip Pekerjaan): tulis hanya itu, penomoran dan format ikut TP yang ada.
Jawaban akhir: dua section itu saja, lalu satu baris jumlah TC per phase.
```

## Format Output
Template tanpa baris kosong agar ringkas; di file beri baris kosong antar blok. TC `cek`: `**Phase:**` / `**Tipe:**` / `**Sumber:**`, lalu `**Command:**` dan `**Expect:**` ([Tipe TC](#tipe-tc)).

```markdown
# Test Plan: <plan-id>
**Companion to:** `STAGES/overlays/plans/<plan-id>.md` · **ADR:** `STAGES/overlays/adrs/<adr-file>.md` · **Generated by:** `bubat-r test-plan` · **Date:** YYYY-MM-DD
**Execution status:** ⏳ pending
## Status TC
| TC | Phase | Status | Tipe | Sumber | Bukti | SHA |
|---|---|---|---|---|---|---|
| TC-01 | B | ⏳ pending | unit | Keputusan #1 | `TestLedger_PostEntry` | — |
## Test Cases
### TC-01: <perilaku, satu kalimat>
**Phase:** B — <judul> · **Tipe:** unit · **Sumber:** ADR › Keputusan #1
**Given:** <state awal konkret> · **When:** <aksi / input> · **Expected:** <nilai, error, side effect>
**Level bukti:** fungsi, DB nyata
**Mutasi:** hapus cek saldo di `Ledger.PostEntry`; `PostEntry` tidak menulis baris jurnal
**Bukti (rencana):** `TestLedger_PostEntry` di `ledger/post_test.go`
**Pass criteria:**
- [ ] test ada dan assertion-nya memeriksa Expected (bukan hanya "tidak error")
- [ ] test jalan di Level bukti, tiap Mutasi membuat test gagal
- [ ] `go test ./ledger -run TestLedger_PostEntry` pass
## Di luar cakupan
| Item | Sumber | Alasan |
|---|---|---|
## Deviation Log
| TC | Phase | Status | Deviasi | Catatan |
|---|---|---|---|---|
```

- Urutan kolom `## Status TC` tetap (`exec` membaca posisi, `Status` kolom ke-3). `Phase` hanya huruf. Status: `⏳ pending`, `PASS`, `FAIL`, `BLOCKED`, `WAIVED`. `PASS` / `FAIL` / `BLOCKED` hanya verifier ([`exec.md` › Verifier](./exec-verifier.md#verifier)); `cek` oleh koordinator ([TC cek](./exec-ops.md#tc-cek)); `WAIVED` hanya keputusan user, alasan di Deviation Log. `**Execution status:**` (diisi koordinator `exec`): `⏳ pending` → `🚧 in progress` → `✔ pass` (semua `PASS` / `WAIVED`) atau `❌ fail`.
- **Rule:** plan bilang cara membangun, test plan bilang cara membuktikan; yang membangun bukan yang membuktikan, tapi standar buktinya sama. Tiap TC wajib Expected yang bisa di-assert dan Pass criteria terukur.

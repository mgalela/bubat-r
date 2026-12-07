# Stage J Eval

Ukur nilai tambah Stage J (`AGENTS.md` hirarkis) di atas artifacts `reconstruction/`.

Pertanyaan yang dijawab:

1. **C vs B** — apakah root + child `AGENTS.md` menurunkan biaya / menaikkan akurasi dibanding artifacts saja?
2. **D vs C** — apakah child docs perlu, atau root index saja cukup?
3. **Break-even** — berapa task sampai biaya generate + refresh Stage J terbayar?
4. **Staleness** — seberapa cepat `AGENTS.md` basi setelah code berubah?

## Files

| File | Fungsi |
|---|---|
| `tasks.template.json` | Template task set (8 task: locate, boundary, change, bugfix, control) |
| `parse-sessions.js` | `init` → generate `runs.csv`; `parse` → metrics + report dari JSONL Claude Code |
| `staleness-audit.template.md` | Audit sampel klaim `AGENTS.md` setelah N commit |

## Kondisi

| Cond | Isi worktree target |
|---|---|
| A | repo mentah — tanpa `reconstruction/`, tanpa `AGENTS.md`, tanpa integrasi bubat-r |
| B | `reconstruction/` + integrasi bubat-r default (apa yang dipakai sekarang) |
| C | B + root `AGENTS.md` + semua child `AGENTS.md` hasil Stage J |
| D | B + root `AGENTS.md` saja |

A opsional (hanya untuk konteks seberapa besar nilai rekonstruksi secara umum). Keputusan Stage J dari **B, C, D**.

## Langkah

### 1. Siapkan task set

```bash
cp tools/stage-j-eval/tasks.template.json <eval-dir>/tasks.json
```

Isi dari artifacts (`02`, `05`, `06`, `08`, `12`) lalu **verifikasi manual di code**. Aturan:

- prompt identik di semua kondisi, tanpa menyebut `AGENTS.md` / `reconstruction/` / bubat-r
- minimal 1 task di area dengan contradiction di `12-drift-ambiguity-report.md` (uji "no false certainty")
- 1 control task di area yang **tidak** dapat child doc (T08)
- `relevant_paths` = fragmen path yang dicari agent; dipakai untuk hitung `explore_before_relevant`

### 2. Siapkan worktree per kondisi

Commit setup tiap kondisi supaya reset antar-run tidak menghapus file kondisi.

```bash
cd <target-repo>
for c in A B C D; do git worktree add -b eval-$c ../eval-$c HEAD; done

# A: buang semua context
(cd ../eval-A && git rm -rq --ignore-unmatch reconstruction .bubat-r AGENTS.md CLAUDE.md && \
  find . -name AGENTS.md -not -path './.git/*' -delete && git commit -qam "eval: cond A")

# B: buang semua AGENTS.md
(cd ../eval-B && find . -name AGENTS.md -not -path './.git/*' -exec git rm -q {} + ; git commit -qm "eval: cond B")

# C: biarkan semua AGENTS.md
# D: buang child AGENTS.md, sisakan root
(cd ../eval-D && find . -mindepth 2 -name AGENTS.md -not -path './.git/*' -exec git rm -q {} + ; git commit -qm "eval: cond D")
```

**Claude Code**: pastikan `AGENTS.md` benar-benar dimuat. Bila tool tidak auto-load `AGENTS.md`, tambahkan `CLAUDE.md` berisi `@AGENTS.md` di tiap direktori yang punya `AGENTS.md` (kondisi C dan D saja), lalu commit. Tanpa ini C ≈ B karena docs tidak terbaca, dan hasilnya mengukur loading, bukan isi.

Kalau `reconstruction/` / `AGENTS.md` sebelumnya belum di-commit di target, copy dulu lalu commit di tiap worktree.

### 3. Generate daftar run

```bash
node tools/stage-j-eval/parse-sessions.js init \
  --tasks <eval-dir>/tasks.json --conditions B,C,D --reps 2 --out <eval-dir>/runs.csv
```

Urutan run diacak (kolom `order`) supaya drift model/waktu tidak bias ke satu kondisi.

### 4. Jalankan tiap run

Satu run = **sesi baru**, model sama, mode permission sama. Awali prompt dengan marker:

```text
[EVAL:T01-C-r1] Where is <Entity X> created and persisted? ...
```

Contoh headless:

```bash
cd ../eval-C
claude -p "[EVAL:T01-C-r1] $(jq -r '.tasks[] | select(.id=="T01") | .prompt' <eval-dir>/tasks.json)"
```

Setelah task `change` / `bugfix`: jalankan `verify_cmd`, catat hasil, lalu reset:

```bash
git reset -q --hard && git clean -fdq
```

Jangan reuse sesi, jangan `/clear` lalu lanjut di sesi yang sama (session file sama → metrics tercampur).

### 5. Score manual

Isi kolom di `runs.csv`:

- `score` — 0/1/2 per rubric task
- `false_claims` — jumlah klaim salah/overclaim (termasuk certainty palsu di area contradiction)
- `session_id` — opsional; kosong = dicari via marker

Score sebaiknya dilakukan **blind** (sembunyikan kolom `condition` saat menilai).

### 6. Biaya Stage J

Jalankan `bubat-r export docr` di sesi baru dengan marker `[EVAL:COST-J-generate]`, dan satu refresh (`impact`/`gap` yang menyentuh `AGENTS.md`) dengan `[EVAL:COST-J-refresh-1]`. Baris `COST-*` di `runs.csv` dipakai untuk hitung break-even.

### 7. Parse

```bash
node tools/stage-j-eval/parse-sessions.js parse \
  --tasks <eval-dir>/tasks.json --runs <eval-dir>/runs.csv --baseline B
```

Output: `<eval-dir>/metrics.csv` (per run) dan `<eval-dir>/report.md` (per kondisi, per task vs baseline, decision hints).

### 8. Staleness

Setelah ~20–50 commit di target, isi `staleness-audit.template.md` di repo target asli (bukan worktree eval).

## Metrics

| Metric | Arti |
|---|---|
| `cost_units` | biaya relatif harga input token: `input + 1.25×cache_write_5m + 2×cache_write_1h + 0.1×cache_read + 5×output`. Metric utama. |
| `context_tokens` | total token input (incl. cache) seluruh turn |
| `explore_calls` | Read/Grep/Glob/LS + Bash eksplorasi (cat, grep, rg, find, ls, sed, ast-index, …) |
| `explore_before_relevant` | jumlah explore call sebelum tool call pertama yang menyentuh `relevant_paths` |
| `relevant_touched` | 1 bila agent pernah menyentuh `relevant_paths` |
| `irrelevant_reads` | file unik di-Read yang bukan relevant dan bukan context doc |
| `context_reads` / `agents_md_reads` | baca `AGENTS.md` / `CLAUDE.md` / `reconstruction/` / `.bubat-r/` — bukti docs dipakai |
| `edits_relevant` | edit yang kena `relevant_paths` |
| `tool_errors`, `duration_s`, `turns`, `delegations` | pendukung |

Usage di-dedupe per `message.id` (Claude Code menulis satu baris JSONL per content block dengan usage yang sama). Transkrip subagent di `<session-id>/` ikut dihitung.

## Aturan Keputusan

| Hasil | Keputusan |
|---|---|
| C hemat < 15% vs B **dan** score tidak naik | Stage J opsional; default ke D atau hapus |
| D ≈ C (±10% cost, score tidak turun) | buang child docs, root index saja |
| false claims C > B | cek overclaim/staleness child docs sebelum dipakai lagi |
| C jelas lebih baik + staleness ≤ 10% | pertahankan; tambah consumer internal (`plan`/`exec` baca `AGENTS.md` terdekat) |

Threshold bisa diubah via `--threshold`. Dengan < 6 run per kondisi, hasil hanya indikatif.

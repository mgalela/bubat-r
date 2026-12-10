#!/usr/bin/env bash
# bubat-r exec — cek mekanis koordinator. Aturan: exec.md, exec-ops.md.
#
#   start    <plan> <X> [--lanjut] [--msg M]   tandai 🚧, commit dokumen, catat PRE
#   base     <plan> <X>                        catat PRE baru (putaran temuan, resume)
#   check    <plan> <X> [--pre SHA]            cek hasil builder + anti-akal + daftar TC
#   verified <plan> <X> [TC-xx ...]            cek sesudah verifier
#   done     <plan> <X> [--token T] [--durasi D] [--msg M] [file ...]
#   doc      <plan> <message> [file ...]       commit dokumen
#   sisa     <plan>                            status phase, TC belum lulus, item keamanan
#   prompt   <plan> <X> <builder|verifier>     rakit prompt subagent dari template exec-<peran>.md
#            [--batasan T]... [--tulis T] [--pesan T] [--msg M] [--tc "TC-xx ..."]
#            [--pre SHA] [--base-r SHA] [--putaran perbaikan|temuan] [--audit]
#
# Exit: 0 ok · 1 cek gagal · 2 salah pakai / prasyarat · 3 butuh keputusan user.
# Env BUBATR_TRAILER: trailer commit (opsional).
set -uo pipefail

die() { echo "exec.sh: $*" >&2; exit 2; }

[ $# -ge 2 ] || die "pakai: exec.sh <start|base|check|verified|done|doc|sisa|prompt> <plan> ..."
CMD=$1; PLAN_ARG=$2; shift 2
[ -f "$PLAN_ARG" ] || die "plan tidak ada: $PLAN_ARG"

CDIR=$(cd "$(dirname "$0")" && pwd -P)
TOP=$(git rev-parse --show-toplevel 2>/dev/null) || die "bukan repo git"
TOP=$(cd "$TOP" && pwd -P)
PLAN=$(cd "$(dirname "$PLAN_ARG")" && pwd -P)/$(basename "$PLAN_ARG")
case $PLAN in */STAGES/overlays/plans/*.md) ;; *) die "plan harus di STAGES/overlays/plans/" ;; esac
BHOME=${PLAN%/STAGES/overlays/plans/*}
ID=$(basename "$PLAN" .md)
case $BHOME in "$TOP"/*) HREL=${BHOME#"$TOP"/} ;; *) HREL= ;; esac
EX=(); [ -n "$HREL" ] && EX=(":(top,exclude)$HREL")
STATE_DIR=$(cd "$TOP" && cd "$(git rev-parse --git-dir)" && pwd -P)/bubat-r-exec

g() { git -C "$TOP" "$@"; }
header() { grep -m1 "^\*\*$1:\*\*" "$PLAN" | sed "s/^\*\*$1:\*\* *//"; }
hash_of() {
  [ -f "$1" ] || { echo -; return; }
  if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}
worktrees() { g worktree list | wc -l | tr -d ' '; }
dirty() { g status --porcelain -- . ${EX[@]+"${EX[@]}"}; }

TP=$(header 'Test plan' | sed -n 's/^`\([^`]*\)`.*/\1/p')
[ -n "$TP" ] && TP=$BHOME/$TP
[ -n "$TP" ] && [ ! -f "$TP" ] && die "test plan di header tidak ada: $TP"
GATES=$(header 'Quality gates')
SLUG=$(grep -m1 '^| *Branch plan *|' "$PLAN" | sed -n 's/^[^`]*`\([^`]*\)`.*/\1/p')
[ -n "$SLUG" ] || SLUG=$(echo "$ID" | tr 'A-Z' 'a-z')

phase_file() { echo "${PLAN%.md}/phase-$1.md"; }
phase_text() { # <X>
  local f; f=$(phase_file "$1")
  if [ -f "$f" ]; then cat "$f"
  else awk -v h="^## Phase $1( |$)" '$0 ~ h {p=1;print;next} /^## /{p=0} p' "$PLAN"; fi
}
need_phase() {
  [[ $1 =~ ^[A-Z]$ ]] || die "phase = satu huruf A-Z"
  [ -n "$(phase_text "$1")" ] || die "phase $1 tidak ada di plan"
}
task_count() { phase_text "$1" | awk '/^### Tasks/{f=1;next} /^### /{f=0} /^## /{f=0} f' | grep -c '^- \['; }
open_boxes() { phase_text "$1" | awk '/^### (Tasks|Acceptance)/{f=1;next} /^### /{f=0} /^## /{f=0} f' | grep -c '^- \[ \]'; }
phase_status() { phase_text "$1" | grep -m1 '^\*\*Status:\*\*' | sed 's/^\*\*Status:\*\* *//; s/ *$//'; }

# TC belum PASS / WAIVED. <phase|.> <tipe-regex> → "TC-01 unit"
tc_open() {
  [ -n "$TP" ] || return 0
  awk -F'|' -v p="$1" -v t="$2" '/^## Status TC/{f=1;next} /^## /{f=0}
    f && $2 ~ /TC-/ { ph=$3; ty=$5; id=$2; gsub(/ /,"",ph); gsub(/ /,"",ty); gsub(/ /,"",id)
      if ((p=="." || ph==p) && ty ~ "^(" t ")$" && $4 !~ /PASS|WAIVED/) print id, ty }' "$TP"
}

state_write() { # <X> <key> <value>
  mkdir -p "$STATE_DIR"; local f=$STATE_DIR/$ID-$1
  { [ -f "$f" ] && grep -v "^$2=" "$f"; echo "$2=$3"; } > "$f.tmp"; mv "$f.tmp" "$f"
}
state_read() { sed -n "s/^$2=//p" "$STATE_DIR/$ID-$1" 2>/dev/null; }
record_base() { # <X>
  rm -f "$STATE_DIR/$ID-$1"
  state_write "$1" PRE "$(g rev-parse HEAD)"
  state_write "$1" QG "$(hash_of "$BHOME/quality-gates.yaml")"
  state_write "$1" WT "$(worktrees)"
  state_write "$1" BRANCH "$(g branch --show-current)"
}

rewrite() { # <file> <awk args...>
  local f=$1 t; shift; t=$(mktemp)
  awk "$@" "$f" > "$t" && cat "$t" > "$f"; rm -f "$t"
}
set_phase() { # <X> <status> <sha|-> <token|-> <durasi|->
  local x=$1 st=$2 sha=$3 tok=$4 dur=$5 f
  rewrite "$PLAN" -F'|' -v OFS='|' -v x="$x" -v st="$st" -v sha="$sha" -v tok="$tok" -v dur="$dur" '
    /^## /{sec=$0}
    { c=$2; gsub(/^ +| +$/,"",c) }
    (sec ~ /^## Phase status/ || sec ~ /^## Detail Plans/) && /^\|/ && (c==x || index(c, x " ")==1) {
      if (sec ~ /status/) { $3=" " st " "; if (sha!="-") $4=" " sha " "
        if (NF>=9) { if (tok!="-") $7=" " tok " "; if (dur!="-") $8=" " dur " " } }
      else $4=" " st " "
    }
    {print}'
  f=$(phase_file "$x"); [ -f "$f" ] || f=$PLAN
  rewrite "$f" -v h="^## Phase $x( |$)" -v st="$st" -v sha="$sha" -v whole="$([ "$f" = "$PLAN" ] && echo 0 || echo 1)" '
    BEGIN{p=whole}
    !whole && /^## /{p = ($0 ~ h)}
    p && /^\*\*Status:\*\*/ && !s {$0="**Status:** " st "  "; s=1}
    p && sha!="-" && /^\*\*Commit SHA:\*\*/ && !c {$0="**Commit SHA:** " sha "  "; c=1}
    {print}'
}

commit_docs() { # <message> [file ...]
  local msg=$1 f; shift
  if [ -z "$HREL" ] || g check-ignore -q "$BHOME"; then
    echo "commit dokumen dilewati: \${BUBATR_HOME} di luar repo / di-ignore"; return 0
  fi
  local files=()
  for f in "$PLAN" "${PLAN%.md}" "$TP" "$BHOME/STAGES/A/00-workflow-status.md" "$BHOME/quality-gates.yaml" "$@"; do
    [ -n "$f" ] && [ -e "$f" ] || continue
    case $f in /*) ;; *) f=$PWD/$f ;; esac
    g check-ignore -q "$f" || files+=("$f")
  done
  g add -- "${files[@]}" || die "git add gagal"
  if g diff --cached --quiet -- "${files[@]}"; then echo "commit dokumen: tanpa perubahan"; return 0; fi
  local trailer=(); [ -n "${BUBATR_TRAILER:-}" ] && trailer=(-m "$BUBATR_TRAILER")
  g commit -q -m "$msg" ${trailer[@]+"${trailer[@]}"} -- "${files[@]}" || die "git commit gagal"
  echo "commit dokumen: $(g rev-parse --short HEAD)"
}

# Isi blok ```text di bawah heading "Prompt <Peran>".
template() { # <file> <heading>
  awk -v h="^#+ $2\$" '$0 ~ h {f=1} f && /^[[:space:]]*```text/ {p=1; next} p && /^[[:space:]]*```/ {exit} p' "$1"
}
# Ganti placeholder di $T. Tidak ada = template berubah, berhenti.
fill() { # <placeholder> <nilai>
  local pat=$1 val=$2
  [[ $T == *"$pat"* ]] || die "template berubah, placeholder tidak ada: $pat"
  T=${T//"$pat"/$val}
}
env_constraints() {
  awk '/^environment:/{f=1;next} /^[^ #]/{f=0}
    f && /^  constraints:/{c=1; v=$0; sub(/^  constraints: */,"",v); sub(/ *#.*$/,"",v); if (v!="" && v!="[]") print "!inline"; next}
    c && /^ *- /{sub(/^ *- */,""); if (!sub(/^"/,"") ) sub(/^\047/,""); sub(/["\047] *(#.*)?$/,""); print; next}
    c && /^ *[A-Za-z_]+:/{c=0}' "$BHOME/quality-gates.yaml" 2>/dev/null
}
tc_type() { awk -F'|' -v id="$1" '/^## Status TC/{f=1;next} /^## /{f=0} f { i=$2; t=$5; gsub(/ /,"",i); gsub(/ /,"",t); if (i==id) print t }' "$TP"; }

case $CMD in
prompt)
  [ $# -ge 2 ] || die "prompt <plan> <X> <builder|verifier>"; X=$1; ROLE=$2; shift 2; need_phase "$X"
  case $ROLE in builder|verifier) ;; *) die "peran = builder | verifier" ;; esac
  CONS=(); TULIS="tidak ada yang diizinkan"; PESAN=; CMSG=; TCS=; PRE=; BASE_R=; ROUND=; AUDIT=0
  while [ $# -gt 0 ]; do
    case $1 in --audit) AUDIT=1; shift; continue ;; esac
    [ $# -ge 2 ] || die "opsi butuh nilai: $1"
    case $1 in
      --batasan) CONS+=("$2") ;; --tulis) TULIS=$2 ;; --pesan) PESAN=$2 ;; --msg) CMSG=$2 ;;
      --tc) TCS=$2 ;; --pre) PRE=$2 ;; --base-r) BASE_R=$2 ;; --putaran) ROUND=$2 ;;
      *) die "opsi tidak dikenal: $1" ;;
    esac; shift 2
  done
  [ -n "$PRE" ] || PRE=$(state_read "$X" PRE)
  [ -n "$PRE" ] || die "PRE tidak tercatat; jalankan start dulu atau pakai --pre"
  BR=$(state_read "$X" BRANCH); [ -n "$BR" ] || BR=$(g branch --show-current)

  CFG=$(env_constraints)
  [ "$CFG" != '!inline' ] || die "environment.constraints inline tidak didukung; tulis sebagai list"
  LIST=$( [ -z "$CFG" ] || echo "$CFG"; [ ${#CONS[@]} -eq 0 ] || printf '%s\n' "${CONS[@]}" )
  [ -n "$LIST" ] || { LIST=-; echo "catatan: tanpa environment.constraints; susun dari komentar config, kirim lewat --batasan" >&2; }

  PF=$(phase_file "$X")
  if [ ! -f "$PF" ]; then PF="section \`## Phase $X\` di plan itu"; fi

  shopt -u patsub_replacement 2>/dev/null
  if [ "$ROLE" = builder ]; then
    T=$(template "$CDIR/exec-builder.md" 'Prompt Builder')
    [ -n "$T" ] || die "template builder tidak ada di $CDIR/exec-builder.md"
    if [ -z "$TCS" ] && [ -n "$TP" ]; then
      TCS=$(awk -F'|' -v p="$X" '/^## Status TC/{f=1;next} /^## /{f=0} f && $2 ~ /TC-/ { i=$2; ph=$3; gsub(/ /,"",i); gsub(/ /,"",ph); if (ph==p) print i }' "$TP")
    fi
    TCS=$(echo $TCS | sed 's/ /, /g'); [ -n "$TCS" ] || TCS=-
    if [ -z "$CMSG" ]; then
      TITLE=$(phase_text "$X" | grep -m1 -E "^#+ Phase $X( |\$)" | sed -E "s/^#+ Phase $X *(—|-|:)? *//")
      CMSG="refactor($SLUG): phase $X${TITLE:+ — $TITLE}"
    fi
    fill '<path absolut ${BUBATR_HOME}/commands/test-plan.md>' "$CDIR/test-plan.md"
    fill '${BUBATR_HOME}' "$BHOME"
    fill '<X>' "$X"
    fill '<path plan>' "$PLAN"
    fill '<path phase file atau section>' "$PF"
    fill '<path absolut TP-<plan-id>.md atau ->' "${TP:--}"
    fill '<TC-ID, ... atau ->' "$TCS"
    fill '<nama branch>' "$BR"
    fill '<PRE>' "$PRE"
    fill '<commit message>' "$CMSG"
    fill '<external_writes yang diizinkan beserta batasnya, atau "tidak ada yang diizinkan">' "$TULIS"
    fill '<environment.constraints, satu baris per item, atau ->' "$LIST"
  else
    T=$(template "$CDIR/exec-verifier.md" 'Prompt Verifier')
    [ -n "$T" ] || die "template verifier tidak ada di $CDIR/exec-verifier.md"
    [ -n "$TP" ] || die "plan tanpa test plan: tanpa verifier"
    POST=$(state_read "$X" POST); [ -n "$POST" ] || die "POST tidak tercatat; jalankan check dulu"
    [ -n "$TCS" ] || TCS=$(tc_open "$X" 'unit|integration|statis' | awk '{print $1}')
    [ -n "$TCS" ] || die "tidak ada TC untuk verifier di phase $X"
    INTEG=; IL=
    for tc in $TCS; do [ "$(tc_type "$tc")" = integration ] && INTEG=1; done
    L=$(echo "$T" | grep -m1 '^<Hanya putaran')
    [ -n "$L" ] || die "template berubah: baris putaran tidak ada"
    if [ -n "$ROUND" ]; then
      [ -n "$BASE_R" ] || die "--putaran butuh --base-r"
      fill "$L" "Putaran $ROUND. Base putaran: $BASE_R."
    else fill "$L"$'\n' ""; fi
    L='Integration: <baris sesuai profil>'
    if [ -z "$INTEG" ]; then fill "$L"$'\n' ""
    else
      case $(header 'Profil') in
        *P4*) [ "$AUDIT" = 1 ] || IL='jalankan up / test / down sendiri.' ;;
      esac
      [ -n "${IL:-}" ] || IL='jangan up ulang; audit assertion terhadap Expected dan ### Results phase Gate: integration (pass / fail / skip). Results tidak di SHA = HEAD atau tanpa test itu: jalankan.'
      fill '<baris sesuai profil>' "$IL"
    fi
    fill '<path absolut ${BUBATR_HOME}/commands/test-plan.md>' "$CDIR/test-plan.md"
    if [ -n "$HREL" ]; then fill '<${BUBATR_HOME} relatif>' "$HREL"
    else fill " ':(exclude)<\${BUBATR_HOME} relatif>'" ""; fi
    fill '<X>' "$X"
    fill '<path absolut TP>' "$TP"
    fill '<path plan>' "$PLAN"
    fill '<path phase file / section>' "$PF"
    fill '<nama branch>' "$BR"
    fill '<PRE>' "$PRE"
    fill '<POST>' "$POST"
    fill '<TC-ID, ...>' "$(echo $TCS | sed 's/ /, /g')"
    fill '<environment.constraints, satu baris per item, atau ->' "$LIST"
  fi
  [ -z "$PESAN" ] || T=$T$'\n\n'$PESAN
  mkdir -p "$STATE_DIR"; OUT=$STATE_DIR/$ID-$X.$ROLE.md
  printf '%s\n' "$T" > "$OUT"
  echo "prompt: $OUT"
  ;;

start)
  [ $# -ge 1 ] || die "start <plan> <X>"; X=$1; shift; need_phase "$X"
  OK=0; MSG="docs($SLUG): phase $X — mulai"
  while [ $# -gt 0 ]; do case $1 in
    --lanjut) OK=1 ;; --msg) MSG=$2; shift ;; *) die "opsi tidak dikenal: $1" ;; esac; shift; done
  ST=$(phase_status "$X")
  case $ST in *done*|*merged*) die "phase $X sudah selesai: $ST" ;; esac
  case $ST in *'in progress'*) ;; *)
    D=$(dirty); [ -z "$D" ] || { echo "working tree kotor di luar \${BUBATR_HOME}:"; echo "$D"; exit 2; } ;;
  esac
  N=$(task_count "$X")
  ISSUES=; [ -n "$TP" ] && ISSUES=$(grep -F "**Issue ke phase $X.**" "$TP")
  if [ "$OK" = 0 ] && { [ "$N" -gt 10 ] || [ -n "$ISSUES" ]; }; then
    echo "BUTUH KEPUTUSAN — belum ada yang diubah. Ulangi dengan --lanjut sesudah user menjawab."
    [ "$N" -gt 10 ] && echo "task: $N (> 10)"
    [ -n "$ISSUES" ] && echo "$ISSUES"
    exit 3
  fi
  OLD=; case $ST in *'in progress'*) OLD=$(state_read "$X" PRE) ;; esac
  set_phase "$X" '🚧 in progress' - - -
  commit_docs "$MSG"
  record_base "$X"
  [ -z "$OLD" ] || state_write "$X" PRE "$OLD"   # resume: PRE lama tetap
  echo "phase $X: $N task"
  echo "branch: $(state_read "$X" BRANCH)"
  echo "PRE: $(state_read "$X" PRE)"
  echo "TC phase: $(tc_open "$X" '.*' | awk '{printf "%s(%s) ", $1, $2}')"
  ;;

base)
  [ $# -eq 1 ] || die "base <plan> <X>"; need_phase "$1"; record_base "$1"
  echo "PRE: $(state_read "$1" PRE)"
  ;;

check)
  [ $# -ge 1 ] || die "check <plan> <X>"; X=$1; shift; need_phase "$X"
  PRE=
  while [ $# -gt 0 ]; do case $1 in --pre) PRE=$2; shift ;; *) die "opsi tidak dikenal: $1" ;; esac; shift; done
  [ -n "$PRE" ] || PRE=$(state_read "$X" PRE)
  [ -n "$PRE" ] || die "PRE tidak tercatat; pakai --pre <sha>"
  g cat-file -e "$PRE^{commit}" 2>/dev/null || die "PRE tidak dikenal: $PRE"
  FAILS=0
  fail() { echo "FAIL: $1"; shift; [ $# -gt 0 ] && echo "$1" | head -20; FAILS=$((FAILS+1)); }

  B=$(state_read "$X" BRANCH)
  [ -z "$B" ] || [ "$B" = "$(g branch --show-current)" ] || fail "branch aktif bukan $B: $(g branch --show-current)"
  echo "commit PRE..HEAD:"; g log --format='  %h %s' "$PRE..HEAD"
  if [ -n "$HREL" ]; then
    for c in $(g rev-list "$PRE..HEAD"); do
      F=$(g -c core.quotepath=off show --name-only --format= "$c")
      IN=$(echo "$F" | awk -v h="$HREL/" 'index($0,h)==1' | head -1)
      OUT=$(echo "$F" | awk -v h="$HREL/" 'NF && index($0,h)!=1' | head -1)
      [ -n "$IN" ] && [ -n "$OUT" ] && fail "commit campur kode + \${BUBATR_HOME}: $(g log -1 --format=%h "$c")"
    done
  fi
  D=$(dirty); [ -z "$D" ] || fail "working tree kotor" "$D"
  N=$(open_boxes "$X"); [ "$N" = 0 ] || fail "$N checkbox Tasks/Acceptance belum tercentang"
  WT=$(state_read "$X" WT)
  [ -z "$WT" ] || [ "$(worktrees)" -le "$WT" ] || fail "git worktree bertambah"

  H=$(g diff "$PRE..HEAD" -- . ${EX[@]+"${EX[@]}"} | grep -nE '^\+.*(nolint|eslint-disable|noqa|#\[allow|rubocop:disable|shellcheck disable|@ts-ignore|@ts-expect-error|@ts-nocheck|type: *ignore|pragma: *no cover|istanbul ignore|c8 ignore|v8 ignore|t\.Skip|\.skip\(|\.only\(|\bxit\(|\bxdescribe\(|pytest\.mark\.(skip|xfail)|@Disabled|@Ignore)')
  [ -z "$H" ] || fail "anti-akal: suppression / skip (cek apakah disebut task)" "$H"
  H=$(g diff "$PRE..HEAD" -- ':(top,glob)**/*_test.*' ':(top,glob)**/*.test.*' ':(top,glob)**/*.spec.*' ':(top,glob)**/test_*.py' ':(top,glob)**/tests/**' ${EX[@]+"${EX[@]}"} \
    | grep -nE '^\+.*\b[A-Za-z_]*[Ss]kip[A-Za-z_]*\(' | grep -vE ':\+[[:space:]]*(func|def|(async )?function) ')
  [ -z "$H" ] || fail "anti-akal: skip lewat helper (cek definisinya)" "$H"

  case $GATES in
    off*) echo "gates off: cek manual config linter / coverage repo yang berubah" ;;
    *)
      PROT=()
      while IFS= read -r p; do [ -n "$p" ] && PROT+=(":(top)$p"); done < <(
        awk '/^protected:/{f=1;next} /^[^ #]/{f=0} f && /^ *- /{sub(/^ *- */,""); sub(/ *#.*$/,""); gsub(/["\047]/,""); print}' "$BHOME/quality-gates.yaml" 2>/dev/null)
      if [ ${#PROT[@]} -gt 0 ]; then
        H=$(g diff --name-only "$PRE..HEAD" -- "${PROT[@]}")
        [ -z "$H" ] || fail "file protected berubah (cek apakah disebut task)" "$H"
      fi
      QG=$(state_read "$X" QG)
      [ -z "$QG" ] || [ "$QG" = "$(hash_of "$BHOME/quality-gates.yaml")" ] || fail "quality-gates.yaml berubah"
      ;;
  esac

  state_write "$X" POST "$(g rev-parse HEAD)"
  echo "POST: $(g rev-parse HEAD)"
  echo "TC verifier: $(tc_open "$X" 'unit|integration|statis' | awk '{printf "%s ", $1}')"
  for tc in $(tc_open "$X" cek | awk '{print $1}'); do
    echo "TC cek $tc:"
    awk -v h="^### $tc:" '$0 ~ h {f=1;next} /^##/{f=0} f && /^\*\*(Command|Expect):\*\*/' "$TP"
  done
  [ "$FAILS" = 0 ] && { echo "CHECK OK"; exit 0; }
  echo "CHECK FAIL ($FAILS)"; exit 1
  ;;

verified)
  [ $# -ge 1 ] || die "verified <plan> <X> [TC ...]"; X=$1; shift; need_phase "$X"
  POST=$(state_read "$X" POST); [ -n "$POST" ] || die "POST tidak tercatat; jalankan check dulu"
  FAILS=0
  [ "$(g rev-parse HEAD)" = "$POST" ] || { echo "FAIL: HEAD bergeser dari $POST"; FAILS=1; }
  D=$(dirty); [ -z "$D" ] || { echo "FAIL: working tree kotor"; echo "$D"; FAILS=1; }
  WT=$(state_read "$X" WT)
  [ -z "$WT" ] || [ "$(worktrees)" -le "$WT" ] || { echo "FAIL: git worktree bertambah"; FAILS=1; }
  OPEN=$(tc_open "$X" 'unit|integration|statis' | awk '{print $1}')
  if [ $# -gt 0 ]; then OPEN=$(echo "$OPEN" | grep -xF -f <(printf '%s\n' "$@")); fi
  [ -z "$OPEN" ] || { echo "FAIL: TC belum PASS / WAIVED: $(echo $OPEN)"; FAILS=1; }
  [ "$FAILS" = 0 ] && { echo "VERIFIED OK"; exit 0; }
  exit 1
  ;;

done)
  [ $# -ge 1 ] || die "done <plan> <X>"; X=$1; shift; need_phase "$X"
  TOK=-; DUR=-; MSG="docs($SLUG): phase $X — selesai"; FILES=()
  while [ $# -gt 0 ]; do case $1 in
    --token) TOK=$2; shift ;; --durasi) DUR=$2; shift ;; --msg) MSG=$2; shift ;;
    --*) die "opsi tidak dikenal: $1" ;; *) FILES+=("$1") ;; esac; shift; done
  N=$(open_boxes "$X"); [ "$N" = 0 ] || { echo "FAIL: $N checkbox belum tercentang"; exit 1; }
  OPEN=$(tc_open "$X" '.*' | awk '{printf "%s ", $1}')
  [ -z "$OPEN" ] || { echo "FAIL: TC belum PASS / WAIVED: $OPEN"; exit 1; }
  SHA=$(g log -1 --abbrev=8 --format=%h -- . ${EX[@]+"${EX[@]}"})
  set_phase "$X" '✔ done' "$SHA ($(date +%F))" "$TOK" "$DUR"
  commit_docs "$MSG" ${FILES[@]+"${FILES[@]}"}
  echo "phase $X: ✔ done @$SHA"
  ;;

doc)
  [ $# -ge 1 ] || die "doc <plan> <message> [file ...]"; MSG=$1; shift
  commit_docs "$MSG" "$@"
  ;;

sisa)
  echo "Phase status:"
  awk '/^## /{f = /^## Phase status/} f && /^\|/' "$PLAN"
  if [ -n "$TP" ]; then
    echo "TC belum PASS / WAIVED:"; tc_open . '.*' | sed 's/^/  /'
    echo "Keamanan:"; grep -F '**Keamanan.**' "$TP"
  fi
  true
  ;;

*) die "subcommand tidak dikenal: $CMD" ;;
esac

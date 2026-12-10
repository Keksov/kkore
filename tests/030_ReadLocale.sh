#!/usr/bin/env bash
# ReadLocale — static check of kkore's own files (and the kbool root's
# kbool.sh and bin/*) for `read` calls that bash's UTF-8 `read` bugs can hit,
# and for LC_ALL assignments a readonly LC_ALL breaks (the kbool core read
# audit, docs/dev/read-audit-core/PLAN.md R3 / R2-C; a port of
# kklass/tests/156_ReadLocale.sh, itself a port of kcl/tests/016_ReadLocale.sh,
# kcl README §1.6; kkore CONTRIBUTING.md "Reading text"):
#   bug 1  bash 5.1 / 5.2: a lone UTF-8 lead byte and the delimiter after it
#          are taken as one character, so the line runs on into the next
#          (a `read` whose delimiter is LF or another printable byte). The
#          LAST line is hit too: with no next line the read runs to EOF,
#          returns 1, and keeps the LF in the value when IFS holds no LF —
#          every here-string ends in that LF (`<<<` adds it), and so does
#          `< <(printf '%s\n' ...)`;
#   bug 2  every bash: a timed read that times out inside a multibyte
#          character loses the bytes after its first.
#
# A `read` passes the main check when one of these holds:
#   P  an `LC_ALL=C` prefix on the read itself (rule G then wants it in the
#      non-readonly branch of a guard);
#   L  its function sets `local ... LC_ALL=C` on an earlier line WITHOUT a
#      guard (rule G flags that local), or behind the readonly guard (`[[
#      ${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C`, `if [[ ${LC_ALL[@]@a} !=
#      *r* ]]; then local LC_ALL=C`) when the function is on the PINOK list
#      with the reason why a readonly LC_ALL cannot reach the read in another
#      locale than C (a guarded local pins nothing under a readonly C.UTF-8);
#   N  it is untimed (no `-t`, also inside combined flags like `-rt`, no
#      array-expanded options) and reads with `-d ''` or `-N` (neither is
#      hit by bug 1);
#   Z  a `read -t 0` probe (it reads nothing);
#   R  it is the first line of an `if [[ ${LC_ALL[@]@a} == *r* ]]; then`
#      branch (only a readonly LC_ALL takes it, and the C locale cannot be
#      had there; the other branch is checked as any read);
#   A  its function is on the ALLOW list below, with the reason.
# And the last-line rule (E): a read fed by a here-string or by
# `< <(printf ...)` on the same line is flagged unless P, L or N holds or its
# function is on the EALLOW list with the reason why its LAST field cannot
# end in a lone lead byte (or why the effect is harmless), when
#   * its IFS holds no LF — an `IFS=X` prefix without `\n` in X, or no
#     prefix in a function that assigned IFS on an earlier line (the LF is
#     kept in the value), or
#   * its rc is used — `if` / `while` / `until` / `elif` / `||` / `&&` on the
#     line (the read returns 1 at that last line, whatever IFS).
# A default-IFS read whose rc is not used passes E: a kept LF is trailing IFS
# whitespace and is trimmed.
# mapfile / readarray are never hit and are not checked; prefer them for
# whole-file and command-output line loops.
#
# Rule G (LC_ALL assignments). Under a readonly LC_ALL a plain `LC_ALL=x`
# aborts up to the nearest eval or the top level, `local LC_ALL[=x]` fails
# with a message, and a prefix `LC_ALL=x cmd` prints a message the command's
# own `2>/dev/null` does not catch — and under `set -e` (in a substitution:
# with inherit_errexit) the failed prefix assignment ENDS the shell, inside a
# `{ ...; } 2>/dev/null` group or not (the group only makes the death
# silent). So every LC_ALL assignment — local / declare / typeset / export /
# readonly with a value, a plain one, `+=`, a prefix, `unset LC_ALL`,
# `printf -v LC_ALL`, an `eval` string that assigns it — is flagged unless it
# is the only one in the NON-readonly branch of an exact guard:
#   [[ ${LC_ALL[@]@a} == *r* ]] || ASSIGNMENT          (the rest of the line)
#   if [[ ${LC_ALL[@]@a} != *r* ]]; then ASSIGNMENT     (up to ; else / ; elif / ; fi)
#   if [[ ${LC_ALL[@]@a} == *r* ]]; then ...; else ASSIGNMENT
#   the line right after `if|elif [[ ${LC_ALL[@]@a} != *r* ]]; then`, or
#   after a bare `else` (or on an `else ...` line) of an `== *r*` head
# — or its function is on GALLOW with the reason. Also flagged: the guard
# written `${LC_ALL@a}` (it exits a set -u shell when LC_ALL is unset;
# `${LC_ALL[@]@a}` does not, and sees an unset readonly too). Not flagged:
# `export LC_ALL` without a value (a readonly's export attribute: the
# readonly branch's `$(export LC_ALL; exec TOOL)`), `declare -p ... LC_ALL`,
# `env LC_ALL=C cmd` (no shell assignment), a case pattern `LC_ALL=*)`.
#
# Scanned: kkore's *.sh outside tests/, docs/, examples/, bench/, and the
# kbool root's kbool.sh and its bin/* shell scripts (a shebang naming bash or
# sh; kkore's tests assume the kbool tree, they source ../../ktests).
# Comment lines and here-document bodies are skipped; the text of a
# double-quoted string is blanked first (a message saying "(read it ...)" is
# prose) unless it holds `$(` or a `read -OPTION` (generated code such as
# `eval "IFS=: read -r ..."` is checked); single-quoted strings and escaped
# characters are skipped while looking for the quotes. A `}` at the start of
# a line ends the function: reads after it are top-level (function ''). An
# ALLOW / EALLOW / GALLOW / PINOK entry that no longer matches a flagged (or,
# PINOK, a guarded-pinned) line fails too, so the lists stay honest. The
# patterns and the scanner are checked against sample lines and sample
# functions.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KTESTS_LIB_DIR="$SCRIPT_DIR/../../ktests"
source "$KTESTS_LIB_DIR/ktest.sh"

kt_test_init "ReadLocale" "$SCRIPT_DIR" "$@"

ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TOP="$(cd "$ROOT/.." && pwd)"

# "FILE FUNCTION" -> the reason the reads there are safe without the C locale
# (the core read audit's R1 table, docs/dev/read-audit-core/R1_TABLE.md)
PLAIN2="an image's line 1 (ASCII) and its plain line, read with two line reads: a merge with line 3 (no <US> in it) only lengthens the last stamped FILE field, and the fields the caller uses come first"
PROCSTAT="a /proc/PID/stat line: the comm field (any bytes) sits mid-line, the line ends in ASCII digits"
declare -A ALLOW=(
    ['kimage.sh kk._img_kid']="the fresh process's why text, written with printf '%s' (no LF: the read ends at EOF, where bug 1 has no next line to merge into), and its NAME.ht 'MS MS' timings (ASCII digits, pattern-checked)"
    ['kimage.sh kk._img_prune']="$PLAIN2 (prune uses the fields 0-7); and a background writer's marker NAME.bg (time, token, pid, tag, pgid: ASCII fields kimgbg writes)"
    ['kimage.sh kk._img__forgetmine']="$PLAIN2 (forget uses the field 8, the request hash)"
    ['kimgbg.sh kk._imgbg_marker']="its own marker: time, token, pid, tag, pgid (ASCII fields it writes itself)"
    ['kimgbg.sh kk._imgbg_spawn']="$PROCSTAT"
    ['kimgbg.sh kk._imgbg_watch']="1-second timed waits on the inner writer's stdout pipe: only the rc (EOF / timeout) is used, never the value, so a merge (bug 1) or bytes lost mid-character (bug 2) touch nothing anyone reads"
    ['kimgbg.sh kk._imgbg_main']="$PROCSTAT"
    ['kimgbg.sh kk._imgbg_write']="$PLAIN2 (the background writer uses the field 0, the write time)"
    ['kimghit.sh kk._image__check']="$PLAIN2 (only after kk._image__hdr failed; it uses the field 0, the write time); and the dates-mode NAME.NONCE.ref nonce (hex digits)"
    ['kimghit.sh kk._image_hfile']="a hold 'TIME REASON', one line: rc 1 at its end is covered by '|| [[ -n \$t ]]'; a REASON ending in a lone lead byte (a Latin-1 path at its end) keeps the LF in a status text only, no decision reads it"
    ['kimghit.sh kk._image_prep']="/proc/version (MSYS / Cygwin only): ASCII"
)

# rule E: "FILE FUNCTION" -> why the LAST field of its here-string / printf
# reads cannot end in a lone UTF-8 lead byte, or why a kept LF is harmless
declare -A EALLOW=(
)

# rule G: "FILE FUNCTION" -> why its LC_ALL assignment needs no guard
declare -A GALLOW=(
)

# rule L: "FILE FUNCTION" -> why its guarded `local LC_ALL=C` still pins the
# reads after it (a readonly LC_ALL skips the local)
declare -A PINOK=(
    ['kimghit.sh kk._image__hdr']="a readonly C or POSIX is bytes already; any other readonly value returns 2 (a plain load) before the read"
)

q="'"
# a NAME=VALUE prefix's VALUE: unquoted text, '...', "..." ($'..' = $ + '..')
VAL="([^[:space:]${q}\"]|${q}[^${q}]*${q}|\"[^\"]*\")*"
# the start of a `read` command: line start or a command separator / keyword,
# and an optional keyword (then, do, else, ...), then optional NAME=VALUE
# prefixes (IFS=, LC_ALL=C); group 4 = the prefixes
RD_PAT="(^|[;&|({!)\"])[[:space:]]*((then|do|else|elif|if|while|until)[[:space:]]+)?((([A-Z_]+=${VAL})[[:space:]]+)*)((builtin|command)[[:space:]]+)?read[[:space:]]"
# an IFS assignment: group 2 = its value
IFS_PAT="(^|[[:space:];(])IFS=(${VAL})([[:space:];]|$)"
# a read fed by a here-string or by printf through a process substitution
FEED_PAT="<<<|<[[:space:]]*<\([[:space:]]*(command[[:space:]]+)?printf[[:space:]]"
# the tokens blank() steps over: an escaped character, a single-quoted
# string, a double-quoted string (escapes honoured); the leftmost one wins
TOK_PAT='\\.|'"${q}[^${q}]*${q}"'|"([^"\\]|\\.)*"'
# a line whose read's rc is used (rule E)
RC_PAT='(^|[;&|({!)[:space:]])(if|while|until|elif)[[:space:]]|[|][|]|&&'

# rule G: the VALUE of an LC_ALL= word (as VAL, and a command separator or
# parenthesis ends it)
LCV="([^[:space:]${q}\";&|()<>]|${q}[^${q}]*${q}|\"[^\"]*\")*"
SEPC='(^|[;&|({!)[:space:]])'
# rule G: `local LC_ALL` with or without a value (a readonly's local fails)
LCL_PAT="${SEPC}local([[:space:]]+[^;&|()]*)?[[:space:]]LC_ALL([+]?=|[[:space:];)]|\$)"
# rule G: declare / typeset / export / readonly of LC_ALL with a value
LCD_PAT="${SEPC}(declare|typeset|export|readonly)([[:space:]]+[^;&|()]*)?[[:space:]]LC_ALL[+]?="
# rule G: unset LC_ALL; printf -v LC_ALL
LCU_PAT="${SEPC}unset([[:space:]]+[^;&|()]*)?[[:space:]]LC_ALL([[:space:];)]|\$)"
LCP_PAT="${SEPC}printf[[:space:]]+(-[[:alpha:]]+[[:space:]]+)*-v[[:space:]]*LC_ALL([[:space:];)]|\$)"
# rule G: an LC_ALL= / += word at the start of a command (after a separator
# or keyword and other NAME=VALUE words) — a plain assignment or a prefix,
# told apart by what follows its value; group 1 empty = the line start
LCA_PAT="(^|[;&|({!)])[[:space:]]*((then|do|else|elif|if|while|until|time)[[:space:]]+)?(([A-Z_]+=${VAL})[[:space:]]+)*LC_ALL([+]?)="
# rule G: an eval whose (raw) text assigns LC_ALL
LCE_PAT="${SEPC}eval[[:space:]].*LC_ALL[+]?="
# rule G: the exact guard forms
GD='\[\[[[:space:]]+\$\{LC_ALL\[@\]@a\}[[:space:]]+'
GA_RE='^[[:space:]]*'"$GD"'==[[:space:]]+\*r\*[[:space:]]+\]\][[:space:]]*\|\|[[:space:]]+(.*)$'
GB_RE='^[[:space:]]*(if|elif)[[:space:]]+'"$GD"'!=[[:space:]]+\*r\*[[:space:]]+\]\];[[:space:]]*then[[:space:]]+(.*[^[:space:]].*)$'
GC_RE='^[[:space:]]*(if|elif)[[:space:]]+'"$GD"'==[[:space:]]+\*r\*[[:space:]]+\]\];[[:space:]]*then([[:space:]]+(.*))?$'
GHEAD_RE='^[[:space:]]*(if|elif)[[:space:]]+'"$GD"'!=[[:space:]]+\*r\*[[:space:]]+\]\];[[:space:]]*then[[:space:]]*$'
ELSE_RE='^[[:space:]]*else([[:space:]]+(.*))?$'
FI_RE='(^|[;[:space:]])fi([[:space:];]|$)'

# rd_kind LINE — R: "C" (prefix), "Z" (probe), "N" (untimed -d ''/-N), "" (none)
rd_kind() {
    local l=$1
    R=''
    if [[ $l =~ (^|[[:space:]])LC_ALL=C[[:space:]]+([A-Z_]+=[^[:space:]]*[[:space:]]+)*((builtin|command)[[:space:]]+)?read[[:space:]] ]]; then R=C; return; fi
    if [[ $l =~ read[[:space:]]+(-[a-z]+[[:space:]]+)*-t[[:space:]]+0([[:space:]]|$) ]] && [[ ! $l =~ -t[[:space:]]+[^0[:space:]] ]]; then R=Z; return; fi
    if [[ ! $l =~ [[:space:]]-[a-zA-Z]*t && $l != *'[@]}"'* && $l != *':+-t'* ]]; then
        if [[ $l == *"-d ''"* || $l =~ [[:space:]]-N[[:space:]] ]]; then R=N; fi
    fi
}

# lc_count SEG — GC: the LC_ALL assignments in SEG (a blanked code text), GK:
# the kind of the first ("local", "declare", "unset", "printf -v", "plain",
# "append", "prefix")
lc_count() {
    local r m v
    GK='' GC=0
    r=$1
    while [[ $r =~ $LCL_PAT ]]; do GC=$(( GC + 1 )); GK=${GK:-local}; r=${r#*"${BASH_REMATCH[0]}"}; done
    r=$1
    while [[ $r =~ $LCD_PAT ]]; do GC=$(( GC + 1 )); GK=${GK:-${BASH_REMATCH[2]}}; r=${r#*"${BASH_REMATCH[0]}"}; done
    r=$1
    while [[ $r =~ $LCU_PAT ]]; do GC=$(( GC + 1 )); GK=${GK:-unset}; r=${r#*"${BASH_REMATCH[0]}"}; done
    r=$1
    while [[ $r =~ $LCP_PAT ]]; do GC=$(( GC + 1 )); GK=${GK:-'printf -v'}; r=${r#*"${BASH_REMATCH[0]}"}; done
    r=$1
    while [[ $r =~ $LCA_PAT ]]; do
        m=${BASH_REMATCH[0]} h=${BASH_REMATCH[1]} v=${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}
        r=${r#*"$m"}
        [[ $r =~ ^${LCV} ]] && r=${r:${#BASH_REMATCH[0]}}
        # a case pattern `LC_ALL=*)` at the line start is no assignment
        [[ -z $h && $r == ')'* ]] && continue
        GC=$(( GC + 1 ))
        [[ -z $GK ]] || continue
        if [[ -n $v ]]; then GK=append; continue; fi
        # more NAME=VALUE words, then the end of the command: a plain assignment
        while [[ $r =~ ^[[:space:]]+[A-Za-z_][A-Za-z0-9_]*=${LCV} ]]; do r=${r:${#BASH_REMATCH[0]}}; done
        if [[ $r =~ ^[[:space:]]*($|[;&|\)\}]) ]]; then GK=plain; else GK=prefix; fi
    done
}

# cut_branch SEG — BR: SEG up to its first `; else` / `; elif` / `; fi`, REST:
# the rest from there
cut_branch() {
    local s=$1 t c
    BR=$s REST=''
    for t in '; fi' '; else' '; elif'; do
        c=${s%%"$t"*}
        if (( ${#c} < ${#BR} )); then BR=$c REST=${s:${#c}}; fi
    done
}

# lc_line LINE RAW NEXT ELSEOK — G: what rule G flags on LINE (blanked; RAW
# the line as written): "@a", "eval", a kind of lc_count, or "" (nothing, or
# the one assignment of the non-readonly branch of an exact guard). NEXT=1:
# the line right after a guard head (all of it guarded); ELSEOK=1: an `else`
# line here belongs to an `== *r*` head. GN: the assignments seen.
lc_line() {
    local l=$1 raw=$2 seg='' rest=$1 c
    G='' GN=0
    if [[ $l == *'${LC_ALL@a}'* ]]; then G='@a'; GN=1; return 0; fi
    if [[ $raw =~ $LCE_PAT ]]; then G=eval; GN=1; return 0; fi
    [[ $l == *LC_ALL* ]] || return 0
    if (( $3 )); then
        seg=$l rest=''
    elif [[ $l =~ $GA_RE ]]; then
        seg=${BASH_REMATCH[1]} rest=''
    elif [[ $l =~ $GB_RE ]]; then
        cut_branch "${BASH_REMATCH[2]}"; seg=$BR rest=$REST
    elif [[ $l =~ $GC_RE ]]; then
        cut_branch "${BASH_REMATCH[3]}"; rest=$BR
        if [[ $REST == '; else'* ]]; then
            cut_branch "${REST#; else}"; seg=$BR rest+=$REST
        else
            rest+=$REST
        fi
    elif (( $4 )) && [[ $l =~ $ELSE_RE ]]; then
        cut_branch "${BASH_REMATCH[2]}"; seg=$BR rest=$REST
    fi
    lc_count "$seg"; c=$GC
    if (( c > 1 )); then G="$GK (more than one in a guarded branch)"; fi
    lc_count "$rest"
    if (( GC )); then G=$GK; fi
    GN=$(( c + GC ))
}

# blank LINE — B: LINE with the text of every double-quoted string that holds
# neither `$(` nor a `read -OPTION` replaced by "" (prose in messages is not
# code); escaped characters and single-quoted strings are stepped over, so a
# quote inside them pairs with nothing
blank() {
    local l=$1 out='' m
    while [[ $l =~ $TOK_PAT ]]; do
        m=${BASH_REMATCH[0]}
        out+=${l%%"$m"*}
        if [[ $m != '"'* || $m == *'$('* || $m =~ (^|[^[:alnum:]_])read[[:space:]]+-[a-zA-Z] ]]; then
            out+=$m
        else
            out+='""'
        fi
        l=${l#*"$m"}
    done
    B=$out$l
}

# a line that pins the C locale for the rest of its function (rule L)
PIN_RE='(^|[[:space:]])local[[:space:]]([^#]*[[:space:]])?LC_ALL=C([[:space:];]|$)'
# the head of a readonly-only branch (rule R)
RO_IF='^[[:space:]]*if[[:space:]]+\[\[[[:space:]]+\$\{LC_ALL\[@\]@a\}[[:space:]]+==[[:space:]]+\*r\*[[:space:]]+\]\];[[:space:]]+then[[:space:]]*$'
# a here-document operator (not <<<) and its word (from the raw line)
HD_RE='(^|[^<])<<(-?)[[:space:]]*\\?['"${q}"'"]?([A-Za-z_][A-Za-z0-9_]*)'

# scan_lines REL — scans the array L (the lines of REL). FLAG / EFLAG /
# GFLAG: "REL fn" -> the first flagged line (main check / rule E / rule G);
# PINUSE: the PINOK functions whose guarded pin passed a read; NSITE,
# NESITE, NGSITE count the read sites, the here-string / printf-fed ones and
# the lines with LC_ALL assignments.
declare -A FLAG=() EFLAG=() GFLAG=() PINUSE=()
NSITE=0 NESITE=0 NGSITE=0
scan_lines() {
    local rel=$1 line raw n=0 fn='' pinned=0 rog=-9 gh=-9 roact=0 fifs=0 blk v lacks pok gl hd='' hdt=0 t
    for line in "${L[@]}"; do
        n=$(( n + 1 ))
        if [[ -n $hd ]]; then
            t=$line
            (( hdt )) && t=${t#"${t%%[!$'\t']*}"}
            [[ $t == "$hd" ]] && hd=''
            continue
        fi
        if [[ $line =~ ^([A-Za-z_][A-Za-z0-9_.:-]*)\(\)[[:space:]]*\{ ]]; then
            fn=${BASH_REMATCH[1]} pinned=0 fifs=0 roact=0
        elif [[ $line == '}'* ]]; then
            fn='' pinned=0 fifs=0 roact=0     # the function ended: what follows is top level
            continue
        fi
        [[ $line =~ ^[[:space:]]*# ]] && continue
        raw=$line
        blank "$line"; line=$B
        # the guard context of this line: right after a head, an `else` of an
        # `== *r*` head, or the guard on the line itself
        gl=0
        (( gh == n - 1 )) && gl=1
        [[ $line == *'${LC_ALL[@]@a}'* ]] && gl=1
        (( roact )) && [[ $line =~ $ELSE_RE ]] && gl=1
        if [[ $line =~ $PIN_RE ]]; then
            if (( gl )); then (( pinned == 1 )) || pinned=2; else pinned=1; fi
        fi
        [[ $line =~ $RO_IF ]] && rog=$n
        if [[ $line == *LC_ALL* || $raw == *eval*LC_ALL* ]]; then
            lc_line "$line" "$raw" "$(( gh == n - 1 ))" "$roact"
            (( GN )) && NGSITE=$(( NGSITE + 1 ))
            if [[ -n $G ]]; then
                [[ -n ${GFLAG["$rel $fn"]+x} ]] || GFLAG["$rel $fn"]="$rel:$n: [$G] ${line#"${line%%[![:space:]]*}"}"
            fi
        fi
        # the guard heads and the `== *r*` blocks' else
        if [[ $line =~ $GHEAD_RE ]]; then
            gh=$n
        elif [[ $line =~ $GC_RE ]]; then
            [[ ${BASH_REMATCH[3]} =~ $FI_RE ]] || roact=1
        elif (( roact )) && [[ $line =~ $ELSE_RE ]]; then
            if [[ -z ${BASH_REMATCH[2]} ]]; then gh=$n; elif [[ ${BASH_REMATCH[2]} =~ $FI_RE ]]; then roact=0; fi
        elif (( roact )) && [[ $line =~ ^[[:space:]]*fi([[:space:];]|$) ]]; then
            roact=0
        fi
        # a here-document starts after this line (not inside an arithmetic ((...)))
        if [[ $line == *'<<'* && $line != *'(('* && $raw =~ $HD_RE ]]; then
            hd=${BASH_REMATCH[3]} hdt=0
            [[ -n ${BASH_REMATCH[2]} ]] && hdt=1
        fi
        if ! [[ $line =~ $RD_PAT ]]; then
            # an IFS assignment that is not a read's prefix sets the function's IFS
            if [[ $line =~ $IFS_PAT ]]; then
                if [[ ${BASH_REMATCH[2]} == *'\n'* ]]; then fifs=0; else fifs=1; fi
            fi
            continue
        fi
        blk=${BASH_REMATCH[4]}
        NSITE=$(( NSITE + 1 ))
        rd_kind "$line"
        # a pin counts: an unguarded one, or a guarded one on PINOK
        pok=0
        if (( pinned == 1 )); then
            pok=1
        elif (( pinned == 2 )) && [[ -n ${PINOK["$rel $fn"]+x} ]]; then
            pok=1
        fi
        if [[ $line =~ $FEED_PAT ]]; then
            NESITE=$(( NESITE + 1 ))
            if [[ $R != C && $R != N ]] && (( ! pok )); then
                lacks=$fifs
                if [[ " $blk" =~ $IFS_PAT ]]; then
                    v=${BASH_REMATCH[2]}
                    if [[ $v == *'\n'* ]]; then lacks=0; else lacks=1; fi
                fi
                [[ $line =~ $RC_PAT ]] && lacks=1
                if (( lacks )); then
                    [[ -n ${EFLAG["$rel $fn"]+x} ]] || EFLAG["$rel $fn"]="$rel:$n: ${line#"${line%%[![:space:]]*}"}"
                fi
            fi
        fi
        [[ -n $R ]] && continue
        if (( pok )); then
            (( pinned == 2 )) && PINUSE["$rel $fn"]=1
            continue
        fi
        (( rog == n - 1 )) && continue
        [[ -n ${FLAG["$rel $fn"]+x} ]] || FLAG["$rel $fn"]="$rel:$n: ${line#"${line%%[![:space:]]*}"}"
    done
}

# scan — kkore's files, then the kbool root's kbool.sh and bin/* (REL
# ../kbool.sh, ../bin/NAME); NTOP counts the root files scanned
NTOP=0
scan() {
    local f
    while IFS= read -r -d '' f; do
        L=()
        mapfile -t L < "$f"
        scan_lines "${f#"$ROOT"/}"
    done < <(find "$ROOT" \( -path "$ROOT/tests" -o -path "$ROOT/docs" -o -path "$ROOT/examples" \
                 -o -path "$ROOT/bench" -o -path "$ROOT/.git" \) -prune -o -name '*.sh' -type f -print0 | LC_ALL=C sort -z)
    for f in "$TOP/kbool.sh" "$TOP"/bin/*; do
        [[ -f $f ]] || continue
        L=()
        mapfile -t L < "$f"
        if [[ $f != *.sh && ! ${L[0]-} =~ ^'#!'.*[/[:space:]](ba)?sh([[:space:]]|$) ]]; then continue; fi
        scan_lines "../${f#"$TOP"/}"
        NTOP=$(( NTOP + 1 ))
    done
}

# fail_list TITLE TEXT — kt_test_fail with TEXT's backslashes kept (the
# failure line goes through echo -e: `$'\n'` would end the shown line)
fail_list() {
    local t=$2
    kt_test_fail "$1"$'\n'"${t//\\/\\\\}"
}

kt_test_start "the read pattern matches its samples and skips prose"
bad=''
for s in 'IFS= read -r x' '    while IFS= read -r -d "$d" -u 3 l || :; do' 'if ! IFS= read -r -N 1 c; then' \
         '{ read -r a < f; } 2>/dev/null' 'x=1; read -r y' 'LC_ALL=C IFS= read -r -u 0 l' \
         "    IFS=' ' read -r t r < f" "IFS=\$'\\x1f' read -r -a A <<<\"\$s\"" \
         "then IFS='\${separator}' read -r\${prop_read} <<< x" "else IFS=: read -r a b < <(printf x)" '    while (( n++ < 40 )) && IFS= read -r l; do' \
         'case $k in a) IFS= read -r ans ;; esac' 'builtin read -r l < f' '    command read -r l < f' \
         'eval "IFS=: read -r $vars <<< \$1"' "printf '%s\"' x; IFS= read -r l < f; echo \"y\""; do
    blank "$s"
    [[ $B =~ $RD_PAT ]] || bad+=" [must match: $s]"
done
for s in 'kk.debug "gawk would read stdin"' 'mapfile -t a < f' 'x_read -r' \
         '        echo "Error: a body binds no fields (read it with \$this.F, or \"x\")" >&2' \
         "kk.debug \"the file can't be read\"; x=1"; do
    blank "$s"
    if [[ $B =~ $RD_PAT ]]; then bad+=" [must not match: $s]"; fi
done
rd_kind 'LC_ALL=C IFS= read -r -t 1 -u 0 l'; [[ $R == C ]] || bad+=" [prefix not seen]"
rd_kind 'read -t 0 -u 3 || break'; [[ $R == Z ]] || bad+=" [probe not seen]"
rd_kind "IFS= read -r -d '' -n 9 -t 2 -u 3 v"; [[ -z $R ]] || bad+=" [a timed -d '' taken as safe]"
rd_kind "IFS= read -r -d '' v < f"; [[ $R == N ]] || bad+=" [an untimed -d '' not seen]"
rd_kind 'IFS= read -r "${to[@]}" -u 0 l'; [[ -z $R ]] || bad+=" [array options taken as untimed]"
rd_kind "IFS= read -rt 2 -d '' v"; [[ -z $R ]] || bad+=" [a combined -rt with -d '' taken as untimed]"
rd_kind 'LC_ALL=C command read -r l'; [[ $R == C ]] || bad+=" [prefix on command read not seen]"
s='            if [[ ${LC_ALL[@]@a} == *r* ]]; then'; [[ $s =~ $RO_IF ]] || bad+=" [the readonly branch head not seen]"
for s in '    local LC_ALL=C' '    local IFS= x LC_ALL=C' '    if [[ ${LC_ALL[@]@a} != *r* ]]; then local LC_ALL=C; fi' \
         '    [[ ${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C' '    if [[ ${LC_ALL[@]@a} != *r* ]]; then local LC_ALL=C __x="" __y=""'; do
    [[ $s =~ $PIN_RE ]] || bad+=" [a pin not seen: $s]"
done
for s in '    local LC_ALL=C.UTF-8' '    local LC_ALL=$1' '    LC_ALL=C' '    local LC_ALL=Cx'; do
    if [[ $s =~ $PIN_RE ]]; then bad+=" [taken as a pin: $s]"; fi
done
if [[ -z $bad ]]; then kt_test_pass "samples ok"; else kt_test_fail "${bad# }"; fi

kt_test_start "G: the LC_ALL assignment check on its sample lines"
# each sample: the kind lc_line must give ('' = not flagged, '*' = any) | the line
bad=''
GS=(
    'local|    local LC_ALL=C' "local|    local - LC_ALL=C IFS=\$'\\n' x=1" 'local|    local LC_ALL' 'export|export LC_ALL=C'
    'declare|    declare -x LC_ALL=$v' 'readonly|x=1; readonly LC_ALL=C.UTF-8' 'plain|    LC_ALL=C'
    'plain|x=1; LC_ALL=C.UTF-8; y=2' 'plain|( LC_ALL=C; f )' 'plain|lens=$(LC_ALL=C; f)' 'plain|    LC_ALL=C IFS=: ;'
    'append|    LC_ALL+=x' 'prefix|LC_ALL=C sort f' 'prefix|    x=$(LC_ALL=C command stat f 2>/dev/null) || return 1'
    'prefix|IFS= LC_ALL=C read -r x' 'prefix|    LC_ALL=C printf -v s %q "$v"'
    'prefix|        __e=$(LC_ALL=C exec "$p" --version </dev/null 2>&1 >&3 3>&-) || :'
    'prefix|        gnu9) { __so=$(LC_ALL=C command stat -c %s -- "$@"); } 2>/dev/null || return 1 ;;'
    'prefix|    { LC_ALL=C printf -v s %q "${!n}"; } 2>/dev/null'
    'prefix|    { :; }; LC_ALL=C sort f; { :; } 2>/dev/null' 'prefix|    x=$(LC_ALL=C sort f) # { see } 2>/dev/null'
    'unset|    unset LC_ALL' 'unset|    unset -v x LC_ALL' 'printf -v|    printf -v LC_ALL %s C' 'eval|    eval "LC_ALL=C"'
    '@a|    if [[ ${LC_ALL@a} == *r* ]]; then'
    'local|    [[ ${LC_ALL[@]@a} != *r* ]] || local LC_ALL=C' 'local|    [[ ${LC_ALL[@]@a} == *r* ]] && local LC_ALL=C'
    'plain|    : "${LC_ALL[@]@a}"; LC_ALL=C' 'plain|    : ${LC_ALL[@]@a}; LC_ALL=C'
    'prefix|    if [[ ${LC_ALL[@]@a} == *r* ]]; then LC_ALL=C sort f; fi'
    'prefix|    if [[ ${LC_ALL[@]@a} != *r* ]]; then :; else LC_ALL=C sort f; fi'
    'prefix|    if [[ ${LC_ALL[@]@a} != *r* ]]; then local LC_ALL=C; fi; LC_ALL=C sort f'
    '*|    [[ ${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C; LC_ALL=C sort f'
    '|    [[ ${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C'
    '|    if [[ ${LC_ALL[@]@a} != *r* ]]; then local LC_ALL=C __x="" __y=""'
    '|    if [[ ${LC_ALL[@]@a} != *r* ]]; then LC_ALL=C sort f; fi'
    '|    if [[ ${LC_ALL[@]@a} == *r* ]]; then sort f; else LC_ALL=C sort f; fi'
    '|    { x=$(export LC_ALL; exec stat f); } 2>/dev/null || return 1'
    '|x=$(env LC_ALL=C sort f)' '|    declare -p IFS LC_ALL > "$1.pre" 2>/dev/null || :'
    '|    [[ ${LC_ALL-} != C && ${LC_ALL-} != POSIX ]]' '|    local MY_LC_ALL=1 LC_ALL_X=2' '|    MY_LC_ALL=1'
    '|        LC_ALL=*) echo x ;;' '|    kk.debug "LC_ALL=C is not set"' '|    export LC_ALL'
)
for s in "${GS[@]}"; do
    want=${s%%|*} body=${s#*|}
    blank "$body"
    lc_line "$B" "$body" 0 0
    if [[ $want == '*' ]]; then
        [[ -n $G ]] || bad+=" [want flagged, got '': $body]"
    else
        [[ $G == "$want" ]] || bad+=" [want '$want', got '$G': $body]"
    fi
done
lc_line '    local LC_ALL=C' '' 1 0; [[ -z $G ]] || bad+=" [the guard head's branch flagged]"
lc_line '    local LC_ALL=C; LC_ALL=C sort f' '' 1 0; [[ -n $G ]] || bad+=" [two assignments in a guarded line passed]"
lc_line '    else local LC_ALL=C; fi' '' 0 1; [[ -z $G ]] || bad+=" [the else of an == *r* head flagged]"
lc_line '    else local LC_ALL=C; fi' '' 0 0; [[ -n $G ]] || bad+=" [an else of no guard passed]"
for s in '    if [[ ${LC_ALL[@]@a} != *r* ]]; then' '    elif [[ ${LC_ALL[@]@a} != *r* ]]; then'; do
    [[ $s =~ $GHEAD_RE ]] || bad+=" [a guard head not seen: $s]"
done
for s in '    if [[ ${LC_ALL[@]@a} == *r* ]]; then' '    if [[ ${LC_ALL[@]@a} != *r* || -n $x ]]; then' \
         '    if [[ ${LC_ALL[@]@a} != *r* && $x ]]; then' '    if [[ ${LC_ALL@a} != *r* ]]; then'; do
    if [[ $s =~ $GHEAD_RE ]]; then bad+=" [taken as a guard head: $s]"; fi
done
if [[ -z $bad ]]; then kt_test_pass "${#GS[@]} sample lines + 4 contexts + 6 heads ok"; else kt_test_fail "${bad# }"; fi

kt_test_start "the scanner on sample functions: the main check, the last-line rule (E) and rule G"
# each sample: a function f<N>, its lines split on ~~; want "main E G" (1 = flagged)
declare -a SMP=(
    "1 1 0|IFS=: read -r a b <<< \"\$x\""
    "1 1 0|IFS= read -r x <<< \"\$v\""
    "1 1 0|IFS= read -r x < <(printf '%s\\n' \"\$v\")"
    "1 1 0|IFS=\$'\\x1f' read -r -a A <<<\"\${1#*:}\""
    "1 0 0|read -r a b <<< \"\$x\""
    "1 0 0|IFS=\$' \\t\\n' read -r a <<< \"\$x\""
    "1 0 0|IFS= read -r x < \"\$f\""
    "1 0 0|IFS=: read -r a b < <(compgen -A function)"
    "0 0 1|LC_ALL=C IFS=: read -r a b <<< \"\$x\""
    "0 0 1|{ LC_ALL=C IFS=: read -r a b <<< \"\$x\"; } 2>/dev/null"
    "0 0 0|if [[ \${LC_ALL[@]@a} != *r* ]]; then~~LC_ALL=C IFS=: read -r a b <<< \"\$x\"~~fi"
    "0 0 0|IFS= read -r -d '' x <<< \"\$v\""
    "1 1 0|local i=0 IFS=/~~read -r -a d <<< \"\$p\""
    "1 0 0|local IFS=\$'\\n'~~read -r -a d <<< \"\$p\""
    "0 0 1|local LC_ALL=C~~IFS=: read -r a b <<< \"\$x\""
    "1 1 0|if [[ \${LC_ALL[@]@a} != *r* ]]; then local LC_ALL=C; fi~~IFS=: read -r a b <<< \"\$x\""
    "1 0 0|[[ \${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C~~while IFS= read -r l; do :; done < f"
    "1 0 0|if [[ \${LC_ALL[@]@a} != *r* ]]; then~~local LC_ALL=C~~fi~~IFS= read -r a < f"
    "0 0 1|if [[ \${LC_ALL[@]@a} != *r* ]]; then~~:~~local LC_ALL=C~~fi"
    "0 0 1|if [[ \${LC_ALL[@]@a} != *r* || -n \$x ]]; then~~local LC_ALL=C~~fi"
    "0 0 0|if [[ \${LC_ALL[@]@a} == *r* ]]; then~~x=1~~else~~local LC_ALL=C~~fi"
    "0 0 1|if [[ \${LC_ALL[@]@a} == *r* ]]; then~~local LC_ALL=C~~fi"
    "0 0 1|if [[ \${LC_ALL[@]@a} == *r* ]]; then~~x=1~~fi~~else~~local LC_ALL=C"
    "0 0 0|if [[ \${LC_ALL[@]@a} != *r* ]]; then~~{ x=\$(LC_ALL=C command stat f); } 2>/dev/null~~else~~{ x=\$(export LC_ALL; exec stat f); } 2>/dev/null~~fi"
    "0 0 1|{ :; }; LC_ALL=C sort f; { :; } 2>/dev/null"
    "0 0 1|unset LC_ALL"
    "0 0 1|eval \"LC_ALL=C\""
    "0 0 0|case \$1 in~~LC_ALL=*) echo x ;;~~esac"
    "0 0 0|cat <<'X'~~  LC_ALL=C sort file~~  IFS= read -r l~~X"
    "0 0 1|cat <<-X~~\tLC_ALL=C sort file~~\tX~~LC_ALL=C sort g"
    "0 0 0|echo \"Error: x (read it with \\\$this.F)\" >&2"
    "1 1 0|if read -r a <<< \"\$x\"; then :; fi"
    "1 1 0|read -r a <<< \"\$x\" && :"
    "1 0 0|IFS= read -rt 2 -d '' v"
    "1 0 0|case \$k in a) IFS= read -r ans ;; esac"
    "1 0 0|command read -r l < \"\$f\""
    "1 1 0|eval \"IFS=: read -r \$v <<< \\\$1\""
    "1 0 0|printf '%s\"' x; IFS= read -r l < f; echo \"y\""
    "0 0 0|kk.debug \"the file can't be read\"; x=1"
    "0 0 1|x=\$(LC_ALL=C command stat f 2>/dev/null)"
    "0 0 1|{ x=\$(LC_ALL=C command stat f); } 2>/dev/null"
)
FLAG=() EFLAG=() GFLAG=() bad='' i=0
for s in "${SMP[@]}"; do
    i=$(( i + 1 ))
    want=${s%%|*} body=${s#*|}
    body=${body//'\t'/$'\t'}
    L=("f$i() {")
    while [[ $body == *'~~'* ]]; do L+=("    ${body%%'~~'*}"); body=${body#*'~~'}; done
    L+=("    $body" "}")
    # (a here-document's tab-indented body: as written, no indent added)
    [[ ${L[*]} == *$'\t'* ]] && L=("${L[@]/#    $'\t'/$'\t'}")
    scan_lines "sample$i"
    got="$([[ -n ${FLAG["sample$i f$i"]+x} ]] && echo 1 || echo 0) $([[ -n ${EFLAG["sample$i f$i"]+x} ]] && echo 1 || echo 0) $([[ -n ${GFLAG["sample$i f$i"]+x} ]] && echo 1 || echo 0)"
    [[ $got == "$want" ]] || bad+=" [sample $i '${s#*|}': want $want, got $got]"
done
# a `}` line ends the function: a read after it is top level (function ''),
# not pinned by the function's local LC_ALL=C nor filed under its name
FLAG=()
L=("g1() {" "    local LC_ALL=C" "    IFS= read -r a < f" "}" "IFS= read -r top < g")
scan_lines scope1
[[ -n ${FLAG["scope1 "]+x} && -z ${FLAG["scope1 g1"]+x} ]] || bad+=" [a top-level read after a pinned function: flagged=[${!FLAG[*]}]]"
FLAG=()
L=("g2() {" "    :" "}" "while IFS= read -r top; do :; done < g")
scan_lines scope2
[[ -n ${FLAG["scope2 "]+x} && -z ${FLAG["scope2 g2"]+x} ]] || bad+=" [a top-level read filed under the function before it: flagged=[${!FLAG[*]}]]"
# a guarded pin pins for a function on PINOK (and marks it used)
FLAG=() PINUSE=()
PINOK['pin1 g3']=sample
L=("g3() {" "    [[ \${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C" "    IFS= read -r a < f" "}")
scan_lines pin1
unset 'PINOK[pin1 g3]'
[[ -z ${FLAG["pin1 g3"]+x} && -n ${PINUSE["pin1 g3"]+x} ]] || bad+=" [a guarded pin of a PINOK function: flagged=[${!FLAG[*]}] used=[${!PINUSE[*]}]]"
if [[ -z $bad ]]; then kt_test_pass "${#SMP[@]} samples + 3 scope cases ok"; else kt_test_fail "${bad# }"; fi
FLAG=() EFLAG=() GFLAG=() PINUSE=() NSITE=0 NESITE=0 NGSITE=0

scan

kt_test_start "the scan root: kkore's files and the kbool root's kbool.sh and bin/* shell scripts"
if (( NSITE == 0 )); then
    kt_test_fail "no read site found: the scan root or the pattern is broken"
elif (( NTOP == 0 )); then
    kt_test_fail "the kbool root's kbool.sh / bin/* not found from $ROOT"
else
    kt_test_pass "$NSITE read sites, $NGSITE lines with LC_ALL assignments; $NTOP root files"
fi

kt_test_start "every read is in the C locale, untimed -d ''/-N, a probe, or on ALLOW with a reason"
out=''
for k in "${!FLAG[@]}"; do
    [[ -n ${ALLOW[$k]+x} ]] || out+="[$k] ${FLAG[$k]}"$'\n'
done
if [[ -z $out ]]; then
    kt_test_pass "$NSITE read sites, ${#FLAG[@]} functions on ALLOW, ${#PINUSE[@]} on PINOK"
else
    fail_list "not in the C locale and not on ALLOW (fix it, or add 'FILE FUNCTION' with the reason):" "$(printf '%s' "$out" | LC_ALL=C sort)"
fi

kt_test_start "E: every here-string / printf-fed read whose IFS holds no LF or whose rc is used is on EALLOW with a reason"
out=''
for k in "${!EFLAG[@]}"; do
    [[ -n ${EALLOW[$k]+x} ]] || out+="[$k] ${EFLAG[$k]}"$'\n'
done
if [[ -z $out ]]; then
    kt_test_pass "$NESITE here-string / printf-fed reads, ${#EFLAG[@]} functions on EALLOW"
else
    fail_list "on bash 5.1/5.2 a here-string or printf-fed read whose value ends in a lone lead byte returns 1 and, when IFS holds no LF, keeps the LF (use word splitting under set -f, the default IFS without using the rc, mapfile, an LC_ALL=C prefix, or add 'FILE FUNCTION' to EALLOW with the reason):" "$(printf '%s' "$out" | LC_ALL=C sort)"
fi

kt_test_start "G: every LC_ALL assignment is the one assignment of a guard's non-readonly branch, or on GALLOW"
out=''
for k in "${!GFLAG[@]}"; do
    [[ -n ${GALLOW[$k]+x} ]] || out+="[$k] ${GFLAG[$k]}"$'\n'
done
if [[ -z $out ]]; then
    kt_test_pass "$NGSITE lines with LC_ALL assignments, ${#GFLAG[@]} functions on GALLOW"
else
    fail_list "under a readonly LC_ALL a plain LC_ALL=x aborts, local LC_ALL=x fails with a message, a prefix prints one and ends a set -e shell even in a { ...; } 2>/dev/null group (put it in the non-readonly branch: [[ \${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C, or if [[ \${LC_ALL[@]@a} != *r* ]]; then PREFIX ...; else no prefix; fi, or add 'FILE FUNCTION' to GALLOW with the reason):" "$(printf '%s' "$out" | LC_ALL=C sort)"
fi

kt_test_start "every ALLOW, EALLOW, GALLOW and PINOK entry is still in use (no stale entries)"
out=''
for k in "${!ALLOW[@]}"; do
    [[ -n ${FLAG[$k]+x} ]] || out+="ALLOW $k"$'\n'
done
for k in "${!EALLOW[@]}"; do
    [[ -n ${EFLAG[$k]+x} ]] || out+="EALLOW $k"$'\n'
done
for k in "${!GALLOW[@]}"; do
    [[ -n ${GFLAG[$k]+x} ]] || out+="GALLOW $k"$'\n'
done
for k in "${!PINOK[@]}"; do
    [[ -n ${PINUSE[$k]+x} ]] || out+="PINOK $k"$'\n'
done
if [[ -z $out ]]; then
    kt_test_pass "${#ALLOW[@]} ALLOW + ${#EALLOW[@]} EALLOW + ${#GALLOW[@]} GALLOW + ${#PINOK[@]} PINOK entries, all in use"
else
    fail_list "stale entries (the line moved, was fixed or the function renamed):" "$(printf '%s' "$out" | LC_ALL=C sort)"
fi

kt_test_log "030_ReadLocale.sh completed"

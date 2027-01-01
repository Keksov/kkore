#!/usr/bin/env bash
# Kproc — other processes by pid: kkore/kproc.sh (FM-N24 stage N4; the
# functions were fv.video's, kfm's and tpipe's).
#
#   A  loading: on demand, once, lint, through a load image, nothing left
#      behind; a call never prints and leaves REPLY, BASH_REMATCH and (but for
#      parent and startTime) RESULT alone, under set -eu, an IFS of digits,
#      nocasematch, extglob, a readonly LC_ALL and one that names no locale
#   B  alive: words that are no pid; a running, an ended, a zombie, a stopped
#      process; one that execs again and again (the Cygwin family's stat says
#      Z of it, FM-N35)
#   C  parent, isChild, startTime; a program whose name looks like the fields
#      after it
#   D  closeFds
#   E  findEnv: the entry, a `:` list, the order, BAD, the signal at once, the
#      malformed calls; the Cygwin family: a program from elsewhere is read by
#      a child, one whose environ ends its reader (FM-N23) joins BAD
#
# What a system cannot tell (no /proc: macOS, FreeBSD) is checked as "not
# known". Every process signalled here was started here. The environ of a
# process is read by the test in a child only.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KTESTS_LIB_DIR="$SCRIPT_DIR/../../ktests"
source "$KTESTS_LIB_DIR/ktest.sh"

kt_test_init "Kproc" "$SCRIPT_DIR" "$@"

KBOOL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$KBOOL_ROOT/kbool.sh" || exit 2
source "$SCRIPT_DIR/unit_lint.sh"

TMPD="$(cd "$(kt_fixture_tmpdir)" && pwd)"
cd "$TMPD" || exit 2

PIDS=()
kt035_cleanup() {
    local p
    for p in ${PIDS[@]+"${PIDS[@]}"}; do kill -KILL "$p" 2>/dev/null; done
    { wait ${PIDS[@]+"${PIDS[@]}"}; } 2>/dev/null
    return 0
}
kt_fixture_cleanup_register kt035_cleanup

# what this system can tell
STAT=0 ENVI=0 CYG=0
if [[ -r /proc/$BASHPID/stat ]]; then STAT=1; fi
if [[ -r /proc/$BASHPID/environ ]]; then ENVI=1; fi
if [[ -r /proc/$BASHPID/exename ]]; then CYG=1; fi

check() {   # GOT WANT
    if [[ "$1" == "$2" ]]; then kt_test_pass "$1"; else kt_test_fail "got [$1] want [$2]"; fi
}
skip() { kt_test_pass "SKIP: ENV $1"; }
# rc CMD... — R = its status
rc() { R=0; "$@" || R=$?; }
# slay PID — a child of this shell, just forked: killed and reaped. The Windows
# runtimes lose a SIGKILL sent to a process in the middle of its first exec
# (2 in 100 `sleep &` killed at once lived on): sent again until it is gone,
# and no `wait` before that, which would last as long as the child
slay() {
    local i
    for (( i = 0; i < 100; i++ )); do
        kill -KILL "$1" 2>/dev/null
        if ! kproc.alive "$1" || (( ! STAT )); then break; fi
        sleep 0.05
    done
    wait "$1" 2>/dev/null
}
# full FILE — wait until FILE has something in it (10 s)
full() { local i; for (( i = 0; i < 200; i++ )); do [[ -s $1 ]] && return 0; sleep 0.05; done; return 1; }

# ---------------------------------------------------------------------------
kt_test_section "035: loading, and what a call leaves alone"

kt_test_start "kbool.sh alone does not load kproc; kk.uses kproc finds kkore/kproc.sh by name; the functions there"
got="$("$BASH" -c 'source "$1/kbool.sh" || exit 9; declare -F kproc.alive >/dev/null && echo early; kk.uses kproc; echo "rc=$?"
for f in alive parent isChild closeFds startTime findEnv; do declare -F "kproc.$f" >/dev/null || echo "no $f"; done
[[ ${__KK_UNITS[kproc]} -ef $1/kkore/kproc.sh ]] && echo same' _ "$KBOOL_ROOT" 2>&1)"
check "$got" $'rc=0\nsame'

kt_test_start "sourced under set -eu, twice; it leaves functions kproc.* behind and no variable"
got="$("$BASH" -c 'set -eu; source "$1/kbool.sh"; v0=$(compgen -v | grep -v "^_") f0=$(compgen -A function)
source "$1/kkore/kproc.sh"; source "$1/kkore/kproc.sh"
for v in $(compgen -v | grep -v "^_"); do case $'"'\\n'"'$v0$'"'\\n'"'v0$'"'\\n'"'f0$'"'\\n'"'KK_UNIT_DIR$'"'\\n'"' in *$'"'\\n'"'$v$'"'\\n'"'*) ;; *) echo "var $v" ;; esac; done
for f in $(compgen -A function); do case $'"'\\n'"'$f0$'"'\\n'"' in *$'"'\\n'"'$f$'"'\\n'"'*) ;; *) [[ $f == kproc.* ]] || echo "function $f" ;; esac; done
compgen -v | grep __kproc || :
echo end' _ "$KBOOL_ROOT" 2>&1)"
check "$got" end

kt_test_start "lint: no file-scope 'local' and no 'declare' without -g"
lint="$(kk_unit_lint "$SCRIPT_DIR/../kproc.sh" 2>&1)"; lrc=$?
check "rc=$lrc ${lint//$'\n'/ | }" "rc=0 "

kt_test_start "through a load image (written by the first start, used by the second): the same answers"
cat > img.sh <<'EOF'
source "$1/kbool.sh" || exit 9
kk.image kproc || exit 8
r=0; kproc.alive "$$" || r=$?
z=(); declare -A b=()
e=0; kproc.findEnv KT035NONE=1 z b "$$" || e=$?
echo "$r $e ${#z[@]} ${__KK_UNITS[kproc]:+unit}"
EOF
got=''
for i in 1 2; do
    got+="$(env -u VERBOSE_KKLASS KBOOL_IMAGE=on KBOOL_IMAGE_DIR="$TMPD/img" __KK_IMG_MINLOAD=0 "$BASH" img.sh "$KBOOL_ROOT" 2>&1)|"
done
n=0; for f in "$TMPD"/img/*; do [[ -f $f ]] && n=1; done
e=1; if (( ! ENVI )); then e=3; fi
check "$got image $n" "0 $e 0 unit|0 $e 0 unit| image 1"

kk.uses kproc || { kt_test_start "kk.uses kproc"; kt_test_fail "rc=$?"; exit 1; }

# every call in a hostile shell: what it says on stdout and stderr, the
# caller's variables after it; the unknown pid is one that has ended
cat > hostile.sh <<'EOF'
source "$1/kbool.sh" || exit 9
kk.uses kproc || exit 9
sleep 60 & p=$!
sleep 0 & g=$!; wait "$g"
env "KT035=x:$$" sleep 60 & q=$!
sleep 0.5
case $2 in
    ro)   readonly LC_ALL=C.UTF-8 ;;
    none) { export LC_ALL=xx_XX.KT035; } 2>/dev/null ;;
    rono) { readonly LC_ALL=xx_XX.KT035; } 2>/dev/null ;;
esac
shopt -s nocasematch extglob
o=()
declare -A b=()
exec 5>&1 6>&2 >said 2>&1
set -eu
RESULT=mine REPLY=mine
[[ abc =~ b ]]
IFS=0123456789
r=''
t() { local s=0; "$@" || s=$?; r="$r $s"; }
t kproc.alive "$p"; t kproc.alive "$g"; t kproc.alive ''
t kproc.isChild "$p"; t kproc.isChild "$g"
t kproc.findEnv "KT035=x:$$" o b "$p" "$q"
t kproc.findEnv -l -s CONT "KT035=$$" o b "$p" "$q"
t kproc.findEnv -q
r="$r $RESULT $REPLY ${BASH_REMATCH[0]}"
t kproc.parent "$p"; r="$r [$RESULT]"
t kproc.startTime "$p"; r="$r [${RESULT:+some}]"
t kproc.parent "$g"; r="$r [$RESULT]"
t kproc.startTime ''; r="$r [$RESULT]"
r="$r $REPLY ${BASH_REMATCH[0]} $-"
x=$(for f in alive isChild parent startTime; do kproc.$f "$p" || :; kproc.$f "$g" || :; done; kproc.findEnv "KT035=x:$$" o b "$q" || :; kproc.closeFds)
r="$r sub[$x]"
IFS=' '
set +eu
kill -KILL "$p" "$q"; wait "$p" "$q"
exec >&5 2>&6
r=${r//"[$$]"/[me]}
if [[ ${o[*]} == "$q $q" ]]; then r+=" both"; else r+=" o[${o[*]}]"; fi
echo "$r said[$(grep -v Killed said)]"
EOF
if (( STAT )); then w=" 0 1 1 0 3 0 0 2 mine mine b 0 [me] 0 [some] 1 [] 1 [] mine b"
elif (( ! ENVI )); then w=" 0 1 1 3 3 3 3 2 mine mine b 1 [] 1 [] 1 [] 1 [] mine b"; fi
for how in plain ro none rono; do
    kt_test_start "set -eu, IFS=0123456789, nocasematch, extglob, LC_ALL: $how — the answers, nothing said (in a subshell either), RESULT, REPLY, BASH_REMATCH and the options kept"
    got="$("$BASH" hostile.sh "$KBOOL_ROOT" "$how" 2>&1)"
    if (( ! STAT && ENVI )); then skip "/proc without stat"; continue; fi
    f=${got#"$w "}; f=${f%% *}
    if [[ $f == *e*u* || $f == *u*e* ]]; then f=eu; fi
    g=both; if (( ! ENVI )); then g='o[]'; fi
    check "${got%"${got#"$w"}"}|$f|${got#* sub}" "$w|eu|[] $g said[]"
done

# ---------------------------------------------------------------------------
kt_test_section "035: alive"

sleep 300 & P=$!; PIDS+=("$P")
sleep 0 & G=$!; wait "$G"
kt_test_start "this shell, a subshell of it, a child: alive; an ended one: not"
rc kproc.alive "$$"; got=$R; got+=$(rc kproc.alive "$BASHPID"; echo "$R"); rc kproc.alive "$P"; got+=$R; rc kproc.alive "$G"; got+=$R
check "$got" 0001

kt_test_start "what is no pid is not alive: no argument, '', a word, 0, -1, -PID, 007, ' PID', a path, a glob, a number past every pid"
got=''
rc kproc.alive; got+=$R
for w in '' x 0 -1 "-$P" "0$P" " $P" "$P " "../proc/$P" '*' '[0123456789]*' 99999999999999999999 "$P;"; do rc kproc.alive "$w"; got+=$R; done
check "$got" 11111111111111

kt_test_start "a stopped process is alive"
kill -STOP "$P"; sleep 0.2; rc kproc.alive "$P"; kill -CONT "$P"
check "$R" 0

# (a child nobody reaps: a zombie where the system can tell. It ends only when
# its parent is the sleep already: a shell would reap it, dash and busybox ash
# after any built-in command, bash at once)
sh -c 'sh -c "i=0; while [ ! -e z.go ] && [ \$i -lt 300 ]; do sleep 0.1; i=\$((i+1)); done" & echo $! > z.pid; exec sleep 300' & H=$!; PIDS+=("$H")
full z.pid; Z=$(<z.pid)
if (( STAT )); then
    for (( i = 0; i < 100; i++ )); do
        a=''; IFS= read -r -d '' a 2>/dev/null < "/proc/$H/cmdline" || :
        if [[ ${a##*/} == sleep* ]]; then break; fi
        sleep 0.1
    done
fi
: > z.go
kt_test_start "a process that has ended and that its parent has not reaped is not alive"
if (( ! STAT )); then skip "no /proc: kill -0 alone, which finds it"
else
    R=0
    for (( i = 0; i < 100 && ! R; i++ )); do sleep 0.1; rc kproc.alive "$Z"; done
    # (kill -0 still finds it, else the test says nothing)
    kill -0 "$Z" 2>/dev/null; z=$?
    check "alive $R, kill -0 $z" "alive 1, kill -0 0"
fi

# (the Cygwin family's stat says Z in the middle of an exec, FM-N35)
printf '%s\n' 'if [[ -e x.stop ]]; then exit 0; fi' 'exec "$BASH" ./x.sh' > x.sh
"$BASH" ./x.sh & X=$!; PIDS+=("$X")
kt_test_start "a process that execs again and again is alive at every look"
n=0 bad=0 e=$(( ${EPOCHREALTIME//[!0123456789]/} + 3000000 ))
while (( n < 6 || (n < 300 && ${EPOCHREALTIME//[!0123456789]/} < e) )); do
    kproc.alive "$X" || bad=$(( bad + 1 ))
    n=$(( n + 1 ))
    if (( n % 20 == 0 )); then sleep 0.02; fi
done
: > x.stop
wait "$X"
check "rc $? bad $bad" "rc 0 bad 0"

# ---------------------------------------------------------------------------
kt_test_section "035: parent, isChild, startTime"

sh -c 'sleep 300 & echo $! > g.pid; wait' & H2=$!; PIDS+=("$H2")
full g.pid; GC=$(<g.pid); PIDS+=("$GC")
if (( STAT )); then
    kt_test_start "parent: of a child this shell, of a grandchild the child"
    rc kproc.parent "$P"; got="$R $RESULT"; rc kproc.parent "$GC"; got+=" $R $RESULT"
    check "$got" "0 $BASHPID 0 $H2"
    kt_test_start "isChild: a child 0, a grandchild 1, an ended one 3; in a subshell its own child 0, the shell's 1"
    got=''; for p in "$P" "$GC" "$G"; do rc kproc.isChild "$p"; got+=$R; done
    got+=$(sleep 300 >/dev/null & p=$!; rc kproc.isChild "$p"; echo -n "$R"; rc kproc.isChild "$P"; echo "$R"; slay "$p")
    check "$got" 01301
    kt_test_start "startTime: a number, the same at a second call, not that of a process started 1.2 s later"
    # (P's: not `sleep` itself just forked, whose exec gives it a new one on Windows)
    rc kproc.startTime "$P"; a=$RESULT; kproc.startTime "$P"; b=$RESULT
    sleep 1.2; sleep 300 & p=$!; PIDS+=("$p"); sleep 0.5; kproc.startTime "$p"; c=$RESULT
    if [[ $R == 0 && $a == "$b" && -n $a && $a != *[!0-9]* && -n $c && $a != "$c" ]]; then kt_test_pass "$a $c"; else kt_test_fail "rc $R [$a] [$b] [$c]"; fi
    kt_test_start "startTime is field 22 (counted here from the end: 52 fields)"
    if [[ $OSTYPE != linux* ]]; then skip "the number of fields is Linux's"
    else
        IFS=' ' read -r -d '' -a F < "/proc/$P/stat"
        check "$a" "${F[${#F[@]}-52+21]}"
    fi
    # a program whose name has the look of the fields after it: a bash under
    # another name, which stops itself
    N='a) Z 9 (b'
    cp "$BASH" "$TMPD/$N"
    "$TMPD/$N" -c 'kill -STOP $$; exit 0' & p=$!; PIDS+=("$p")
    for (( i = 0; i < 100; i++ )); do IFS= read -r -d '' s < "/proc/$p/stat"; [[ $s == *"$N"* && ${s##*) } == T* ]] && break; sleep 0.05; done 2>/dev/null
    kt_test_start "a program named '$N': alive, its parent and its start time from behind the name"
    rc kproc.alive "$p"; got=$R; rc kproc.parent "$p"; got+=" $R $RESULT"; rc kproc.startTime "$p"; got+=" $R"
    s=${s##*) }; IFS=' ' read -r -a F <<< "$s"
    check "$got $RESULT" "0 0 $BASHPID 0 ${F[19]}"
    kill -KILL "$p" 2>/dev/null; wait "$p" 2>/dev/null
else
    kt_test_start "no /proc: parent and startTime are not known (rc 1, RESULT ''), isChild 3"
    RESULT=x; rc kproc.parent "$P"; got="$R[$RESULT]"; RESULT=x; rc kproc.startTime "$P"; got+="$R[$RESULT]"; rc kproc.isChild "$P"; got+=$R
    check "$got" "1[]1[]3"
fi
kt_test_start "what is no pid has no parent and no start time (rc 1, RESULT ''), and is nobody's child (1)"
got=''
for w in '' x 0 -1 "../proc/$P"; do
    RESULT=x; rc kproc.parent "$w"; got+="$R[$RESULT]"; RESULT=x; rc kproc.startTime "$w"; got+="$R[$RESULT]"; rc kproc.isChild "$w"; got+="$R "
done
check "$got" "1[]1[]1 1[]1[]1 1[]1[]1 1[]1[]1 1[]1[]1 "

# ---------------------------------------------------------------------------
kt_test_section "035: closeFds"

# (each case in a bash of its own; an fd is open when `<&N` works)
cat > fds.sh <<'EOF'
source "$1/kbool.sh" || exit 9
kk.uses kproc || exit 9
open() { local n s=''; for n; do if { : <&"$n"; } 2>/dev/null; then s+="$n "; fi; done; printf '%s' "${s% }"; }
case $2 in
    keep) exec 3</dev/null 4</dev/null 7>/dev/null 12</dev/null; RESULT=r; kproc.closeFds 7; printf '%s' "$? $RESULT open: $(open 0 1 2 3 4 7 12)" ;;
    more) exec 3</dev/null 4</dev/null 7>/dev/null 12</dev/null 17</dev/null; kproc.closeFds 7 '' 12 3 99; printf '%s' "$? open: $(open 0 1 2 3 4 7 12 17)" ;;
    none) exec 3</dev/null 7>/dev/null; set -f; kproc.closeFds; printf '%s' "$? open: $(open 0 1 2 3 7) $-" ;;
    full) exec 3</dev/null 4</dev/null 5</dev/null 6</dev/null 7</dev/null 8</dev/null 9</dev/null; kproc.closeFds; echo said >&2; printf '%s' "open: $(open 0 1 2 3 4 5 6 7 8 9)" ;;
    pipe) exec 4> >(cat >/dev/null; echo ended > ended); ( kproc.closeFds; exec sleep 5 ) & exec 4>&-
          for (( i = 0; i < 60; i++ )); do [[ -s ended ]] && break; sleep 0.05; done
          [[ -s ended ]] && printf ended; kill -KILL $!; wait $! 2>/dev/null ;;
    lines) kproc.closeFds; printf 'and the script goes on' ;;
esac
EOF
exec {n}</dev/null; k=0
for f in /proc/self/fd/* /dev/fd/*; do if [[ ${f##*/} == "$n" ]]; then k=1; fi; done
exec {n}<&-
if (( ! k )); then
    kt_test_start "closeFds"; skip "neither /proc/self/fd nor /dev/fd lists an fd above 2 here"
else
    kt_test_start "every fd but 0, 1, 2 and KEEP is closed; rc 0, RESULT kept"
    check "$("$BASH" fds.sh "$KBOOL_ROOT" keep 2>&1)" "0 r open: 0 1 2 7"
    kt_test_start "more than one KEEP; an empty one and one that is not open are none"
    check "$("$BASH" fds.sh "$KBOOL_ROOT" more 2>&1)" "0 open: 0 1 2 3 7 12"
    kt_test_start "without KEEP, under set -f (which stays on)"
    got="$("$BASH" fds.sh "$KBOOL_ROOT" none 2>&1)"
    if [[ $got == '0 open: 0 1 2 '*f* ]]; then kt_test_pass "$got"; else kt_test_fail "[$got]"; fi
    kt_test_start "with 3 to 9 in use (the list's own folder has 10 then): stderr is still the caller's"
    check "$("$BASH" fds.sh "$KBOOL_ROOT" full 2>fds.err)|$(<fds.err)" "open: 0 1 2|said"
    kt_test_start "a subshell that closed them holds no pipe open: its reader sees the end"
    check "$("$BASH" fds.sh "$KBOOL_ROOT" pipe 2>&1)" ended
    kt_test_start "bash's own fd of the script file stays"
    check "$("$BASH" fds.sh "$KBOOL_ROOT" lines 2>&1)" 'and the script goes on'
fi

# ---------------------------------------------------------------------------
kt_test_section "035: findEnv"

# (every call in this shell unless it says otherwise; T = a run's own word)
T=kt$$.$RANDOM
kt_test_start "a malformed call is rc 2: nothing read, nothing signalled, OUT and BAD as they were"
O=(old) got=''; declare -A B=([7]=1); declare -A M=(); S=scalar; readonly RO=(1); declare -rA RB=(); I=(x)
bad2() { rc kproc.findEnv "$@"; got+=$R; }
bad2; bad2 "K=$T"; bad2 "K=$T" O; bad2 K O B "$P"; bad2 "=$T" O B "$P"; bad2 '' O B "$P"
bad2 -s "K=$T" O B "$P"; bad2 -s '' "K=$T" O B "$P"; bad2 -s 9 "K=$T" O B "$P"; bad2 -s NOSUCH "K=$T" O B "$P"; bad2 -s
bad2 -l K= O B "$P"; bad2 -l K=a:b O B "$P"; bad2 -x "K=$T" O B "$P"
bad2 "K=$T" 1x B "$P"; bad2 "K=$T" '' B "$P"; bad2 "K=$T" 'O[0]' B "$P"; bad2 "K=$T" __kproc_a B "$P"; bad2 "K=$T" RESULT B "$P"; bad2 "K=$T" M B "$P"; bad2 "K=$T" RO B "$P"
bad2 "K=$T" O O "$P"; bad2 "K=$T" O I "$P"; bad2 "K=$T" O S "$P"; bad2 "K=$T" O NOSUCH "$P"; bad2 "K=$T" O RB "$P"; bad2 "K=$T" O __kproc_f "$P"
check "$got ${O[*]} ${!B[*]}" "222222222222222222222222222 old 7"

if (( ! ENVI )); then
    kt_test_start "no /proc/PID/environ here: rc 3, OUT and BAD as they were"
    rc kproc.findEnv -s KILL "K=$T" O B "$P"; rc2=$R; rc kproc.alive "$P"
    check "$rc2 ${O[*]} ${!B[*]} alive $R" "3 old 7 alive 0"
else
    # marked ENTRY... — a sleep started with each ENTRY; P1, P2, … ; waited
    # for until its environ shows its last one (read by a child)
    mk=()
    marked() {
        local e i
        for e; do
            env "$e" sleep 300 & mk+=("$!"); PIDS+=("$!")
        done
        for (( i = 0; i < 200; i++ )); do
            if ( mapfile -d '' -t v < "/proc/$!/environ"; for x in "${v[@]}"; do [[ $x == "$e" ]] && exit 0; done; exit 1 ) 2>/dev/null; then return 0; fi
            sleep 0.05
        done
        return 1
    }
    marked "K035=$T" "K035=$T.x" "XK035=$T" "K035=${T^^}" "K035=$T"
    m1=${mk[0]} m2=${mk[1]} m3=${mk[2]} m4=${mk[3]} m5=${mk[4]}
    O=(old); B=()
    kt_test_start "the pids with exactly this entry, appended in the order given, each once; not a longer value, a longer name, another case (nocasematch on)"
    shopt -s nocasematch
    rc kproc.findEnv "K035=$T" O B "$m5" "$m4" "$P" "$m3" "$m2" "$m1" "$m5" '' x "$G" "[0123456789]*"
    shopt -u nocasematch
    check "$R ${O[*]} | ${!B[*]}" "0 old $m5 $m1 | "
    kt_test_start "none has it: rc 1, OUT as it was; no candidate at all: 1"
    rc kproc.findEnv "K035=$T.y" O B "$m1" "$m2"; got=$R; rc kproc.findEnv "K035=$T" O B; got+=$R
    check "$got ${O[*]}" "11 old $m5 $m1"
    kt_test_start "a pid in BAD is passed over; OUT may be a variable that is not there yet"
    unset -v O; B=([$m5]=1)
    rc kproc.findEnv "K035=$T" O B "$m5" "$m1"
    check "$R ${O[*]} | ${!B[*]}" "0 $m1 | $m5"
    kt_test_start "in a function, OUT and BAD its locals"
    f() { local -a o=(); local -A b=(); kproc.findEnv "K035=$T" o b "$m1"; echo "$? ${o[*]}"; }
    check "$(f)" "0 $m1"

    marked "L035=$T" "L035=a:$T" "L035=$T:b" "L035=a:$T:b" "L035=a:x$T:b" "L035=a:${T^^}" "K035=$T"
    kt_test_start "-l: the item alone, last, first, in the middle; not a longer item, another case (nocasematch on), another name"
    O=() B=()
    shopt -s nocasematch
    rc kproc.findEnv -l "L035=$T" O B "${mk[@]:5}"
    shopt -u nocasematch
    check "$R ${O[*]}" "0 ${mk[*]:5:4}"
    kt_test_start "without -l the whole value counts"
    O=(); rc kproc.findEnv "L035=a:$T:b" O B "${mk[@]:5}"
    check "$R ${O[*]}" "0 ${mk[8]}"

    # the signal: noted by a kill of this test's, each read by a wrapper
    eval "t_has$(declare -f kproc._hasEnv | sed '1s/^kproc\._hasEnv//')"
    : > log
    ( kproc._hasEnv() { echo "read $1" >> log; t_has "$@"; }
      kill() { echo "kill $*" >> log; builtin kill "$@"; }
      O=(); kproc.findEnv -s STOP "K035=$T" O B "$m1" "$m2" "$m5" )
    kt_test_start "-s STOP: each one found gets it before the next is read; the others get none"
    mapfile -t L < log
    want="kill -l STOP|read $m1|kill -s STOP $m1|read $m2|read $m5|kill -s STOP $m5"
    IFS='|'; got="${L[*]}"; unset IFS
    check "$got" "$want"
    kt_test_start "… and is stopped, the others are not"
    got=''
    for (( i = 0; i < 100; i++ )); do
        got=''
        for p in "$m1" "$m2" "$m5"; do s=''; IFS= read -r -d '' s < "/proc/$p/stat"; s=${s##*) }; got+=${s:0:1}; done
        [[ $got == T?T ]] && break
        sleep 0.05
    done
    if [[ $got == T[!T]T ]]; then kt_test_pass "$got"; else kt_test_fail "states [$got]"; fi

    kt_test_start "programs of the runtime alone (or no Cygwin family): no child is made"
    sleep 0 & b=$!; wait "$b"
    O=(); kproc.findEnv "K035=$T" O B "$m1" "$m2" "$$" "$G"
    check "$(( $! == b )) ${O[*]}" "1 $m1"
fi

# --- the Cygwin family: programs from outside this bash's folder ------------
if (( ! CYG )); then
    kt_test_start "a program from outside this bash's folder is read by a child"; skip "not the Cygwin family"
else
    cp "$BASH" "$TMPD/other.exe"
    # (it stops itself, its environ stays readable: the runtime's own memory)
    env "K035=$T" "$TMPD/other.exe" -c 'echo $$ > o.pid; while :; do read -t 1 <> o.fifo; done' 2>/dev/null &
    PIDS+=("$!")
    full o.pid; OP=$(<o.pid); PIDS+=("$OP")
    : > log
    kt_test_start "a program from outside this bash's folder is read by a child, the runtime's own ones by this process; the signal sent there, before the next read; OUT in the order given"
    ( me=$BASHPID
      kproc._hasEnv() { if [[ $BASHPID == "$me" ]]; then echo "own $1" >> log; else echo "child $1" >> log; fi; t_has "$@"; }
      kill() { if [[ $1 == -s ]]; then echo "kill $*" >> log; fi; builtin kill "$@"; }
      O=(); B=(); kproc.findEnv -s CONT "K035=$T" O B "$OP" "$m1"; echo "$? ${O[*]} | ${!B[*]}" >> log )
    mapfile -t L < log
    IFS='|'; got="${L[*]}"; unset IFS
    check "$got" "own $m1|kill -s CONT $m1|child $OP|kill -s CONT $OP|0 $OP $m1 | "
    kt_test_start "a child that says nothing (none could be made) ends the look, rc by what was found"
    got=$( kproc._envChild() { :; }; O=(); B=(); rc kproc.findEnv "K035=$T" O B "$OP" "$m1"; echo "$R ${O[*]} | ${!B[*]}" )
    check "$got" "0 $m1 | "
    kt_test_start "a DEBUG trap's output in the child is no answer"
    got=$( set -T; trap 'echo 12 noise' DEBUG; O=(); B=(); kproc.findEnv "K035=$T" O B "$OP" "$m1" >/dev/null; r=$?; trap - DEBUG; echo "$r ${O[*]} | ${!B[*]}" )
    check "${got##*$'\n'}" "0 $OP $m1 | "
    kt_test_start "a line \`+\` without a pid from the child is no answer (nor an empty subscript)"
    got=$( kproc._envChild() { printf '%s\n' "$1" + "+$1" end; }; O=(); B=(); kproc.findEnv "K035=$T" O B "$OP" "$m1"; echo "$? ${O[*]} | ${!B[*]}" 2>&1 ) 2>plus.err
    check "$got [$(<plus.err)]" "0 $OP $m1 |  []"
    kt_test_start "a child that ends in the middle: the pid it ended at joins BAD, a new child reads the rest; that pid is never read again"
    : > log
    got=$( kproc._hasEnv() { echo "$1" >> log; if [[ $1 == "$OP" ]]; then builtin kill -KILL "$BASHPID"; fi; t_has "$@"; }
        env "K035=$T" "$TMPD/other.exe" -c 'echo $$ > o2.pid; while :; do read -t 1 <> o.fifo; done' >/dev/null 2>&1 & q=$!
        full o2.pid; q2=$(<o2.pid)
        O=(); B=(); rc kproc.findEnv "K035=$T" O B "$OP" "$q2" "$m1"; a="$R ${O[*]} | ${!B[*]}"
        O=(); rc kproc.findEnv "K035=$T" O B "$OP" "$q2" "$m1"; a+=" / $R ${O[*]} | ${!B[*]}"
        builtin kill -KILL "$q" "$q2" 2>/dev/null
        n=0; mapfile -t L < log; for x in "${L[@]}"; do if [[ $x == "$OP" ]]; then n=$(( n + 1 )); fi; done
        a=${a//$q2/Q}; echo "${a//$OP/OP} read $n" ) 2>/dev/null
    check "$got" "0 Q $m1 | OP / 0 Q $m1 | OP read 1"
    # (Q too, were the subshell itself the one that ended)
    { kill -KILL "$(<o2.pid)" "$OP"; wait "$OP"; } 2>/dev/null

    # a native Windows program whose environment is over 1.5 MB (a PowerShell
    # that sets 60 variables of 30000 characters for itself): the runtime ends
    # whoever reads its environ (FM-N23). NS: the status of such a reader (0
    # or 1: a runtime that reads it, or no answer in 30 s)
    kt_test_start "beside a native program whose environ ends its reader (status 129): this shell lives, the marked one is found, the program is in BAD and alive"
    ps=$(type -P powershell.exe) || ps=$(cygpath -u "${SYSTEMROOT:-C:/Windows}/System32/WindowsPowerShell/v1.0/powershell.exe" 2>/dev/null)
    if [[ ! -x $ps ]]; then skip "no powershell.exe"
    else
        "$ps" -NoProfile -NonInteractive -Command '1..60 | % { [Environment]::SetEnvironmentVariable("KT_BIG$_", "x" * 30000) }; Start-Sleep 90' </dev/null >/dev/null 2>&1 &
        NP=$! NS=''; PIDS+=("$NP")
        for (( i = 0; i < 100; i++ )); do
            { ( mapfile -d '' -t v < "/proc/$NP/environ" ); NS=$?; } >/dev/null 2>&1
            if (( NS > 1 )); then break; fi
            sleep 0.3
        done
        # (a subshell: without the child it is the one that ends)
        got=$( O=(); B=(); rc kproc.findEnv -s CONT "K035=$T" O B "$NP" "$m1" 2>np.err; echo "$R ${O[*]} | ${!B[*]}" )
        r=$?
        want="0 $m1 | "; if (( NS > 1 )); then want+=$NP; fi
        rc kproc.alive "$NP"
        check "$r [$got] alive $R [$(<np.err)]" "0 [$want] alive 0 []"
        kill -KILL "$NP" 2>/dev/null; wait "$NP" 2>/dev/null
    fi
fi

kt035_cleanup
kt_test_log "035_Kproc.sh completed"

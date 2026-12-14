#!/usr/bin/env bash
# ImageLazy — lazy classes in a load image (kklass/docs/dev/archive/LAZY_PLAN.md stage
# L1): KBOOL_IMAGE_LAZY off keeps format v1 and its image; on (the default since
# 2026-12-12; unset, and an invalid value, which adds a debug line) writes
# format v2 (another key: another
# file) whose classes are registered at the start and loaded at their first
# use. A start equals the plain load once every class is loaded; the first
# `.new` and a static method as the first use behave as eagerly; a first use in
# a subshell loads again in the parent; set -e / set -u / a readonly
# LC_ALL=C caller; a damaged text fails at the first use only (rc 1, one line
# on stderr, the shell goes on); the undo of a lazy image drops its classes
# without loading them (Q7); the registration the image carries equals what
# kk._lazy_reg makes (Q2). Chains, the eager directive, the clash check and the
# format switch: 033. Fixture: image_fixture.sh (if_build, if_lazy).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KTESTS_LIB_DIR="$SCRIPT_DIR/../../ktests"
source "$KTESTS_LIB_DIR/ktest.sh"

kt_test_init "ImageLazy" "$SCRIPT_DIR" "$@"

source "$SCRIPT_DIR/unit_fixture.sh"
source "$SCRIPT_DIR/image_fixture.sh"
UF_FX="$_KT_TMPDIR/fx"
if_build "$UF_FX" && if_lazy "$UF_FX" || { kt_test_start "fixture"; kt_test_fail "if_build / if_lazy failed"; exit 1; }
FX="$UF_FX"
UF_ENV=(KBOOL_IMAGE_DIR="$FX/img" KBOOL_IMAGE_CHECK=dates)
H='source "$FX/kbool.sh" || exit 9'
# (the debug lines of one kk.image call, written to FILE)
DBG='while IFS= read -r l; do [[ $l == *"image: "* || $l == *"kklass: "* ]] && echo "${l%% /*}"; done'

# ---------------------------------------------------------------------------
kt_test_section "032: KBOOL_IMAGE_LAZY=off — format v1 (the opt-out), its own image"

uf_run 'export KBOOL_IMAGE_LAZY=off; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; echo "rc=$?"; '"$DBG"' < "$FX/e.txt"; for f in "$FX"/img/lzb-*.img; do IFS= read -r l < "$f"; echo "${f##*/} ${l% * * *}"; done'
V1=${UF_OUT##*$'\n'}; V1=${V1%% *}
[[ $UF_OUT == "rc=0"$'\n'*"kbool: image: wrote"$'\n'*"lzb-"*".img # kbool image v1" && $V1 == lzb-*.img ]]
uf_check "off: format v1 written (line 1 \`# kbool image v1 …\`)" $?
uf_run 'for v in off; do KBOOL_IMAGE_LAZY=$v "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; echo "rc=$?"; while IFS= read -r l; do [[ $l == *"image: "* ]] || continue; [[ $l == *"/img/"* ]] && l="${l%% /*} ${l##*/img/}"; echo "$l"; done < "$FX/e.txt"'\''; done'
[[ $UF_OUT == "rc=0"$'\n'"kbool: image: loaded from $V1" ]]
uf_check "off again: the same key, the v1 image hits" $?

# ---------------------------------------------------------------------------
kt_test_section "032: KBOOL_IMAGE_LAZY=on — format v2, its own file"

uf_run 'export KBOOL_IMAGE_LAZY=on; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; echo "rc=$?"; while IFS= read -r l; do [[ $l == *"image: wrote"* ]] && echo "${l%% /*}"; [[ $l == *"writer profile"* ]] && { l=${l#*lazy }; echo "lazy ${l%% classes*}"; }; done < "$FX/e.txt"; n=0; for f in "$FX"/img/lzb-*.img; do [[ ${f##*/} == '"$V1"' ]] && continue; IFS= read -r l < "$f"; echo "${f##*/} ${l% * * *}"; while IFS= read -r l; do [[ $l == "_KKLASS_LAZY["* ]] && n=$(( n + 1 )); done < "$f"; done; echo "entries=$n"'
V2=${UF_OUT%$'\n'entries=*}; V2=${V2##*$'\n'}; V2=${V2%% *}
[[ $UF_OUT == "rc=0"$'\n'"kbool: image: wrote"$'\n'"lazy 5 of 5"$'\n'"lzb-"*".img # kbool image v2"$'\n'"entries=5" && $V2 != "$V1" ]]
uf_check "on: format v2 written to another file (another key): 5 of 5 classes lazy, 5 registrations" $?
uf_run 'for v in "" on maybe; do KBOOL_IMAGE_LAZY=$v "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; echo "rc=$?"; while IFS= read -r l; do [[ $l == *"image: "* ]] || continue; [[ $l == *"/img/"* ]] && l="${l%% /*} ${l##*/img/}"; echo "$l"; done < "$FX/e.txt"'\''; done'
[[ $UF_OUT == "rc=0"$'\n'"kbool: image: loaded from $V2"$'\n'"rc=0"$'\n'"kbool: image: loaded from $V2"$'\n'"rc=0"$'\n'"kbool: image: KBOOL_IMAGE_LAZY=maybe is not on|off; using on"$'\n'"kbool: image: loaded from $V2" ]]
uf_check "unset (the default), on and an invalid value (a debug line): the same key, the v2 image hits" $?

uf_run 'export KBOOL_IMAGE_LAZY=on; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; echo "rc=$? pending=$(printf "%s " $(printf "%s\n" "${!_KKLASS_LAZY[@]}" | LC_ALL=C sort))"; declare -f TPt.new | { read -r a; read -r b; read -r c; echo "$a|$c"; }; echo "methods=${TBase_class_methods[*]-unset} parent=$TMid_parent_class text=${__kk_lz_TLeaf:+set} fns=${#__kk_img_fns[@]}"; kk.derivesFrom TLeaf TBase; echo "derives=$? pending=${#_KKLASS_LAZY[@]}"; '"$DBG"' < "$FX/e.txt"'
[[ $UF_OUT == "rc=0 pending=TAbs TBase TLeaf TMid TPt "$'\n'"TPt.new ()|kk._lazy_load TPt || return;"$'\n'"methods=unset parent=TBase text=set fns=0"$'\n'"derives=0 pending=5"$'\n'"kbool: image: loaded from" ]]
uf_check "a v2 start: every class registered (stubs, the parent scalar, the text), none built; kk.derivesFrom loads nothing" $?

uf_run 'export KBOOL_IMAGE_LAZY=on; bash "$FX/st.sh" plain "$FX/p.d"; bash "$FX/st.sh" hit "$FX/h.d"; bash "$FX/lcmp.sh" "$FX/p.d" "$FX/h.d"'
[[ $UF_OUT == "cmp rc=0 " ]]
uf_check "a v2 start with every class loaded equals the plain load (the lazy registry aside) [H12]" $?

C1='TLeaf.new o1 a b > "$FX/o.$$"; echo "new rc=$?" >> "$FX/o.$$"; o1.foo x >> "$FX/o.$$"; echo "foo rc=$?" >> "$FX/o.$$"; echo "pend=${#_KKLASS_LAZY[@]}" >> "$FX/o.$$"; cat "$FX/o.$$" > "$FX/o.$1"'
uf_run 'export KBOOL_IMAGE_LAZY=on; bash "$FX/st.sh" plain "$FX/p1.d" '"'$C1'"'; bash "$FX/st.sh" hit "$FX/h1.d" '"'$C1'"'; bash "$FX/lcmp.sh" "$FX/p1.d" "$FX/h1.d"; cat "$FX/o.plain"; echo ===; cat "$FX/o.hit"'
A=${UF_OUT#*$'\n'}; A=${A%%$'\n'===*}; B=${UF_OUT##*$'\n'===$'\n'}
[[ $UF_OUT == "cmp rc=0 "$'\n'* && ${A%pend=*} == "${B%pend=*}" && $A == *"new rc=0"$'\n'*"foo rc=4"$'\n'"pend=0" && $B == *"pend=2" ]]
uf_check "the first .new (TLeaf: its ancestors first) and a method: the output and rc of the plain load; then the same state" $?

C2='TLeaf.sm a b; echo " rc=$?"; TBase.Bump q; echo " rc=$? Count=$TBase_static_Count"; TBase.Bump; echo " rc=$?"'
uf_run 'export KBOOL_IMAGE_LAZY=on; "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e9.txt"; '"$C2"'; cat "$FX/e9.txt"; echo "pend=${#_KKLASS_LAZY[@]}"'\''; echo ===; '"$H"'; kk.uses lzb; '"$C2"
B=${UF_OUT%%$'\n'===*}; A=${UF_OUT#*$'\n'===$'\n'}
[[ $B == "$A"$'\n'"kbool: image: loaded from "*$'\n'"pend=2" && $A == *"rc=6"$'\n'*"Bump 1 args=q"*" rc=5 Count=1"$'\n'*" rc=5" ]]
uf_check "a static method as the first use (TLeaf.sm, TBase.Bump): loads the class, the call gets its arguments and rc [H20]" $?

uf_run 'export KBOOL_IMAGE_LAZY=on; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e8.txt"; '"$DBG"' < "$FX/e8.txt"; x=$(TBase.new b1 n1; b1.Hello z); echo "sub=[${x//$'\''\n'\''/|}] parent=${_KKLASS_LAZY[TBase]:0:1}${_KKLASS_LAZY_DONE[TBase]-}"; TBase.new b2 n2; b2.Hello w; echo "rc=$? done=${_KKLASS_LAZY_DONE[TBase]-}"'
[[ $UF_OUT == "kbool: image: loaded from"$'\n'"sub=[TBase.Create(n1)|TBase.Hello name=n1 args=z] parent=p"$'\n'"TBase.Create(n2)"$'\n'"TBase.Hello name=n2 args=w"$'\n'"rc=3 done=1" ]]
uf_check "a first use in a subshell loads there only; the parent loads again at its own first use [H15]" $?

uf_run 'export KBOOL_IMAGE_LAZY=on; set -eu; unset RESULT; readonly LC_ALL=C; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; '"$DBG"' < "$FX/e.txt"; shopt -s nocasematch; TLeaf.new o2 c >/dev/null; o2.foo y || echo "foo rc=$?"; TPt.new p1; echo "ok $- pend=${#_KKLASS_LAZY[@]}"'
[[ $UF_OUT == "kbool: image: loaded from"$'\n'"TLeaf.foo y name=c tag=leaf cr=["*"]"$'\n'"foo rc=4"$'\n'"ok "*" pend=1" && ${UF_OUT##*ok } == *e* && ${UF_OUT##*ok } == *u* ]]
uf_check "a set -e / set -u / nocasematch caller under a readonly LC_ALL=C: the start hits, first uses load, the caller's options stay [H17]" $?

# ---------------------------------------------------------------------------
kt_test_section "032: a damaged text fails at its first use, the shell goes on"

# (the image text changed in place: the start reads no size, the end mark of
# TPt's text broken (L4a: the text is evaluated, its mark names another class —
# the in-text check is kk._lazy_reg's, not the image start's), a syntax error
# put into TAbs's)
uf_run 'f=$FX/img/'"$V2"'; cp "$f" "$FX/v2.bak"; LC_ALL=C; IFS= read -r -d "" z < "$f"; z=${z/$'\''\n'\''__kk_lz_end=TPt/$'\''\n'\''__kk_lz_end=TPx}; z=${z/$'\''\n'\''__kk_lz_end=TAbs/$'\''\n'\''if then$'\''\n'\''__kk_lz_end=TAbs}; printf "%s" "$z" > "$f"; export KBOOL_IMAGE_LAZY=on; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; '"$DBG"' < "$FX/e.txt"; TPt.new p1; echo "rc=$?"; TPt.new p2 2>/dev/null; echo "again rc=$?"; TAbs.new a1 2>"$FX/e2.txt"; echo "rc=$? state=${_KKLASS_LAZY[TAbs]:0:1} methods=${TAbs_class_methods+set}"; TLeaf.new o3 d >/dev/null; echo "leaf rc=$? alive"; cp "$FX/v2.bak" "$f"; while IFS= read -r l; do echo "${l##*: }"; done < "$FX/e2.txt"'
[[ $UF_OUT == "kbool: image: loaded from"$'\n'"kklass: class TPt cannot be loaded: the eval of its text stopped before the end mark"$'\n'"rc=1"$'\n'"again rc=1"$'\n'"rc=1 state=f methods="$'\n'"leaf rc=0 alive"$'\n'*"syntax error near unexpected token "*$'\n'"the eval of its text failed (rc "*") or stopped before the end mark" ]]
uf_check "a damaged lazy text: the start hits; its first use is rc 1 with one line on stderr, every later use too; other classes load" $?

# ---------------------------------------------------------------------------
kt_test_section "032: the undo of a lazy image (Q7), the registration (Q2)"

# lzh chained on top of lzb (P loaded plainly: kklass's functions are P's, so
# a wrapper of kk._lazy_need sees every load; the image holds no kklass code)
uf_run 'export KBOOL_IMAGE_LAZY=on; '"$H"'; kk.uses lzb; VERBOSE_KKLASS=debug kk.image lzh 2>"$FX/e.txt"; '"$DBG"' < "$FX/e.txt"'
[[ $UF_OUT == "kbool: image: no image"*$'\n'"kbool: image: wrote"* ]]
uf_check "(lzh: a v2 image on top of lzb written)" $?
uf_run 'export KBOOL_IMAGE_LAZY=on LZH_FAIL=1; '"$H"'; kk.uses lzb; eval "kk._lazy_need_real() $(declare -f kk._lazy_need | { read -r _; IFS= read -r -d "" b; printf "%s" "$b"; })"; kk._lazy_need() { echo "NEED $1 ${_KKLASS_LAZY[$1]:0:1}" >> "$FX/need.txt"; kk._lazy_need_real "$@"; }; : > "$FX/need.txt"; VERBOSE_KKLASS=debug kk.image lzh 2>"$FX/e.txt"; echo "rc=$?"; while IFS= read -r l; do [[ $l == *"undone"* ]] && echo "undone"; done < "$FX/e.txt"; echo "need=[$(< "$FX/need.txt")] entry=${_KKLASS_LAZY[TH]-none} text=${__kk_lz_TH-none}"'
[[ $UF_OUT == "rc="*$'\n'"undone"$'\n'"need=[] entry=none text=none" ]]
uf_check "a lazy image whose hook fails is undone: its class dropped, never loaded (no kk._lazy_need), its text gone [Q7]" $?

# Q2: the registration a v2 start sourced (kk._lazy_regtext's lines) is the
# state kk._lazy_reg makes from the same arguments
uf_run 'export KBOOL_IMAGE_LAZY=on; '"$H"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; '"$DBG"' < "$FX/e.txt"; st() { declare -p TLeaf_parent_class; echo "${_KKLASS_LAZY[TLeaf]}"; declare -f TLeaf.new TLeaf.sm TLeaf.Bump; declare -F TLeaf.foo; }; a=$(st); e=${_KKLASS_LAZY[TLeaf]}; s=${e##*$'\''\037'\''}; t=$__kk_lz_TLeaf; kk._lazy_drop TLeaf; unset TLeaf_parent_class; declare -F TLeaf.new || echo dropped; __kk_lz_TLeaf=$t; kk._lazy_reg TLeaf TMid __kk_lz_TLeaf $s; echo "reg rc=$?"; b=$(st); [[ $a == "$b" ]] && echo same; TLeaf.new o4 >/dev/null; echo "rc=$?"'
[[ $UF_OUT == "kbool: image: loaded from"$'\n'"dropped"$'\n'"reg rc=0"$'\n'"same"$'\n'"rc=0" ]]
uf_check "the registration in the image equals kk._lazy_reg's (the parent scalar, the entry, the stubs) [Q2]" $?

# ---------------------------------------------------------------------------
kt_test_section "032: B (L4a) — the eager tables as compound assignments, a caller's local of their name"

# lzt: an eager table of plain keys (folded into `LZT_M=(…)`), a key with a
# control byte (an element line, then `LZT_M+=(…)`), a key with a blank (the
# loop form); an indexed list with a CR value (an element line)
if_unit "$FX" lzt <<'EOF'
declare -gA LZT_M=([a]=1 [b]=2 [c.d]=3 [$'\t']=tab ["k y"]=5 [e]=6 [f]=7)
declare -ga LZT_L=(x "y z")
LZT_L[2]=$'cr\r' LZT_L[3]=w
lzt.s() { local k; for k in "${!LZT_M[@]}"; do printf '%q=%q\n' "$k" "${LZT_M[$k]}"; done | LC_ALL=C sort; declare -p LZT_L; }
EOF
touch -t 202001010000 "$FX"/kcl/lzt/lzt.sh
# lztf.sh FORMAT — "forms ok" when the lzt image of FORMAT (v1 / v2) holds
# those forms (the control-byte key's place in the table's order is the
# hash's: a run before it or not, `+=` after it when one follows)
cat > "$FX/lztf.sh" <<'EOF'
for f in "$FX"/img/lzt-*.img; do
    IFS= read -r l < "$f"
    [[ $l == "# kbool image $1 "* ]] || continue
    IFS= read -r -d '' z < "$f"
    t=$'\n'"LZT_M[\$'\\t']=tab"$'\n'
    l=$'\n'"LZT_L=([0]=x [1]=y\\ z)"$'\n'"LZT_L[2]=\$'cr\\r'"$'\n'"LZT_L+=([3]=w)"$'\n'
    [[ $z == *$'\n'"declare -gA LZT_M=()"$'\n'* && ( $z == *$'\n'"LZT_M=(["* || $z == *$'\n'"LZT_M+=(["* ) \
       && $z == *"[a]=1"* && $z == *"[c.d]=3"* && $z == *"$t"* && $z == *$'\n'"declare -ga LZT_L=()$l"* \
       && $z == *"__kk_img_k=(k\\ y)"* && $z != *$'\n'"LZT_M[a]="* ]] && echo "forms ok"
done
EOF
for v in off on; do
    F=v1; [[ $v == off ]] || F=v2
    # (VERBOSE_KKLASS=debug in every run that may hit: it is a key row)
    uf_run 'export KBOOL_IMAGE_LAZY='"$v"'; '"$H"'; VERBOSE_KKLASS=debug; kk.image lzt 2>/dev/null; echo "rc=$?"; source "$FX/lztf.sh" '"$F"
    [[ $UF_OUT == "rc=0"$'\n'"forms ok" ]]
    uf_check "$F: the eager tables as \`declare -g<a|A> X=()\` + \`X=([k]=v …)\`, element lines for a CR value and a control-byte key (then \`X+=(…)\`), the loop form for a key with a blank" $?
    uf_run 'export KBOOL_IMAGE_LAZY='"$v"'; '"$H"'; VERBOSE_KKLASS=debug; kk.image lzt 2>/dev/null; echo "${__KK_UNIT_PID[lzt]-image}"; lzt.s'
    A=$UF_OUT
    uf_run "$H"'; KBOOL_IMAGE=off kk.image lzt; echo "${__KK_UNIT_PID[lzt]+normal}"; lzt.s'
    [[ $A == "image"$'\n'"${UF_OUT#normal$'\n'}" && $UF_OUT == "normal"$'\n'* && $A == *"k\\ y=5"* && $A == *"\$'\\t'=tab"* && $A == *"[2]=\$'cr\\r'"* ]]
    uf_check "$F: a hit reads the folded tables back to the plain load's elements (the CR value, the control-byte key and the blank key too)" $?
    uf_run 'export KBOOL_IMAGE_LAZY='"$v"'; '"$H"'; VERBOSE_KKLASS=debug; f() { local -A LZT_M=([mine]=x); kk.image lzt 2>"$FX/e.txt"; echo "rc=$? ${__KK_UNIT_PID[lzt]+normal} in: $(declare -p LZT_M)"; }; f; lzt.s; grep -c "'\''LZT_M'\'' exists in this shell already" "$FX/e.txt"'
    A=$UF_OUT
    uf_run "$H"'; f() { local -A LZT_M=([mine]=x); KBOOL_IMAGE=off kk.image lzt 2>/dev/null; echo "rc=$? normal in: $(declare -p LZT_M)"; }; f; lzt.s; echo 1'
    [[ $A == "$UF_OUT" && $A == "rc=0 normal in: declare -A LZT_M=([mine]=\"x\" )"$'\n'* ]]
    uf_check "$F: a caller's \`local -A\` of an eager table's name: the start refuses (the clash check — what makes \`X=(…)\` safe there), a plain kk.uses; the caller's local untouched, the global table complete — as a plain load in that caller" $?
done

# lzloc.sh MODE (evaluated by st.sh, both modes) — a function holding locals
# of every class table name of TBase and TMid (`local`, `local -a` or
# `local -A` after the table's kind; the names from a subshell that loads
# them) makes the FIRST use (TMid.new: under a v2 hit it loads TBase and TMid
# from the writer's "ga" texts); its locals compared before and after
cat > "$FX/lzloc.sh" <<'EOF2'
__lzl_n=$( (TMid.new __lzl_o q >/dev/null 2>&1; for x in $(compgen -v TBase_) $(compgen -v TMid_); do [[ $x == *_parent_class ]] && continue; d=$(declare -p "$x"); d=${d#declare -}; echo "${d%% *}:$x"; done) )
echo "tables ${__lzl_n//$'\n'/ }" > "$FX/lzl.$1"
echo "before ${_KKLASS_LAZY[TMid]:0:1}${_KKLASS_LAZY[TBase]:0:1}" >> "$FX/lzl.$1"
__lzl_f() {
    local __lzl_x __lzl_b __lzl_a
    for __lzl_x in $__lzl_n; do
        case ${__lzl_x%%:*} in
            *A*) local -A "${__lzl_x#*:}"; printf -v "${__lzl_x#*:}[z]" LOCAL ;;
            *a*) local -a "${__lzl_x#*:}"; printf -v "${__lzl_x#*:}[0]" LOCAL ;;
            *)   local "${__lzl_x#*:}=LOCAL" ;;
        esac
    done
    __lzl_b=$(for __lzl_x in $__lzl_n; do declare -p "${__lzl_x#*:}"; done)
    TMid.new __lzl_m q >/dev/null 2>&1
    echo "new rc=$?" >> "$FX/lzl.$1"
    __lzl_a=$(for __lzl_x in $__lzl_n; do declare -p "${__lzl_x#*:}"; done)
    [[ $__lzl_a == "$__lzl_b" && $__lzl_b == *'[z]="LOCAL"'* && $__lzl_b == *'="LOCAL"'* ]] && echo "locals kept" >> "$FX/lzl.$1"
}
__lzl_f "$1"
echo "after ${_KKLASS_LAZY_DONE[TMid]-}${_KKLASS_LAZY_DONE[TBase]-}" >> "$FX/lzl.$1"
unset -v __lzl_n; unset -f __lzl_f
EOF2
uf_run 'export KBOOL_IMAGE_LAZY=on; bash "$FX/st.sh" plain "$FX/p3.d" '\''source "$FX/lzloc.sh" plain'\''; bash "$FX/st.sh" hit "$FX/h3.d" '\''source "$FX/lzloc.sh" hit'\''; bash "$FX/lcmp.sh" "$FX/p3.d" "$FX/h3.d"; cat "$FX/lzl.plain"; echo ===; cat "$FX/lzl.hit"'
A=${UF_OUT#*$'\n'}; A=${A%%$'\n'===*}; B=${UF_OUT##*$'\n'===$'\n'}
[[ $UF_OUT == "cmp rc=0 "$'\n'* && ${A%%$'\n'before*} == "${B%%$'\n'before*}" && $A == *"A:TBase_method_owner"* && $A == *"a:TBase_class_methods"* && $A == *"-:TBase_static_Count"* \
   && $A == *$'\n'"before "$'\n'"new rc="*$'\n'"locals kept"$'\n'"after " \
   && $B == *$'\n'"before pp"$'\n'"new rc="*$'\n'"locals kept"$'\n'"after 11" && ${A#*new rc=}11 == "${B#*new rc=}" ]]
uf_check "a v2 start, then the first use (TMid.new: TBase and TMid load) inside a function holding locals (\`local\`, \`local -a\`, \`local -A\`) of every class table name: the locals untouched, the globals equal a plain load's" $?

kt_test_log "032_ImageLazy.sh completed"

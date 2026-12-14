#!/usr/bin/env bash
# ImageLazyChain — lazy classes in a load image, part 2 (kklass/docs/dev/
# LAZY_PLAN.md stage L1; part 1: 032): the eager directive `kk.lazy --eager
# CLASS...` (decision 2c: an eager class has eager ancestors) and its errors;
# a chained image on top of units whose classes are lazy (the writer loads
# them first, Q4 / H13; an eager class over a lazy class of theirs loads it at
# the start, before the base check); the clash check over the lazy names (Q5:
# a text variable, a stub, the lazy table); the format switch (a v1 image
# under on and a v2 one under off are misses; v1 on top of lazy classes not
# loaded is a plain kk.uses; pruning keeps the other format's images).
# Fixture: image_fixture.sh (if_build, if_lazy).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KTESTS_LIB_DIR="$SCRIPT_DIR/../../ktests"
source "$KTESTS_LIB_DIR/ktest.sh"

kt_test_init "ImageLazyChain" "$SCRIPT_DIR" "$@"

source "$SCRIPT_DIR/unit_fixture.sh"
source "$SCRIPT_DIR/image_fixture.sh"
UF_FX="$_KT_TMPDIR/fx"
if_build "$UF_FX" && if_lazy "$UF_FX" || { kt_test_start "fixture"; kt_test_fail "if_build / if_lazy failed"; exit 1; }
FX="$UF_FX"
UF_ENV=(KBOOL_IMAGE_DIR="$FX/img" KBOOL_IMAGE_CHECK=dates)
H='source "$FX/kbool.sh" || exit 9'
DBG='while IFS= read -r l; do [[ $l == *"image: "* || $l == *"kklass: "* ]] && echo "${l%% /*}"; done'
ON='export KBOOL_IMAGE_LAZY=on; '"$H"
# (the image lines of the debug output, a path cut to its file name)
DBF='while IFS= read -r l; do [[ $l == *"image: "* ]] || continue; [[ $l == *"/img/"* ]] && l="${l%% /*} ${l##*/img/}"; echo "${l%%: the *}"; done'

# ---------------------------------------------------------------------------
kt_test_section "033: the eager directive kk.lazy --eager (decision 2c)"

uf_run "$ON"'; VERBOSE_KKLASS=debug kk.image lze 2>"$FX/e.txt"; '"$DBG"' < "$FX/e.txt"; "$BASH" -c '\''source "$FX/kbool.sh"; VERBOSE_KKLASS=debug kk.image lze 2>"$FX/e2.txt"; while IFS= read -r l; do [[ $l == *"loaded from"* ]] && echo hit; done < "$FX/e2.txt"; echo "lazy=${!_KKLASS_LAZY[*]} e1=${TE1_class_methods[*]} e2=${TE2_class_methods[*]} e3=${TE3_class_methods[*]-unset} eager=${__KK_UNIT_EAGER[lze]}"; TE3.new t; t.c; t.b; t.a'\'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'*"hit"$'\n'"lazy=TE3 e1=a e2=a b e3=unset eager=TE2"$'\n'"TE3.c"$'\n'"TE2.b"$'\n'"TE1.a" ]]
uf_check "kk.lazy --eager TE2: TE2 and its ancestor TE1 eager, TE3 lazy; the directive is kept in the unit registry" $?

uf_run "$H"'; kk.lazy --eager TX; echo "rc=$?"; kk.uses lzbad; echo "rc=$? ${LZBAD_V-unset}"'
[[ $UF_OUT == *"kk.lazy --eager TX: not inside a unit's load"*$'\n'"rc=2"$'\n'*"kk.lazy: usage 'kk.lazy --eager [--own] CLASS...' (in unit 'lzbad')"*$'\n'"rc="[1-9]*" unset" ]]
uf_check "kk.lazy outside a unit's load: rc 2 and a message; a usage error inside one: rc 2, the unit fails" $?
if_unit "$FX" lzbad2 <<'EOF'
kk.lazy --eager 'T X' || return
EOF
touch -t 202001010000 "$FX"/kcl/lzbad2/lzbad2.sh
uf_run "$H"'; kk.uses lzbad2; echo "rc=$?"'
[[ $UF_OUT == *"kk.lazy --eager: 'T X' is not a class name"*$'\n'"rc="[1-9]* ]]
uf_check "kk.lazy --eager with a name that is no identifier: refused, the unit fails" $?

# ---------------------------------------------------------------------------
kt_test_section "033: a chained image on top of lazy classes (Q4, H13)"

# lzb from its v2 image (its classes lazy), then lzc, and (in another
# process) lzd written: the writer loads lzb's lazy classes first. (Not lzd
# after lzc in one process: TSub, built after an image start, keeps a site
# record with positions in lzb's image — kklass's functions come from it —,
# which a fresh process's plain load of lzc does not have: no image, in
# format v1 too.)
uf_run 'export KBOOL_IMAGE_LAZY=on; "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>/dev/null'\''; for u in lzc lzd; do "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>/dev/null; echo "p0=${#_KKLASS_LAZY[@]}"; VERBOSE_KKLASS=debug kk.image '\''$u'\'' 2>"$FX/e.txt"; '"$DBG"' < "$FX/e.txt"; echo "p1=${#_KKLASS_LAZY[@]}"'\''; done'
[[ $UF_OUT == "p0=5"$'\n'"kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'*"p1=0"$'\n'"p0=5"$'\n'"kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'*"p1=0" ]]
uf_check "chained writers on top of a v2 start: lzc and lzd written (lzb's lazy classes loaded first) [Q4]" $?
uf_run 'for f in "$FX"/img/lzd-*.img; do IFS= read -r l < "$f"; echo "${l% * * *}"; while IFS= read -r l; do [[ $l == "__kk_img_base=("* ]] && { eval "$l"; for e in "${__kk_img_base[@]}"; do [[ $e == l* ]] && echo "${e//$'\''\037'\''/:}"; done; }; done < "$f"; done | LC_ALL=C sort'
[[ $UF_OUT == "# kbool image v2"$'\n'"l:TBase::=:"$'\n'"l:TMid::=:" ]]
uf_check "lzd (TDx eager over lzb's TMid): its base list has l entries for TMid and its ancestor TBase" $?
uf_run "$ON"'; for u in lzb lzd; do VERBOSE_KKLASS=debug kk.image $u 2>"$FX/e.txt"; '"$DBF"' < "$FX/e.txt"; done; echo "lazy=$(printf "%s\n" "${!_KKLASS_LAZY[@]}" | LC_ALL=C sort | tr "\n" " ") done=$(printf "%s\n" "${!_KKLASS_LAZY_DONE[@]}" | LC_ALL=C sort | tr "\n" " ") tdx=${_KKLASS_LAZY[TDx]-eager}"; TDx.new d1 q >/dev/null; d1.dx 1; d1.Hello 2; echo "rc=$?"'
[[ $UF_OUT == "kbool: image: loaded from lzb-"*$'\n'"kbool: image: loaded from lzd-"*$'\n'"lazy=TAbs TLeaf TPt  done=TBase TMid  tdx=eager"$'\n'"TDx.dx 1"$'\n'"TMid.Hello"$'\n'"TBase.Hello name="*" args=2"$'\n'"rc=3" ]]
uf_check "a start of lzb and lzd: lzd's l entry loaded TMid (and TBase) before its base check; TDx eager, works [H13]" $?
uf_run "$ON"'; for u in lzb lzc; do VERBOSE_KKLASS=debug kk.image $u 2>"$FX/e.txt"; '"$DBF"' < "$FX/e.txt"; done; echo "lazy=$(printf "%s\n" "${!_KKLASS_LAZY[@]}" | LC_ALL=C sort | tr "\n" " ")"; TSub.new s1 >/dev/null; s1.bar; echo "rc=$? lazy=${#_KKLASS_LAZY[@]} done=$(printf "%s\n" "${!_KKLASS_LAZY_DONE[@]}" | LC_ALL=C sort | tr "\n" " ") LZC_V=$LZC_V"'
[[ $UF_OUT == "kbool: image: loaded from lzb-"*$'\n'"kbool: image: loaded from lzc-"*$'\n'"lazy=TAbs TBase TLeaf TMid TPt TSub "$'\n'"TSub.bar "*$'\n'"rc=0 lazy=3 done=TBase TMid TSub  LZC_V=2" ]]
uf_check "a start of lzb and lzc: TSub lazy over lzb's lazy classes; its first use loads TBase, TMid, TSub" $?

# ---------------------------------------------------------------------------
kt_test_section "033: the clash check over the lazy names (Q5)"

clash() {   # TITLE PRESET WHY
    uf_run "$ON"'; '"$2"'; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; echo "rc=$? ${__KK_UNITS[lzb]+loaded}"; while IFS= read -r l; do [[ $l == *"image: "* ]] && echo "${l#kbool: image: }"; done < "$FX/e.txt"'
    [[ $UF_OUT == "rc=0 loaded"$'\n'*"$3"* && $UF_OUT != *"loaded from"* ]]
    uf_check "$1" $?
}
clash "a variable named like a lazy text (__kk_lz_TBase) exists: a plain kk.uses" '__kk_lz_TBase=x' "'__kk_lz_TBase' exists in this shell already"
clash "a function named like a stub (TPt.new) exists: a plain kk.uses" 'TPt.new() { :; }' "the function 'TPt.new' exists in this shell already: a lazy class's stub would replace it"
clash "the lazy table (_KKLASS_LAZY) exists: a plain kk.uses" 'declare -gA _KKLASS_LAZY=()' "'_KKLASS_LAZY' exists in this shell already"

# ---------------------------------------------------------------------------
kt_test_section "033: the format switch"

uf_run 'for v in off on off on; do KBOOL_IMAGE_LAZY=$v "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; '"$DBF"' < "$FX/e.txt"; echo "lazy=${#_KKLASS_LAZY[@]}"'\''; done'
[[ $UF_OUT == "kbool: image: no image lzb-"*$'\n'"kbool: image: wrote lzb-"*$'\n'"kbool: image: writer profile (ms)"*$'\n'"lazy=0"$'\n'"kbool: image: loaded from lzb-"*$'\n'"lazy=5"$'\n'"kbool: image: loaded from lzb-"*$'\n'"lazy=0"$'\n'"kbool: image: loaded from lzb-"*$'\n'"lazy=5" ]]
uf_check "off, on, off, on: each setting hits its own image (v1, v2), the other one stays" $?

# a v1 file under the v2 name (and back): the header tells them apart — a
# miss; one written an hour ago (if_age: a younger one is a 10-minute hold,
# a writer's race) is written again in the right format
PATHS='KBOOL_IMAGE_LAZY=off "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image --path lzb 2>/dev/null'\''; KBOOL_IMAGE_LAZY=on "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image --path lzb 2>/dev/null'\'
uf_run "$PATHS"
LV1=${UF_OUT%%$'\n'*} LV2=${UF_OUT#*$'\n'}
cp "$LV2" "$FX/v2.keep" && cp "$LV1" "$LV2" && if_age "$LV2" 3600
uf_run 'KBOOL_IMAGE_LAZY=on "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; '"$DBF"' < "$FX/e.txt"'\''; IFS= read -r l < "'"$LV2"'"; echo "${l% * * *}"'
A=$UF_OUT
cp "$FX/v2.keep" "$LV1" && if_age "$LV1" 3600
uf_run 'KBOOL_IMAGE_LAZY=off "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/e.txt"; '"$DBF"' < "$FX/e.txt"'\''; IFS= read -r l < "'"$LV1"'"; echo "${l% * * *}"'
UF_OUT="$A"$'\n'"$UF_OUT"
[[ $LV1 != "$LV2" && $UF_OUT == "kbool: image: not an image of format v2, or its header is incomplete"*$'\n'"kbool: image: wrote lzb-"*$'\n'*"# kbool image v2"$'\n'"kbool: image: not an image of format v1, or its header is incomplete"*$'\n'"kbool: image: wrote lzb-"*$'\n'*"# kbool image v1" ]]
uf_check "a v1 file where on looks (and a v2 file where off looks): a miss, rewritten in the right format" $?

uf_run "$ON"'; VERBOSE_KKLASS=debug kk.image lzb 2>/dev/null; KBOOL_IMAGE_LAZY=off; VERBOSE_KKLASS=debug kk.image lzc 2>"$FX/e.txt"; echo "rc=$? ${__KK_UNITS[lzc]+loaded} lazy=${#_KKLASS_LAZY[@]}"; while IFS= read -r l; do [[ $l == *"image: "* ]] && echo "${l#kbool: image: }"; done < "$FX/e.txt"; TSub.new s2 >/dev/null; echo "rc=$?"'
[[ $UF_OUT == "rc=0 loaded lazy="[0-9]*$'\n'*"lazy classes of the units loaded before are not loaded (an image of format v2 loaded them; KBOOL_IMAGE_LAZY is off now)"*$'\n'"rc=0" && $UF_OUT != *"wrote"* && $UF_OUT != *"loaded from"* ]]
uf_check "off on top of lazy classes not loaded (lzb from its v2 image): lzc plainly, no v1 image of it [H13]" $?

# pruning reads both formats: a write of another image keeps the v2 ones
uf_run "$H"'; VERBOSE_KKLASS=debug VERBOSE_KKLASS=debug kk.image lzn 2>/dev/null; n=0; for f in "$FX"/img/*.img; do IFS= read -r l < "$f"; [[ $l == "# kbool image v2 "* ]] && n=$(( n + 1 )); done; echo "v2=$n"'
[[ $UF_OUT == "v2=4" ]]
uf_check "pruning after another write keeps the v2 images (lzb, lzc, lzd, lze)" $?

# ---------------------------------------------------------------------------
kt_test_section "033: critic fixes — live instances of P's lazy classes, unit variables, the text rules"
# (another image folder: the pruning row above counts the v2 images of img)

# I1: lzi makes an instance of lzb's TMid; TMid is lazy in lzb's v2 image.
# An instance method goes through kk._exec (no stub): lzi's image loads TMid
# (with TBase) at the start through its `l` entries.
cat > "$FX/i1.sh" <<'EOS'
source "$FX/kbool.sh" || exit 9
export KBOOL_IMAGE_LAZY=on KBOOL_IMAGE_DIR="$FX/img2"
VERBOSE_KKLASS=debug kk.image lzb 2>"$FX/i1.e"
[[ $1 == b ]] || VERBOSE_KKLASS=debug kk.image lzi 2>>"$FX/i1.e"
while IFS= read -r l; do [[ $l == *"image: "* || $l == *"kklass: "* ]] && echo "${l%% /*}"; done < "$FX/i1.e"
if [[ $1 == s ]]; then
    echo "tmid=${_KKLASS_LAZY[TMid]-loaded} tbase=${_KKLASS_LAZY[TBase]-loaded} tleaf=${_KKLASS_LAZY[TLeaf]+lazy}"
    gm.Hello x; echo "rc=$? LZI_V=$LZI_V"
fi
EOS
uf_run '"$BASH" "$FX/i1.sh" b >/dev/null; "$BASH" "$FX/i1.sh" w; echo ---; "$BASH" "$FX/i1.sh" s; for f in "$FX"/img2/lzi-*.img; do while IFS= read -r l; do [[ $l == "__kk_img_base=("* ]] && { eval "$l"; for e in "${__kk_img_base[@]}"; do [[ $e == l* ]] && echo "${e//$'\''\037'\''/:}"; done; }; done < "$f"; done | LC_ALL=C sort'
[[ $UF_OUT == "kbool: image: loaded from"$'\n'"kbool: image: no image"$'\n'"kbool: image: wrote"*$'\n'"---"$'\n'"kbool: image: loaded from"$'\n'"kbool: image: loaded from"$'\n'"tmid=loaded tbase=loaded tleaf=lazy"$'\n'"TMid.Hello"$'\n'"TBase.Hello name=igor args=x"$'\n'"rc=3 LZI_V=1"$'\n'"l:TBase::=:"$'\n'"l:TMid::=:" ]]
uf_check "a chained v2 image with a live instance of a lazy class of P: l entries for the class and its ancestor; the instance's methods work after the start [critic I1]" $?

# I2: a unit variable named after a class (TV_cache, TV_map) is no class
# table: it stays eager, and the settings hook that reads it sees it
cat > "$FX/i2.sh" <<'EOS'
source "$FX/kbool.sh" || exit 9
export KBOOL_IMAGE_LAZY=on KBOOL_IMAGE_DIR="$FX/img2"
VERBOSE_KKLASS=debug kk.image "$1" 2>"$FX/i2.e"
while IFS= read -r l; do [[ $l == *"image: "* ]] || continue; [[ $l == *"loaded from"* || $l == *"wrote"* ]] && l=${l%% /*}; echo "$l"; done < "$FX/i2.e"
case $1 in
    lzp)  echo "seen=$LZP_SEEN tv=${_KKLASS_LAZY[TV]+lazy}"; lzp.show; TVr.new r; r.look; r.draw ;;
    lzq)  echo "n=$LZQ_N" ;;
    lzq2) echo "n=$LZQ2_N tq2=${_KKLASS_LAZY[TQ2]-eager}"; TQ2.new q; q.q ;;
esac
EOS
uf_run 'for i in 1 2; do "$BASH" "$FX/i2.sh" lzp; done'
[[ $UF_OUT == "kbool: image: no image"*$'\n'"kbool: image: wrote"*$'\n'"seen=hello tv="$'\n'"cache=[hello] map=[1]"$'\n'"TVr.look"$'\n'"TV.draw"$'\n'"kbool: image: loaded from"$'\n'"seen=hello tv=lazy"$'\n'"cache=[hello] map=[1]"$'\n'"TVr.look"$'\n'"TV.draw" ]]
uf_check "a unit's TV_cache / TV_map stay eager (kk._lazy_classvar): the hook that reads TV_cache sees it at a start, TV itself lazy [critic I2]" $?
uf_run '"$BASH" "$FX/i2.sh" lzq; "$BASH" "$FX/i2.sh" lzq2; "$BASH" "$FX/i2.sh" lzq2'
[[ $UF_OUT == "kbool: image: no image"*$'\n'*"simulated image start differs"*$'\n'"n=1"$'\n'*"kbool: image: wrote"*$'\n'"n=1 tq2=eager"$'\n'"TQ2.q"$'\n'"kbool: image: loaded from"$'\n'"n=1 tq2=eager"$'\n'"TQ2.q" && $UF_OUT == *"held for an hour"* ]]
uf_check "a hook that reads a lazy class's table: the simulated start (hooks before the loads) refuses the image; with kk.lazy --eager it is written and hits [critic I2]" $?

# M1: a class whose text breaks a rule stays eager (a debug line), the image
# is written. TW1's method holds the string kk._lazy_load; the writer's
# functions are wrapped to lose TW2's stub, to add a CR byte to TW3's text
# (a rule only where the parser drops CR: Git-bash, MSYS2) and to make
# kk._lazy_regtext refuse TW4; TW5 stays lazy
cat > "$FX/w.sh" <<'EOS'
source "$FX/kbool.sh" || exit 9
export KBOOL_IMAGE_LAZY=on KBOOL_IMAGE_DIR="$FX/img2"
# (unchained: the writer's simulation runs in this process, with the
# wrappers; kk._lazy_regtext is wrapped once kklass is loaded — at the first
# text — and puts itself back after refusing TW4)
if [[ $1 == w ]]; then
    kk._image_lib || exit 9
    eval "$(declare -f kk._img__fnt | sed '1s/^kk._img__fnt /kk._img__fnt0 /')"
    kk._img__fnt() {
        kk._img__fnt0 "$@" || return
        [[ $1 == __kk_iml_a ]] || return 0
        if ! declare -F kk._lazy_regtext0 >/dev/null && [[ -z ${W_DONE-} ]]; then
            W_DONE=1
            eval "$(declare -f kk._lazy_regtext | sed '1s/^kk._lazy_regtext /kk._lazy_regtext0 /')"
            kk._lazy_regtext() {
                [[ $2 == TW4 ]] || { kk._lazy_regtext0 "$@"; return; }
                eval "$(declare -f kk._lazy_regtext0 | sed '1s/^kk._lazy_regtext0 /kk._lazy_regtext /')"
                unset -f kk._lazy_regtext0
                return 1
            }
        fi
        __kk_imj_fn=${__kk_imj_fn//"TW2.new () "/"TW2.nev () "}
        if [[ $__kk_imj_fn == *"TW3.w () "* ]]; then printf -v __kk_imj_fn '%s\r\n' "$__kk_imj_fn"; fi
        return 0
    }
fi
VERBOSE_KKLASS=debug kk.image lzw 2>"$FX/w.e"
while IFS= read -r l; do [[ $l == *"image: lazy: "* || $l == *"image: wrote"* || $l == *"image: loaded"* || $l == *"no image"* ]] && echo "${l%% /*}"; done < "$FX/w.e"
if [[ $1 == s ]]; then
    for c in TW1 TW2 TW3 TW4 TW5; do printf '%s=%s ' "$c" "${_KKLASS_LAZY[$c]+lazy}"; done; echo
    TW2.new a; a.w; TW5.new b; b.w
fi
EOS
uf_run 'printf -v cr "\r"; eval "p='\''$cr'\''"; [[ -n $p ]] && echo dr=0 || echo dr=1; "$BASH" "$FX/w.sh" w; echo ---; "$BASH" "$FX/w.sh" s'
if [[ $UF_OUT == "dr=1"* ]]; then tw3=$'\n'"kbool: image: lazy: the class TW3 stays eager: its text holds a CR byte this parser drops"; tw3s="TW3="; else tw3="" tw3s="TW3=lazy"; fi
[[ $UF_OUT == "dr="[01]$'\n'"kbool: image: no image"*$'\n'"kbool: image: lazy: the class TW1 stays eager: its text holds kk._lazy_load (a stub inside it would outlive its load)"$'\n'"kbool: image: lazy: the class TW2 stays eager: its text does not define its stub TW2.new$tw3"$'\n'"kbool: image: lazy: the class TW4 stays eager: kk._lazy_regtext refused it"$'\n'"kbool: image: wrote"*$'\n'"---"$'\n'"kbool: image: loaded from"$'\n'"TW1= TW2= $tw3s TW4= TW5=lazy "$'\n'"TW2.w"$'\n'"TW5.w" ]]
uf_check "the writer's text rules (kk._lazy_load inside, a missing stub, a CR byte where the parser drops it, kk._lazy_regtext refusing) make that class eager, with a debug line; the image is written [critic M1]" $?

kt_test_log "033_ImageLazyChain.sh completed"

#!/usr/bin/env bash
# ImageLazyOwn — the own-image eager hint `kk.lazy --eager --own CLASS...`
# (kklass/docs/dev/archive/LAZY_PLAN.md §7.9, option (c)): it holds only in the image
# whose request names the unit (`kk.image UNIT`; each unit of `kk.image A B`),
# not in an image that loads the unit as a dependency; the ancestor rule as
# for `--eager`; its errors (a usage error taints the unit; outside a load and
# in a subshell: rc 2); a chained request whose `--own` names its own class
# (eager, its `l` entries for P's ancestors) and a class of P (ignored); the
# registry (__KK_UNIT_EAGER_OWN) is held by the image (v1 and v2), survives
# a start and a chained image after it, and goes with the undo.
# Fixture: image_fixture.sh (if_build, if_lazy); the units below.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KTESTS_LIB_DIR="$SCRIPT_DIR/../../ktests"
source "$KTESTS_LIB_DIR/ktest.sh"

kt_test_init "ImageLazyOwn" "$SCRIPT_DIR" "$@"

source "$SCRIPT_DIR/unit_fixture.sh"
source "$SCRIPT_DIR/image_fixture.sh"
UF_FX="$_KT_TMPDIR/fx"
if_build "$UF_FX" && if_lazy "$UF_FX" || { kt_test_start "fixture"; kt_test_fail "if_build / if_lazy failed"; exit 1; }
FX="$UF_FX"
# lzo   TO1 <- TO2 <- TO3, TO4; `--own TO2` (TO1 by the ancestor rule)
# lzr   kk.uses lzo; TR (lzo is a dependency here)
# lzm   `--eager TM1`, `--own TM2`; TM1, TM2, TM3 unrelated
# lzs   kk.uses lzb; `--own TS2 TPt`: TS2 : TMid (lzb's), TS1; TPt is lzb's
# lzt   `--own TT1`; TT1, TT2; a hook that fails when LZT_FAIL=1 (the undo)
# lzob1-3 the errors: no class, a bad name, a subshell
if_unit "$FX" lzo <<'EOF'
kk.uses kklass || return
kk.lazy --eager --own TO2 || return
defineClass TO1 "" method a 'echo "TO1.a"'
defineClass TO2 TO1 method b 'echo "TO2.b"'
defineClass TO3 TO2 method c 'echo "TO3.c"'
defineClass TO4 "" method d 'echo "TO4.d"'
EOF
if_unit "$FX" lzr <<'EOF'
kk.uses lzo || return
defineClass TR "" method r 'echo "TR.r"'
EOF
if_unit "$FX" lzm <<'EOF'
kk.uses kklass || return
kk.lazy --eager TM1 || return
kk.lazy --eager --own TM2 TM2 || return
defineClass TM1 "" method a 'echo "TM1.a"'
defineClass TM2 "" method b 'echo "TM2.b"'
defineClass TM3 "" method c 'echo "TM3.c"'
EOF
if_unit "$FX" lzs <<'EOF'
kk.uses lzb || return
kk.lazy --eager --own TS2 TPt || return
defineClass TS1 "" method a 'echo "TS1.a"'
defineClass TS2 TMid method s 'echo "TS2.s"'
EOF
if_unit "$FX" lzt <<'EOF'
kk.uses kklass || return
kk.lazy --eager --own TT1 || return
defineClass TT1 "" method a 'echo "TT1.a"'
defineClass TT2 "" method b 'echo "TT2.b"'
lzt._s() { [[ ${LZT_FAIL-} != 1 ]] || return 5; return 0; }
kk.settings lzt._s || return
EOF
if_unit "$FX" lzob1 <<'EOF'
kk.lazy --eager --own || return
LZOB1_V=1
EOF
if_unit "$FX" lzob2 <<'EOF'
kk.lazy --eager --own 'T X' || return
EOF
if_unit "$FX" lzob3 <<'EOF'
( kk.lazy --eager --own TX ); LZOB3_RC=$?
LZOB3_OWN=${__KK_UNIT_EAGER_OWN[lzob3]-none}
EOF
touch -t 202001010000 "$FX"/kcl/lz*/*.sh
UF_ENV=(KBOOL_IMAGE_DIR="$FX/img" KBOOL_IMAGE_CHECK=dates)
H='source "$FX/kbool.sh" || exit 9'
# lz.sh UNIT... — a fresh process: kk.image of each unit in LZ_PRE first
# (quiet: the units loaded before, P), then kk.image UNIT... (v2), its image
# lines, the classes still lazy (sorted; after a write none: the writer's
# load is a plain one) and the own registry
cat > "$FX/lz.sh" <<'EOS'
source "$FX/kbool.sh" || exit 9
for p in ${LZ_PRE-}; do kk.image "$p" 2>/dev/null || exit 8; done
VERBOSE_KKLASS=debug kk.image "$@" 2>"$FX/lz.e"; r=$?
while IFS= read -r l; do [[ $l == *"image: "* ]] || continue; case $l in *"no image"*|*"wrote"*|*"loaded from"*|*"undone"*) echo "${l%% /*}" ;; esac; done < "$FX/lz.e"
printf -v l '%s\n' "${!_KKLASS_LAZY[@]}"
l=$(LC_ALL=C sort <<< "${l%$'\n'}")
echo "rc=$r lazy=[${l//$'\n'/ }] own=${__KK_UNIT_EAGER_OWN[*]-}"
EOS

# ---------------------------------------------------------------------------
kt_test_section "034: --own holds in the unit's own image only"

uf_run 'for i in 1 2; do "$BASH" "$FX/lz.sh" lzo; done; "$BASH" -c '\''source "$FX/kbool.sh"; kk.image lzo; TO3.new t; t.c; t.b; t.a; TO4.new u; u.d'\'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own=TO2"$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[TO3 TO4] own=TO2"$'\n'"TO3.c"$'\n'"TO2.b"$'\n'"TO1.a"$'\n'"TO4.d" ]]
uf_check "kk.image lzo: --own TO2 makes TO2 and its ancestor TO1 eager, TO3 (a subclass) and TO4 lazy; the hint rides in the image's registry" $?

uf_run 'for i in 1 2; do "$BASH" "$FX/lz.sh" lzr; done'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own=TO2"$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[TO1 TO2 TO3 TO4 TR] own=TO2" ]]
uf_check "kk.image lzr (lzo a dependency): lzo's --own is ignored, every class lazy; the registry still holds it" $?

uf_run 'for i in 1 2; do "$BASH" "$FX/lz.sh" lzr lzo; done'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own=TO2"$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[TO3 TO4 TR] own=TO2" ]]
uf_check "kk.image lzr lzo: lzo is named, so a unit of the request — its --own holds (TO1 TO2 eager)" $?

uf_run 'for i in 1 2; do "$BASH" "$FX/lz.sh" lzm; done; "$BASH" -c '\''source "$FX/kbool.sh"; kk.image lzm; echo "eager=${__KK_UNIT_EAGER[lzm]} own=${__KK_UNIT_EAGER_OWN[lzm]}"'\'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own=TM2"$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[TM3] own=TM2"$'\n'"eager=TM1 own=TM2" ]]
uf_check "--eager and --own side by side in one unit: two records (a repeat counted once), both eager in the own image" $?

uf_run 'for i in 1 2; do KBOOL_IMAGE_LAZY=off "$BASH" "$FX/lz.sh" lzo; done'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own=TO2"$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[] own=TO2" ]]
uf_check "KBOOL_IMAGE_LAZY=off: a v1 image, every class eager; the registry holds the hint there too" $?

uf_run "$H"'; kk.uses lzo; echo "rc=$? own=${__KK_UNIT_EAGER_OWN[lzo]} lazy=${#_KKLASS_LAZY[@]}"; kk.unit --forget lzo; echo "own=${__KK_UNIT_EAGER_OWN[lzo]-gone}"'
[[ $UF_OUT == "rc=0 own=TO2 lazy=0"$'\n'"own=gone" ]]
uf_check "a plain kk.uses only records the hint; kk.unit --forget drops it" $?

# ---------------------------------------------------------------------------
kt_test_section "034: the errors"

uf_run "$H"'; kk.lazy --eager --own TX; echo "rc=$?"; kk.uses lzob1; echo "rc=$? ${LZOB1_V-unset}"; kk.uses lzob2; echo "rc=$?"; kk.uses lzob3; echo "rc=$? sub=$LZOB3_RC own=$LZOB3_OWN"'
[[ $UF_OUT == *"kk.lazy --eager --own TX: not inside a unit's load"*$'\n'"rc=2"$'\n'*"kk.lazy: usage 'kk.lazy --eager [--own] CLASS...' (in unit 'lzob1')"*$'\n'"rc="[1-9]*" unset"$'\n'*"kk.lazy --eager --own: 'T X' is not a class name"*$'\n'"rc="[1-9]*$'\n'*"kk.lazy --eager --own TX: called in a subshell of the load of unit 'lzob3'"*$'\n'"rc=0 sub=2 own=none" ]]
uf_check "kk.lazy --eager --own: outside a load rc 2; no class or a bad name: rc 2, the unit fails; in a subshell of a load: rc 2, nothing recorded" $?

# ---------------------------------------------------------------------------
kt_test_section "034: chained — the request's own class, a class of P"

# lzb from its v2 image (P), then lzs written on top: --own TS2 (lzs's own,
# over lzb's TMid) eager with l entries for TMid and TBase; --own TPt (lzb's)
# ignored, as `--eager` naming P's class (033 lzd); TS1 lazy
uf_run '"$BASH" -c '\''source "$FX/kbool.sh" || exit 9; kk.image lzb 2>/dev/null'\''; for i in 1 2; do LZ_PRE=lzb "$BASH" "$FX/lz.sh" lzs; done; "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; kk.image lzb; VERBOSE_KKLASS=debug kk.image lzs 2>/dev/null; printf "%s\n" "${!_KKLASS_LAZY[@]}" | LC_ALL=C sort | tr "\n" " "; echo; TS2.new s; s.s; s.Hello 1'\''; for f in "$FX"/img/lzs-*.img; do while IFS= read -r l; do [[ $l == "__kk_img_base=("* ]] && { eval "$l"; for e in "${__kk_img_base[@]}"; do [[ $e == l* ]] && echo "${e//$'\''\037'\''/:}"; done; }; done < "$f"; done | LC_ALL=C sort'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own=TS2 TPt"$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[TAbs TLeaf TPt TS1] own=TS2 TPt"$'\n'"TAbs TLeaf TPt TS1 "$'\n'"TS2.s"$'\n'"TMid.Hello"$'\n'"TBase.Hello name="*" args=1"$'\n'"l:TBase::=:"$'\n'"l:TMid::=:" ]]
uf_check "a chained request: --own TS2 eager over lzb's TMid (l entries for TMid, TBase); --own TPt (lzb's class) ignored, TPt stays lazy" $?

# ---------------------------------------------------------------------------
kt_test_section "034: the registry survives a start, a chained image after it, the undo"

uf_run 'for i in 1 2; do LZ_PRE=lzo "$BASH" "$FX/lz.sh" lzt; done'
[[ $UF_OUT == "kbool: image: no image"$'\n'"kbool: image: wrote"$'\n'"rc=0 lazy=[] own="*$'\n'"kbool: image: loaded from"$'\n'"rc=0 lazy=[TO3 TO4 TT2] own="* && ${UF_OUT##*own=} == @(TO2 TT1|TT1 TO2) ]]
uf_check "lzo from its image, then lzt chained on top (written, then a hit): both own hints in the registry, each held in its own image" $?

uf_run 'export LZT_FAIL=1; "$BASH" -c '\''source "$FX/kbool.sh" || exit 9; kk.image lzo 2>/dev/null; eval "kk._uses_real() $(declare -f kk._uses | { read -r _; IFS= read -r -d "" b; printf "%s" "$b"; })"; kk._uses() { [[ -n ${W-} ]] || { W=1; echo "fallback: lzo=${__KK_UNIT_EAGER_OWN[lzo]-none} lzt=${__KK_UNIT_EAGER_OWN[lzt]-none} tt1=${TT1_class_methods[*]-unset}"; }; kk._uses_real "$@"; }; VERBOSE_KKLASS=debug kk.image lzt 2>"$FX/e.txt"; echo "rc=$? lzt=${__KK_UNIT_EAGER_OWN[lzt]-none}"; while IFS= read -r l; do [[ $l == *undone* ]] && echo undone; done < "$FX/e.txt"'\'
[[ $UF_OUT == "fallback: lzo=TO2 lzt=none tt1=unset"$'\n'"rc="[1-9]*" lzt=none"$'\n'*"undone"* ]]
uf_check "a chained start whose hook fails is undone: lzt's own entry goes with it (lzo's stays), then the plain kk.uses" $?

kt_test_log "034_ImageLazyOwn.sh completed"

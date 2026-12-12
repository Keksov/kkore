#!/usr/bin/env bash
# LocaleHazards — kkore under a readonly LC_ALL and under set -u with LC_ALL
# unset (the kbool core read audit, docs/dev/read-audit-core/PLAN.md R2-C,
# owner decision D6 a): a readonly LC_ALL made `local LC_ALL=C` print a
# message on every image start (and the byte-counted header then never hit
# with a non-ASCII path), and the stat prefix, the writer's scopes and
# ktool._banner print theirs. Now: C1 the image start under a readonly LC_ALL
# that is not C / POSIX is a quiet plain load (a debug line says why), under
# a readonly C it hits; with no image yet it is a plain load too (no writer,
# kkore/kimage.sh not even loaded, no --background writer); C2
# kk._image_stamp prints nothing and stamps the same; C4 the writer
# (`--rebuild`) refuses (no image, no hold); C5 ktool._banner prints nothing;
# under a readonly C with `set -e` and inherit_errexit no LC_ALL prefix ends
# the shell or a substitution (a failed prefix assignment would: the stat
# mode start, the banner, the base check's %q of a CR value, C3); and a set -u
# caller with LC_ALL unset — plain or an unset readonly (`declare -r
# LC_ALL`) — never exits on the guard (`${LC_ALL[@]@a}`, not `${LC_ALL@a}`).
# A rejected LC_ALL stays a documented limit (kkore README).
# Fixture: image_fixture.sh (dates mode; stat mode for one row); one image
# write per LC_ALL and mode.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KTESTS_LIB_DIR="$SCRIPT_DIR/../../ktests"
source "$KTESTS_LIB_DIR/ktest.sh"

kt_test_init "LocaleHazards" "$SCRIPT_DIR" "$@"

source "$SCRIPT_DIR/unit_fixture.sh"
source "$SCRIPT_DIR/image_fixture.sh"
UF_FX="$_KT_TMPDIR/fx"
if_build "$UF_FX" || { kt_test_start "fixture"; kt_test_fail "if_build failed"; exit 1; }
FX="$UF_FX"
UF_ENV=(KBOOL_IMAGE_DIR="$FX/img" KBOOL_IMAGE_CHECK=dates)
H='source "$FX/kbool.sh" || exit 9; VERBOSE_KKLASS=debug'   # (debug in every key alike)
# OTHER: the lines of $FX/e.txt that are not kk.image's debug lines
OTHER='other() { local l; while IFS= read -r l; do [[ $l == "kbool: image: "* ]] || echo "OTHER: $l"; done < "$FX/e.txt"; }'
RO_U='readonly LC_ALL=C.UTF-8'
RO_C='readonly LC_ALL=C'
# a fake tool for ktool._banner
printf '#!/bin/sh\necho "GNU fake 1.0"\n' > "$FX/fk"
chmod +x "$FX/fk"
KHIT='declare -F kk._image_stamp >/dev/null || source "$FX/kkore/kimghit.sh" || exit 8'

# ---------------------------------------------------------------------------
kt_test_section "031: the image start and the writer under a readonly LC_ALL (C1, C4)"

uf_run "$H"'; kk.image ia 2>/dev/null'
uf_run "$H"'; kk.image ia 2>&1 | { IFS= read -r l; echo "$l"; cat >/dev/null; }'
[[ $UF_OUT == "kbool: image: loaded from $FX/img/ia-"*".img" ]]
uf_check "the fixture image of ia, written and hit under LC_ALL=C.UTF-8" $?
IMG_IA=$(echo "$FX"/img/ia-*.img)

uf_run "$RO_U; $H; $OTHER"'; kk.image ia 2>"$FX/e.txt"; echo "rc=$?"; ia.f; other; grep -c "loaded from" "$FX/e.txt"; grep -c "^kbool: image: LC_ALL is readonly: the header is byte-counted; a normal load (kk.uses ia)$" "$FX/e.txt"; ls "$FX/img" | grep -c "\.hold$"'
[[ $UF_OUT == "rc=0"$'\n'"ia.f a b \"q\" \$x 4 v 2 7"$'\n'"0"$'\n'"1"$'\n'"0" ]]
uf_check "readonly LC_ALL=C.UTF-8: the image start is a quiet plain load — nothing on stderr but the debug why, no hit, no hold; the script works [C1]" $?

uf_run "$RO_U; $H; $OTHER"'; kk.image ib 2>"$FX/e.txt"; echo "rc=$?"; ib.f; other; grep -c "^kbool: image: no image .*/ib-.*\.img yet; LC_ALL is readonly (C.UTF-8): no image is written in this shell; a normal load (kk.uses ib)$" "$FX/e.txt"; declare -F kk._img_write >/dev/null && echo "kimage.sh loaded"; ls "$FX/img" | grep -c "^ib-"'
[[ $UF_OUT == "rc=0"$'\n'"ib.f"$'\n'"1"$'\n'"0" ]]
uf_check "readonly LC_ALL=C.UTF-8, no image yet: a quiet plain load with the why — no writer (kkore/kimage.sh not loaded), no image file, no hold" $?

uf_run "$RO_U; $H; $OTHER"'; kk.image --background ib3 2>"$FX/e.txt"; echo "rc=$? $IB3_LOADED"; other; declare -F kk._imgbg_fore >/dev/null && echo "kimgbg.sh loaded"; ls "$FX/img" | grep -c "^ib3-"'
[[ $UF_OUT == "rc=0 1"$'\n'"0" ]]
uf_check "readonly LC_ALL=C.UTF-8, no image yet, --background: a plain load, no background writer spawned (kkore/kimgbg.sh not loaded, no marker, no image)" $?

uf_run "$RO_U; $H; $OTHER"'; kk.image --rebuild ib 2>"$FX/e.txt"; echo "rc=$?"; ib.f; other; grep -c "^kbool: image: no image written: LC_ALL is readonly (C.UTF-8): an image is written in the C locale$" "$FX/e.txt"; ls "$FX/img" | grep -c "^ib-"'
[[ $UF_OUT == "rc=0"$'\n'"ib.f"$'\n'"1"$'\n'"0" ]]
uf_check "readonly LC_ALL=C.UTF-8, --rebuild: the writer refuses with the why — no image file, no hold; the load runs plain [C4]" $?

uf_run "$RO_C; $H; $OTHER"'; kk.image ib 2>"$FX/e.txt"; echo "rc=$?"; other; grep -c "^kbool: image: wrote " "$FX/e.txt"'
A=$UF_OUT
uf_run "$RO_C; $H; $OTHER"'; kk.image ib 2>"$FX/e.txt"; ib.f; other; grep -c "^kbool: image: loaded from " "$FX/e.txt"'
UF_OUT="$A"$'\n'"$UF_OUT"
[[ $UF_OUT == "rc=0"$'\n'"1"$'\n'"ib.f"$'\n'"1" ]]
uf_check "readonly LC_ALL=C: the writer writes and the next start hits, nothing on stderr but the debug lines [C1, C4]" $?

# ---------------------------------------------------------------------------
kt_test_section "031: kk._image_stamp and ktool._banner under a readonly LC_ALL (C2, C5)"

# ST: the first stat flavour that works here, and the hash stamp, of kbool.sh
ST='for f in gnu9 gnu bsd9 bsd; do if kk._image_stamp $f "$FX/kbool.sh"; then echo "$f $__kk_im_so"; break; fi; done; kk._image_stamp hash "$FX/kbool.sh"; echo "hash rc=$? $__kk_im_so"'
uf_run "$H; $KHIT; $ST"
A=$UF_OUT
uf_run "$RO_U; $H; $KHIT; $ST"
[[ -n $A && $A == "$UF_OUT" && $A == *$'\n'"hash rc=0 "* ]]
uf_check "kk._image_stamp under readonly LC_ALL=C.UTF-8: nothing on stderr, the same stamps as without it (${A%%$'\n'*}) [C2]" $?

BN='source "$FX/kkore/ktool.sh" || exit 8; ktool._banner "$FX/fk"; echo "banner=${__KTOOL_BANNER[$FX/fk]-none}"'
uf_run "$RO_U; $H; $BN"
A=$UF_OUT
uf_run "$RO_C; $H; $BN"
UF_OUT="$A | $UF_OUT"
[[ $UF_OUT == "banner=GNU fake 1.0 | banner=GNU fake 1.0" ]]
uf_check "ktool._banner under readonly LC_ALL=C.UTF-8 and readonly LC_ALL=C: nothing on stderr, the banner read [C5]" $?

# ---------------------------------------------------------------------------
kt_test_section "031: readonly LC_ALL=C under set -e and inherit_errexit (no prefix assignment)"

# stat mode (its own folder): written under readonly C, then a start under
# set -e + inherit_errexit — the stamp's substitution must not die
UF_ENV=(KBOOL_IMAGE_DIR="$FX/imgs" KBOOL_IMAGE_CHECK=stat)
( umask 077 && mkdir -p "$FX/imgs" )
uf_run "$RO_C; $H"'; kk.image ib 2>&1 | grep -c "^kbool: image: wrote "'
A=$UF_OUT
uf_run "$RO_C; $H; $OTHER"'; set -e; shopt -s inherit_errexit; kk.image ib 2>"$FX/e.txt"; ib.f; other; grep -c "^kbool: image: loaded from " "$FX/e.txt"; { ls "$FX/imgs" | grep -c "\.hold$" || :; }; echo survived'
UF_OUT="$A"$'\n'"$UF_OUT"
[[ $UF_OUT == "1"$'\n'"ib.f"$'\n'"1"$'\n'"0"$'\n'"survived" ]]
uf_check "stat mode, readonly LC_ALL=C, set -e + inherit_errexit: the start hits (the stamp runs, no stale, no hold), the script goes on [C2]" $?
UF_ENV=(KBOOL_IMAGE_DIR="$FX/img" KBOOL_IMAGE_CHECK=dates)

uf_run "$RO_C; $H"'; source "$FX/kkore/ktool.sh" || exit 8; set -e; shopt -s inherit_errexit; ktool._banner "$FX/fk"; echo "banner=${__KTOOL_BANNER[$FX/fk]-none}"'
[[ $UF_OUT == "banner=GNU fake 1.0" ]]
uf_check "ktool._banner under readonly LC_ALL=C, set -e + inherit_errexit: the banner read, not an empty one [C5]" $?

# the base check's `sq` record (a read scalar whose value holds a CR, kept in
# its %q form), through kk._image__fits itself (a seam: no chained image)
FT='V=$'"'"'a\rb'"'"'; printf -v q %q "$V"; S=$__KK_SEP; __kk_img_vs=""; declare -a __kk_img_base=("r${S}V${S}s${S}q${S}$q"); kk._image__fits; echo "fits=$?"; V=x; kk._image__fits || echo "changed=$?"; echo survived'
uf_run "$RO_C; $H; $KHIT; set -e; $FT"
[[ $UF_OUT == "fits=0"$'\n'"changed=2"$'\n'"survived" ]]
uf_check "kk._image__fits on an sq record under readonly LC_ALL=C and set -e: the %q compare runs (equal: 0, changed: 2), the script goes on [C3]" $?

# ---------------------------------------------------------------------------
kt_test_section "031: set -u callers with LC_ALL unset"

# HD: kk._image__hdr on ia's image (the caller's locals as kk._image_check's; __kk_im_fv: the format kk._image_prep chose, v2 by default)
HD='__kk_im_fv=v2 __kk_im_img=$1 __kk_im_why="" __kk_hc_1="" __kk_hc_2="" __kk_img_vs=""; declare -a __kk_im_pl=() __kk_img_files=(); kk._image__hdr; echo "hdr=$? ${__kk_im_why}"'
SU='kk._image_stamp hash "$FX/kbool.sh"; echo "stamp=$?"; source "$FX/kkore/ktool.sh" || exit 8; ktool._banner "$FX/fk"; echo "banner=${__KTOOL_BANNER[$FX/fk]-none}"'
uf_run "unset LC_ALL; set -u; $H; $KHIT; set -- \"$IMG_IA\"; $HD; $SU; echo survived"
[[ $UF_OUT == "hdr=0 "$'\n'"stamp=0"$'\n'"banner=GNU fake 1.0"$'\n'"survived" ]]
uf_check "set -u, LC_ALL unset: the header reads, the stamp and the banner run — no exit, no message" $?

uf_run "unset LC_ALL; declare -r LC_ALL; set -u; $H; $KHIT; set -- \"$IMG_IA\"; $HD; $SU; "'kk.image ia 2>"$FX/e.txt"; echo "rc=$?"; ia.f; '"$OTHER"'; other; ls "$FX/img" | grep -c "^ia-.*\.img$"; echo survived'
[[ $UF_OUT == "hdr=2 LC_ALL is readonly: the header is byte-counted"$'\n'"stamp=0"$'\n'"banner=GNU fake 1.0"$'\n'"rc=0"$'\n'"ia.f a b \"q\" \$x 4 v 2 7"$'\n'"1"$'\n'"survived" ]]
uf_check "set -u, an unset readonly LC_ALL (declare -r LC_ALL): the header refuses quietly, the stamp and the banner run, kk.image ia loads plain (no image written) — no exit, no message" $?

kt_test_log "031_LocaleHazards.sh completed"

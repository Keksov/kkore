# Changelog — kkore

kkore holds the system units of kbool: the unit loader (`kk.unit`, `kk.uses`,
`kk.project`, `kk.config`, `kk.defined`, `kk.namespace`), output and argument
helpers, the error trap, frames and unique names, a key/value store, and the GNU
tool resolver `ktool`. This file groups the
whole history by phase, newest first. The reference is [README.md](README.md).
Commit hashes in parentheses point at the change for readers who want the diff.

## Unreleased

### The own-image eager hint `kk.lazy --eager --own` (2026-12-14, LAZY_PLAN §7.9)

`kk.lazy --eager --own CLASS...` (`kuse.sh`) keeps CLASS (with its
ancestors) eager only in the unit's own lazy image: the image whose request
names the unit (`kk.image UNIT`; each unit of `kk.image A B`), not one that
loads the unit as a dependency. Recorded in a new registry table
`__KK_UNIT_EAGER_OWN` (made by `kk._unit_tables`, dropped with the unit,
held by the image like `__KK_UNIT_EAGER`: `__KK_IMG_REGA` / `__KK_IMG_REG`),
the same checks and errors as `--eager` (the usage message now reads
`kk.lazy --eager [--own] CLASS...`). The writer (`kimage.sh`
`kk._img__lazy`) takes the eager seeds from every loaded unit's `--eager`
hints plus the `--own` hints of the request's units — the stems of the files
the request resolved to (`__kk_im_reqf`); the background writer runs the same
call, the simulations decide nothing. An `--own` name of a class of the units
loaded before (a chained image) is ignored, as for `--eager`. Without
`--own` lines the images are byte for byte the same as before (fv.dlg v1 /
v2, fv.serve, tstringlist, chained fv.dlg / fv.serve / thashset; nonce and
write time aside). New test 034 (10 checks); 033's usage-message row updated.

### Smaller, quicker image bodies (2026-12-12, LAZY_PLAN L4a)

The image writer (`kimage.sh`) writes the arrays of the eager part as
`declare -g<a|A> X=()` followed by one compound assignment `X=([k]=v …)`
instead of one `X[k]=v` line per element (`kk._img__vals`; "B" of LAZY_PLAN
§7.6). An element whose value holds a CR (Git-bash and MSYS2 drop a CR inside
a compound assignment) and an associative key with a control byte keep their
element line (the elements after it follow as `X+=(…)`, so the order is the
table's); keys that are not plain keep the loop form. Like the element lines,
`X=(…)` assigns through the caller's scope: safe because a start refuses an
image whose names a caller can see (`kk._image__clash`), checked by a new
032 row (a caller's `local -A` of an eager table: a plain `kk.uses`, the local
untouched). A lazy class's text (format v2) now declares the variables of
one attribute set in one `declare -g` statement (the "ga" form of kklass's text
contract). The loaded state is the same as before, `declare -p` and
`declare -f` text for text (fv.dlg v1 and v2, every lazy class loaded, Git-bash
and Cygwin). fv.dlg's v1 image is 14% smaller (1.89 → 1.62 MB), the v2 image
5% (1.69 → 1.60 MB); its source takes 5-8% less for v1, 2-5% for v2 (laptop).
No format string or key row changed: a start sources the body and never parses
it, and an image of the old writer is stale anyway (`kimage.sh` is a checked
file). kkore 032's damaged-text row now expects the loader's executed-mark
message (the in-text check moved to `kk._lazy_reg`).

### Lazy images are the default (2026-12-12, LAZY_PLAN option D, decision 4)

`KBOOL_IMAGE_LAZY` now defaults to **on**: `kk.image` writes and starts
format v2 (lazy classes) unless `KBOOL_IMAGE_LAZY=off`, which keeps the v1
images byte for byte as before (the two stay keyed apart, so both kinds of
file stay valid side by side). Another value means `on`, plus the debug line
`KBOOL_IMAGE_LAZY=X is not on|off; using on`. The switch is in
`kk._image_prep` (`kimghit.sh`); the rest is docs. The CI bench (LAZY_PLAN
§7.5) decided it: a `fvdlg --msgbox` start through the v2 image takes about
0.89-0.94 of the v1 time, an `fvserve` hello start about 0.80, and no row
is slower. The earlier entry below says "off (the default)": that was the
state until this change.

### Lazy classes in an image (2026-12-11, LAZY_PLAN option D, stage L1)

`KBOOL_IMAGE_LAZY=on` makes `kk.image` write and start **format v2**: the
classes the load built are not created at the start, only registered with
kklass (L0): the parent scalar, a stub per `CLASS.*` function, the
`_KKLASS_LAZY` entry; each class's variables and functions are one text
(`__kk_lz_CLASS`) evaluated at its first use. Off (the default) writes and
starts v1 byte for byte as before; v1 and v2 are keyed apart (`kbool image
v2` in the key), so both images stay valid side by side.

* **The writer** (`kimage.sh`, `kk._img__lazy`): a class is lazy unless it
  has a live instance, a readonly / exported / nameref variable or an
  associative key that is not plain, a redefined function (chained), no
  `CLASS.*` function, an eager descendant, or a unit names it in the new
  verb **`kk.lazy --eager CLASS...`** (`kuse.sh`, recorded in
  `__KK_UNIT_EAGER`, dropped with the unit). Only kklass's own tables of a
  class (kklass `kk._lazy_classvar`) ride in its text; a unit's other
  `CLASS_*` variables stay eager. A class whose text breaks a rule (a
  loader call inside, a stub not defined, a raw CR where the parser drops
  CRs) or that kklass will not register stays eager, with a debug line. The
  simulated starts run the settings hooks with the classes still lazy, check
  that every live instance's class is built, then load every lazy class
  before the compare (equality with a plain load, the registry and texts
  aside). A chained writer loads P's lazy classes first.
* **The start** (`kimghit.sh`): a new base entry kind `l` loads a lazy
  class of P (and its ancestors) before the base check, when an eager class
  of the image sits on it or a live instance the image holds belongs to it
  (instance methods have no stub); the clash check also covers the stub names (one
  more `declare -F` in the group); off over P with lazy classes not all
  loaded is a plain `kk.uses` (inside the chained branch: no cost
  unchained). The undo drops the lazy classes without loading them.
* **Pruning** and the image path read both formats.
* Tests 032 (lazy start equals a plain load: tables, first `new`, statics,
  subshell, `set -eu`, a readonly `LC_ALL`, nocasematch, damaged texts, undo
  without loads, the registration) and 033 (`kk.lazy --eager`, chains v2 over
  v2, `l` entries, clashes, switching formats, a v1 file under the v2 path,
  off over lazy P, pruning; an instance of P's lazy class, unit variables
  named after a class, a hook reading a class table, the text rules).

### A class built after an image start keeps its file's site (2026-12-11, LAZY_PLAN L1 critic, pre-existing)

After an image start kklass's functions are defined by the image file, so
kklass's `kk._class_site` recorded positions in that image for a class built
plainly afterwards; a fresh process's load of the same units does not, and a
chained writer on top failed ("the simulated image start differs:
V:_KKLASS_CLASS_SITE[…]"). `kk._image__apply` records the image files it
sourced in `__KK_IMG_LOADED` (no image state: `__KK_IMG_*`), and kklass skips
their frames as it skips its own files. Test: kkore 028 "a class built after a
start keeps the site of its file".

### kklass's site cache is no image state (2026-12-11, LAZY_PLAN L1 critic, pre-existing)

kklass's `__KK_SITE_Z0` / `__KK_SITE_Z0P` (its verdict on `$0`, made again
for every other `$0`) sit in kkore's `__KK_*` namespace, which the image
writer treats as kkore's own tables: an image written under `bash -c … A`
held A's verdict, and a chained writer under `bash -c … B` saw the class
build change it — "the load changed a kkore table other than the unit
registry" and a one-hour hold. Both names are in `__KK_IMG_NEVER` now (never
in an image, never compared; the fresh-process simulation skips them), rather
than moved under `_KKLASS_*`: there they would be a kklass table that images
carry and chained base checks compare, and another `$0` would make every
chained start a miss. Test: kkore 028 "kklass's site cache is no image state".

### RESULT after an image start (2026-12-11, LAZY_PLAN L1 critic, pre-existing)

No image holds `RESULT` (it is in `__KK_IMG_SKIP`), so an image start left it
unset where a plain load leaves it set (kklass's builders write it). kklass's
`kk._invoke` reads `$RESULT`, so the first method call of a `set -u` script
after a start ended the script. `kk._image__apply` now sets an unset `RESULT`
to `""`. Test: kkore 022 "RESULT after a start".

### A readonly `LC_ALL` (2026-12-10, core read audit R2-C)

kkore switches to the C locale in a few places with `local LC_ALL=C` or an
`LC_ALL=C cmd` prefix. Under `readonly LC_ALL=…` each of them printed
`LC_ALL: readonly variable` (the image start on every start; a group's
`2>/dev/null` does not catch it, and under `set -e` a prefix ends the shell
even inside `if` or before `|| :`), and the image header, counted in bytes,
was misread when it held a non-ASCII path. kkore now branches on the guard
and uses no `LC_ALL` prefix under a readonly `LC_ALL`:

* **`kk.image` start**: under a readonly `LC_ALL` that is not `C` / `POSIX` the
  start is a quiet normal load (no image used, no writer, no hold; under
  `VERBOSE_KKLASS=debug` a line says `LC_ALL is readonly: the header is
  byte-counted`); with no image yet it is a plain `kk.uses` too (the writer is
  not loaded; `--background` starts no child), and the debug line says `no
  image … yet; LC_ALL is readonly`. Under a readonly `C` / `POSIX` it hits and
  writes as before. Nothing is printed, and a `set -e` shell goes on. The hit
  path pays one `[[ ]]` test.
* **The image writer** (`kk.image --rebuild`) refuses under such a readonly
  `LC_ALL` (`no image written: LC_ALL is readonly (…)` in the debug output; no
  image, no hold — the key does not see readonly, a hold would also stop a
  later start without it). Under a readonly `C` / `POSIX` it writes, silently.
* **The stamp** (`stat` / `hash` modes) and **`ktool`'s banner probe** no
  longer print the message; their output is the same. Under a readonly
  `LC_ALL` the tool runs as `$(export LC_ALL; exec tool …)`. Outside it the
  stamp takes one fork, not two (the old `$(… 2>/dev/null)` form could not
  exec the tool directly).
* Under `set -u` with `LC_ALL` unset, plain or an unset readonly
  (`declare -r LC_ALL`), nothing exits: the guard is `${LC_ALL[@]@a}`.
* A **rejected** `LC_ALL` set in the script stays a documented limit
  ([README §6](README.md#6-limitations)).
* Tests: `030_ReadLocale.sh` (a static check of every `read` and every
  `LC_ALL` assignment in kkore, `kbool.sh` and `bin/*`), `031_LocaleHazards.sh`.

## 0.1.1 — 2026-11-08

No change to the units.

* Tests: the `uf_win` fixtures accept Cygwin's `/cygdrive/<drive>/` paths, for
  the new standalone Cygwin CI row (593bff6).

## 0.1.0 — 2026-11-01

### Launch: portability, CI and the bash 5.1 floor (2026-10-20 .. 2026-10-30, launch L0-L5)

* **Bash 5.1 is the floor**: `kc.exists`, `kc.delete` and `kv.free` no longer
  double-expand subscripts (a 5.1 failure); special-key tests and a static check
  (018) keep it that way (9d21c81).
* **`ktool`**, the GNU tool resolver (`ktool.gnu FAMILY`, `ktool.lastError`):
  units that wrap `grep`, `sed`, `gawk`, `find`, `head` or `tail` get an absolute
  path to a real GNU tool, including the `g`-prefixed names on FreeBSD, or a
  reason why none is usable (aa318a4). It accepts uutils `head` and `tail` from
  0.2.2 and refuses older ones with a version hint (83e750b). Loaded on demand with
  `kk.uses ktool`, not by `kbool.sh`.
* Windows-only cases of test 011 are "not applicable" passes elsewhere and follow
  the real drive letter on CI; test 014 writes `bash -i` stderr to a file, not a
  pipe (FreeBSD); test 007's perf contract is the best of up to three runs.
* Tests call `"$KT_TIMEOUT"` and SKIP when neither `timeout` nor `gtimeout` exists.
* All files are LF; every script starts with `#!/usr/bin/env bash` and has its exec
  bit; comma-locale-safe `EPOCHREALTIME` splits in tests 006/007.
* Test 015 no longer depends on the clone's folder name; CI workflow that runs the
  13-row kbool matrix with this commit as kkore (ca183f4); `CONTRIBUTING.md`.
* MIT `LICENSE` added; internal plans moved to `docs/dev/`.

### `kk.uses` and the unit loader (2026-10-06 .. 2026-10-17, uses U1-U5)

* **`kk.unit` / `kk.uses` / `kk.defined`** (U1a): a Pascal-like unit directive.
  `kk.uses tlist` loads a unit by name from a search path, once, and reports a
  unit that failed to load.
* **Configuration**: a config chain read at load, `kk.project` and `kk.config`
  (U1b).
* **Declared namespaces** with `kk.namespace`; a unit name that is taken is refused
  (U2b). A refused `kk.namespace` taints the loading unit, and a declared namespace
  is shared only within its owner's folder (U4 review, U44).
* The system units `kuse klib kerr kvar kcfg` carry unit headers; a failed
  dependency taints the dependent unit; lookup is cwd-safe (U3).
* A fast path for re-loading an already loaded unit (`kk.unit` calls `kk._unit`
  only the first time, about 19 percent cheaper) (K7).
* Single-quoted `unset` of variable subscripts (U2a review).
* A doc-example checker and the `kuse` API reference in the README (U5).
* `kk.class --forget` warns about live instances.

### Shared helpers and strict identifiers (2026-09-06 .. 2026-10-05)

* `kk.isInt` and `kk.isNum`: shared numeric guards used across kcl; sourcing is
  safe under `set -u` (7532cad).
* `kk.debug` and `kk._outName`: the shared diagnostic switch and output-name
  validator (kcl review P9); `kk.warn` writes warnings to stderr and is silenced
  by `VERBOSE_KKLASS=quiet`.
* A locale-exact identifier rule shared by `kk._is_ident`, `kk._outName`,
  `kk._setOut` and `kc.alias`: no locale switch, and exact under every locale,
  `globasciiranges` and `nocasematch` combination (c5f8181). Names such as `ı`,
  `İ` or `Ａ` now answer rc 2 without a bash diagnostic.
* Fork-free clock in the `kv.new` batch timing test.

### Hardening (2026-07-08)

* A hardening and optimisation pass over the core, and a fix so `kerr.sh` does not
  leak a global `SCRIPT_DIR` (5fb403a, 5b54035).

### Foundations (2025-11-28 .. 2026-06-01)

* First version: library helpers, variable management (`kv.*`), configuration
  management (`kc.*`) with edge-case tests, error handling split into its own
  module with input validation, and frame management for nested calls.
* An option to exit on error, and script-directory resolution fixed.
* The test runner became a thin wrapper over the ktests framework.

# Changelog — kkore

kkore holds the system units of kbool: the unit loader (`kk.unit`, `kk.uses`,
`kk.project`, `kk.config`, `kk.defined`, `kk.namespace`), output and argument
helpers, the error trap, frames and unique names, a key/value store, and the GNU
tool resolver `ktool`. This file groups the
whole history by phase, newest first. The reference is [README.md](README.md).
Commit hashes in parentheses point at the change for readers who want the diff.

## Unreleased

### New unit kproc: other processes by pid (2026-12-29)

* **kproc** (`kk.uses kproc`; not loaded by `kbool.sh`): `alive`, `parent`, `isChild`, `startTime`, `closeFds` and
  `findEnv` (the processes with a given entry in their environment). It prints nothing and forks nothing, except one
  child of `findEnv` on Git-bash, MSYS2 and Cygwin, so it can be called in trap handlers. Reference:
  [README, section 9](README.md).
* On Git-bash, MSYS2 and Cygwin a process in the middle of an `exec` is not taken for an ended one, although
  `/proc/PID/stat` calls it a zombie there; and a native program with a very large environment cannot end the shell
  that looks at it.

### ktool: GNU tar (2026-12-28)

* **`ktool.gnu tar`** finds GNU tar and passes over bsdtar.

### Fixed

* **`ke.onError`** returned status 2 with a message when the caller's `IFS` held a digit.

## 0.2.0 — 2026-12-14

kkore 0.2.0 adds load images. `kk.image UNIT...` loads the same units as
`kk.uses`, saves what the load did, and starts the next run of the script from
that saved state: for `fv.dlg` and its dependencies in about a fifth of the time
of a normal load. Units put their environment-dependent load code into settings
hooks (`kk.settings`), which an image start runs again. By default an image
builds each class at its first use, not at the start.

### Changes you may notice

* **Nothing changes for a script that uses `kk.uses`.** Images are used only
  where a script calls `kk.image` (kbool's `bin/fvdlg` and `bin/fvserve` do).
* **Images are lazy by default** (format v2): a start through an image builds a
  class at its first use. A script that reads a class's tables or static
  variables before any call of the class finds nothing there; name such a class
  in its unit with `kk.lazy --eager CLASS`, or set `KBOOL_IMAGE_LAZY=off` for
  format v1, where every class is built at the start.
* **Images are written once again after an upgrade.** The kbool version
  (`KBOOL_VERSION`, set by `kbool.sh`) is part of an image's key, so the first
  start of each script after an upgrade is a normal load that writes a new image.
  Old images are pruned after 30 days.
* **`kk.image` under a readonly `LC_ALL`** that is not `C` or `POSIX` is a plain
  `kk.uses`, without any message: no image is read or written.
* `ktool`'s version probe no longer prints `LC_ALL: readonly variable` when the
  caller made `LC_ALL` readonly.

### Load images: `kk.image` (2026-11-24 .. 2026-11-27)

* **`kk.image [--optional] UNIT...`** loads the same units as `kk.uses UNIT...`
  and returns the same rc. The first start loads normally and writes an image;
  a later start sources the image and runs the units' settings hooks. Any doubt
  means a normal load. A script changes one line (`kk.image fv.dlg` instead of
  `kk.uses fv.dlg`). Reference:
  [README, kk.image](README.md#kkimage-unit--load-images).
* **`--background`:** a miss does not wait for the image to be written. The
  units load normally, and a short-lived detached bash writes the image (a few
  seconds, at most 120 s). It holds none of the script's descriptors and does not
  touch `$!` or the job table. `KBOOL_IMAGE=off` turns images off.
* **`--rebuild`**, **`--forget`** and **`--path`** write a new image, remove a
  request's images, and print the image path a start would use.
* **Settings:** `KBOOL_IMAGE=off`, `KBOOL_IMAGE_DIR` (default under
  `$XDG_CACHE_HOME` or `~/.cache`, `%LOCALAPPDATA%` on the Windows runtimes),
  `KBOOL_IMAGE_CHECK=stat|dates|hash` (how a changed file is noticed: `stat` on
  Linux, macOS and BSD, `dates` on Git-bash, MSYS2 and Cygwin),
  `KBOOL_IMAGE_CHAIN=on|off`, `KBOOL_IMAGE_LAZY=on|off`; `VERBOSE_KKLASS=debug`
  prints one line per decision.
* **Safety:** an image is checked against every file of the load on each start
  and is used only from folders and files the user owns (others are refused,
  with one WARNING per process). A damaged image is undone and the units load
  normally. A load that cannot be replayed exactly (it changes traps, options,
  exports or variables the script set before, or leaves a descriptor open) gets
  no image, and a hold stops retries for an hour.
* **Units loaded before** (`kk.uses tstringlist; kk.image fv.dlg`): the image
  holds only what the new load changed and checks on each start that the
  earlier state is still what it was.
* **Cost** (GitHub's Linux runners, `fv.dlg` with its dependencies): a start
  through an image takes 0.13–0.15 s instead of about 0.6 s. The first start,
  which writes the image, takes 4–5 s; with `--background` it takes what a
  normal load takes (a1b7d42, c4d6f77, 8df4352, ce85356).

### Settings hooks: `kk.settings` and `kk.localeDefault` (2026-11-24)

* **`kk.settings FN [VAR...]`**, called during a unit's load, runs FN at once and
  records it with the variables it sets. FN holds the load-time code whose
  result can differ between two starts: reads of the environment, a caller's
  preset (`: "${X:=default}"`), the locale, probes. An image start runs the
  hooks again, so these values are fresh on every start. Reference:
  [README, settings hooks](README.md#kksettings-fn-var-and-kklocaledefault--settings-hooks).
* **`kk.localeDefault`** exports `LC_CTYPE=C.UTF-8` when none of `LC_ALL`,
  `LC_CTYPE` and `LANG` is set.
* kklass and every kcl unit have their hooks; a unit of your own needs
  them only to be loaded through an image.

### Lazy classes in images (2026-12-11 .. 2026-12-14)

* **Format v2**, the default since 2026-12-12: a start through the image does
  not build the classes; each gets a stub per `CLASS.*` function and is built
  from its saved text at its first use. A class stays eager (built at the start)
  when it has a live instance or something a stub cannot cover. The CI bench: a
  `fvdlg --msgbox` start takes 0.89–0.94 of the v1 time, an `fvserve` start about
  0.80, and no row is slower. v1 and v2 images are keyed apart, so both stay
  valid side by side.
* **`kk.lazy --eager CLASS...`**, in a unit file, keeps a class (with its
  ancestors) eager in every image that loads the unit.
  **`kk.lazy --eager --own CLASS...`** does that only in the unit's own image
  (`kk.image UNIT`), not in the image of another unit that loads it. Reference:
  [README, kk.lazy](README.md#kklazy---eager-class--keep-a-class-eager-in-a-lazy-image).
* Images are smaller and quicker to source since 2026-12-12: arrays are written
  as one compound assignment. `fv.dlg`'s v1 image is 14% smaller (1.89 → 1.62
  MB), its v2 image 5% (1.69 → 1.60 MB) (83dc6c0, 2a21154, 07c8d14, 7b19072).

### A readonly `LC_ALL` (2026-12-10)

kkore switches to the C locale in a few places. Under `readonly LC_ALL=…` each of
them printed `LC_ALL: readonly variable`, and under `set -e` an `LC_ALL=C`
prefix ended the shell even inside `{ …; } 2>/dev/null`. kkore no longer assigns
`LC_ALL` when it is readonly (47742b5):

* `kk.image` and its writer: see "Changes you may notice". A readonly `C` or
  `POSIX` still uses and writes images.
* The image stamp and `ktool`'s version probe give the same output without the
  message.
* Under `set -u` with `LC_ALL` unset (also `declare -r LC_ALL` without a value)
  nothing exits.
* Test 030 checks every `read` and every `LC_ALL` assignment in kkore,
  `kbool.sh` and `bin/*`; test 031 covers the readonly cases.

### Documentation (2026-11-09)

* README, `kk.unit`: a dotted unit name (`fv.dlg`) declares no function
  namespace (093c70b).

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

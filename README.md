# kkore — the kbool system units

> Part of [kbool](https://github.com/Keksov/kbool): installation, quick start and the other components are there.

kkore is the bottom layer of kbool: the units `kbool.sh` always loads, in this
order — `kuse` (the unit loader), `klib`, `kerr`, `kvar`, `kcfg`. They are
registered as loaded **system units**: `kk.uses klib` is a no-op, they are never
forgotten and never resolved again by name. Load them by loading kbool:

```bash
source /path/to/kbool/kbool.sh || exit
```

The entry document — install, quick start, how to run the tests — is the
[kbool README](https://github.com/Keksov/kbool/blob/main/README.md); the header shapes are in
[kbool reference, Units](https://github.com/Keksov/kbool/blob/main/docs/reference.md#units) and the
configuration chain in
[kbool reference, Configuration](https://github.com/Keksov/kbool/blob/main/docs/reference.md#configuration). This page is the
reference of the loader's public functions (section 1), the rules they keep
(2–4), the security notes (5), the limitations (6), the GNU tool resolver
(7) and the processes by pid (9). The design, with every decision and its reasons, is [kklass/USES_PLAN.md](https://github.com/Keksov/kklass/blob/main/docs/dev/archive/USES_PLAN.md);
the code comments of [`kuse.sh`](kuse.sh) are the fine print.

| unit | defines | |
|---|---|---|
| `kuse` | `kk.unit`, `kk.uses`, `kk.namespace`, `kk.project`, `kk.config`, `kk.defined`, `kk.settings`, `kk.localeDefault` | section 1 |
| `klib` | `kl.write`, `kl.writeln`, `kl.errln`, `kl.getTopCaller`; the guards `kk.isInt`, `kk.isNum`, `kk._outName`, `kk._is_ident`; `kk.debug`, `kk.warn` | contract: [kcl/README.md §1.2, §1.5, §1.7](https://github.com/Keksov/kcl/blob/main/README.md#1-the-kcl-contract) |
| `kerr` | the ERR trap and error reporting: `ke.setTrap`, `ke.onError`, `ke.setError`, `ke.hasError`, `ke.reportError`, `ke.enableErrorReport`, `ke.errorsReportingOff`, `ke.exitOnErrorOn/Off` | the trap is set by an explicit `ke.setTrap` (units take no arguments) |
| `kvar` | `kv.new` (unique names), the frame stack `kv.framePush/Pop/Current/Instance/Class`, `kv.set/get/free` | used by kklass's dispatch |
| `kcfg` | a key/value store: `kc.set/get/exists/delete/keys/clear`, `kc.setTrue/setFalse/isTrue/isFalse`, `kc.alias` | not the kbool configuration (that is `kk.config`) |
| `ktool` | the GNU tool resolver: `ktool.gnu`, `ktool.lastError` | **not** a system unit: loaded on demand (`kk.uses ktool`), section 7 |
| `kproc` | other processes by pid: `kproc.alive`, `kproc.parent`, `kproc.isChild`, `kproc.closeFds`, `kproc.startTime`, `kproc.findEnv` | **not** a system unit: loaded on demand (`kk.uses kproc`), section 9 |

Declared function namespaces of kkore (no class or instance may take them):
`kk kl ke kv kc` and the unit names `kuse klib kerr kvar kcfg`; `ktool` and
`kproc` once they are loaded.

---

## 1. The loader API (`kuse.sh`)

Conventions as in [kcl/README.md §1](https://github.com/Keksov/kcl/blob/main/README.md#1-the-kcl-contract): a
value comes back in `RESULT`, a list into a caller array (`OUTVAR`); rc 0 /
1 / 2. One difference: a **loader error is printed** (`kbool: error: …` on
stderr, silenced only by `VERBOSE_KKLASS=quiet`) — it is a compile error of the
program, not a member's rc-1 miss. Every function here is fork-free, and all
of them refuse to work (rc 2, printed) in a shell where `kbool.sh` is not
loaded — except `kk.uses` and `kk.project`, which load `$KBOOL_HOME/kbool.sh`
first when it exists (a child bash that inherited the functions).

### `kk.unit NAME` — the unit header

    kk.unit NAME || return $__kk_unit_rc        # line 2 of every unit

| rc | meaning | `$__kk_unit_rc` | the `source` returns |
|---|---|---|---|
| 0 | load the unit now: it is registered, `KK_UNIT_DIR` = its folder, `NAME` declared as a namespace | 0 | the unit's own rc |
| 1 | already loaded (or a complete earlier load): skip | 0 | 0 |
| 2 | error, printed: NAME is not the file stem, a usage error, the same NAME loaded from another file, a cycle, NAME is a built class / a live instance / another folder's namespace, not called from a sourced file | 2 | 2 |

An rc-2 header error also **taints** the unit around it (section 2.4). With
arguments (`source unit.sh x`) it prints `kbool: WARNING: unit 'NAME' called
with arguments; units take none` and goes on.

**A dotted NAME** (`fv.views`; the file is `fv.views.sh`) is loaded and
registered like any unit, but it declares **no function namespace**: namespaces
are identifiers, and the header declares NAME only when `kk._is_ident NAME`
holds (`kuse.sh`, in `kk.unit`). So the kklass guard "a class or an instance may
not be named like a unit / namespace" has nothing to check for such a unit
(`__KK_NAMESPACES` has no entry for it). That is harmless: a class or an
instance name cannot contain a dot (`defineClass 'a.b'` → `Invalid class name`,
`T.new 'a.b'` → `Invalid instance name`), so none can clash with it. The unit's
functions `NAME.*` are still its own; the kcl test harness counts them that way.

### `kk.unit --forget NAME` — the development hatch

Drops NAME's registration and the sites of the classes it declared, so the next
`source` / `kk.uses` loads it again and rebuilds them. Live instances of the old
classes are not touched. rc 0 forgotten; rc 1 NAME is not registered; rc 2
(printed) no name, a system unit, or the unit is being loaded right now. A
unit's declared namespace stays (the reload re-declares it from the same file).

### `kk.uses [--optional] ARG...` — load units once

* **ARG** with `/` or `\`, or ending in `.sh`, is a **PATH**: relative to the
  folder of the calling file (`$PWD` when there is none). Anything else is a
  **NAME** (no blanks, `*`, `?`, `[`).
* **rc 0**: every ARG is loaded or was already. Otherwise the **first failure**
  stops the list: rc 2 for a loader error (printed: not found, not a name, a
  cycle, a name clash, a dependency's incomplete load), else the unit's own
  non-zero rc (`kbool: error: kk.uses: loading unit 'X' failed (rc=N)`).
* A failed load is **forgotten** (a retry loads it again) and **taints** the
  unit whose load called `kk.uses` (section 2.4).
* **`--optional`** (leading, applies to every ARG): a failure prints nothing
  and taints nothing; the rc still reports it.
* Each unit is sourced with **no positional arguments** and `KK_UNIT_DIR` is
  restored afterwards. A loaded NAME costs ~30 µs (a cached hit per calling
  file), a no-op `source` of a loaded unit ~0.2 ms; the first NAME lookup of a
  shell builds the name index (one glob per search folder, 4–6 ms with kcl).

### `kk.namespace X [Y ...]` — more function namespaces

Declares `X.*` (and `Y.*` …) as function namespaces of the calling file; the
unit being loaded, if any, is their owner. kklass then refuses a class or an
instance named X. rc 0 (a repeat is a no-op). rc 2 (printed; the unit being
loaded is tainted): no name, not an identifier, X is a built class or a live
instance, X is already declared by a file in **another folder** (U44: only a
package — files of one folder — may share a namespace; a namespace named like a
class is never shared but with that class's own file), kbool not loaded.

### `kk.project PATH|NAME` — the project level

PATH (contains `/` or `\`, or ends in `.conf`): the project file — relative to
the calling file's folder (`$PWD` at a prompt). NAME:
`~/.kbool/NAME/project.conf`, else `$USERPROFILE/.kbool/NAME/project.conf`. rc 0:
read, merged as the second-strongest level and applied (the name index and the
resolution caches start over). rc 0 too, doing nothing: the same file again (any
spelling, `-ef`). rc 2 (printed; nothing applied, a later call may try again):
usage, not found, unreadable, another project already set, or **too late** — a
non-system unit was already used (`kk.uses`, found or not, `--optional` too) or
sourced. The system units are only `kuse klib kerr kvar kcfg`; `kklass` and
every kcl unit are non-system. There is no automatic project-file discovery.

### `kk.config KEY [OUTVAR]` — the merged configuration

| KEY | without OUTVAR | with OUTVAR |
|---|---|---|
| `debug`, `ckkdir` (scalars) | `RESULT` = the value; rc 1 + `RESULT=''` when unset or empty | rc 2 |
| `unitpath`, `defines` (lists) | `RESULT` = the entries joined by newlines; rc 1 + `RESULT=''` when empty | the caller's indexed array OUTVAR gets the entries, `RESULT` = their count; rc 1 + `RESULT=''` + OUTVAR emptied when empty |

Inside `$( )` the value is printed. rc 2, silent (the reason under
`VERBOSE_KKLASS=debug`): no or an unknown KEY (exact match, also under
`nocasematch`), extra arguments, a bad, reserved, associative or readonly
OUTVAR. `unitpath` lists the config levels' folders only (absolute, folded); the
system paths are not in it.

### `kk.defined NAME` — a define

rc 0 NAME is in the merged `defines`; rc 1 not; rc 2 no name or more than one
argument (and, printed, kbool not loaded). Case-sensitive. Use it in an
ordinary `if` — there is no conditional-loading syntax.

### `kk.settings FN [VAR...]` and `kk.localeDefault` — settings hooks

A unit's load-time code whose result can differ between two starts of a
script goes into one function of the unit, its **settings hook**: reads of the
environment or of a caller's preset of a public name (`: "${X:=default}"`),
the locale, `PATH` probes, pids and descriptors. The unit passes that function
to `kk.settings` with the variables it sets:

```bash
greet._settings() {
    : "${GREET_NAME:=world}"     # a caller's preset wins
    kk.localeDefault             # LC_CTYPE=C.UTF-8 when no locale is set
    return 0
}
kk.settings greet._settings GREET_NAME LC_CTYPE || return
```

* `kk.settings` is valid **only during a unit's load**, after FN is defined. It
  runs FN at once and records it under the unit being loaded, in load order,
  with each VAR (several units may list one VAR: a unit that appends to another
  unit's registry lists that variable too). FN may be `:` (VARs only, nothing
  to run). Internal `__` self-defaults stay at load and need no hook.
* rc = FN's rc, so `|| return` fails the load when the hook fails. A non-zero
  rc also **taints** the unit (section 2.4), so even a plain-sourced unit that
  ignored it loads again next time.
* rc 2, printed, nothing recorded or run: outside a unit's load, or in a
  subshell of it (`x=$(kk.settings …)` — the record would be lost with the
  subshell). rc 2, printed, and the unit tainted like a header error: no FN,
  FN not a function, a VAR that is not a name, a call from inside a running
  hook.
* `kk.unit --forget` (and any failed load) drops the unit's records; a reload
  records them again.
* The records let a load image (`kk.image`, below) run the hooks again on every
  start instead of the whole load.
* `kk.localeDefault` exports `LC_CTYPE=C.UTF-8` when none of `LC_ALL`,
  `LC_CTYPE`, `LANG` is set non-empty, and does nothing otherwise. rc 0.

**Writing a hook.** An image start runs the hook again, outside the load, so:

* it is a function: a plain `declare X` / `declare -A M` in it makes a local
  that is gone when it returns — write `declare -g` / `declare -gA` (a plain
  assignment or `: "${X:=d}"` is global already);
* end it with `return 0`, or make sure its last command cannot fail: a last
  line `[[ -n ${X-} ]] && Y=1` returns 1 whenever `X` is unset, and
  `kk.settings FN || return` then fails the load in some environments only;
* no `kk.settings`, `kk.uses` or `source` of a unit inside it: only the unit's
  load loads units. `kk.settings` there and a `kk.uses` / `source` that would
  load a unit are refused (rc 2, printed, the unit tainted); a `kk.uses` of a
  unit already loaded stays the usual no-op (rc 0);
* no load-only context: `KK_UNIT_DIR`, the loader's state and the load's
  arguments are not there on an image start — keep a copy at file scope
  (`GREET_DIR=$KK_UNIT_DIR`) and read the copy;
* it must be safe to run again: an append to a registry checks for its entry
  first, a default uses `:=`, nothing counts twice.

<!-- doctest -->
```bash
mkdir -p lib
cat > lib/greet.sh <<'EOF'
[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2
kk.unit greet || return $__kk_unit_rc
greet._settings() { : "${GREET_NAME:=world}"; kk.localeDefault; return 0; }
kk.settings greet._settings GREET_NAME LC_CTYPE || return
greet.hello() { echo "hello, $GREET_NAME (LC_CTYPE=${LC_CTYPE-unset})"; }
EOF
source /path/to/kbool/kbool.sh || exit
unset LANG LC_ALL LC_CTYPE                   # no locale at all
GREET_NAME=kbool
kk.uses lib/greet.sh; greet.hello            # => hello, kbool (LC_CTYPE=C.UTF-8)
kk.settings greet._settings; echo "rc=$?"    # => rc=2
# 2> kk.settings greet._settings: not inside a unit's load
```

### `kk.lazy --eager CLASS...` — keep a class eager in a lazy image

Only for images of format v2 (the default, `KBOOL_IMAGE_LAZY=on`, under `kk.image` below): a class
named here is loaded at the start through the image (with its ancestors) instead of at
its first use. Call it in the unit file, for a class whose tables something reads before
any call of it. Recorded under the unit being loaded, dropped with it; a class of another
unit counts too, a name that is no class of the image is ignored. Without an image, or
with `KBOOL_IMAGE_LAZY=off`, it only records. rc 0; rc 2 (printed) outside a unit's load
or in a subshell of it, and for a usage error (no `--eager`, no CLASS, a CLASS that is
not a name), which also taints the unit. In a chained image it cannot make a class of the
units loaded before eager (their image is written already).

`kk.lazy --eager --own CLASS...` is the same hint for the unit's **own image** only: the
image whose request names the unit (`kk.image UNIT`, and each unit of `kk.image A B`), not
an image that loads the unit as a dependency of another request. A unit used both on its
own and by other units keeps the classes its own callers always need eager without making
the other images pay for them:

```bash
kk.unit fv.dlg
kk.uses fv.app fv.dialogs
kk.lazy --eager TApplication TDesktop TBackground   # every image that loads fv.dlg
kk.lazy --eager --own TDlgApp TDialog TFrame TWindow # `kk.image fv.dlg` only, not fv.serve's
```

Recorded under the unit apart from the plain hints (`__KK_UNIT_EAGER_OWN`), dropped with
it, the same errors. The request is the units the `kk.image` call names (a path by its file
stem), never the units they load or the units loaded before it (a chained image's prior
set: an `--own` name of one of their classes is ignored, as for `--eager`); the background
writer runs the same call, so it sees the same request. A plain `kk.uses`, and any
`kk.image` that falls back to one, only records it.

### `kk.image UNIT...` — load images

`kk.image UNIT...` loads the same units as `kk.uses UNIT...` and returns the same rc. The
first start loads them normally and then saves an **image** of what the load did: the new
functions, the new variables, the class tables, the unit registration. A later start of
the same script sources that image instead of loading the units again, then runs the
units' settings hooks (above), so environment-dependent values are fresh on every start.
Any doubt means a normal load. A script changes one line:

```bash
source /path/to/kbool/kbool.sh || exit
kk.image fv.dlg || exit          # was: kk.uses fv.dlg
```

| call | does | rc |
|---|---|---|
| `kk.image [--optional] UNIT...` | a start through a valid image; else a normal load, then the image is written for the next start (unless a hold says not to, below) | `kk.uses`' rc; a hit is 0 |
| `kk.image --background [--optional] UNIT...` | as `kk.image`, but a miss does not wait for the writer: a normal load at once, and a **short-lived background process** writes the image (below) | `kk.uses`' rc; a hit is 0 |
| `kk.image --rebuild [--optional] UNIT...` | a normal load, then a new image even when the old one is valid; clears a hold | the load's rc |
| `kk.image --forget UNIT...` | removes this request's images, holds and helper files (every key) | 0; 2 without a unit |
| `kk.image --path [UNIT...]` | prints the image path this start would use (without units: the folder) | 0 valid; 1 none, stale, refused or held; 2 a usage error |

`--optional` works as in `kk.uses`; a failed optional unit means no image (and a hold).
`--background` cannot be combined with `--rebuild`, `--forget` or `--path` (rc 2).

**The background writer (`--background`).** The first start writes the image for 4–5 s
(Cygwin ~8 s) after its load — too long for a command that should answer at once, such as
`bin/fvdlg`. With `--background` a miss loads the units normally and returns; the image is
written by a separate bash of the same runtime, started detached, which **ends by itself**
when the image is written (a few seconds; a hard limit of 120 s, then it is killed). The
next start hits. What to know:

* **It is a process of its own.** After a first call (and the first call after kbool or a
  unit changed) a `bash …/kkore/kimgbg.sh` runs for a few seconds after your script has
  returned. Its stdin, stdout and stderr are `/dev/null` and it holds none of your
  descriptors: `x=$(cmd)` returns at once, nothing waits for it. Your shell's `$!` and job
  table are untouched (`wait` never waits for it). Where the tools exist it runs under
  `setsid` (no terminal), `timeout` and `nice`; GNU `timeout` (Linux with glibc, the Windows
  runtimes) gives it a process group of its own and at the limit kills it with its children,
  busybox's (Alpine) and FreeBSD's signal the writer alone. Without `timeout` (stock macOS)
  the writer is its own watchdog and at the limit stops itself, not its children. **To
  turn it off: `KBOOL_IMAGE=off`** (no image, no writer; every call a normal load).
* **One writer per image.** While a writer runs, its marker `NAME.bg` sits next to the
  image; a second start meanwhile loads normally and starts no second writer.
* **Failures.** A writer that refuses holds for an hour, as above. A writer killed (a
  logout, the limit, a container that ended) never leaves a damaged image (images are
  renamed into place); the next start sees the stale marker and holds for 10 minutes
  instead of starting a new writer.
* **It writes what a normal `kk.image` would.** It gets your settings (every `KBOOL_*`,
  `VERBOSE_KKLASS`, the locale, `HOME`, the umask, the current folder, the calling file)
  and writes only when its own key equals your start's.
* **Not used** (a hit is still used, else a plain `kk.uses`): when units were loaded
  before `kk.image` (chained images are written in the foreground only).
* **Limits.** Git-bash has no `setsid`: the writer stays in the console / terminal session
  (closing the window may kill it: then the 10-minute hold). Stock macOS has neither
  `setsid` nor `timeout`: the writer is its own watchdog and at the limit only it is
  killed, not its children. The foreground writer refuses a load that would set a variable
  your script set before without exporting it; the background writer cannot see such
  variables and may write an image; your starts then load normally (the start's check
  finds the variable), which is safe but never a hit.

**Settings** (read on every call):

| variable | effect |
|---|---|
| `KBOOL_IMAGE=off` (or `0`) | every `kk.image` is a plain `kk.uses`; nothing is read or written |
| `KBOOL_IMAGE_DIR=DIR` | the image folder (absolute). Default: `$XDG_CACHE_HOME/kbool/image/v1`, else `~/.cache/kbool/image/v1` on Linux, macOS and BSD; on Git-bash, MSYS2 and Cygwin `%LOCALAPPDATA%\kbool\image\v1`, else `%USERPROFILE%\AppData\Local\…`, else `~/.cache/…`. Root uses images only under `KBOOL_IMAGE_DIR` |
| `KBOOL_IMAGE_CHECK=stat\|dates\|hash` | how a changed file is noticed (below). Default `stat` on Linux, macOS and BSD, `dates` on the Windows runtimes; another value means the default |
| `KBOOL_IMAGE_CHAIN=on\|off` | `on` (default): an image may sit on top of units loaded before `kk.image` (below); `off`: then a plain `kk.uses` |
| `KBOOL_IMAGE_LAZY=on\|off` | `on` (default): image format v2, **lazy classes** (below), in an image file of its own; `off`: format v1, every class loaded at the start (both stay valid side by side); another value means `on` |
| `VERBOSE_KKLASS=debug` | one `kbool: image: …` line on stderr for every decision (hit, miss, why no image) |

**What makes an image valid.** Each image belongs to one *key*: the kbool folder, the bash
binary and version, the system, the check mode, `KBOOL_VERSION`, the request and the files
it resolves to, the units loaded before (their names, order and files), the merged
configuration and `VERBOSE_KKLASS`. Another key means another image file. On every start
the image must also be fresh: every file of the load, `kbool.sh`, the kkore files and
`kklass.sh` are checked in the chosen mode:

* `stat` runs one `stat` per start and compares size, times, inode, owner and mode;
* `dates` runs nothing: every file must be older than the image's reference file. A copy
  with old dates (`cp -p`, an archive of an unreleased tree) is not noticed; release
  archives are covered by `KBOOL_VERSION`. A clock that runs behind the files' (a network
  folder) can let a stale image through: use `stat` or `hash` there;
* `hash` runs one `cksum` per start (content only).

A dependency that resolves to another file now is stale too. A stale or missing image
means a normal load and a new image.

**Units loaded before (chaining).** With `kk.uses tstringlist; kk.image fv.dlg` the image
holds only what the `fv.dlg` load added or changed. Every slot it changed that existed
before (another unit's table entry, a registry, a scalar, a redefined function) is saved
with its earlier value, and a start first checks that those slots still hold those
values. Variables of the earlier units that the new units' files name are checked the same
way (their value, or an array's size). A script that changed such state after the image
was made gets a plain `kk.uses`.

**When there is no image** (a normal load; the reason in the debug line). The writer
writes nothing when the load fails; changes exports, traps, options, aliases, the umask,
function attributes or the hash table outside the settings hooks; changes a variable or
function that existed before (without units loaded before; with them the change is
saved as described above, but a removed variable, changed attributes, a changed export,
nameref or readonly variable are refused); would set a variable that existed before only
when it is absent (an environment preset of a unit's default); leaves a file descriptor
open; or when the load is too quick to be worth an image (less than 1.5 times what a
start would cost); nor under a readonly `LC_ALL` that is not `C` or `POSIX` (the
image is made in the C locale, which such a shell cannot switch to; no hold).
A start is a plain `kk.uses` when the folder is not trusted, when a
variable the image would create already exists in the caller's view (a global, a local of
a calling function — even a bare `local NAME` —, a nameref, a readonly or exported one),
when a saved earlier slot differs, under `set -a`, under a readonly `LC_ALL` that is not
`C` or `POSIX` (the header is counted in bytes; with no image yet the writer is not
loaded and `--background` starts no child; nothing is printed, a `set -e` shell goes
on, the debug line says `LC_ALL is readonly`), inside a unit's load or a settings
hook, or when `KBOOL_IMAGE_CHAIN=off` and units are loaded already.

**Holds.** When the writer refuses, it leaves a hold (`NAME.hold`): for one hour every
start of that key is a plain `kk.uses` and nothing is written. A load that is only just
too quick for an image, and an image written less than 10 minutes ago that is stale or
damaged again, are held too (the first for 10 minutes). `--rebuild` and `--forget` clear
a hold.

**Trust and damage.** Images are shell code, so a start checks before reading one: every
folder level from the base down is owned by you and is no symbolic link or junction; the
image and its helper files are your regular files; with `stat` on Linux, macOS and BSD an
image that others can write, and a folder that everyone can write without the sticky bit,
are refused. An existing image that fails a check gives one WARNING per process. Folders
and files are made under `umask 077`. A damaged image (cut short, a syntax error) is
undone and the units are loaded normally; a flipped byte that still parses is not
noticed, and one inside an array index or an integer value can end the script (there is
no checksum). The image folder is pruned on every write: images older than 30 days or of
a removed kbool tree, more than 8 per request and earlier units, 16 per request name, 64
or 256 MB per folder.

**Lazy classes (format v2, the default; `KBOOL_IMAGE_LAZY=off` writes v1).** A start through a v2 image does
not create the classes' tables and methods: each class the load built gets its parent
name, one small stub per `CLASS.*` function and an entry in kklass's lazy registry; its
tables and functions are kept as one text that is evaluated at the class's first use
(`TFoo.new`, a static method, any `TFoo.*` call), its ancestors first. What a class does
after that is what it does without an image. A class stays **eager** (loaded at the start,
as in v1) when it has a live instance, a readonly, exported or nameref variable or an
associative key that is not plain, when the load redefined a function of it (chaining),
when it has no `CLASS.*` function, when it is an ancestor of an eager class, and when a
unit names it:

```bash
kk.unit myunit
kk.uses tstringlist
kk.lazy --eager TMyTable      # its tables are read before any call of it
```

`kk.lazy --eager CLASS...` works only inside a unit's load (rc 2 otherwise; a usage error
taints the unit); it is recorded under the unit and dropped with it, and a name that is
no class of the image is ignored. A damaged class text fails at that class's first use
(rc 1, one line on stderr: `kklass: class TFoo cannot be loaded: …`), not at the start.
A function of a stub's name in the caller's shell means a plain `kk.uses`, as for any
other name of the image. Only kklass's own tables of a class ride in its text; a unit's
other variables named after a class (`TFoo_cache`) stay eager. Chaining works in both
directions: a v2 image over units loaded before loads what it needs of them at the start
(the classes an eager class derives from and those of instances the new units made —
also under `kk.image --path`, and when a later check turns the start into a plain
`kk.uses`, which loads them too); `KBOOL_IMAGE_LAZY=off` over units whose lazy classes are
not all loaded (they came from a v2 image) is a plain `kk.uses`. A read of a lazy class's
table or static variable before any call of the class (`${TFoo_static_Count}`) finds
nothing: name such a class in `kk.lazy --eager`. A settings hook that reads a class's
tables makes the writer refuse the lazy image (its simulated start runs the hooks before
any class is loaded) until the class is named there. `kk.lazy --eager --own CLASS...`
keeps a class eager in the unit's own image only (`kk.image UNIT`), not in the image of
another unit that loads it; it is a speed hint only — a class that must be eager for
correctness (a table or static read before any call) needs plain `--eager`, because
another unit's image leaves an `--own` class lazy. The image folder keeps its name
`…/image/v1` for both formats.

**What an image holds.** Plain bash, sourced by the start and never parsed
(only its header lines are read): the functions as `declare -f` prints them,
the variables as `declare -g` statements, every array as `declare -g<a|A> X=()`
followed by one compound assignment `X=([k]=v …)` — an element whose value holds
a CR byte and an associative key with a control byte get a line of their own
(MSYS2 and Git-bash drop a CR inside a compound assignment), a key with
blanks or quotes goes through a small loop. Such a compound assignment, like
an element line, would write into a caller's local of that name: the start
refuses an image any of whose names the caller can see (above). A lazy class's
text declares its tables in a few `declare -g` statements (one per attribute
set), which skip a caller's locals — the text runs at the class's first use,
under any caller. The layout is documented in `kimage.sh` (the format
comment). Since these forms are only sourced, a writer that changes them needs
no new format string: `kimage.sh` is one of the checked files, so an image of
an older writer is stale and written again.

**Limits.**

* An image is valid for the earlier units *as their own load leaves them*, plus the checks
  above. A unit that reads earlier units' state through their **functions**, or through
  names built at run time (`eval`, `${!name}`), is not guarded: set
  `KBOOL_IMAGE_CHAIN=off` for such a program.
* A calling function's local that shadows a global of an earlier unit which a new unit
  sets with `declare -g`: the normal load writes the global, a start writes the local.
* MSYS2 and Git-bash drop CR bytes when they read code. A function with a CR byte is
  rewritten by kklass when kklass is part of the load; without kklass such a load gets no
  image there. A changed earlier value (chaining) that holds a CR byte is refused.
* bash 5.1 and 5.2 print `1<> FILE` as `<> FILE`, which would read back as fd 0. The image
  writes `1<>` again, checked by reading each such function back; a ` <> ` inside a
  string fails that check, and that load gets no image there (also when that bash would print fd 0 bare too).
* On bash 5.1 a function with `&> "$var"` gets no image.
* A script whose settings make the load set different values every time (pids, random
  values outside the settings hooks) gets no image.

**Shared Windows machines.** On MSYS2 and Cygwin without `LOCALAPPDATA` and
`USERPROFILE`, images go to `~/.cache`, which lies inside the runtime's install folder
(`C:\msys64\home\you`, `C:\cygwin64\home\you`). Other local users may be able to write
there, and the file checks cannot tell on these runtimes. On a shared machine set
`KBOOL_IMAGE_DIR` to a folder only you can write, or `KBOOL_IMAGE=off`.

**Cost.** Measured on GitHub's Linux runners for `fv.dlg` with its dependencies. A start
through an image takes about a fifth of a plain load: 0.13–0.15 s instead of about 0.6 s.
The checks take about 25–30 ms of that. With a `kk.uses` before it, an image start adds
about as much as an unchained one. The first start, which loads normally and writes the
image, takes 4–5 s; with `--background` it takes what a plain load takes (the spawn costs
about 2 ms on Linux and 25–45 ms on the Windows runtimes), and the write happens in the
background. The times move with the machine; the ratios stay. To measure on your
machine, run the `image` and `fvdlg` suites of `tools/bench`.

### Variables

| name | |
|---|---|
| `KBOOL_HOME` | exported by `kbool.sh`: the folder it was loaded from (a preset naming another folder is overwritten with a WARNING) |
| `KBOOL_CONFIG` | read: the strongest config file; a relative value is made absolute after the read |
| `KK_UNIT_DIR` | while a unit loads: its folder as sourced, made absolute (not normalised) — the way a unit finds its own data files. Outside a load its value is meaningless (it stays at the last unit plain-sourced, or is restored by `kk.uses`). Read it at file scope **before** plain-sourcing anything (a plain nested source leaves it at that file's folder; `kk.uses` restores it); code that needs the folder at run time keeps a copy (`MATH_DIR=$KK_UNIT_DIR`) |
| `__kk_unit_rc` | the header's return value (above) |
| `VERBOSE_KKLASS` | `quiet` silences loader messages; `debug` shows the silent rc-2 reasons; the config's `debug` key sets it only when nobody else did |

<!-- doctest -->
```bash
mk() {  # mk FILE NAME BODY — a unit with the user header
    printf '%s\n' '#!/bin/bash' \
        '[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2' \
        "kk.unit $2 || return \$__kk_unit_rc" "$3" > "$1"
}
mkdir -p lib
mk lib/alpha.sh alpha 'echo "alpha: dir=${KK_UNIT_DIR##*/}"'
mk lib/wrong.sh right ''
source /path/to/kbool/kbool.sh || exit
kk.uses lib/alpha.sh; echo "rc=$?"           # => alpha: dir=lib
                                             # => rc=0
source lib/alpha.sh; echo "rc=$?"            # => rc=0
kk.uses lib/wrong.sh; echo "rc=$?"           # => rc=2
# 2> unit header 'kk.unit right' does not match the file name 'wrong.sh'
# 2> kbool: error: kk.uses: loading unit 'wrong' failed (rc=2)
kk.unit --forget alpha; echo "rc=$?"         # => rc=0
kk.unit --forget alpha; echo "rc=$?"         # => rc=1
kk.unit alpha; echo "rc=$?"                  # => rc=2
# 2> kk.unit alpha: not the header of a unit file
```

---

## 2. Units: the rules

### 2.1 The header and its placement

The two header lines must be the first lines that are neither blank nor `#`
lines — a shebang and a comment block may come first — and must end within the
file's first **512 characters**: the name index reads one 512-character block
per candidate file, without a fork. Shapes:

```bash
# inside the kbool tree: ONE relative path, to kbool.sh (../ in kkore and kklass, ../../ in kcl)
[[ ${__KK_UNITS[@]@a} == A* ]] || source "${BASH_SOURCE%tlist.sh}../../kbool.sh" || return
kk.unit tlist || return $__kk_unit_rc
```

```bash
# outside the tree: through KBOOL_HOME (rc 2 when neither kbool nor KBOOL_HOME is there)
[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2
kk.unit myunit || return $__kk_unit_rc
```

Line 1 is the loader guard: `__KK_UNITS` is an associative array with an
element exactly while kbool is loaded in this shell (set -u safe, no fork, not
fooled by an exported scalar). `kuse.sh` itself has no header — `kbool.sh`
sources it plainly and registers it.

### 2.2 Identity

A unit's name is its file stem (`kk.unit` with another name is rc 2). The name
is **unique** in a shell: the registry maps NAME → the file it was loaded from,
and the same file in any spelling (`C:\x`, `C:/x`, `/c/x`, `a/../b`, a symlink)
is recognised with `[[ -ef ]]`. The same NAME from another file is rc 2 —
whether the second file is sourced, named by path, or what `kk.uses NAME`
resolves to from some caller. Among HEADERED files of one name on the search
path the first one wins, silently.

### 2.3 Lookup of a NAME

1. the calling file's folder — a relative calling file is taken against the
   `$PWD` it was loaded from (a script that `cd`s keeps its folder). Without a
   calling file (a prompt, `bash -c`, `bash -s`, a pipe): only at an
   **interactive prompt** (`$-` has `i`), as `$PWD`;
2. the `unitpath` folders of the merged configuration, strongest level first;
3. the system paths `$KBOOL_HOME/kkore`, `$KBOOL_HOME/kklass`, `$KBOOL_HOME/kcl/*`.

A folder entry `dir/*` means every subfolder of `dir`, each probed for
`NAME.sh`. Only a file whose header names it (`kk.unit NAME`) counts. A loaded
kkore or kklass unit is never resolved again — a headered `klib.sh` in the
caller's folder or in `$PWD` is ignored (a name NOT loaded yet is found in the
caller's folder first). A loaded unit no lookup finds (loaded by path
from elsewhere) is a no-op by NAME. Resolutions are cached per (calling folder,
NAME) for the shell session; `kk.project` empties the caches.

<!-- doctest -->
```bash
printf '%s\n' '#!/bin/bash' \
    '[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2' \
    'kk.unit near || return $__kk_unit_rc' 'echo "near: loaded"' > near.sh
printf '%s\n' '#!/bin/bash' \
    '[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2' \
    'kk.unit klib || return $__kk_unit_rc' 'echo "a fake klib"' > klib.sh   # a headered decoy
source /path/to/kbool/kbool.sh || exit
kk.uses klib; echo "klib: rc=$?"             # => klib: rc=0
bash -c 'source "$KBOOL_HOME/kbool.sh"; kk.uses near; echo "bash -c: rc=$?"'   # => bash -c: rc=2
# 2> kk.uses: unit 'near' not found
cd /
kk.uses near; echo "script after cd: rc=$?"  # => near: loaded
                                             # => script after cd: rc=0
```

### 2.4 Loaded once; complete or not

`kk.uses` knows a unit's rc: a non-zero source forgets the unit. A **plain**
`source` returns its rc to its caller only, so a plain-sourced unit counts as
complete once its `source` frame has returned — unless a loader error happened
inside its load: a header error, a cycle, a name clash, a refused
`kk.namespace`, a kklass *Duplicate identifier*, or any failed `kk.uses` that is
not `--optional`. That **taints** the innermost unit being loaded, and its next
load — a plain `source` or `kk.uses` — runs it again (`kk.uses` of a tainted unit
that returned 0 is rc 2: `unit 'X' is not completely loaded`). A plain-sourced
unit that fails by its own `return N` cannot be told from a complete one.

A **cycle** (A uses B uses A while A loads) is rc 2 naming the chain:
`kbool: error: circular unit reference: a -> b -> a`.

A file **without** the header loaded by `kk.uses PATH` is remembered by its
lexically normalised path (never by name): a second `kk.uses` of it is a no-op,
a plain `source` re-runs it.

<!-- doctest -->
```bash
mk() { printf '%s\n' '#!/bin/bash' \
        '[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2' \
        "kk.unit $1 || return \$__kk_unit_rc" "$2" > "$1.sh"; }
mk ca 'kk.uses cb || return'
mk cb 'kk.uses ca || return'
mk half 'echo "half: runs"; kk.uses absent || return'
printf 'echo "plain: runs"\n' > plain.sh
source /path/to/kbool/kbool.sh || exit
kk.uses ca; echo "rc=$?"           # => rc=2
# 2> kbool: error: circular unit reference: ca -> cb -> ca
# 2> kk.uses: loading unit 'cb' failed
# 2> kk.uses: loading unit 'ca' failed
# 2> kk.uses: unit 'absent' not found
source ./half.sh; echo "rc=$?"     # => half: runs
                                   # => rc=2
source ./half.sh; echo "rc=$?"     # => half: runs
                                   # => rc=2
kk.uses ./plain.sh ./plain.sh      # => plain: runs
```

### 2.5 Child shells

Bash never exports an array, so a child `bash` — even one that inherited the
loader functions through `set -a` or `export -f` — starts with an **empty
registry** and loads its units again (harmless: same files, same sites).
`kk.uses` and `kk.project` there source `$KBOOL_HOME/kbool.sh` first;
`kk.config`, `kk.defined` and `kk.namespace` are rc 2. A `( … )` / `$( … )`
subshell shares the parent's registry.

---

## 3. Registry and ownership

* **Units** — NAME → file; the file's PWD for relative spellings; done /
  tainted / system flags; NAME → the classes it declared (fed by kklass, so
  `--forget` can drop them); the load order (`__KK_UNIT_ORDER`: every unit in
  the order its load began, system units marked; `kuse.sh` header) and the
  settings hooks with their variables (`kk.settings`).
* **Declared namespaces** — X → the unit and file that declared it first
  (first owner wins). Declared are: every unit's own name (`kk.unit`), every
  `kk.namespace X`, and kkore's `kk kl ke kv kc`; kklass adds its own `kkp`
  and records `kk kl ke kv` itself, so they are taken also without kbool.
  kklass refuses a class or an instance named like any of them with ONE table
  lookup — nothing lists bash's function table (that costs O(functions) after
  any definition, ~quadratic). The other direction holds too: `kk.unit NAME`
  and `kk.namespace X` refuse a NAME / X that already is a built class or a live
  instance (kklass's hook). A namespace's own unit/file may declare a class of
  that name (kcl's `class dateutils` in `dateutils.sh`).
* **Sharing** — a declared namespace may be declared again only from the
  owner's file or a file in the owner's **folder** (a package: thttpserver's
  three files share `ths`; a unit *named* like the namespace counts as such a
  file); a file elsewhere, a file-less caller (a prompt, `bash -c`) or a unit
  named like it from another folder is refused (rc 2).
* **Hooks for kklass** (internal): `kk._unit_current` (the unit being loaded),
  `kk._unit_add_class`, `kk._unit_forget_class` (kklass defines it; `--forget`
  calls it), `kk._namespace_add` / `kk._name_in_use` (kklass's taken-names table).

<!-- doctest -->
```bash
mk() { mkdir -p "${1%/*}"; printf '%s\n' '#!/bin/bash' \
        '[[ ${__KK_UNITS[@]@a} == A* ]] || source "${KBOOL_HOME-}/kbool.sh" || return 2' \
        "kk.unit $2 || return \$__kk_unit_rc" "$3" > "$1"; }
mk pkg/pa.sh pa 'kk.namespace pk || return; pk.one() { :; }'
mk pkg/pb.sh pb 'kk.namespace pk || return; pk.two() { :; }'
mk other/po.sh po 'kk.namespace pk || return'
source /path/to/kbool/kbool.sh || exit
kk.uses pkg/pa.sh pkg/pb.sh; echo "package: rc=$?"   # => package: rc=0
kk.uses other/po.sh; echo "foreign: rc=$?"           # => foreign: rc=2
# 2> 'pk' is already the function namespace of unit pa
# 2> only a file in that folder may share it
# 2> kk.uses: loading unit 'po' failed
kk.namespace kv; echo "kkore's: rc=$?"               # => kkore's: rc=2
```

---

## 4. Configuration file reference

Levels and the merge rule: [kbool reference, Configuration](https://github.com/Keksov/kbool/blob/main/docs/reference.md#configuration).
The reader (`kk._cfg_read`) is fork-free and executes nothing:

* UTF-8; a leading UTF-8 BOM is skipped; LF or CRLF (every CR is dropped). A
  file that is UTF-16 (a `FF FE` / `FE FF` start — PowerShell 5's `>`), holds a
  NUL byte, or has CR-only line ends is ignored with ONE WARNING.
* One `key = value` per line: the key is the text before the first `=`, the
  value the text after it, both trimmed. `#` lines are comments; a `#` inside a
  value is data. No quoting, escapes, `~` or `$VAR`.
* Keys `unitpath` (list of folders), `defines` (list; ASCII names
  `[A-Za-z_][A-Za-z0-9_]*`, case-sensitive), `debug` (`quiet` | `default` |
  `debug`; empty = default), `ckkdir` (folder). A list key repeats to append; an
  empty list value resets (see the merge rule); a scalar's last line wins.
* Folders: every `\` becomes `/` (`C:\x\units\*` is the every-subfolder form); a
  relative one is joined to the config file's folder and `.`/`..` folded
  lexically (symlinks are not resolved); an absolute one keeps its drive / root
  spelling (no cygpath).
* A line without `=` or with an empty key, an unknown key, a bad debug level, a
  define that is not a name (the other names on the line are kept), a line over
  4096 characters: `kbool: WARNING: FILE:LINE: …`, the line skipped. Only the
  first 64 KiB of a file are read (WARNING; the cut last line dropped). Worst
  case under the limits: ≤ 0.26 s per file; a usual 10-line file ~1 ms.
* `debug` writes `VERBOSE_KKLASS` only when it is unset or still holds the value
  the config itself wrote; it is never exported. Limitation: a script that
  assigns exactly the value the config wrote cannot be told from it.
* `/etc/kbool` can be replaced through `__KK_CFG_ETC` — a hook for hermetic
  tests (the ktests runner uses it), not an API.

<!-- doctest -->
```bash
mkdir -p "$HOME/.kbool/demo/units"
cat > "$HOME/.kbool/demo/project.conf" <<'EOF'
unitpath = units
defines  = DEMO TRACE
EOF
source /path/to/kbool/kbool.sh || exit
kk.config defines; echo "rc=$?"                  # => rc=1
kk.project demo || exit
kk.config defines list; echo "$RESULT: ${list[*]}"   # => 2: DEMO TRACE
kk.config unitpath; echo "${RESULT#"$HOME"/}"    # => .kbool/demo/units
kk.defined TRACE; echo "TRACE: rc=$?"            # => TRACE: rc=0
kk.defined NOPE; echo "NOPE: rc=$?"              # => NOPE: rc=1
kk.defined; echo "none: rc=$?"                   # => none: rc=2
kk.config colour; echo "unknown key: rc=$?"      # => unknown key: rc=2
```

---

## 5. Security notes

* **No environment-supplied state.** The registry is a set of associative
  arrays, and bash never exports an array, so no environment variable can
  pre-fill it. `kbool.sh` marks the tables as this shell's with a one-element
  associative array (`__KK_LOADED`); every entry point checks it **before** it
  subscripts a table by a caller-, path- or name-derived key — on a table that
  is not an associative array bash would evaluate the key as arithmetic
  (`d[$(cmd)]` would run `cmd`). A child with inherited exported functions
  therefore sees no registry and starts its own (section 2.5). `kbool.sh`
  starts every boot from freshly declared tables (unset, then declared).
* **Hostile names and paths are data.** Unit names are file stems compared as
  strings and with `-ef`; namespace names must be identifiers; `kk.uses` refuses
  a NAME with blanks or glob characters; array elements are unset with
  single-quoted subscripts (`unset 'T[$k]'`), so `$(…)` inside a key is never
  expanded a second time. The tests run every entry point in an `export -f`
  child and a `set -a` child with `x[$(touch PWN)]` arguments, file names and
  level-named variables: no command runs.
* **No cwd hijack.** A NAME is looked up in the calling file's folder, never in
  `$PWD` for a non-interactive caller without a file (`bash -c`, `bash -s`, a
  pipe); a LOADED kkore / kklass unit is never re-resolved. This is not a
  general guarantee: for a name not loaded yet the calling file's folder comes
  first (first match, silently) — a script whose folder holds a headered
  `kklass.sh` loads it on its first `kk.uses kklass`. Keep unit names unique on
  your search path. The GNU tool resolver (section 7) searches only absolute
  PATH folders: with `PATH=/usr/bin:` in an untrusted folder, bash would run
  `./gsed`; `ktool.gnu sed` never answers it.
* **Config files are data**: nothing is evaluated or expanded; size, line
  length and encoding are capped (section 4).
* **What is trusted**: `KBOOL_HOME` in a shell that has no kbool yet — a user
  unit's header and `kk.uses` / `kk.project` in a registry-less child source
  `$KBOOL_HOME/kbool.sh` (as much trust as `PATH`); `KBOOL_CONFIG` and
  `__KK_CFG_ETC` (where the config is read from); the unit files on your
  search path. Units run with the caller's privileges, like any `source`.

---

## 6. Limitations

* **No reload.** `kk.unit --forget` / `kk.class --forget` are development
  hatches: live instances of a forgotten class keep their old functions, and
  their names lose the taken-name protection (`kk.class --forget` warns).
* **Unprotected plain libraries.** A library with neither a unit header nor a
  `kk.namespace` line declares nothing: `source libns.sh; T.new libns` still
  replaces its `libns.*` functions. Give it a header or one `kk.namespace` line.
* **A plain-sourced unit that fails by its own `return N`** counts as complete
  (section 2.4); load it with `kk.uses`, which sees the rc.
* **`KK_UNIT_DIR` after a plain nested `source`** points at that file's folder
  (section 1, Variables).
* **A copy of an in-tree unit outside its folder** cannot bootstrap kbool (its
  relative line 1 misses `kbool.sh`: the source fails) and clashes by name with
  the original (`already loaded from …`). Put the folder on `unitpath`, or give
  the copy the user header and its own name.
* **The argument WARNING** misses one case: `source FILE FILE` (a single
  argument equal to the file's own path).
* **`kk.project` once**, before the first non-system unit (anything but `kuse
  klib kerr kvar kcfg`); a project file is
  never re-read.
* A unit runs inside `kk.uses` (and the boot inside a function): file-scope
  `local` / `declare` without `-g` would become the loader's locals — the unit
  lint (`kkore/tests/unit_lint.sh`) rejects them.
* `kbool.sh` refuses (rc 2, a message on stderr) a shell that is not bash, bash in POSIX mode, and a bash older than `__KK_BASH_MIN` (5.1).
* **A rejected `LC_ALL`.** A locale the system does not have, set in the script over a
  working one — `LANG=C.UTF-8` from the environment, then `LC_ALL=xx_YY.UTF-8` in the
  script (bash keeps the UTF-8 locale then) —: kkore's short `LC_ALL=C` scopes (the
  `kk.image` start, the image writer, `ktool`'s banner probe) end by setting that name
  back, which bash cannot do. Each image start prints one warning
  (`setlocale: LC_ALL: cannot change locale (xx_YY.UTF-8)`) and leaves the shell in the C
  locale: `${#é}` is 2 afterwards, not 1. Set a locale that exists, or none. A
  *readonly* `LC_ALL` is handled (section 1, `kk.image`): nothing is printed, and a
  `set -e` shell goes on.

---

## 7. The GNU tool resolver (`ktool.sh`)

The core is tool-free; the kcl units that wrap a tool (TSed, TAwk, TGrep, TFind, THead,
TTail, tarchive) drive the **GNU** tool and find it by name. `ktool` is the one place that knows how. It is not loaded by
`kbool.sh`; a unit that needs it says `kk.uses ktool`.

    ktool.gnu FAMILY     RESULT = absolute path of a GNU FAMILY; rc 0 / 1 none / 2 unknown FAMILY
    ktool.lastError      RESULT = why the last failing ktool.gnu failed ('' = none yet)

| FAMILY | g-name | GNU identity in the first `--version` line | FreeBSD | macOS | Alpine | Debian, Ubuntu, Fedora |
|---|---|---|---|---|---|---|
| `sed` | `gsed` | `(GNU sed) `, or at the start `GNU sed version ` (4.2.x) | `pkg install gsed` | `brew install gnu-sed` | `apk add sed` | default |
| `awk` | `gawk` | `GNU Awk ` | `pkg install gawk` | `brew install gawk` | `apk add gawk` | `gawk` (Debian's default awk is mawk) |
| `grep` | `ggrep` | `(GNU grep) ` | `pkg install gnugrep` | `brew install grep` | `apk add grep` | default |
| `find` | `gfind` | `find (GNU findutils) ` | `pkg install findutils` | `brew install findutils` | `apk add findutils` | default |
| `head` | `ghead` | `head (GNU coreutils) `, or uutils coreutils ≥ 0.2.2 (below) | `pkg install coreutils` | `brew install coreutils` | `apk add coreutils` | default |
| `tail` | `gtail` | `tail (GNU coreutils) `, or uutils coreutils ≥ 0.2.2 (below) | `pkg install coreutils` | `brew install coreutils` | `apk add coreutils` | default |
| `tar` | `gtar` | `tar (GNU tar) ` | `pkg install gtar` | `brew install gnu-tar` | `apk add tar` | default |

Git for Windows and MSYS2 ship the GNU tools in `/usr/bin`. uutils coreutils
(the default on Ubuntu 25.10+) is accepted for `head` and `tail` only, from
version 0.2.2 (0.2.2 and 0.12.0 pass the THead/TTail tests; older versions
were not measured): the banner is `[path]head (uutils coreutils) X.Y.Z…` (the family
must be named: a uutils `head` is no `tail`), the version is the three
numbers after the first such marker (a suffix such as `-rc1` is ignored, so a
pre-release of the floor passes), compared numerically against the floor
`__KTOOL_UU_MIN`. An older or unreadable version is refused; the hint
names the version (or says it is unknown), the floor and Ubuntu's `coreutils-from-gnu` package. On musl the
hint names `apk add` only where `/etc/alpine-release` exists.

**Search order.** (1) The override `KCL_GNU_<FAMILY>` (`KCL_GNU_SED`,
`KCL_GNU_AWK`, …) when set and non-empty — then it is the only candidate: a
value with a `/` is a path (relative to `$PWD`) that must be an executable
file, a bare name is searched on PATH, and a wrong override is refused, never
skipped. (2) The g-name in every PATH folder, in PATH order. (3) The plain name
in every PATH folder, in PATH order. Only **absolute** PATH folders are
searched — an empty entry, `.` and relative folders never (section 5); each
folder once, trailing slashes dropped. A candidate counts only when its banner
contains the identity of the table: the banner is the first non-blank line of
its `--version` stdout, leading blanks dropped (run with `LC_ALL=C`, stdin from
`/dev/null`), or the same of its stderr when stdout is all blank — so a warning
on stderr does not hide GNU grep. Only the first 4096 bytes of each stream are
looked at; any amount of output is split in linear time, and NUL bytes are
dropped silently. A candidate that never exits (or leaves a child holding its
stdout) blocks the probe: there is no timeout, by design. busybox (`This is not GNU sed version 4.0`) and BSD answers (`sed: illegal
option -- -`, `grep (BSD grep, GNU compatible) 2.6.0-FreeBSD`, `awk version
20250804`, `bsdtar 3.8.9 - libarchive …`, which is also Windows' own `System32\tar.exe`) are refused.

**Cost and caching.** One `--version` run per candidate path per process: two
shell forks (an outer `$( )` subshell and an inner one that `exec`s the tool —
measured, tool ← subshell ← caller — so stdout and stderr come back apart);
the family's answer — a failure too — is cached under the override's value and
`$PATH` (and `$PWD` for a relative override), so a repeated call is a few
string compares (no fork, no PATH walk) until one of them changes. The caches are plain globals: a `$( … )` child of a
warm shell forks nothing, but what a child resolves dies with it — call
`ktool.gnu` once in the shell that will use it (RESULT mode), not only inside
`$( )`.

**Failure.** rc 1, RESULT '', nothing printed; `ktool.lastError` names
everything that was tried and how to get the tool on this platform (`$OSTYPE`):

```bash
kk.uses ktool
if ktool.gnu sed; then
    sed_bin=$RESULT                     # e.g. /usr/local/bin/gsed on FreeBSD
else
    ktool.lastError; echo "$RESULT" >&2
fi
# FreeBSD without gsed:
#   no GNU sed: gsed not on PATH; /usr/bin/sed is not GNU sed (--version: "sed: illegal option -- -"); FreeBSD: pkg install gsed
```

An unknown FAMILY is rc 2 (`ktool.gnu: unknown tool family 'x' (known: sed awk
grep find head tail tar)`), and so is a call in a shell whose ktool tables are not
its own (an `export -f` child). Every name, path and banner in a reason passes
through one sanitiser (control characters as `?`). `set -u` / `set -e` clean;
globals `__KTOOL_*` (never taken from the environment: declared fresh at load
unless they already are this shell's associative arrays), locals `__ktool_*`.
A new family is one row in each table at the top of `ktool.sh`.

---

## 8. Tests

`bash kkore/tests/tests.sh` (threaded; `--mode single` sequential). The loader:
004 (frame / use / error trap), 009 (units and uses), 010 (kbool.sh), 011
(config and kk.project), 012 (declared namespaces), 013 (system unit headers +
lint), 014 (failed dependencies, lookup without a cwd hijack), 015 (the runnable
examples of this page and of the kbool README), 019 (`kk.settings`,
`kk.localeDefault`, the load-order list), 020 (`KBOOL_VERSION` in `kbool.sh`
equals the newest heading of the kbool CHANGELOG). The GNU tool resolver: 017
(fake tools on a private PATH). Processes by pid: 035. The locale: 030 (a static check of every `read` and
`LC_ALL` assignment in kkore, `kbool.sh` and `bin/*`), 031 (a readonly `LC_ALL`, and
`set -u` with `LC_ALL` unset). Shared helpers, not test files:
`unit_fixture.sh` (a private kbool tree + a hermetic `uf_run`), `unit_lint.sh`,
`doc_examples.sh` (the `<!-- doctest -->` runner).

---

## 9. Processes by pid (`kproc.sh`)

What a program may ask about a process it did not just start, or no longer
trusts to be the one it started. Made for trap handlers, watchdog processes and
the moment between a fork and its `exec`: nothing is ever printed, no function
forks (one exception, in `findEnv`), and `REPLY` and `BASH_REMATCH` are never
written. `kbool.sh` does not load it; a unit that needs it says `kk.uses kproc`.

    kproc.alive PID       rc 0 PID runs, 1 it does not
    kproc.parent PID      RESULT = PID's parent; not known: rc 1, ''
    kproc.isChild PID     rc 0 PID is this process's child, 1 it is not, 3 not known
    kproc.closeFds [KEEP...] closes every fd but 0, 1, 2, each KEEP and bash's own 255
    kproc.startTime PID   RESULT = PID's start time, the system's own number; not known: rc 1, ''
    kproc.findEnv [-l] [-s SIGNAL] ENTRY OUT BAD PID...
                          the PIDs with ENTRY in their environment, appended to OUT

A PID is a decimal number without a leading zero. Anything else is no process
(rc 1; `findEnv` passes it over), so `''`, `0` and `-1` never reach a `kill`.
Only `parent` and `startTime` write `RESULT`: a trap handler that calls one of
them has a `local RESULT` of its own, or it changes the value that the code it
interrupted was about to read.

| | Linux | Git Bash, MSYS2, Cygwin | macOS, FreeBSD |
|---|---|---|---|
| `alive` | `kill -0`, and state in `/proc/PID/stat` not `Z` | `kill -0`, and `/proc/PID/exename` not `<defunct>` | `kill -0` alone: an ended child runs until bash has reaped it |
| `parent`, `isChild` | `/proc/PID/stat` | `/proc/PID/ppid` | not known: rc 1, rc 3 |
| `startTime` | `/proc/PID/stat` | the same; a new one at each `exec` of PID | not known: rc 1 |
| `closeFds` | `/proc/self/fd` | the same | `/dev/fd` (FreeBSD without `fdescfs` lists 0, 1 and 2 only: nothing is closed) |
| `findEnv` | `/proc/PID/environ` | the same, a foreign program's by a child | rc 3 |

`alive` does not read `stat` on the Windows runtimes: it costs 25 ms there and
says `Z` of a live process in the middle of an `exec`. It is rc 1 for a
process this one may not signal.

**`isChild` 3** is an answer of its own, and what it means is the caller's to
say. Whoever holds the pid of a child of its own and only guards against a pid
used again takes it for "it is":

```bash
if kproc.isChild "$pid" || (( $? == 3 )); then kill "$pid"; fi
```

**`findEnv`** finds what a program left behind by a mark that was put into its
environment (`MY_JOB=$token cmd …`), however far its parents are gone. ENTRY is
`NAME=VALUE`, compared exactly; with `-l` the variable is a list with `:` between
the items and VALUE is one of them. The candidates are the caller's choice: it
leaves itself out. With `-s SIGNAL` (a name) each process found gets the signal
at once, before the next one is read, so with `-s STOP` none of them forks on
while the search lasts. OUT is an array, BAD an associative array of the
caller's. rc 0 found, 1 none, 2 a malformed call, 3 no `/proc/PID/environ` here.

```bash
kk.uses kproc
declare -a found=(); declare -A bad=()
kproc.findEnv -s STOP "MY_JOB=$token" found bad "${candidates[@]}"
```

On the Windows runtimes a read of `environ` can end the process that reads it:
a native Windows program with much memory there is a fatal error of the runtime
(3.6; status 129, no trap runs). So a program from outside the folder of this
bash is read by a child process, the only fork of this unit; the pid it ended
at is put into BAD, and a pid in BAD is not read again. A caller that searches
more than once hands over the same BAD. The child sets `$!`.

**A signal can be lost** on the Windows runtimes when it is sent into an `exec`,
`SIGKILL` too, and `kill` still answers 0: of 100 `< <(exec sleep 20)` killed at
once, 83 lived on under Cygwin and 95 under Git Bash (a function run the same
way: 0 of 1200). The next one arrives. A bare `kill` and `wait` can so last as
long as the process: repeat the signal while it is alive, for a bounded time,
and `wait` only for what has gone:

```bash
end=$(( ${EPOCHREALTIME//[!0123456789]/} + 1000000 ))
while kproc.alive "$pid" && (( ${EPOCHREALTIME//[!0123456789]/} < end )); do
    if kproc.isChild "$pid" || (( $? == 3 )); then kill -KILL "$pid"; else break; fi
    sleep 0.05
done
```

Globals: none. Locals: `__kproc_*`.

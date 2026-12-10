# Contributing to kkore

kkore is a submodule of [kbool](https://github.com/Keksov/kbool), and its tests
need the whole tree. The full guide — the one test command, what CI checks,
what the verdicts mean, the house rules — is
[kbool's CONTRIBUTING.md](https://github.com/Keksov/kbool/blob/main/CONTRIBUTING.md).

Work in the `kkore/` folder of a kbool checkout
(`git clone --recurse-submodules https://github.com/Keksov/kbool.git`) and send
the pull request here, against `main`.

* The suite is `tests/` — gate suite id `kkore`. `kbool.sh` loads these units
  for everything else, so a kkore change is checked with every suite: from the
  kbool root, `bash ktests/tools/gate.sh all`.
* `tests/015_DocExamples.sh` runs the `<!-- doctest -->` examples of
  [README.md](README.md) and of kbool's README; `tests/017_GnuTools.sh` the
  `ktool` resolver. `unit_fixture.sh`, `unit_lint.sh` and `doc_examples.sh` are
  helpers, not test files ([README §8](README.md#8-tests)).
* What the loader and the configuration trust: [README §5](README.md#5-security-notes).
* `tests/018_Bash51Hazards.sh` checks the bash 5.1 floor over the non-test code.
* Reading text: in a UTF-8 locale bash 5.1 / 5.2's `read` takes a lone UTF-8
  lead byte (a Latin-1 `é`) and the delimiter after it as one character — the
  line runs on into the next, and a here-string's last field keeps its LF
  when IFS holds no LF. Read files and command output with `mapfile` or an
  untimed `read -d ''` / `-N`, or in a scope with `local LC_ALL=C`. An
  `LC_ALL` change must survive a caller's readonly `LC_ALL`: guard a local
  (`[[ ${LC_ALL[@]@a} == *r* ]] || local LC_ALL=C` — never `${LC_ALL@a}`,
  which exits a `set -u` shell when `LC_ALL` is unset), and never use an
  `LC_ALL=C cmd` prefix under a readonly `LC_ALL`: its message escapes any
  `2>/dev/null`, and under `set -e` it ends the shell even inside `if`, a
  `{ }` group or before `|| :`. Branch on the guard instead:
  `if [[ ${LC_ALL[@]@a} == *r* ]]; then cmd; else LC_ALL=C cmd; fi`, and for an
  outside tool under a readonly value `X=$(export LC_ALL; exec tool …)` (a
  bare `export` of a readonly name is allowed). `tests/030_ReadLocale.sh`
  checks kkore, `kbool.sh` and `bin/*`: every other `read` (and every
  here-string / printf-fed read whose IFS lacks an LF or whose rc is used)
  needs its function on the test's ALLOW / EALLOW list with the reason, and
  every `LC_ALL` assignment (local, plain, `+=`, `unset`, `printf -v`,
  `eval`) or prefix outside the guard's non-readonly branch on GALLOW.
* CI: `.github/workflows/ci.yml` runs kbool's 13 rows with your PR in place of
  kkore; the checks are named `kbool / linux (debian 13)` and so on.

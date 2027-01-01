#!/usr/bin/env bash
[[ ${__KK_UNITS[@]@a} == A* ]] || source "${BASH_SOURCE%kproc.sh}../kbool.sh" || return
kk.unit kproc || return $__kk_unit_rc
# kproc.sh — kkore unit: other processes, by pid. NOT a system unit: kbool.sh
# does not load it; a unit that needs it says `kk.uses kproc`.
#
#   kproc.alive PID       rc 0 PID runs; rc 1 it does not
#   kproc.parent PID      RESULT = PID's parent; not known: rc 1, RESULT=''
#   kproc.isChild PID     rc 0 PID's parent is this process; 1 it is not; 3 not
#                         known
#   kproc.closeFds [KEEP...]
#                         every fd but 0, 1, 2, each KEEP and bash's own 255 closed
#   kproc.startTime PID   RESULT = PID's start time, in the system's own unit
#                         (field 22 of /proc/PID/stat); not known: rc 1, ''
#   kproc.findEnv [-l] [-s SIGNAL] ENTRY OUT BAD PID...
#                         the PIDs with ENTRY in their environment -> OUT
#
# Called in trap handlers, in watchdog processes and between a fork and its
# exec, therefore:
#   * nothing is ever printed, on stdout or stderr, in a subshell either;
#   * RESULT is written by parent and startTime only, REPLY and BASH_REMATCH
#     by none: a handler that calls one of the two protects what it
#     interrupted with a `local RESULT` of its own;
#   * no fork, but for findEnv's child (Cygwin family, below). Where the
#     system has no /proc (macOS, FreeBSD) nothing is asked of `ps` either:
#     parent and startTime are not known there, isChild answers 3, findEnv 3,
#     and alive is `kill -0` alone;
#   * set -e and set -u, any IFS, nocasematch and extglob change no answer. No
#     LC_ALL is touched (a readonly one, or one that names no locale of this
#     system, prints a message when a local of it goes): every file is read
#     whole (`read -d ''`, mapfile), words are compared with [ ], and what is
#     cut is ASCII.
#
# A PID is a decimal number without a leading zero. Anything else ('' above
# all: callers hand over the pid of a process they never had) is no process:
# alive, isChild, parent and startTime answer 1, findEnv passes it over. So 0
# and -1 (a process group, every process) never reach a `kill`.
#
# A signal sent into an exec can be lost on the Cygwin family, SIGKILL too, and
# `kill` says 0: of 100 `< <(exec sleep 20)` killed at once 83 (Cygwin 5.2) and
# 95 (Git-bash 5.3) lived on, of 1200 functions run so none. A second one
# arrives. So before a `wait`, which would last as long as the process: look
# with alive and send it again, for a bounded time (isChild before each one),
# and no `wait` for what is alive after it.
#
# Globals: none. Locals: __kproc_*.

# kproc.alive PID — rc 0: PID runs. `kill -0`, and it is no zombie (inside a
# trap handler bash reaps no child, so `kill -0` alone still finds one that has
# ended): /proc/PID/exename is not `<defunct>` where there is an exename (the
# Cygwin family: /proc/PID/stat costs 25 ms there, a query of the whole system,
# and says state Z of a LIVE process in the middle of an exec, whose Windows
# process is being replaced: every second look at one that execs all the time);
# else the state in /proc/PID/stat is not Z (Linux); else `kill -0` alone
# (macOS, FreeBSD: a child that has ended runs until bash has reaped it).
# rc 1 too for a process this one may not signal (another user's).
kproc.alive() {   # PID
    local __kproc_s=''
    case ${1-} in ''|0*|*[!0123456789]*) return 1 ;; esac
    if ! kill -0 "$1" 2>/dev/null; then return 1; fi
    if [[ -r /proc/$1/exename ]]; then
        # (no newline at its end; read's rc at the end of a file is 1)
        { IFS= read -r -d '' __kproc_s < "/proc/$1/exename"; } 2>/dev/null || :
        if [ "${__kproc_s%$'\n'}" = '<defunct>' ]; then return 1; fi
    elif [[ -r /proc/$1/stat ]]; then
        { IFS= read -r -d '' __kproc_s < "/proc/$1/stat"; } 2>/dev/null || :
        # (the name before the state may hold anything, `) ` too: the last one ends it)
        __kproc_s=${__kproc_s##*) }
        if [[ $__kproc_s == Z* ]]; then return 1; fi
    fi
    return 0
}

# kproc.parent PID — RESULT = PID's parent, from /proc/PID/ppid (Cygwin
# family), else field 4 of /proc/PID/stat (Linux). rc 1 and '': not known (no
# such process, no /proc).
kproc.parent() {   # PID
    local __kproc_s=''
    RESULT=''
    case ${1-} in ''|0*|*[!0123456789]*) return 1 ;; esac
    if [[ -r /proc/$1/ppid ]]; then { IFS= read -r -d '' __kproc_s < "/proc/$1/ppid"; } 2>/dev/null || :; fi
    __kproc_s=${__kproc_s%$'\n'}
    if [[ -z $__kproc_s && -r /proc/$1/stat ]]; then
        { IFS= read -r -d '' __kproc_s < "/proc/$1/stat"; } 2>/dev/null || :
        __kproc_s=${__kproc_s##*) }
        __kproc_s=${__kproc_s#* }
        __kproc_s=${__kproc_s%% *}
    fi
    case $__kproc_s in ''|*[!0123456789]*) return 1 ;; esac
    RESULT=$__kproc_s
}

# kproc.isChild PID — rc 0: PID's parent is this process (BASHPID: in a
# subshell the subshell, whose children they are); rc 1: another one, or no
# pid at all: never signal it; rc 3: not known (kproc.parent; gone, or no
# /proc). What 3 means is the caller's to say:
#   if kproc.isChild "$p" || (( $? == 3 )); then ... fi
kproc.isChild() {   # PID
    local RESULT=''
    case ${1-} in ''|0*|*[!0123456789]*) return 1 ;; esac
    if ! kproc.parent "$1"; then return 3; fi
    if [ "$RESULT" = "$BASHPID" ]; then return 0; fi
    return 1
}

# kproc.closeFds [KEEP...] — every fd but 0, 1, 2, each KEEP (any number of them;
# '' is none) and bash's own 255 is closed; 255 too when it is a terminal (an interactive shell keeps the
# terminal there). For a process of its own, first thing (a watchdog, a
# subshell before its exec): a pipe or a coproc's fd held there would never
# show its end to whoever reads it. The list from /proc/self/fd, else /dev/fd
# (a system whose /dev/fd knows 0, 1 and 2 only, FreeBSD without fdescfs:
# nothing is closed). No redirection around the exec: it would keep the old
# stderr in an fd of its own, and the number that the list's own folder had is
# still to come (exec does not complain about a closed one).
kproc.closeFds() {   # [KEEP...]
    local - __kproc_n __kproc_d=/proc/self/fd __kproc_k=' ' __kproc_s
    set +f
    if [[ ! -d $__kproc_d ]]; then __kproc_d=/dev/fd; fi
    if [[ ! -d $__kproc_d ]]; then return 0; fi
    for __kproc_s; do __kproc_k+="$__kproc_s "; done
    for __kproc_n in "$__kproc_d"/*; do
        __kproc_n=${__kproc_n##*/}
        if [[ -z $__kproc_n || $__kproc_n == *[!0123456789]* || $__kproc_n == [012] || $__kproc_k == *" $__kproc_n "* ]]; then continue; fi
        if [[ $__kproc_n == 255 && ! -t 255 ]]; then continue; fi
        exec {__kproc_n}<&- || :
    done
    return 0
}

# kproc.startTime PID — RESULT = field 22 of /proc/PID/stat (Linux, the Cygwin
# family): with the pid it names one process, for a pid is used again. On the
# Cygwin family each exec gives the pid a new one. rc 1 and '': not known.
kproc.startTime() {   # PID
    local __kproc_s='' __kproc_i
    RESULT=''
    case ${1-} in ''|0*|*[!0123456789]*) return 1 ;; esac
    { IFS= read -r -d '' __kproc_s < "/proc/$1/stat"; } 2>/dev/null || :
    # (after the name: field 3 first)
    __kproc_s=${__kproc_s##*) }
    for (( __kproc_i = 3; __kproc_i < 22; __kproc_i++ )); do
        if [[ $__kproc_s != *' '* ]]; then return 1; fi
        __kproc_s=${__kproc_s#* }
    done
    __kproc_s=${__kproc_s%%[!0123456789]*}
    if [[ -z $__kproc_s ]]; then return 1; fi
    RESULT=$__kproc_s
}

# kproc.findEnv [-l] [-s SIGNAL] ENTRY OUT BAD PID... — the PIDs whose
# environment has ENTRY, `NAME=VALUE`, are appended to the caller's array OUT,
# in the order given, each once. With -l the value of NAME is a list with `:`
# between its items, and VALUE (not empty, no `:` in it) is one of them. With
# -s each one gets SIGNAL (a name: STOP, SIGTERM) at once, from the process
# that found it, before the next one is read: what is stopped forks no more.
# The candidates are the caller's: a PID that must not get the signal (the
# caller's own above all) is not handed over.
#   rc 0 one was found; 1 none; 2 a malformed call (nothing read); 3 there is
#   no /proc/PID/environ here (macOS, FreeBSD)
# The environment is the one the program was started with; another user's is
# not readable, and counts as one without ENTRY.
#
# BAD: the name of an associative array of the caller's. On the Cygwin family
# (3.6) a read of /proc/PID/environ can end the process that reads: more than
# 1.5 MB of memory at the environment of a native Windows program (a php after
# some putenv) is a fatal error of the runtime, status 129, bash says Hangup,
# no trap runs. So a program from outside the folder of this bash (the
# runtime's own programs are there) is read by a child. The pid the child
# ended at joins BAD (value 1), a new child reads the rest; a pid in BAD is
# passed over, so a caller that looks again hands over the same array. (A child
# that ended for a reason of its own, a signal from outside, does the same to
# the pid it was at: that process is not looked at again.) All
# others are read by this process: no fork where there is no such program (a
# child's end is a signal, and a signal is what can end a bash of a loaded
# Cygwin). The child is a process substitution: it sets $!.
kproc.findEnv() {   # [-l] [-s SIGNAL] ENTRY OUT BAD PID...
    local - __kproc_e __kproc_n='' __kproc_s='' __kproc_l=0 __kproc_u='' __kproc_p __kproc_v __kproc_i __kproc_r=1
    local -a __kproc_a=() __kproc_c=() __kproc_z=()
    local -A __kproc_f=()
    set +eu
    while (( $# )); do
        if [ "$1" = -l ]; then __kproc_l=1; shift
        elif [ "$1" = -s ]; then
            __kproc_s=${2-}
            case $__kproc_s in ''|[0123456789]*|*[![:alnum:]]*) return 2 ;; esac
            kill -l "$__kproc_s" >/dev/null 2>&1 || return 2
            shift 2
        else break; fi
    done
    if (( $# < 3 )); then return 2; fi
    __kproc_e=$1
    if [[ $__kproc_e != ?*=* || $__kproc_e == =* ]]; then return 2; fi
    if (( __kproc_l )); then
        __kproc_n=${__kproc_e%%=*}= __kproc_v=${__kproc_e#*=}
        if [[ -z $__kproc_v || $__kproc_v == *:* ]]; then return 2; fi
    fi
    if ! kk._outName "$2" __kproc_ || ! kk._outName "$3" __kproc_ || [ "$2" = "$3" ]; then return 2; fi
    local -n __kproc_o=$2 __kproc_b=$3
    # (the attributes, by exact letters: nocasematch does not know a from A)
    __kproc_v=${__kproc_o@a}
    if [ "${__kproc_v#*[Ar]}" != "$__kproc_v" ]; then return 2; fi
    __kproc_v=${__kproc_b@a}
    if [ "${__kproc_v#*A}" = "$__kproc_v" ] || [ "${__kproc_v#*r}" != "$__kproc_v" ]; then return 2; fi
    shift 3
    if [[ ! -r /proc/$BASHPID/environ ]]; then return 3; fi
    # (exename: the Cygwin family only)
    if [[ -r /proc/$BASHPID/exename ]]; then
        { IFS= read -r -d '' __kproc_u < "/proc/$BASHPID/exename"; } 2>/dev/null
        __kproc_u=${__kproc_u%/*}/
    fi
    for __kproc_p; do
        case $__kproc_p in ''|0*|*[!0123456789]*) continue ;; esac
        if [[ -n ${__kproc_f[$__kproc_p]+x} || -n ${__kproc_b[$__kproc_p]+x} ]]; then continue; fi
        __kproc_f[$__kproc_p]=0
        __kproc_a+=("$__kproc_p")
        if [[ -n $__kproc_u ]]; then
            __kproc_v=''
            { IFS= read -r -d '' __kproc_v < "/proc/$__kproc_p/exename"; } 2>/dev/null
            # (gone, or `<defunct>`)
            if [[ $__kproc_v != /* ]]; then continue; fi
            if ! [ "${__kproc_v%/*}/" = "$__kproc_u" ]; then __kproc_c+=("$__kproc_p"); continue; fi
        fi
        if kproc._hasEnv "$__kproc_p"; then __kproc_f[$__kproc_p]=1 __kproc_r=0; fi
    done
    while (( ${#__kproc_c[@]} )); do
        __kproc_z=()
        mapfile -t __kproc_z < <(kproc._envChild "${__kproc_c[@]}" 2>/dev/null)
        __kproc_i=0 __kproc_p=''
        for __kproc_v in "${__kproc_z[@]}"; do
            # (what a DEBUG trap of the caller's prints there is none of the three)
            if [ "$__kproc_v" = end ]; then __kproc_p=end
            elif [[ -z ${__kproc_v#+} || ${__kproc_v#+} == *[!0123456789]* ]]; then continue
            elif [[ $__kproc_v == +* ]]; then __kproc_f[${__kproc_v#+}]=1 __kproc_r=0
            else __kproc_p=$__kproc_v __kproc_i=$(( __kproc_i + 1 )); fi
        done
        # (nothing at all: no child could be made)
        if [[ -z $__kproc_p || $__kproc_p == end ]]; then break; fi
        __kproc_b[$__kproc_p]=1
        __kproc_c=("${__kproc_c[@]:__kproc_i}")
    done
    for __kproc_p in "${__kproc_a[@]}"; do
        if [[ ${__kproc_f[$__kproc_p]} == 1 ]]; then __kproc_o+=("$__kproc_p"); fi
    done
    return "$__kproc_r"
}

# kproc._hasEnv PID — rc 0: PID's environment has kproc.findEnv's ENTRY
# (__kproc_e; with -l the item __kproc_e's value has, in the list behind
# __kproc_n, `NAME=`: dynamic scope); it has got SIGNAL (__kproc_s) then
kproc._hasEnv() {   # PID
    local __kproc_v __kproc_q __kproc_h=0
    local -a __kproc_x=()
    { mapfile -d '' -t __kproc_x < "/proc/$1/environ"; } 2>/dev/null || return 1
    for __kproc_v in "${__kproc_x[@]}"; do
        if [[ -z $__kproc_n ]]; then
            if [ "$__kproc_v" = "$__kproc_e" ]; then __kproc_h=1; break; fi
            continue
        fi
        __kproc_q=${__kproc_v#"$__kproc_n"}
        if ! [ "$__kproc_n$__kproc_q" = "$__kproc_v" ]; then continue; fi
        __kproc_q+=:
        while [[ -n $__kproc_q ]]; do
            if [ "$__kproc_n${__kproc_q%%:*}" = "$__kproc_e" ]; then __kproc_h=1; break 2; fi
            __kproc_q=${__kproc_q#*:}
        done
    done
    if (( ! __kproc_h )); then return 1; fi
    if [[ -n $__kproc_s ]]; then kill -s "$__kproc_s" "$1" 2>/dev/null; fi
    return 0
}

# kproc._envChild PID... — kproc.findEnv's child: a line `PID` before each
# read, `+PID` for one that has the entry, `end` at the end; without that, the
# last PID is the one that ended it
kproc._envChild() {   # PID...
    local __kproc_p
    trap - ERR DEBUG RETURN
    for __kproc_p; do
        printf '%s\n' "$__kproc_p"
        if kproc._hasEnv "$__kproc_p"; then printf '+%s\n' "$__kproc_p"; fi
    done
    printf 'end\n'
}

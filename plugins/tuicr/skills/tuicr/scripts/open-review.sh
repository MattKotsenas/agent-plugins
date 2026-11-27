#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'tuicr launcher: %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Usage: open-review.sh DIRECTORY [TUICR_ARGS...]
       open-review.sh {-h|--help}

Open tuicr to the right of the inherited Rex or tmux/psmux pane. Give the
new pane 65% of the split and leave focus where it is.

Pass any tuicr arguments unchanged; omit them for tuicr's default picker.
See tuicr --help for review options. Rex requires jq.

On success, print the new pane or block ID.
EOF
}

if [[ $# == 1 && ( $1 == --help || $1 == -h ) ]]; then
    usage
    exit 0
fi
if (( $# == 0 )); then
    usage >&2
    exit 1
fi

if [[ -n ${REX_BLOCK:-} && -n ${TMUX_PANE:-} ]]; then
    fail 'Both REX_BLOCK and TMUX_PANE are set. Ask which multiplexer to use.'
fi
if [[ -z ${REX_BLOCK:-} && -z ${TMUX_PANE:-} ]]; then
    fail 'No inherited REX_BLOCK or TMUX_PANE. Ask where to open the review.'
fi
cd -- "$1" >/dev/null || fail "Cannot open review directory: $1"
shift
directory=$(pwd -P)
rex=rex
case $(uname -s) in
    MINGW*|MSYS*|CYGWIN*)
        rex=rex.com
        tuicr=$(type -P tuicr.exe) || fail 'tuicr.exe is not on PATH.'
        directory=$(cygpath -aw "$directory")
        tuicr=$(cygpath -aw "$tuicr")
        tmux_command=("$tuicr")
        ;;
    *)
        tuicr=$(type -P tuicr) || fail 'tuicr is not on PATH.'
        # tmux sends a single command token through the shell. Use env to
        # preserve the executable path even when tuicr has no arguments.
        tmux_command=(env "$tuicr")
        ;;
esac

if [[ -n ${REX_BLOCK:-} ]]; then
    command -v "$rex" >/dev/null || fail "$rex is not on PATH."
    command -v jq >/dev/null || fail 'The Rex path requires jq to read the new block ID.'
    split=$("$rex" --autostart=false split -b "$REX_BLOCK" --split=right --ratio=65 \
        --focus=false --cwd "$directory" --shell=none --json -- "$tuicr" "$@")
    pane=$(jq -ser --arg anchor "$REX_BLOCK" '
        select(length == 1) | .[0].block_ids | arrays | select(length == 1) | .[0]
        | strings | select(startswith("block:") and . != $anchor)
    ' <<<"$split") || fail 'Rex did not report a new block ID. Check the review before retrying.'
    printf '%s\n' "$pane"
else
    pane=$(tmux split-window -t "$TMUX_PANE" -h -d -P -F '#{pane_id}' -l 65% \
        -c "$directory" -- "${tmux_command[@]}" "$@")
    if [[ ! $pane =~ ^%[0-9]+$ || $pane == "$TMUX_PANE" ]]; then
        [[ -z $pane ]] || printf '%s\n' "$pane" >&2
        fail 'tmux did not report a new pane ID. Check the review before retrying.'
    fi
    printf '%s\n' "$pane"
fi

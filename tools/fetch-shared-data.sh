#!/bin/sh
# Fills a shared game data folder on a Wings node, for servers that use the
# egg's "shared" game data source. Run on the node, as a user that can write
# the folder:
#
#     tools/fetch-shared-data.sh /srv/vcod-data uo cod4
#
# Each game goes in its own subfolder (/srv/vcod-data/uo, ...), from the same
# LinuxGSM archives and SHA-256 checks as the egg's installer. A game already
# present is skipped. Mount /srv/vcod-data read-only at /mnt/vcod.
# Needs curl, GNU tar, xz and sha256sum.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
. "$here/../src/gamedata.sh"

if [ $# -lt 2 ]; then
    echo "Usage: $0 <data folder> <game>... (games: cod uo cod2 cod4)" >&2
    exit 2
fi
root=$1
shift
for game in "$@"; do
    select_game "$game" || {
        echo "Unknown game '$game'. Use cod, uo, cod2 or cod4." >&2
        exit 2
    }
done

for game in "$@"; do
    select_game "$game"
    mkdir -p "$root/$game"
    stage=$(mktemp -d "$root/$game/.vcod-fetch.XXXXXX")
    trap 'rm -rf "$stage"' EXIT
    trap 'exit 1' HUP INT TERM
    fetch_game_data "$root/$game" "$stage"
    rm -rf "$stage"
    trap - EXIT
    missing=$(missing_files "$root/$game")
    if [ -n "$missing" ]; then
        echo "$title data in $root/$game is incomplete. Missing:$missing" >&2
        exit 1
    fi
    # Servers run as an unprivileged container user: everyone may read.
    chmod -R a+rX "$root/$game"
done
echo "Shared game data is ready in $root."

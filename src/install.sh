#!/bin/sh
set -eu

apk add --no-cache ca-certificates curl jq tar xz zstd >/dev/null

fail() {
    echo "$1" >&2
    exit 1
}

[ "$(uname -m)" = x86_64 ] || fail "vcod-server's Linux build runs on x86-64 nodes only."

mkdir -p /mnt/server
cd /mnt/server
stage=$(mktemp -d "$PWD/.vcod-install.XXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM

@GAMEDATA@

game=${VCOD_GAME:-cod}
select_game "$game" || fail "Unknown game '$game'. Use cod, uo, cod2 or cod4."

# vcod: the nightly build, checked against the digest GitHub publishes.
asset=vcod-linux-amd64.tar.zst
curl -fsSL -H 'Accept: application/vnd.github+json' -o "$stage/release.json" \
    https://api.github.com/repos/janost/vcod/releases/tags/nightly ||
    fail "Could not read vcod's nightly release from GitHub."
url=$(jq -r --arg n "$asset" '.assets[] | select(.name == $n) | .browser_download_url' "$stage/release.json")
digest=$(jq -r --arg n "$asset" '.assets[] | select(.name == $n) | .digest // empty' "$stage/release.json")
[ -n "$url" ] || fail "vcod's nightly release has no $asset."
case $digest in
    sha256:*) ;;
    *) fail "vcod's nightly release publishes no SHA-256 digest for $asset." ;;
esac
echo "Downloading vcod nightly..."
curl -fsSL -o "$stage/$asset" "$url"
(cd "$stage" && printf '%s  %s\n' "${digest#sha256:}" "$asset" | sha256sum -c -)
mkdir "$stage/vcod"
tar --zstd -xf "$stage/$asset" -C "$stage/vcod" --strip-components=1 --no-same-owner \
    --exclude='*/vcod'
chmod 755 "$stage/vcod/vcod-server"
cat >"$stage/vcod/start.sh" <<'START_SH'
@START_SH@
START_SH
chmod 755 "$stage/vcod/start.sh"
rm -rf vcod
mv "$stage/vcod" vcod
echo "Installed $(cat vcod/VERSION 2>/dev/null || echo "vcod nightly")."

# Game data. vcod replaces the game's executables only; it reads the stock
# paks of the game you own.
case ${GAME_FILES:-download} in
    download)
        fetch_game_data . "$stage"
        ;;
    manual)
        echo "Game data source is manual. Upload the game files from your own install."
        ;;
    shared)
        if [ -f .vcod-gamedata ]; then
            echo "Game data source is shared. Removing the game data an earlier install downloaded here."
            remove_game_data .
        fi
        echo "Game data source is shared: the server reads ${SHARED_DATA_DIR:-/mnt/vcod}/$game at startup."
        ;;
    *)
        fail "Unknown game data source '${GAME_FILES}'. Use download, manual or shared."
        ;;
esac

# server.cfg is written once and kept across reinstalls, unless it is still
# the one an earlier install wrote: then it is rewritten for this game.
cfg_marker=.vcod-servercfg
if [ -e server.cfg ] && [ -f "$cfg_marker" ] &&
    [ "$(sha256sum server.cfg | cut -d ' ' -f 1)" = "$(cat "$cfg_marker")" ]; then
    rm -f server.cfg
fi
if [ ! -e server.cfg ]; then
    # The starting map is last, so the first rotation moves to a new map.
    case $game in
        cod) rotation="map mp_harbor map mp_brecourt map mp_dawnville map mp_carentan" ;;
        uo) rotation="map mp_foy map mp_arnhem map mp_kursk map mp_cassino" ;;
        cod2) rotation="map mp_burgundy map mp_carentan map mp_dawnville map mp_toujane" ;;
        cod4) rotation="map mp_backlot map mp_strike map mp_crossfire map mp_crash" ;;
    esac
    cat >"$stage/server.cfg" <<CFG
// vcod-server settings for $title.
// The game, starting map, game type, player slots, bots and server name
// are in the panel's startup settings.
//
// Only 'set name "value"' lines are read. Each becomes a --set when the
// server starts, so restart after editing this file.

// Remote console. Leave blank to turn rcon off. CoD 1 and UO clients use
// 'rconPassword <password>', CoD2 and CoD4 clients 'rcon login <password>'.
set rconPassword ""

// Password to join. Leave blank for a public server.
set g_password ""

// Maps played after each match, in the running game type.
set sv_mapRotation "$rotation"

// Keep this many players in the game, filling with bots. 0 is off.
set vc_bot_minplayers "0"
CFG
    mv "$stage/server.cfg" server.cfg
    sha256sum server.cfg | cut -d ' ' -f 1 >"$cfg_marker"
fi

# vcod looks for lower-case main/; uploads from Windows installs often use Main/.
if [ ! -e main ] && [ -d Main ]; then
    ln -s Main main
fi

if [ "${GAME_FILES:-download}" != shared ]; then
    missing=$(missing_files .)
    if [ -n "$missing" ]; then
        echo "$title data is incomplete. Missing:$missing" >&2
        echo "Upload the game's data folders (main/, and uo/ or zone/ where the game has one) before starting." >&2
    fi
fi
echo "Installation complete."

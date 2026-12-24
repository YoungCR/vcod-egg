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

game=${VCOD_GAME:-cod}
lgsm=https://linuxgsm.download
case $game in
    cod)
        title="Call of Duty 1.5"
        data_url=$lgsm/CallOfDuty/cod-1.5b-linux-i386-linuxgsm-20261102.tar.xz
        data_sha=070ce9aa642d1599fb5e6f5da2198d2bef5932a24f57b8a4a0de496fa57c0bfd
        data_size="1.2 GB"
        set -- 'main/*.pk3'
        required="main/pak0.pk3"
        ;;
    uo)
        title="Call of Duty: United Offensive 1.51"
        data_url=$lgsm/CallOfDutyUnitedOffensive/coduo-1.51b-linux-i386-linuxgsm-20261102.tar.xz
        data_sha=138e3ee38c9f5fa2d05342657a6e6df474c67885ef677eaea9422043cf5e5f24
        data_size="2.1 GB"
        set -- 'main/*.pk3' 'uo/*.pk3'
        required="main/pak0.pk3 uo/pakuo00.pk3"
        ;;
    cod2)
        title="Call of Duty 2 1.3"
        data_url=$lgsm/CallOfDuty2/cod2-1.3-linux-i386-linuxgsm-20261101.tar.xz
        data_sha=4cebb34411f15afe70ea02b6e91b619876c8f72c3a17ba97b965859419d6fa07
        data_size="3.6 GB"
        set -- 'main/*.iwd'
        required="main/iw_00.iwd"
        ;;
    cod4)
        # LinuxGSM ships CoD4 as a CoD4x server. Only its stock 1.7 files are
        # kept: CoD4x's own iwds and patch zone are left out.
        title="Call of Duty 4 1.7"
        data_url=$lgsm/CallOfDuty4/cod4x-21.2-linux-i386-linuxgsm-20261102.tar.xz
        data_sha=58b13786d2373521923f7288264edccfbf2734679a15bff0f680195f0bfad88b
        data_size="3.1 GB"
        set -- 'main/iw_*.iwd' 'main/localized_*.iwd' 'zone/english/*.ff'
        required="main/iw_00.iwd zone/english/common_mp.ff"
        ;;
    *)
        fail "Unknown game '$game'. Use cod, uo, cod2 or cod4."
        ;;
esac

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
marker=.vcod-gamedata
case ${GAME_FILES:-download} in
    download)
        if [ "$(head -n 1 "$marker" 2>/dev/null || true)" = "$data_sha" ]; then
            echo "$title data from a previous install is present. Skipping the download."
        else
            echo "Downloading and extracting $title data ($data_size)..."
            mkdir "$stage/data"
            mkfifo "$stage/data.fifo"
            sha256sum <"$stage/data.fifo" >"$stage/data.sha256" &
            hash_pid=$!
            curl -fsSL "$data_url" | tee "$stage/data.fifo" |
                tar -xJ -C "$stage/data" --no-same-owner --no-same-permissions --wildcards "$@"
            wait "$hash_pid"
            [ "$(cut -d ' ' -f 1 "$stage/data.sha256")" = "$data_sha" ] ||
                fail "The game data archive failed its SHA-256 check. Nothing was installed."

            # Remove the files the previous download installed, so data from
            # another game is not left in main/.
            if [ -f "$marker" ]; then
                tail -n +2 "$marker" | while IFS= read -r file; do
                    case $file in
                        main/* | uo/* | zone/*) rm -f "./$file" ;;
                    esac
                done
            fi
            (cd "$stage/data" && find . -type f | sed 's#^\./##' | sort) >"$stage/files"
            while IFS= read -r file; do
                mkdir -p "$(dirname "$file")"
                mv -f "$stage/data/$file" "$file"
            done <"$stage/files"
            { printf '%s\n' "$data_sha"; cat "$stage/files"; } >"$marker"
            echo "Installed $title data."
        fi
        ;;
    manual)
        echo "Game data source is manual. Upload the game files from your own install."
        ;;
    *)
        fail "Unknown game data source '${GAME_FILES}'. Use download or manual."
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

missing=
for file in $required; do
    [ -e "$file" ] || missing="$missing $file"
done
if [ -n "$missing" ]; then
    echo "$title data is incomplete. Missing:$missing" >&2
    echo "Upload the game's data folders (main/, and uo/ or zone/ where the game has one) before starting." >&2
fi
echo "Installation complete."

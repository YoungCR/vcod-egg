#!/bin/bash
# Starts vcod-server from the panel's startup settings and server.cfg.
# Written by the egg's installer; reinstalling replaces it.
set -euo pipefail
cd /home/container

game=${VCOD_GAME:-cod}
case $game in
    cod) flags=(--game cod1 --mod-dir main --set ttycon=0) map=mp_carentan gametype=tdm ;;
    uo) flags=(--game cod1 --mod-dir uo --set ttycon=0) map=mp_cassino gametype=tdm ;;
    cod2) flags=(--game cod2) map=mp_toujane gametype=tdm ;;
    cod4) flags=(--game cod4) map=mp_crash gametype=war ;;
    *)
        echo "Unknown game '$game'. Use cod, uo, cod2 or cod4." >&2
        exit 1
        ;;
esac
map=${START_MAP:-$map}
gametype=${GAMETYPE:-$gametype}

# vcod looks for lower-case main/; uploads from Windows installs often use Main/.
if [[ ! -e main && -d Main ]]; then
    ln -s Main main
fi

case ${MASTER_LIST:-none} in
    none) ;;
    vcod) flags+=(--set dedicated=2) ;;
    all)
        case $game in
            cod) master=codmaster.activision.com ;;
            uo) master=coduomaster.activision.com ;;
            cod2) master=cod2master.activision.com ;;
            cod4) master=cod4master.activision.com ;;
        esac
        flags+=(--set dedicated=2 --set "sv_master2=$master")
        ;;
    *)
        echo "Unknown master server listing '${MASTER_LIST}'. Use none, vcod or all." >&2
        exit 1
        ;;
esac

# vcod-server cannot exec a config at startup, so each `set name value`
# line of server.cfg becomes a --set after the map. Those are applied again
# once the level has loaded, over what the game scripts set.
cfg_sets=()
if [[ -f server.cfg ]]; then
    set_re='^[[:space:]]*(set|seta|sets|setu)[[:space:]]+([A-Za-z0-9_]+)[[:space:]]*(.*)$'
    n=0
    while IFS= read -r line || [[ -n $line ]]; do
        n=$((n + 1))
        line=${line%$'\r'}
        [[ $line =~ ^[[:space:]]*(//|#|$) ]] && continue
        if [[ ! $line =~ $set_re ]]; then
            echo "server.cfg line $n ignored: only 'set name value' lines are read." >&2
            continue
        fi
        name=${BASH_REMATCH[2]}
        rest=${BASH_REMATCH[3]}
        if [[ $rest == \"* ]]; then
            rest=${rest#\"}
            value=${rest%%\"*}
        else
            value=${rest%%[[:space:]]//*}
            value=${value%"${value##*[![:space:]]}"}
        fi
        cfg_sets+=(--set "$name=$value")
    done <server.cfg
fi

server_args=(
    "$map"
    "${flags[@]}"
    --game-dir /home/container
    --port "${SERVER_PORT:-28960}"
    --max-clients "${MAX_PLAYERS:-20}"
    --hostname "${SERVER_NAME:-vcod}"
    --gametype "$gametype"
    --bots "${BOTS:-0}"
    --ban-file /home/container/ban.txt
    --nav-cache /home/container/navcache
    "${cfg_sets[@]}"
)
echo "Starting vcod-server for $game: map $map, game type $gametype, port ${SERVER_PORT:-28960}."
exec ./vcod/vcod-server "${server_args[@]}"

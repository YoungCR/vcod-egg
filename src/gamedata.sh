# Game data for each game vcod hosts: shared by src/install.sh (embedded by
# tools/build-egg.py) and tools/fetch-shared-data.sh (sourced). POSIX sh.
# Needs curl, GNU tar, xz, sha256sum and mkfifo.

# select_game GAME: sets title, data_url, data_sha, data_size, data_files
# (tar wildcards, space separated) and required. Returns 1 for an unknown game.
select_game() {
    lgsm=https://linuxgsm.download
    case $1 in
        cod)
            title="Call of Duty 1.5"
            data_url=$lgsm/CallOfDuty/cod-1.5b-linux-i386-linuxgsm-20261102.tar.xz
            data_sha=070ce9aa642d1599fb5e6f5da2198d2bef5932a24f57b8a4a0de496fa57c0bfd
            data_size="1.2 GB"
            data_files='main/*.pk3'
            required="main/pak0.pk3"
            ;;
        uo)
            title="Call of Duty: United Offensive 1.51"
            data_url=$lgsm/CallOfDutyUnitedOffensive/coduo-1.51b-linux-i386-linuxgsm-20261102.tar.xz
            data_sha=138e3ee38c9f5fa2d05342657a6e6df474c67885ef677eaea9422043cf5e5f24
            data_size="2.1 GB"
            data_files='main/*.pk3 uo/*.pk3'
            required="main/pak0.pk3 uo/pakuo00.pk3"
            ;;
        cod2)
            title="Call of Duty 2 1.3"
            data_url=$lgsm/CallOfDuty2/cod2-1.3-linux-i386-linuxgsm-20261101.tar.xz
            data_sha=4cebb34411f15afe70ea02b6e91b619876c8f72c3a17ba97b965859419d6fa07
            data_size="3.6 GB"
            data_files='main/*.iwd'
            required="main/iw_00.iwd"
            ;;
        cod4)
            # LinuxGSM ships CoD4 as a CoD4x server. Only its stock 1.7 files
            # are kept: CoD4x's own iwds and patch zone are left out.
            title="Call of Duty 4 1.7"
            data_url=$lgsm/CallOfDuty4/cod4x-21.2-linux-i386-linuxgsm-20261102.tar.xz
            data_sha=58b13786d2373521923f7288264edccfbf2734679a15bff0f680195f0bfad88b
            data_size="3.1 GB"
            data_files='main/iw_*.iwd main/localized_*.iwd zone/english/*.ff'
            required="main/iw_00.iwd zone/english/common_mp.ff"
            ;;
        *)
            return 1
            ;;
    esac
}

# missing_files DIR: prints the required files DIR lacks, space separated.
missing_files() {
    missing=
    for file in $required; do
        [ -e "$1/$file" ] || missing="$missing $file"
    done
    printf '%s' "$missing"
}

# remove_game_data DIR: deletes the files an earlier fetch_game_data put in
# DIR, and its marker. Uploaded and other files are kept.
remove_game_data() {
    [ -f "$1/.vcod-gamedata" ] || return 0
    tail -n +2 "$1/.vcod-gamedata" | while IFS= read -r file; do
        case $file in
            main/* | uo/* | zone/*) rm -f "$1/$file" ;;
        esac
    done
    rm -f "$1/.vcod-gamedata"
}

# fetch_game_data DIR STAGE: downloads the selected game's data into DIR,
# verified against data_sha, unless DIR already holds it. STAGE is an empty
# scratch directory on the same filesystem. Data from an earlier fetch of
# another game is removed first.
fetch_game_data() {
    dest=$1
    scratch=$2
    if [ "$(head -n 1 "$dest/.vcod-gamedata" 2>/dev/null || true)" = "$data_sha" ]; then
        echo "$title data is already present in $dest. Skipping the download."
        return 0
    fi
    echo "Downloading and extracting $title data ($data_size)..."
    mkdir "$scratch/data"
    mkfifo "$scratch/data.fifo"
    sha256sum <"$scratch/data.fifo" >"$scratch/data.sha256" &
    hash_pid=$!
    set -f
    # shellcheck disable=SC2086 # data_files is a list of tar wildcards.
    curl -fsSL "$data_url" | tee "$scratch/data.fifo" |
        tar -xJ -C "$scratch/data" --no-same-owner --no-same-permissions --wildcards $data_files
    set +f
    wait "$hash_pid"
    if [ "$(cut -d ' ' -f 1 "$scratch/data.sha256")" != "$data_sha" ]; then
        echo "The $title archive failed its SHA-256 check. Nothing was installed." >&2
        return 1
    fi
    remove_game_data "$dest"
    (cd "$scratch/data" && find . -type f | sed 's#^\./##' | sort) >"$scratch/files"
    while IFS= read -r file; do
        mkdir -p "$dest/$(dirname "$file")"
        mv -f "$scratch/data/$file" "$dest/$file"
    done <"$scratch/files"
    { printf '%s\n' "$data_sha"; cat "$scratch/files"; } >"$dest/.vcod-gamedata"
    echo "Installed $title data."
}

#!/bin/bash

# Follows https://plutonium.pw/docs/server/t6/setting-up-a-server/
# and the launch line in https://github.com/xerxes-at/T6ServerConfigs

GAME_DIRECTORY="${GAME_DIRECTORY:-/t6server/T6}"
PLUTONIUM_DIRECTORY="${PLUTONIUM_DIRECTORY:-/t6server/plutonium}"
IW4ADMIN_DIRECTORY="${IW4ADMIN_DIRECTORY:-/t6server/admin}"
DOWNLOAD_DIRECTORY="${DOWNLOAD_DIRECTORY:-/t6server/downloaded_files}"
STATUS_DIRECTORY="${STATUS_DIRECTORY:-/t6server/status}"
CONFIG_ZIP_URL="https://github.com/xerxes-at/T6ServerConfigs/archive/refs/heads/master.zip"

mkdir -p "$GAME_DIRECTORY" \
         "$PLUTONIUM_DIRECTORY" \
         "$IW4ADMIN_DIRECTORY" \
         "$DOWNLOAD_DIRECTORY" \
         "$STATUS_DIRECTORY"

################################################################################
#                             Game files                                       #
################################################################################

# The guide expects your own Black Ops II install. This image does not download it.
if [ ! -d "$GAME_DIRECTORY/zone" ]; then
    echo "No game files in $GAME_DIRECTORY (missing zone/)."
    echo "Copy your Black Ops II folder there before starting the container."
    echo "Guide: https://plutonium.pw/docs/server/t6/setting-up-a-server/"
    exit 1
fi

################################################################################
#                             Wine prefix                                      #
################################################################################

echo "Wine version:"
wine --version

if [ ! -d /root/.wine ]; then
    echo "Creating wine prefix..."
    WINEDLLOVERRIDES="mscoree=d;mshtml=d" xvfb-run -a wineboot -u
fi

APPDATA_LOCAL="/root/.wine/drive_c/users/root/AppData/Local"
if [ ! -d "$APPDATA_LOCAL" ]; then
    APPDATA_LOCAL=$(find /root/.wine/drive_c/users -type d -path '*/AppData/Local' | head -n 1)
fi
mkdir -p "$APPDATA_LOCAL" "$PLUTONIUM_DIRECTORY"
if [ -d "$APPDATA_LOCAL/Plutonium" ] && [ ! -L "$APPDATA_LOCAL/Plutonium" ]; then
    cp -a "$APPDATA_LOCAL/Plutonium/." "$PLUTONIUM_DIRECTORY/"
    rm -rf "$APPDATA_LOCAL/Plutonium"
fi
ln -sfn "$PLUTONIUM_DIRECTORY" "$APPDATA_LOCAL/Plutonium"

################################################################################
#                             Plutonium launcher                               #
################################################################################

echo "Updating Plutonium..."
bash /t6server/check_updater.sh
if [ ! -f "$PLUTONIUM_DIRECTORY/bin/plutonium-bootstrapper-win32.exe" ]; then
    echo "Plutonium bootstrapper is missing from $PLUTONIUM_DIRECTORY/bin."
    exit 1
fi

################################################################################
#                             T6 config files                                  #
################################################################################

# Guide: everything except localappdata goes in the game folder.
# localappdata/Plutonium goes in %LOCALAPPDATA%\Plutonium.
if [ -e "$STATUS_DIRECTORY/.sv_cfg_files_installed" ]; then
    echo "Server config files already installed."
else
    echo "Downloading T6 config files..."
    if ! wget "$CONFIG_ZIP_URL" -O "$DOWNLOAD_DIRECTORY/server_configs.zip" -q --show-progress; then
        echo "Failed to download T6 config files."
        exit 1
    fi

    rm -rf "$DOWNLOAD_DIRECTORY/server_configs"
    if ! unzip -o "$DOWNLOAD_DIRECTORY/server_configs.zip" -d "$DOWNLOAD_DIRECTORY/server_configs"; then
        echo "Failed to extract T6 config files."
        exit 1
    fi

    cfg_root=$(find "$DOWNLOAD_DIRECTORY/server_configs" -mindepth 1 -maxdepth 1 -type d -name 'T6ServerConfigs-*' | head -n 1)
    if [ -z "$cfg_root" ] || [ ! -d "$cfg_root/localappdata/Plutonium" ]; then
        echo "T6 config archive layout was not recognized."
        exit 1
    fi

    find "$cfg_root" -mindepth 1 -maxdepth 1 ! -name localappdata -exec cp -a {} "$GAME_DIRECTORY/" \;
    cp -a "$cfg_root/localappdata/Plutonium/." "$PLUTONIUM_DIRECTORY/"
    touch "$STATUS_DIRECTORY/.sv_cfg_files_installed"
    echo "T6 config files installed."
fi

################################################################################
#                             Server mode                                      #
################################################################################

if [ "$SERVER_MODE" = "Multiplayer" ]; then
    echo "Server mode is Multiplayer."
    SERVER_MODE_BIN="t6mp"
    CFG="dedicated.cfg"
else
    if [ "$SERVER_MODE" != "Zombie" ]; then
        echo "Invalid SERVER_MODE. Using Zombie."
    else
        echo "Server mode is Zombie."
    fi
    SERVER_MODE_BIN="t6zm"
    CFG="dedicated_zm.cfg"
fi

CFG_PATH="$PLUTONIUM_DIRECTORY/storage/t6/$CFG"
if [ ! -f "$CFG_PATH" ]; then
    echo "Config not found: $CFG_PATH"
    exit 1
fi

if [ "$LAN_MODE" != "true" ] && { [ -z "$SERVER_KEY" ] || [ "$SERVER_KEY" = "YOUR_KEY_HERE" ]; }; then
    echo "Set SERVER_KEY from https://platform.plutonium.pw/serverkeys"
    exit 1
fi

# Replace the first uncommented dvar line, or append it.
set_cfg_line() {
    local file="$1"
    local key="$2"
    local value="$3"
    local tmp
    tmp=$(mktemp)
    awk -v key="$key" -v value="$value" '
        $0 ~ "^" key "([[:space:]]|$)" {
            if (!done) {
                print key " " value
                done = 1
                next
            }
        }
        { print }
        END {
            if (!done) {
                print key " " value
            }
        }
    ' "$file" > "$tmp" && mv "$tmp" "$file"
}

if [ -n "$SERVER_MAX_CLIENTS" ] && [ ! -e "$STATUS_DIRECTORY/.server_config_file_max_clients_modified" ]; then
    echo "Setting sv_maxclients to $SERVER_MAX_CLIENTS"
    set_cfg_line "$CFG_PATH" "sv_maxclients" "$SERVER_MAX_CLIENTS"
    touch "$STATUS_DIRECTORY/.server_config_file_max_clients_modified"
fi

if [ -n "$SERVER_RCON_PASSWORD" ] && [ ! -e "$STATUS_DIRECTORY/.server_config_file_rcon_password_modified" ]; then
    echo "Setting rcon_password."
    set_cfg_line "$CFG_PATH" "rcon_password" "\"$SERVER_RCON_PASSWORD\""
    touch "$STATUS_DIRECTORY/.server_config_file_rcon_password_modified"
fi

if [ -n "$SERVER_PASSWORD" ] && [ ! -e "$STATUS_DIRECTORY/.server_config_file_password_modified" ]; then
    echo "Setting g_password."
    set_cfg_line "$CFG_PATH" "g_password" "\"$SERVER_PASSWORD\""
    touch "$STATUS_DIRECTORY/.server_config_file_password_modified"
fi

if [ -n "$SERVER_MAP_ROTATION" ] && [ ! -e "$STATUS_DIRECTORY/.server_config_file_zm_map_rotation_modified" ]; then
    echo "Setting sv_maprotation."
    if [[ "$SERVER_MAP_ROTATION" == sv_maprotation\ * ]]; then
        rotation_value="${SERVER_MAP_ROTATION#sv_maprotation }"
    else
        rotation_value="\"$SERVER_MAP_ROTATION\""
    fi
    set_cfg_line "$CFG_PATH" "sv_maprotation" "$rotation_value"
    touch "$STATUS_DIRECTORY/.server_config_file_zm_map_rotation_modified"
fi

# IW4MAdmin needs a unique g_log and g_logSync 2.
# https://plutonium.pw/docs/server/t6/setting-up-a-server/#5-optional-install-a-server-management-tool-iw4madmin
if [ ! -e "$STATUS_DIRECTORY/.server_config_file_log_modified" ]; then
    set_cfg_line "$CFG_PATH" "g_logSync" "2"
    if [ -n "$SERVER_LOG" ]; then
        set_cfg_line "$CFG_PATH" "g_log" "\"$SERVER_LOG\""
    fi
    touch "$STATUS_DIRECTORY/.server_config_file_log_modified"
fi

################################################################################
#                     Slim game folder (optional, section 4)                   #
################################################################################

if [ "$SLIM_GAME_FILES" = "true" ] && [ ! -e "$STATUS_DIRECTORY/.game_files_slimmed" ]; then
    echo "Removing players, sound, and video folders."
    rm -rf "$GAME_DIRECTORY/players" "$GAME_DIRECTORY/sound" "$GAME_DIRECTORY/video"

    if [ -d "$GAME_DIRECTORY/zone" ]; then
        echo "Keeping only zone/all and zone/english, and only mp/zm files."
        find "$GAME_DIRECTORY/zone" -mindepth 1 -maxdepth 1 -type d ! -name all ! -name english -exec rm -rf {} +
        for lang in all english; do
            lang_dir="$GAME_DIRECTORY/zone/$lang"
            if [ -d "$lang_dir" ]; then
                find "$lang_dir" -type f -name '*.ipak' -delete
                find "$lang_dir" -type f ! -iname '*mp*' ! -iname '*zm*' -delete
            fi
        done
    fi
    touch "$STATUS_DIRECTORY/.game_files_slimmed"
fi

################################################################################
#                             IW4MAdmin                                        #
################################################################################

if [ -e "$STATUS_DIRECTORY/.admin_files_extracted" ]; then
    echo "IW4MAdmin already installed."
else
    echo "Downloading IW4MAdmin..."
    asset_url=$(curl -fsSL https://api.github.com/repos/RaidMax/IW4M-Admin/releases/latest \
        | grep -oE 'https://[^"]+\.zip' \
        | grep -i 'IW4MAdmin' \
        | head -n 1)
    if [ -z "$asset_url" ]; then
        echo "Could not find an IW4MAdmin zip on the latest GitHub release."
        exit 1
    fi
    if ! wget -O "$DOWNLOAD_DIRECTORY/IW4MAdmin.zip" "$asset_url" -q --show-progress; then
        echo "Failed to download IW4MAdmin."
        exit 1
    fi
    if ! unzip -o "$DOWNLOAD_DIRECTORY/IW4MAdmin.zip" -d "$IW4ADMIN_DIRECTORY"; then
        echo "Failed to extract IW4MAdmin."
        exit 1
    fi
    touch "$STATUS_DIRECTORY/.admin_files_extracted"
fi

if [ ! -f "$IW4ADMIN_DIRECTORY/StartIW4MAdmin.sh" ]; then
    echo "StartIW4MAdmin.sh is missing."
    exit 1
fi
chmod +x "$IW4ADMIN_DIRECTORY/StartIW4MAdmin.sh"

################################################################################
#                             Launch                                           #
################################################################################

WINE_GAME_PATH=$(winepath -w "$GAME_DIRECTORY")

{
    echo '#!/bin/bash'
    printf 'cd %q || exit 1\n' "$PLUTONIUM_DIRECTORY"
    echo 'args=('
    printf '    bin/plutonium-bootstrapper-win32.exe\n'
    printf '    %q\n' "$SERVER_MODE_BIN" "$WINE_GAME_PATH"
    echo '    -dedicated'
    if [ "$LAN_MODE" = "true" ]; then
        echo '    -lan'
    fi
    printf '    +set key %q\n' "$SERVER_KEY"
    printf '    +set fs_game %q\n' "$SERVER_MOD"
    printf '    +set net_port %q\n' "$SERVER_PORT"
    printf '    +exec %q\n' "$CFG"
    echo '    +map_rotate'
    echo ')'
    cat << 'EOF'
while true; do
    echo "Starting: ${args[*]}"
    xvfb-run -a wine "${args[@]}"
    echo "Server stopped. Restarting in 5 seconds."
    sleep 5
done
EOF
} > /t6server/start-server.sh
chmod +x /t6server/start-server.sh

screen -wipe
screen -S plutonium-server -dm bash /t6server/start-server.sh
screen -S admin-panel -dm bash -c "cd \"$IW4ADMIN_DIRECTORY\" && ./StartIW4MAdmin.sh"

tail -f /dev/null

#!/bin/bash

methods=(setup generate_qbittorrent_config get_name get_port get_url get_config_path get_api_key get_category get_api_base_url healthcheck add_download_client add_root_folder add_application)
services=(qbittorrent prowlarr sonarr radarr lidarr bazarr jellyfin seerr)

method="$1"
if [[ -z "$method" || ! " ${methods[@]} " =~ " ${method} " ]]; then
    echo "Unknown method: $2"
    echo "Usage: $0 <method> <service>"
    echo "Available methods: ${methods[*]}"
    echo "Available services: ${services[*]}"
    exit 1
fi

service="$2"
if [[ -n "$service" && ! " ${services[*]} " =~ " ${service} " ]]; then
    echo "Unknown service: $1"
    echo "Usage: $0 <method> <service>"
    echo "Available methods: ${methods[*]}"
    echo "Available services: ${services[*]}"
    exit 1
fi

dir=$(realpath "$0" | sed 's|\(.*\)/.*|\1|')
cd $(dirname "$dir")

env_get() {
  sed -n "s/^$1=//p" .env | tail -n1 | sed -e 's/^["'\'']//' -e 's/["'\'']$//'
}

config_dir=$(env_get CONFIG_DIR); config_dir="${config_dir:-./config}"

get_name() {
    if [[ "$1" == "qbittorrent" ]]; then echo "qBittorrent"
    else echo "${1^}"  # capitalize first letter
    fi
}

get_port() {
    if [[ "$1" == "prowlarr" ]]; then echo ${PROWLARR_PORT:-9696}
    elif [[ "$1" == "sonarr" ]]; then echo ${SONARR_PORT:-8989}
    elif [[ "$1" == "radarr" ]]; then echo ${RADARR_PORT:-7878}
    elif [[ "$1" == "lidarr" ]]; then echo ${LIDARR_PORT:-8686}
    elif [[ "$1" == "bazarr" ]]; then echo ${BAZARR_PORT:-6767}
    elif [[ "$1" == "jellyfin" ]]; then echo ${JELLYFIN_PORT:-8096}
    elif [[ "$1" == "seerr" ]]; then echo ${SEERR_PORT:-5055}
    elif [[ "$1" == "qbittorrent" ]]; then echo ${QBT_WEBUI_PORT:-8080}
    else
        return 1
    fi
}

get_url() {
    local port
    port=$(get_port "$1") || return 1
    echo "http://localhost:$port"
}

get_config_path() {
    if [[ "$1" == "prowlarr" ]]; then echo "$config_dir/$1/config.xml"
    elif [[ "$1" == "sonarr" ]]; then echo "$config_dir/$1/config.xml"
    elif [[ "$1" == "radarr" ]]; then echo "$config_dir/$1/config.xml"
    elif [[ "$1" == "lidarr" ]]; then echo "$config_dir/$1/config.xml"
    elif [[ "$1" == "bazarr" ]]; then echo "$config_dir/$1/config/config.yaml"
    elif [[ "$1" == "seerr" ]]; then echo "$config_dir/$1/settings.json"
    elif [[ "$1" == "qbittorrent" ]]; then echo "$config_dir/$1/qBittorrent/qBittorrent.conf"
    else
        return 1
    fi
}

get_api_key() {
    local config_file
    config_file=$(get_config_path $1)
    if [[ "$1" == "prowlarr" ]]; then
        grep -oP '(?<=<ApiKey>)[^<]+(?=</ApiKey>)' $config_file
    elif [[ "$1" == "sonarr" ]]; then
        grep -oP '(?<=<ApiKey>)[^<]+(?=</ApiKey>)' $config_file
    elif [[ "$1" == "radarr" ]]; then
        grep -oP '(?<=<ApiKey>)[^<]+(?=</ApiKey>)' $config_file
    elif [[ "$1" == "lidarr" ]]; then
        grep -oP '(?<=<ApiKey>)[^<]+(?=</ApiKey>)' $config_file
    elif [[ "$1" == "bazarr" ]]; then
        grep -oP '(?<=apikey: )[^ ]+' $config_file
    elif [[ "$1" == "seerr" ]]; then
        grep -oP '(?<="apiKey": ")[^"]+' $config_file
    elif [[ "$1" == "qbittorrent" ]]; then
        grep -oP '(?<=APIKey=).*' $config_file
    else
        return 1
    fi
}

get_category() {
    if [[ "$1" == "sonarr" ]]; then echo tv
    elif [[ "$1" == "radarr" ]]; then echo movies
    elif [[ "$1" == "lidarr" ]]; then echo music
    else
        return 1
    fi
}

get_api_base_url() {
    local url
    url=$(get_url "$1") || return 1
    if [[ "$1" == "radarr" ]]; then echo "$url/api/v3"
    elif [[ "$1" == "sonarr" ]]; then echo "$url/api/v3"
    elif [[ "$1" == "lidarr" ]]; then echo "$url/api/v1"
    elif [[ "$1" == "prowlarr" ]]; then echo "$url/api/v1"
    else
        return 1
    fi
}

generate_qbittorrent_config() {
    local config_path api_key chars index
    config_path=$(get_config_path qbittorrent)
    mkdir -p $(dirname "$config_path")

    api_key="qbt_"
    chars="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
    for ((i = 0; i < 28; i++)); do
        index=$((RANDOM % ${#chars}))
        api_key+="${chars:index:1}"
    done
    
    set -o noclobber
    echo "\
[BitTorrent]
Session\DefaultSavePath=/data/torrents
Session\Interface=tun0
Session\InterfaceName=tun0
Session\TempPath=/data/torrents/incomplete
Session\TempPathEnabled=true

[WebUI]
APIKey=$api_key
LocalHostAuth=false" > "$config_path"
    set +o noclobber
}

add_download_client() {
    if [[ ! "$1" =~ ^(sonarr|radarr|lidarr)$ ]]; then
        return 1
    fi

    local base_url api_key category qbittorrent_api_key qbittorrent_port
    base_url=$(get_api_base_url "$1") || return 1
    api_key=$(get_api_key "$1") || return 1
    category=$(get_category "$1") || return 1

    qbittorrent_api_key=$(get_api_key qbittorrent) || return 1
    qbittorrent_port=$(get_port qbittorrent) || return 1
    
    echo "Adding qBittorrent as download client for $1..."
    curl --silent --fail-with-body \
        -X POST "$base_url/downloadclient?forceSave=true" \
        -H "X-Api-Key: $api_key" \
        -H "Content-Type: application/json" \
        -d '{
            "enable": true,
            "priority": 1,
            "name": "qBittorrent",
            "implementation": "QBittorrent",
            "configContract": "QBittorrentSettings",
            "fields": [
                {"name": "host", "value": "gluetun"},
                {"name": "port", "value": "'"$qbittorrent_port"'"},
                {"name": "apiKey", "value": "'"$qbittorrent_api_key"'"},
                {"name": "'"${category}Category"'", "value": "'"$category"'"}
            ]
        }'
}

add_root_folder() {
    if [[ ! "$1" =~ ^(sonarr|radarr|lidarr)$ ]]; then
        return 1
    fi

    local base_url api_key category root_folder
    base_url=$(get_api_base_url "$1") || return 1
    api_key=$(get_api_key "$1") || return 1
    category=$(get_category "$1") || return 1

    root_folder="/data/media/$category"

    echo "Adding root folder $root_folder to $1..."
    curl --silent --fail-with-body \
        -X POST "$base_url/rootfolder" \
        -H "X-Api-Key: $api_key" \
        -H "Content-Type: application/json" \
        -d '{
            "path": "'"$root_folder"'"
        }'
}

add_application() {
    if [[ ! "$1" =~ ^(sonarr|radarr|lidarr)$ ]]; then
        return 1
    fi

    local base_url api_key app_name
    base_api_url=$(get_api_base_url prowlarr) || return 1
    api_key=$(get_api_key prowlarr) || return 1

    prowlarr_port=$(get_port prowlarr) || return 1
    prowlarr_url="http://prowlarr:$prowlarr_port"
    app_port=$(get_port "$1") || return 1
    app_url="http://$1:$app_port"
    app_api_key=$(get_api_key "$1") || return 1

    echo "Adding $1 to Prowlarr..."
    curl --silent --fail-with-body \
        -X POST "$base_api_url/applications" \
        -H "X-Api-Key: $api_key" \
        -H "Content-Type: application/json" \
        -d '{
            "syncLevel": "fullSync",
            "name": "'"${1^}"'",
            "implementation": "'"${1^}"'",
            "configContract": "'"${1^}Settings"'",
            "fields": [
                {"name": "prowlarrUrl", "value": "'"$prowlarr_url"'"},
                {"name": "baseUrl", "value": "'"$app_url"'"},
                {"name": "apiKey", "value": "'"$app_api_key"'"}
            ]
        }'

}

healthcheck() {
    if [[ ! "$1" =~ ^(sonarr|radarr|lidarr|prowlarr)$ ]]; then
        return 1
    fi

    local base_url
    base_url=$(get_url "$1") || return 1

    echo "Waiting for $1..."
    curl -fsS -o /dev/null --retry 6 --retry-all-errors "$base_url/ping"
}

setup() {
    local profiles
    profiles=$(env_get COMPOSE_PROFILES)
    profiles="${profiles//,/ }"

    if [[ " $profiles " == *" sonarr "* ]]; then
        healthcheck sonarr || return 1
        add_download_client sonarr || return 1
        add_root_folder sonarr || return 1
    fi
    if [[ " $profiles " == *" radarr "* ]]; then
        healthcheck radarr || return 1
        add_download_client radarr || return 1
        add_root_folder radarr || return 1
    fi
    if [[ " $profiles " == *" lidarr "* ]]; then
        healthcheck lidarr || return 1
        add_download_client lidarr || return 1
        add_root_folder lidarr || return 1
    fi

    if [[ " $profiles " == *" prowlarr "* ]]; then
        healthcheck prowlarr || return 1
        if [[ " $profiles " == *" sonarr "* ]]; then
            add_application sonarr || return 1
        fi
        if [[ " $profiles " == *" radarr "* ]]; then
            add_application radarr || return 1
        fi
        if [[ " $profiles " == *" lidarr "* ]]; then
            add_application lidarr || return 1
        fi
    fi

    echo "Setup complete. Configured qBittorrent as download client \
for Sonarr, Radarr, Lidarr (if activated), added them as applications \
in Prowlarr and set their root folders."
    echo "You still have to set up your indexers in Prowlarr, add Sonarr and Radarr \
in Bazarr and configure Jellyfin and Seerr to your liking. See the README for details."
}

"$method" "$service"
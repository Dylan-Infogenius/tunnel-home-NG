#!/usr/bin/env bash
# Home-NG Tunneling : monte le tunnel WireGuard, le surveille et le reconnecte.
# - à l'arrêt de l'add-on (SIGTERM), l'interface est retirée proprement de l'hôte ;
# - si plus aucun handshake n'est reçu pendant HANDSHAKE_TIMEOUT secondes,
#   le tunnel est démonté, l'enregistrement relancé puis le tunnel remonté.
set -u

DATA_DIR="${DATA_DIR:-/data}"
WG_DIR="${WG_DIR:-/etc/wireguard}"
INSTALL_SCRIPT="${INSTALL_SCRIPT:-/install.sh}"
IFACE="wg0"
WG_CONF="$WG_DIR/$IFACE.conf"

CONFIG_PATH="$DATA_DIR/options.json"
PRIVATE_KEY_FILE="$DATA_DIR/client_private.key"
SERVER_PUBLIC_KEY_FILE="$DATA_DIR/server_public.key"
DATA_FILE="$DATA_DIR/data.json"

log() { echo "$(date '+%d/%m/%y %H:%M:%S') $*"; }
opt() { jq -r --arg k "$1" '.[$k] // empty' "$CONFIG_PATH" 2>/dev/null; }
field() { jq -r --arg f "$1" '.[$f] // empty' "$DATA_FILE" 2>/dev/null; }

CHECK_INTERVAL=$(opt check_interval); CHECK_INTERVAL=${CHECK_INTERVAL:-30}
HANDSHAKE_TIMEOUT=$(opt handshake_timeout); HANDSHAKE_TIMEOUT=${HANDSHAKE_TIMEOUT:-300}

SLEEP_PID=""
TUNNEL_OK=0

iface_exists() { ip link show "$IFACE" >/dev/null 2>&1; }

config_valid() {
    [ -s "$PRIVATE_KEY_FILE" ] && [ -s "$SERVER_PUBLIC_KEY_FILE" ] && [ -s "$DATA_FILE" ] || return 1
    local f
    for f in endpoint network client_ip; do
        [ -n "$(field "$f")" ] || return 1
    done
}

tunnel_down() {
    iface_exists || return 0
    log "Fermeture du tunnel $IFACE..."
    if [ -f "$WG_CONF" ]; then
        wg-quick down "$WG_CONF" >/dev/null 2>&1 || ip link del "$IFACE" 2>/dev/null
    else
        ip link del "$IFACE" 2>/dev/null
    fi
}

tunnel_up() {
    config_valid || { log "Erreur : configuration du tunnel absente ou incomplète."; return 1; }
    local client_ip address
    client_ip=$(field client_ip)
    # Compatibilité : l'API renvoie une IP seule (préfixe /30 par défaut) ; on accepte aussi IP/préfixe
    case "$client_ip" in
        */*) address="$client_ip" ;;
        *)   address="$client_ip/$(jq -r '.prefix // 30' "$DATA_FILE")" ;;
    esac
    mkdir -p "$WG_DIR"
    (
        umask 077
        cat > "$WG_CONF" <<EOF
[Interface]
PrivateKey = $(cat "$PRIVATE_KEY_FILE")
Address = $address

[Peer]
PublicKey = $(cat "$SERVER_PUBLIC_KEY_FILE")
Endpoint = $(field endpoint)
AllowedIPs = $(field network)
PersistentKeepalive = 25
EOF
    )
    if ! wg-quick up "$WG_CONF"; then
        log "Erreur : impossible de monter le tunnel."
        ip link del "$IFACE" 2>/dev/null
        return 1
    fi
    UP_SINCE=$(date +%s)
    TUNNEL_OK=0
    log "Tunnel $IFACE monté ($address -> $(field endpoint)), en attente du premier handshake..."
}

register() {
    if "$INSTALL_SCRIPT"; then
        return 0
    fi
    if config_valid; then
        log "Avertissement : enregistrement impossible, utilisation de la dernière configuration connue."
        return 0
    fi
    return 1
}

reconnect() {
    log "Reconnexion : $1"
    tunnel_down
    register && tunnel_up
}

# Âge en secondes du dernier handshake, ou -1 s'il n'y en a jamais eu
handshake_age() {
    local hs
    hs=$(wg show "$IFACE" latest-handshakes 2>/dev/null | awk '{print $2}' | sort -n | tail -1)
    if [ -z "$hs" ] || [ "$hs" = "0" ]; then
        echo -1
    else
        echo $(( $(date +%s) - hs ))
    fi
}

shutdown() {
    log "Arrêt de l'add-on demandé."
    [ -n "$SLEEP_PID" ] && kill "$SLEEP_PID" 2>/dev/null
    tunnel_down
    log "Tunnel fermé, arrêt."
    exit 0
}
trap shutdown TERM INT

log "Démarrage de l'add-on (vérification toutes les ${CHECK_INTERVAL}s, timeout handshake ${HANDSHAKE_TIMEOUT}s)."

# Nettoyage d'une interface laissée par une exécution précédente (host_network : elle vit sur l'hôte)
tunnel_down

if ! register; then
    log "Erreur : aucune configuration utilisable. Arrêt de l'add-on."
    exit 1
fi
UP_SINCE=$(date +%s)
tunnel_up || log "Nouvelle tentative dans ${CHECK_INTERVAL}s."

while true; do
    # sleep en arrière-plan + wait : le trap SIGTERM est traité immédiatement
    sleep "$CHECK_INTERVAL" &
    SLEEP_PID=$!
    wait "$SLEEP_PID"
    SLEEP_PID=""

    if ! iface_exists; then
        reconnect "interface $IFACE absente"
        continue
    fi

    age=$(handshake_age)
    uptime=$(( $(date +%s) - UP_SINCE ))
    # Après un (re)montage, on laisse HANDSHAKE_TIMEOUT secondes au tunnel pour s'établir
    # (évite aussi de boucler en reconnexion rapide si le serveur est injoignable)
    if [ "$uptime" -lt "$HANDSHAKE_TIMEOUT" ] && [ "$TUNNEL_OK" -eq 0 ] && { [ "$age" -lt 0 ] || [ "$age" -ge "$HANDSHAKE_TIMEOUT" ]; }; then
        continue
    fi
    if [ "$age" -lt 0 ]; then
        reconnect "aucun handshake depuis ${HANDSHAKE_TIMEOUT}s"
    elif [ "$age" -ge "$HANDSHAKE_TIMEOUT" ]; then
        TUNNEL_OK=0
        reconnect "dernier handshake il y a ${age}s"
    elif [ "$TUNNEL_OK" -eq 0 ]; then
        TUNNEL_OK=1
        log "Tunnel connecté (handshake il y a ${age}s)."
    fi
done

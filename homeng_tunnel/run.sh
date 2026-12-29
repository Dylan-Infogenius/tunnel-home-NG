#!/usr/bin/env bash

umask 077

INTERFACE=wg0
WG_CONFIG="/etc/wireguard/$INTERFACE.conf"
PRIVATE_KEY_FILE=/data/client_private.key
PUBLIC_KEY_FILE=/data/client_public.key
DATA_FILE=/data/data.json
RETRY_DELAY=30

log() { echo "$(date '+%d/%m/%y %H:%M:%S') $*"; }

# Attente interruptible par un signal d'arrêt
pause() {
    sleep "$1" &
    wait $!
}

# Une tentative auprès de l'API. Voir install.sh pour les codes de retour.
register() {
    /install.sh &
    wait $!
}

own_interface() {
    [ "$(wg show "$INTERFACE" public-key 2> /dev/null)" = "$(cat "$PUBLIC_KEY_FILE" 2> /dev/null)" ]
}

stop() {
    log "Arrêt de l'application..."
    if ip link show "$INTERFACE" > /dev/null 2>&1 && own_interface; then
        ip link delete dev "$INTERFACE"
    fi
    exit 0
}
trap stop TERM INT

# Démarre (ou redémarre) le tunnel, en réessayant jusqu'à réussir
start_tunnel() {
    ACTIVE_CONFIG=$(cat "$DATA_FILE")
    SERVER_PUBLIC_KEY=$(jq --raw-output '.server_public_key' "$DATA_FILE")
    ENDPOINT=$(jq --raw-output '.endpoint' "$DATA_FILE")

    mkdir -p /etc/wireguard
    cat <<EOF > "$WG_CONFIG"
[Interface]
PrivateKey = $(cat "$PRIVATE_KEY_FILE")
Address = $(jq --raw-output '.client_ip' "$DATA_FILE")/30

[Peer]
PublicKey = $SERVER_PUBLIC_KEY
Endpoint = $ENDPOINT
AllowedIPs = $(jq --raw-output '.network' "$DATA_FILE")
PersistentKeepalive = 25
EOF

    # L'interface vit dans le réseau de l'hôte : elle survit à un arrêt brutal
    # du conteneur. On ne supprime que la nôtre, reconnue à sa clé publique.
    if ip link show "$INTERFACE" > /dev/null 2>&1; then
        if ! own_interface; then
            log "Erreur : une autre interface $INTERFACE existe déjà sur l'hôte."
            log "Si l'application vient d'être réinstallée, redémarrez l'hôte."
            exit 1
        fi
        log "Suppression de l'ancienne interface $INTERFACE..."
        ip link delete dev "$INTERFACE"
    fi

    log "Démarrage du tunnel..."
    until wg-quick up "$INTERFACE"; do
        log "Impossible de démarrer le tunnel, nouvel essai dans $RETRY_DELAY s."
        pause "$RETRY_DELAY"
    done
    STATE=""
}

log "Récupération de la configuration..."
while true; do
    register
    RESULT=$?
    case "$RESULT" in
        0) break ;;
        2)
            log "Démarrage avec la dernière configuration connue, les essais continuent."
            break
            ;;
        3) exit 1 ;;
    esac
    log "Nouvel essai dans $RETRY_DELAY s."
    pause "$RETRY_DELAY"
done

start_tunnel

# Surveiller la connexion. WireGuard renouvelle son handshake toutes les deux
# minutes environ : au-delà de trois minutes, le tunnel est coupé.
while true; do
    pause "$RETRY_DELAY"

    # Démarré sur une ancienne configuration : insister jusqu'à avoir la vraie
    if [ "$RESULT" -ne 0 ]; then
        register
        RESULT=$?
        if [ "$RESULT" -ne 0 ]; then
            log "Nouvel essai dans $RETRY_DELAY s."
        elif [ "$(cat "$DATA_FILE")" != "$ACTIVE_CONFIG" ]; then
            log "La configuration a changé, redémarrage du tunnel."
            start_tunnel
            continue
        fi
    fi

    HANDSHAKE=$(wg show "$INTERFACE" latest-handshakes | cut -f2)
    if [ $(($(date +%s) - ${HANDSHAKE:-0})) -lt 180 ]; then
        [ "$STATE" = up ] || log "Tunnel connecté."
        STATE=up
    else
        [ "$STATE" = down ] || log "Pas de réponse du serveur VPN $ENDPOINT, nouvelles tentatives en cours..."
        STATE=down
        # WireGuard ne résout le nom DNS qu'une fois : le refaire au cas où
        # l'adresse IP du serveur aurait changé.
        wg set "$INTERFACE" peer "$SERVER_PUBLIC_KEY" endpoint "$ENDPOINT" 2> /dev/null
    fi
done

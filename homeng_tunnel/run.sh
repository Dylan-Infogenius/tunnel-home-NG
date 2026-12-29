#!/usr/bin/env bash

umask 077

INTERFACE=wg0
WG_CONFIG="/etc/wireguard/$INTERFACE.conf"
PRIVATE_KEY_FILE=/data/client_private.key
PUBLIC_KEY_FILE=/data/client_public.key
DATA_FILE=/data/data.json

log() { echo "$(date '+%d/%m/%y %H:%M:%S') $*"; }

log "Récupération de la configuration..."
if ! /install.sh; then
    log "Erreur lors de la configuration. Arrêt de l'application."
    exit 1
fi

SERVER_PUBLIC_KEY=$(jq --raw-output '.server_public_key' "$DATA_FILE")
ENDPOINT=$(jq --raw-output '.endpoint' "$DATA_FILE")
NETWORK=$(jq --raw-output '.network' "$DATA_FILE")
CLIENT_IP=$(jq --raw-output '.client_ip' "$DATA_FILE")

mkdir -p /etc/wireguard
cat <<EOF > "$WG_CONFIG"
[Interface]
PrivateKey = $(cat "$PRIVATE_KEY_FILE")
Address = $CLIENT_IP/30

[Peer]
PublicKey = $SERVER_PUBLIC_KEY
Endpoint = $ENDPOINT
AllowedIPs = $NETWORK
PersistentKeepalive = 25
EOF

# L'interface vit dans le réseau de l'hôte : elle survit à un arrêt brutal du
# conteneur. On ne supprime que la nôtre, reconnue à sa clé publique.
if ip link show "$INTERFACE" > /dev/null 2>&1; then
    if [ "$(wg show "$INTERFACE" public-key 2> /dev/null)" != "$(cat "$PUBLIC_KEY_FILE")" ]; then
        log "Erreur : une autre interface $INTERFACE existe déjà sur l'hôte."
        log "Si l'application vient d'être réinstallée, redémarrez l'hôte."
        exit 1
    fi
    log "Suppression de l'ancienne interface $INTERFACE..."
    ip link delete dev "$INTERFACE"
fi

stop() {
    log "Arrêt du tunnel..."
    wg-quick down "$INTERFACE"
    exit 0
}
trap stop TERM INT

log "Démarrage du tunnel..."
if ! wg-quick up "$INTERFACE"; then
    log "Erreur : impossible de démarrer le tunnel."
    exit 1
fi

# Surveiller la connexion. WireGuard renouvelle son handshake toutes les deux
# minutes environ : au-delà de trois minutes, le tunnel est coupé.
STATE=""
while true; do
    sleep 15 &
    wait $!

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

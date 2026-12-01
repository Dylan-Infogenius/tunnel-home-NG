#!/usr/bin/env bash
# Enregistre le client auprès de l'API Home-NG et récupère la configuration du tunnel.
# Code retour : 0 si la configuration a été (re)écrite, 1 sinon.
# En cas d'échec, les fichiers déjà présents dans /data ne sont PAS modifiés.
set -u
umask 077

DATA_DIR="${DATA_DIR:-/data}"
CONFIG_PATH="$DATA_DIR/options.json"
API_URL="${API_URL:-https://vpn01.home-ng.app/api/register}"

PRIVATE_KEY_FILE="$DATA_DIR/client_private.key"
PUBLIC_KEY_FILE="$DATA_DIR/client_public.key"
SERVER_PUBLIC_KEY_FILE="$DATA_DIR/server_public.key"
DATA_FILE="$DATA_DIR/data.json"

log() { echo "$(date '+%d/%m/%y %H:%M:%S') $*"; }

API_KEY=$(jq -r '.api_key // empty' "$CONFIG_PATH" 2>/dev/null)
if [ -z "$API_KEY" ]; then
    log "Erreur : une API key est requise (onglet Configuration de l'add-on)."
    exit 1
fi

# Clés du client : générées une seule fois puis conservées
if [ ! -s "$PRIVATE_KEY_FILE" ] || [ ! -s "$PUBLIC_KEY_FILE" ]; then
    log "Génération des clés WireGuard du client..."
    wg genkey > "$PRIVATE_KEY_FILE.tmp" || { log "Erreur : génération de clé impossible."; exit 1; }
    wg pubkey < "$PRIVATE_KEY_FILE.tmp" > "$PUBLIC_KEY_FILE.tmp" || { log "Erreur : calcul de la clé publique impossible."; exit 1; }
    mv "$PRIVATE_KEY_FILE.tmp" "$PRIVATE_KEY_FILE"
    mv "$PUBLIC_KEY_FILE.tmp" "$PUBLIC_KEY_FILE"
fi
chmod 600 "$PRIVATE_KEY_FILE"
CLIENT_PUBLIC_KEY=$(cat "$PUBLIC_KEY_FILE")

log "Enregistrement auprès de l'API Home-NG..."
PAYLOAD=$(jq -cn --arg k "$CLIENT_PUBLIC_KEY" '{public_key: $k}')
# -f : un code HTTP >= 400 (clé invalide, erreur serveur...) est bien traité comme un échec
if ! RESPONSE=$(curl -sS -f --max-time 20 --retry 3 --retry-delay 5 \
        -X POST "$API_URL" \
        -H "Authorization: Bearer $API_KEY" \
        -H "Content-Type: application/json" \
        -d "$PAYLOAD"); then
    log "Erreur : échec de la requête vers l'API (réseau ou code HTTP d'erreur)."
    exit 1
fi

# Tous les champs nécessaires doivent être présents (jq renvoie "null" sans le // empty)
for field in server_public_key endpoint network client_ip; do
    value=$(jq -r --arg f "$field" '.[$f] // empty' <<<"$RESPONSE" 2>/dev/null)
    if [ -z "$value" ]; then
        log "Erreur : réponse de l'API invalide (champ '$field' manquant)."
        exit 1
    fi
done

# Écriture atomique : une réponse incomplète n'écrase jamais une configuration valide
jq -r '.server_public_key' <<<"$RESPONSE" > "$SERVER_PUBLIC_KEY_FILE.tmp"
printf '%s\n' "$RESPONSE" > "$DATA_FILE.tmp"
mv "$SERVER_PUBLIC_KEY_FILE.tmp" "$SERVER_PUBLIC_KEY_FILE"
mv "$DATA_FILE.tmp" "$DATA_FILE"

log "Enregistrement OK : IP tunnel $(jq -r '.client_ip' "$DATA_FILE"), endpoint $(jq -r '.endpoint' "$DATA_FILE")."
exit 0

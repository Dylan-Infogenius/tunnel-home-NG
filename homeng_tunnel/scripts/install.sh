#!/usr/bin/env bash
# Enregistre la clé publique du client auprès de l'API et sauvegarde la
# configuration du tunnel dans /data/data.json. Fait une seule tentative :
# c'est run.sh qui recommence jusqu'à réussir.
#
# Codes de sortie :
#   0 : configuration reçue
#   1 : échec, à réessayer
#   2 : échec, à réessayer, mais la dernière configuration est utilisable
#   3 : API key absente, inutile de réessayer

# Les fichiers créés ici ne doivent être lisibles que par root
umask 077

API_URL="${API_URL:-https://vpn01.home-ng.app/api/register}"
CONFIG_PATH=/data/options.json
PRIVATE_KEY_FILE=/data/client_private.key
PUBLIC_KEY_FILE=/data/client_public.key
DATA_FILE=/data/data.json
RESPONSE_FILE=/tmp/response.json

log() { echo "$(date '+%d/%m/%y %H:%M:%S') $*"; }

# Vérifie que la configuration est complète et que chaque champ a le format
# attendu, car ces valeurs sont recopiées dans la configuration wg-quick.
valid_config() {
    jq -e '
        (.server_public_key | test("\\A[A-Za-z0-9+/]{43}=\\z")) and
        (.endpoint | test("\\A[A-Za-z0-9.-]+:[0-9]+\\z")) and
        (.network | test("\\A[0-9./, ]+\\z")) and
        (.client_ip | test("\\A[0-9.]+\\z"))
    ' "$1" > /dev/null 2>&1
}

# API injoignable : on repart de la dernière configuration connue
use_saved_config() {
    if valid_config "$DATA_FILE"; then
        exit 2
    fi
    exit 1
}

API_KEY=$(jq --raw-output '.api_key // empty' "$CONFIG_PATH")
if [ -z "$API_KEY" ]; then
    log "Erreur : Une API key est requise pour communiquer avec l'API."
    exit 3
fi

if [ ! -s "$PRIVATE_KEY_FILE" ]; then
    log "Génération des clés WireGuard pour le client..."
    wg genkey > "$PRIVATE_KEY_FILE" || exit 1
fi
# Les anciennes versions créaient ce fichier lisible par tous
chmod 600 "$PRIVATE_KEY_FILE"
if ! CLIENT_PUBLIC_KEY=$(wg pubkey < "$PRIVATE_KEY_FILE"); then
    log "Erreur : clé privée invalide dans $PRIVATE_KEY_FILE."
    exit 1
fi
echo "$CLIENT_PUBLIC_KEY" > "$PUBLIC_KEY_FILE"
log "Clé publique du client : $CLIENT_PUBLIC_KEY"

log "Envoi de la clé publique au serveur..."
if ! HTTP_CODE=$(curl -sS -o "$RESPONSE_FILE" -w '%{http_code}' \
    --connect-timeout 10 --max-time 20 \
    -X POST "$API_URL" \
    -H "Authorization: Bearer $API_KEY" \
    -H "Content-Type: application/json" \
    -d "{\"public_key\": \"$CLIENT_PUBLIC_KEY\"}"); then
    log "Impossible de communiquer avec l'API."
    use_saved_config
fi

case "$HTTP_CODE" in
    200) ;;
    401|403)
        log "Erreur : API key refusée par le serveur (HTTP $HTTP_CODE)."
        exit 1
        ;;
    *)
        log "L'API a répondu HTTP $HTTP_CODE."
        use_saved_config
        ;;
esac

if ! valid_config "$RESPONSE_FILE"; then
    log "Réponse de l'API invalide."
    use_saved_config
fi

mv "$RESPONSE_FILE" "$DATA_FILE" || exit 1
log "Configuration du tunnel enregistrée."

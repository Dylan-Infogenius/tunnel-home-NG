FROM alpine:3.24

# Installer WireGuard et dépendances
RUN apk add --no-cache wireguard-tools bash jq curl

# Copier les scripts
COPY run.sh /run.sh
COPY scripts/install.sh /install.sh
RUN chmod +x /run.sh /install.sh

CMD [ "/run.sh" ]

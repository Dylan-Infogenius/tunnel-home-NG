FROM alpine:3.20

# WireGuard (wg, wg-quick), iproute2 (ip link / route complets), jq, curl
RUN apk add --no-cache bash curl iproute2 jq wireguard-tools

COPY run.sh /run.sh
COPY scripts/install.sh /install.sh
RUN chmod +x /run.sh /install.sh

CMD [ "/run.sh" ]

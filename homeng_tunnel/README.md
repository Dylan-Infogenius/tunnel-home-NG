# Home Assistant Add-on : Home-NG Tunneling

![aarch64][aarch64-shield] ![amd64][amd64-shield] ![armhf][armhf-shield] ![armv7][armv7-shield] ![i386][i386-shield]

Accès distant à Home Assistant via le reverse proxy Home-NG, **sans ouvrir de port** chez vous.

## Fonctionnement

1. Au démarrage, l'add-on génère une paire de clés WireGuard (une seule fois, conservée dans `/data`).
2. Il s'enregistre auprès de l'API Home-NG avec votre clé d'API et récupère la configuration du tunnel.
3. Il monte un tunnel WireGuard sortant vers Home-NG ; le reverse proxy Home-NG joint Home Assistant par ce tunnel.
4. Le tunnel est surveillé en continu : sans handshake pendant `handshake_timeout` secondes, il est fermé puis rétabli automatiquement. Si l'API est momentanément injoignable, la dernière configuration connue est réutilisée.
5. À l'arrêt de l'add-on, le tunnel est fermé proprement.

## Installation

1. Ajouter le dépôt `https://github.com/Dylan-Infogenius/tunnel-home-NG` dans la boutique des modules complémentaires.
2. Installer **Home-NG Tunneling**.
3. Renseigner la clé d'API fournie par Home-NG, puis **Démarrer**.

## Configuration

```yaml
api_key: "votre-cle-api"
check_interval: 30      # secondes entre deux vérifications du tunnel (10-3600)
handshake_timeout: 300  # secondes sans handshake avant reconnexion (60-3600)
```

## Prérequis côté Home Assistant

Pour que Home Assistant accepte les requêtes du reverse proxy, autoriser le proxy dans `configuration.yaml` :

```yaml
http:
  use_x_forwarded_for: true
  trusted_proxies:
    - 10.0.0.0/8   # à adapter au réseau du tunnel communiqué par Home-NG
```

[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
[armhf-shield]: https://img.shields.io/badge/armhf-yes-green.svg
[armv7-shield]: https://img.shields.io/badge/armv7-yes-green.svg
[i386-shield]: https://img.shields.io/badge/i386-yes-green.svg

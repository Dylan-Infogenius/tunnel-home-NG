# Home Assistant App: Home-NG Tunneling

![Supports aarch64 Architecture][aarch64-shield] ![Supports amd64 Architecture][amd64-shield]

Connecte Home Assistant au VPN Home-NG via un tunnel WireGuard.

## Fonctionnement

Au démarrage, l'application génère une paire de clés WireGuard (la première fois seulement), envoie la clé publique à l'API Home-NG et reçoit la configuration du tunnel. La clé privée ne quitte jamais votre machine.

## Installation

1. Dans Home Assistant, ouvrez **Paramètres** -> **Applications** (**Modules complémentaires** avant la version 2026.2), puis la boutique, et ajoutez ce dépôt : `https://github.com/Dylan-Infogenius/tunnel-home-NG`
2. Actualisez la page.
3. Installez « Home-NG Tunneling ».
4. Renseignez votre API key dans l'onglet **Configuration**, puis démarrez l'application.

## Configuration

```yaml
api_key: "votre-api-key"
```

| Option | Description |
| --- | --- |
| `api_key` | Clé fournie par Home-NG (obligatoire). |

## Dépannage

En cas d'échec, l'application réessaie toutes les 30 secondes jusqu'à réussir. Consultez son journal :

- **API key refusée** : vérifiez la valeur de `api_key`.
- **Pas de réponse du serveur VPN** : la clé publique affichée dans le journal n'est peut-être pas encore autorisée sur le serveur, ou le port UDP est bloqué.

[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg

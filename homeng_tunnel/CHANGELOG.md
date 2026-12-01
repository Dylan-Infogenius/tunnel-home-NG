# Changelog

## 0.0.28

- Surveillance du tunnel : reconnexion automatique quand plus aucun handshake n'est reçu.
- Fermeture propre du tunnel à l'arrêt de l'add-on (plus d'interface `wg0` orpheline sur l'hôte).
- L'enregistrement n'écrase plus une configuration valide en cas d'échec de l'API ; la dernière configuration connue est réutilisée.
- Détection correcte des erreurs HTTP de l'API et des réponses incomplètes.
- Clé privée et configuration WireGuard en droits 600 ; la réponse de l'API n'est plus affichée en entier dans les logs.
- Clé d'API masquée dans l'interface ; nouvelles options `check_interval` et `handshake_timeout`.
- Suppression des permissions inutilisées (API Supervisor/Home Assistant, ingress).
- Image de base Alpine 3.20.

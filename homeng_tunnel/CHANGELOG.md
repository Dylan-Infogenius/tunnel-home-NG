# Changelog

## 0.1.0

- Image de base Alpine 3.24 (la 3.18 n'est plus maintenue).
- Architectures 32 bits (armhf, armv7, i386) retirées : Home Assistant ne les prend plus en charge.
- Permissions inutilisées retirées (API Supervisor et Home Assistant, ingress, stdin).
- L'API key est masquée dans l'interface.
- Les erreurs de l'API (clé refusée, réponse invalide) sont détectées et affichées.
- Si l'API est injoignable, la dernière configuration connue est utilisée.
- Le tunnel est fermé proprement à l'arrêt et recréé au redémarrage.
- L'état de la connexion est affiché dans le journal et l'adresse du serveur est de nouveau résolue en cas de coupure.
- La clé privée n'est plus lisible que par root.

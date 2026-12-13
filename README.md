![CI](https://github.com/AmonKm/Stack-monitoring/actions/workflows/check.yml/badge.svg)
![Prometheus](https://img.shields.io/badge/Prometheus-v3.13.7-e6522c)
![Loki](https://img.shields.io/badge/Loki-3.7.11-f5a623)
![Alloy](https://img.shields.io/badge/Alloy-v1.22.0-f5a623)
![Grafana](https://img.shields.io/badge/Grafana-13.3.3-F46800)
 
# Stack Monitoring
 
Stack de supervision Prometheus, Loki, Alloy et Grafana, déployée avec Docker Compose.
Elle collecte les métriques (node_exporter) et les logs syslog d'une infrastructure Linux et d'un pare-feu pfSense.
 
Projet né d'une SAE (groupe 6.2), refondu en v2 pour être plus simple à déployer et à maintenir.
 
## Fonctionnement
Un schéma de meilleure qualité sera bientôt visible ici.
```
VMs + pfSense ── syslog UDP 514 ──▶ rsyslog (hôte) ──▶ /var/log/syslog-remote/<host>/
                                                              │
                                                        Alloy (lit les fichiers)
                                                              ▼
VMs + pfSense ◀── scrape :9100 ── Prometheus            Loki (stockage local)
                                        └──────▶ Grafana ◀────┘
```
 
* **Prometheus** récupère les métriques des node_exporter et évalue les alertes.
* **rsyslog** (sur l'hôte) reçoit les logs et les range dans un dossier par machine.
* **Alloy** lit ces fichiers, extrait quelques labels et les envoie à Loki.
* **Loki** stocke les logs sur disque.
* **Grafana** affiche les dashboards, provisionnés automatiquement.
 
## Prérequis
 
Sur la VM monitoring (testé sous Debian 13) :
 
* Docker avec le plugin Compose, et `make`
* rsyslog
* node_exporter (`apt install prometheus-node-exporter`)
 
## Installation
 
```bash
git clone https://github.com/AmonKm/Stack-monitoring.git
cd Stack-monitoring
 
cp .env.example .env
nano .env                  # GF_ADMIN_PASSWORD obligatoire, PFSENSE_HOSTNAME à adapter
 
sudo mkdir -p /var/log/syslog-remote
sudo cp docs/rsyslog.conf /etc/rsyslog.d/00-stack-monitoring.conf
sudo systemctl restart rsyslog
 
make up                    # vérifie les configs puis lance la stack
```
 
Grafana est ensuite disponible sur `http://<IP_VM_MONITORING>:3000` (utilisateur `admin`).
 
### Si un pare-feu est actif (ufw)
 
Les conteneurs utilisent le réseau `172.18.0.0/16`, fixé dans le compose. Il faut autoriser Prometheus à joindre le node_exporter de l'hôte, et les machines supervisées à envoyer leurs logs :
 
```bash
sudo ufw allow from 172.18.0.0/16 to any port 9100 proto tcp
sudo ufw allow from <RÉSEAU_SUPERVISÉ> to any port 514 proto udp
```
 
## Ajouter une machine à superviser
 
Sur la machine :
 
```bash
sudo apt install -y prometheus-node-exporter
echo '*.* @<IP_VM_MONITORING>:514' | sudo tee /etc/rsyslog.d/90-forward.conf
sudo systemctl restart rsyslog
```
 
Sur la VM monitoring :
 
1. Ajouter son IP dans `prometheus/targets/si.yml` (pris en compte en 30 secondes, sans redémarrage).
2. Ajouter un bloc `loki.source.file` pour son dossier dans `alloy/config.alloy`, puis `docker compose restart alloy`.
 
Pour pfSense : **Status > System Logs > Settings**, activer le remote logging vers `<IP_VM_MONITORING>:514` (Firewall Events et System Events, format RFC 5424), et cocher **Log** sur au moins une règle de pare-feu.
 
## Commandes utiles
 
* `make check` valide toutes les configs (compose, Prometheus, Loki, Alloy). C'est aussi ce que lance la CI.
* `make up` et `make down` démarrent et arrêtent la stack.
* `make reload` recharge la config Prometheus à chaud.
 
## Accès
 
Seul Grafana est exposé sur le réseau. Les autres services écoutent uniquement en local :
 
* Grafana : `0.0.0.0:3000`
* Prometheus : `127.0.0.1:9090`
* Loki : `127.0.0.1:3100`
* Alloy (interface et graphe des composants) : `127.0.0.1:12345`
 
Pour ouvrir une interface locale depuis un autre poste : `ssh -L 12345:localhost:12345 user@vm-monitoring`.
 
## Dashboards et alertes
 
Quatre dashboards sont fournis : pfSense Firewall, DHCP et Mail, Système, Cybersécurité. Certains sont en cours de refonte...
 
Alertes Prometheus : machine injoignable, CPU élevé, RAM critique, disque presque plein, et les équivalents pour le pare-feu.
 
## Dépannage
 
* **Pas de logs pfSense** : vérifier le nom du dossier créé avec `ls /var/log/syslog-remote/`. Il doit correspondre exactement à `PFSENSE_HOSTNAME`.
* **Erreur `empty ring` au démarrage de Loki** : normal pendant une trentaine de secondes.
* **Une cible Prometheus en timeout** : c'est presque toujours le pare-feu (voir plus haut).
* **Tester la chaîne de logs sans pfSense** : envoyer une fausse ligne filterlog vers l'IP de la VM.
 
```bash
echo "<134>1 $(date -u +%FT%TZ) pfSense.home.arpa filterlog 1 - - 5,,,1000000103,em0,match,block,in,4,0x0,,64,0,0,DF,6,tcp,60,1.2.3.4,10.0.0.5,51234,22,0" \
  | nc -u -w1 <IP_VM_MONITORING> 514
```
 
## Nouveautés de la v2
 
* Promtail (en fin de vie) remplacé par Grafana Alloy.
* MinIO retiré : Loki stocke ses données en local, ce qui supprime l'erreur `NoSuchBucket`.
* Labels allégés : les IP et les ports sont extraits au moment de la requête dans Grafana.
* Correction des règles d'alerte (labels perdus dans la recording rule CPU).
* Makefile et CI GitHub Actions pour valider les configs.

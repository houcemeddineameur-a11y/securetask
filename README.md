# SecureTask API : projet final DevSecOps

SecureTask est une **API REST sécurisée de gestion de tâches** (Spring Boot 4.2, Java 21). Chaque utilisateur crée un compte, se connecte et obtient un jeton **JWT**, puis gère ses propres tâches. Un administrateur a accès à des statistiques globales.

> 📘 **Beginner? / Débutant ?** English: [BEGINNER_GUIDE.md](BEGINNER_GUIDE.md). Français : commencez par le [guide pas à pas](GUIDE_DEBUTANT.md) : notions, installation, comptes et secrets, explication détaillée des 11 jobs, supervision, dépannage et questions d'oral.

Le projet applique, sur une nouvelle application, toute la démarche DevSecOps vue en TP :

| Pratique | Outil | Où |
|---|---|---|
| Qualité de la pipeline et du Dockerfile | **actionlint**, **Hadolint** | job `lint` |
| Détection de secrets | **Gitleaks** | job `secrets-scan` |
| Tests, couverture minimale, SBOM | JUnit 5, MockMvc, **JaCoCo** (Coverage Gate), **CycloneDX** | job `build-test` |
| Analyse statique (SAST) | **SonarCloud** (Quality Gate) + **CodeQL** | jobs `sonarcloud`, `codeql` |
| Analyse des dépendances (SCA) | **OWASP Dependency-Check** | job `dependency-check` |
| Licences et nouvelles dépendances (PR) | **Dependency Review** | job `dependency-review` |
| Image : démarrage, configuration, CVE | smoke test + **Trivy** (config + image) | job `docker-scan` |
| Test dynamique (DAST) authentifié | **OWASP ZAP** | job `dast` |
| Chaîne d'approvisionnement | SBOM + provenance SLSA + signature **Cosign** | job `publish` |
| Récapitulatif | tableau de tous les contrôles | job `summary` |
| Mises à jour automatiques | **Dependabot** | `.github/dependabot.yml` |
| Conteneurisation durcie | Docker multi-étapes, non-root | `Dockerfile`, `docker-compose.yml` |
| Supervision et alertes | **Prometheus + Grafana** | `monitoring/` |

---

## 1. Fonctionnalités

- **Authentification JWT** : inscription, connexion, jeton signé HS256 valable 15 min (émetteur et expiration vérifiés).
- **Rôles** `USER` / `ADMIN` : les routes `/api/admin/**` sont réservées aux administrateurs.
- **CRUD des tâches** : titre, description, statut (`TODO`, `IN_PROGRESS`, `DONE`), priorité, échéance, indicateur « en retard ».
- **Recherche et pagination** : filtre par statut, recherche dans le titre, taille de page limitée à 100.
- **Validation des entrées** : politique de mot de passe (12 caractères minimum, majuscule, minuscule, chiffre), format du nom d'utilisateur et de l'email, longueurs maximales.
- **Protection contre la force brute** : un compte est bloqué 15 min après 5 échecs de connexion (HTTP 429 + `Retry-After`).
- **Anti-IDOR** : un utilisateur ne voit que ses tâches. La tâche d'un autre renvoie 404.
- **Erreurs propres** au format RFC 7807, sans stack trace ni détail technique.
- **En-têtes de sécurité** : CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy, HSTS (en HTTPS).
- **Métriques métier et sécurité** : connexions réussies et échouées, comptes bloqués, inscriptions, tâches créées.
- **Documentation OpenAPI** (Swagger UI), aussi utilisée par OWASP ZAP.

### Endpoints

| Méthode | URL | Accès | Rôle |
|---|---|---|---|
| POST | `/api/auth/register` | public | Créer un compte |
| POST | `/api/auth/login` | public | Obtenir un JWT |
| GET | `/api/users/me` | connecté | Mon profil |
| GET | `/api/tasks?status=&search=&page=&size=` | connecté | Lister mes tâches |
| POST | `/api/tasks` | connecté | Créer une tâche |
| GET | `/api/tasks/{id}` | connecté | Détail |
| PUT | `/api/tasks/{id}` | connecté | Modifier |
| PATCH | `/api/tasks/{id}/status` | connecté | Changer le statut |
| DELETE | `/api/tasks/{id}` | connecté | Supprimer |
| GET | `/api/admin/users` | ADMIN | Liste des utilisateurs |
| GET | `/api/admin/stats` | ADMIN | Statistiques |
| GET | `/swagger-ui.html` | public | Documentation interactive |
| GET | `/actuator/health`, `/actuator/prometheus` | public (port 8081 en prod) | Supervision |

---

## 2. Structure du projet

```
securetask/
├── .github/
│   ├── workflows/devsecops.yml      # pipeline CI/CD sécurisée (11 jobs)
│   └── dependabot.yml
├── .zap/rules.tsv                   # règles OWASP ZAP (FAIL / WARN / IGNORE)
├── .gitleaks.toml                   # configuration Gitleaks
├── .hadolint.yaml                   # configuration Hadolint
├── .trivyignore                     # exceptions Trivy justifiées (vide par défaut)
├── monitoring/
│   ├── prometheus/prometheus.yml    # cibles collectées
│   ├── prometheus/alert-rules.yml   # alertes (API down, force brute, 5xx...)
│   └── grafana/                     # datasource + dashboard provisionnés automatiquement
├── scripts/demo.sh                  # démonstration de l'API + génération de trafic
├── src/main/java/com/example/securetask/
│   ├── auth/      # inscription, connexion, JWT, anti force brute
│   ├── task/      # entité, service, contrôleur des tâches
│   ├── user/      # utilisateurs, rôles, endpoints admin
│   ├── config/    # Spring Security, JWT, OpenAPI
│   ├── metrics/   # métriques Micrometer personnalisées
│   └── common/    # gestion centralisée des erreurs
├── src/main/resources/
│   ├── application.yml              # profils dev (H2) et prod (PostgreSQL)
│   └── db/migration/V1__init_schema.sql   # migration Flyway
├── src/test/...                     # 25 tests (unitaires + intégration)
├── Dockerfile                       # multi-étapes, non-root
├── docker-compose.yml               # API + PostgreSQL + Prometheus + Grafana
├── .env.example                     # modèle des variables secrètes
└── dependency-check-suppressions.xml
```

---

## 3. Lancer le projet en local

### Prérequis

- Java 21 et Maven 3.9 (ou l'IDE VS Code / IntelliJ)
- Docker Desktop (pour la pile complète)
- Git

### Option A : mode développement (sans Docker)

Base H2 en mémoire, aucune configuration nécessaire :

```bash
mvn spring-boot:run
```

- API : http://localhost:8080
- Swagger UI : http://localhost:8080/swagger-ui.html

> En dev, si `JWT_SECRET` n'est pas défini, une clé aléatoire est générée au démarrage (un avertissement s'affiche). Aucun secret n'est écrit dans le code.

Lancer les tests :

```bash
mvn verify          # 25 tests + Coverage Gate + rapport target/site/jacoco/index.html + SBOM
```

### Option B : pile complète avec Docker Compose

```bash
# 1. Créer le fichier de secrets local (ignoré par Git)
cp .env.example .env

# 2. Remplacer toutes les valeurs "change-me" dans .env
#    Pour générer un secret :  openssl rand -base64 48
#    (sous Windows sans openssl : utiliser Git Bash, qui l'inclut)

# 3. Construire et démarrer
docker compose up -d --build

# 4. Vérifier que tout est "healthy"
docker compose ps
```

| Service | URL | Remarque |
|---|---|---|
| API | http://localhost:8080 | profil `prod`, PostgreSQL |
| Swagger UI | http://localhost:8080/swagger-ui.html | |
| Prometheus | http://localhost:9090 | Status → Targets : `securetask` doit être **UP** |
| Grafana | http://localhost:3000 | identifiants : `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` du `.env` |

Le dashboard **SecureTask - DevSecOps** (dossier *SecureTask*) et la source de données Prometheus sont **créés automatiquement** (provisioning) : il n'y a rien à importer à la main.

### Générer du trafic et tester la sécurité

```bash
./scripts/demo.sh
```

Le script inscrit un utilisateur, se connecte, crée des tâches, vérifie les refus 401 et 403, simule une **attaque par force brute** (5 échecs puis 429) et génère 30 s de trafic. Les panneaux Sécurité du dashboard Grafana montrent alors les échecs de connexion et le compte bloqué, et l'alerte `AccountLockouts` apparaît dans Prometheus → Alerts.

Exemple manuel avec curl :

```bash
curl -X POST http://localhost:8080/api/auth/register -H "Content-Type: application/json" \
  -d '{"username":"aymen","email":"aymen@example.com","password":"MonMotDePasse2026"}'

curl -X POST http://localhost:8080/api/auth/login -H "Content-Type: application/json" \
  -d '{"username":"aymen","password":"MonMotDePasse2026"}'
# => {"accessToken":"eyJ...","tokenType":"Bearer","expiresIn":900}

curl http://localhost:8080/api/tasks -H "Authorization: Bearer eyJ..."
```

Arrêter la pile : `docker compose down` (ajouter `-v` pour supprimer aussi les données).

---

## 4. Ce que vous devez faire vous-même (étape par étape)

Ces étapes demandent vos comptes personnels : elles ne peuvent pas être faites à votre place.

### Étape 1 : créer le dépôt GitHub

1. Sur GitHub : **New repository** → nom `securetask` → **Public** (recommandé : SonarCloud gratuit et onglet Security disponible) → ne cochez pas « Add README ».
2. Dans le dossier du projet :
   ```bash
   git init
   git add .
   git commit -m "Initial commit - SecureTask DevSecOps"
   git branch -M main
   git remote add origin https://github.com/<votre-compte>/securetask.git
   git push -u origin main
   ```
   Vérifiez avec `git status` que le fichier `.env` n'est **pas** suivi (il est dans `.gitignore`).

Le premier push lance la pipeline. Les jobs SonarCloud, Dependency-Check et publish échoueront tant que les secrets ci-dessous ne sont pas créés : c'est normal.

### Étape 2 : SonarCloud

1. Connectez-vous sur https://sonarcloud.io avec GitHub.
2. **+ → Analyze new project** → choisissez votre organisation, puis le dépôt `securetask` → **Set Up**.
3. Notez la **Organization Key** et la **Project Key** (Information du projet).
4. **Désactivez l'analyse automatique** : *Administration → Analysis Method → Automatic Analysis : OFF*. Sinon, l'analyse de la pipeline est refusée, car deux analyses ne peuvent pas tourner en même temps.
5. Créez un jeton : *My Account → Security → Generate Token*. Copiez-le.

### Étape 3 : clé API NVD (pour OWASP Dependency-Check)

1. Demandez une clé gratuite sur https://nvd.nist.gov/developers/request-an-api-key.
2. Validez le lien reçu par email et copiez la clé.

> Sans clé, le premier téléchargement de la base de vulnérabilités peut prendre plus d'une heure. Avec la clé, comptez quelques minutes. La base est ensuite mise en cache.

### Étape 4 : Docker Hub

1. Sur https://hub.docker.com : *Account settings → Personal access tokens → Generate new token*, avec la permission **Read & Write**.
2. Copiez le jeton.

### Étape 5 : ajouter les secrets GitHub

Dans le dépôt : **Settings → Secrets and variables → Actions → New repository secret** :

| Nom | Valeur |
|---|---|
| `SONAR_TOKEN` | jeton SonarCloud (étape 2.5) |
| `SONAR_ORGANIZATION` | Organization Key SonarCloud |
| `SONAR_PROJECT_KEY` | Project Key SonarCloud |
| `NVD_API_KEY` | clé NVD (étape 3) |
| `DOCKERHUB_USERNAME` | votre nom d'utilisateur Docker Hub |
| `DOCKERHUB_TOKEN` | jeton Docker Hub (étape 4) |

`GITHUB_TOKEN` est fourni automatiquement par GitHub : ne le créez pas.

### Étape 6 : relancer et vérifier la pipeline

1. Onglet **Actions** → *DevSecOps Pipeline* → **Run workflow** (ou faites un nouveau commit).
2. Vérifiez que les jobs passent au vert. Sur un push vers `main`, 10 jobs tournent. `dependency-review` ne tourne que sur une pull request : il apparaît alors *skipped*, ce qui est normal.
3. Lisez le **Summary** de l'exécution : tableau récapitulatif, résultats des tests, couverture, résumé ZAP, image signée.
4. Téléchargez les rapports en bas de la page (**Artifacts**) : `test-reports`, `sbom-cyclonedx`, `gitleaks-report`, `dependency-check-report`, `trivy-report`, `zap-report`.
5. Résultats complémentaires :
   - SonarCloud : Quality Gate, bugs, vulnérabilités, security hotspots, couverture ;
   - onglet **Security → Code scanning** du dépôt (dépôt public) : alertes CodeQL, Trivy et Dependency-Check.
6. Sur Docker Hub, l'image `<votre-compte>/securetask` apparaît avec les tags `latest` et le SHA du commit. Vérifiez la signature (voir section 5.3).
7. Pour voir le job `dependency-review` : créez une branche, modifiez un fichier, ouvrez une **pull request** vers `main`. Toute la pipeline sauf `publish` tourne sur la PR.

### Étape 7 (recommandée) : protéger la branche main

*Settings → Branches → Add branch ruleset* : exigez une pull request et le succès des jobs de la pipeline avant toute fusion. Activez aussi *Settings → Code security → Dependabot alerts / security updates* et *Secret scanning*.

### Étape 8 : captures pour le compte rendu

Faites les captures indiquées dans le compte rendu (graphe de la pipeline, Summary, SonarCloud, onglet Security, rapports Trivy, Dependency-Check et ZAP, Docker Hub, Prometheus Targets et Alerts, dashboard Grafana après `demo.sh`).

### En cas d'échec d'un job

| Job en échec | Cause probable | Que faire |
|---|---|---|
| `sonarcloud` : *You are running CI analysis while Automatic Analysis is enabled* | analyse automatique active | SonarCloud → Administration → Analysis Method → OFF |
| `sonarcloud` : *Project not found* / 401 | secrets Sonar faux | vérifier `SONAR_ORGANIZATION`, `SONAR_PROJECT_KEY`, `SONAR_TOKEN` |
| `secrets-scan` : *missing gitleaks license* | dépôt d'une **organisation** GitHub | créer une licence gratuite sur gitleaks.io et l'ajouter en secret `GITLEAKS_LICENSE` (inutile pour un compte personnel) |
| `dependency-check` très long ou erreur 403 NVD | clé NVD absente ou pas encore activée | ajouter `NVD_API_KEY`, attendre l'activation de la clé et relancer |
| `dependency-check` : *CVSS score ≥ 7* | nouvelle CVE dans une dépendance | mettre à jour la dépendance (souvent via la PR Dependabot). Si c'est un faux positif, l'ajouter, justifié, dans `dependency-check-suppressions.xml` |
| `docker-scan` (Trivy) : CVE HIGH/CRITICAL | nouvelle CVE corrigée dans une version plus récente | relancer (l'image de base est mise à jour), ou monter la version de Spring Boot. Exception justifiée : `.trivyignore` |
| `publish` : *unauthorized* | jeton Docker Hub faux ou en lecture seule | recréer `DOCKERHUB_TOKEN` en Read & Write |

---

## 5. La pipeline expliquée étape par étape

Fichier : `.github/workflows/devsecops.yml`. Elle se lance à chaque push et à chaque pull request vers `main`, ou à la main (*Run workflow*).

```
 lint ──────────┐
 secrets-scan ──┤
 build-test ────┼──> codeql
                ├──> sonarcloud
                ├──> dependency-check
                └──> docker-scan ──> dast
                                       │
 (PR) dependency-review                ▼
                    publish (main uniquement, si tout est vert)
                                       │
                                    summary
```

Les jobs sans dépendance tournent **en parallèle**. Le plus lent est Dependency-Check, et la pipeline complète prend 10 à 15 minutes. L'image n'est publiée que si **tous** les contrôles sont verts.

### 5.1 Les jobs un par un

| # | Job | Outil | Ce qu'il fait | Pourquoi c'est utile | Il bloque si... |
|---|---|---|---|---|---|
| 1 | `lint` | actionlint, Hadolint | vérifie la syntaxe du workflow (expressions, scripts shell via shellcheck) et les bonnes pratiques du Dockerfile | une erreur de pipeline est trouvée avant d'attendre 10 min. Un Dockerfile mal écrit donne une image fragile ou dangereuse | erreur de syntaxe, erreur Hadolint |
| 2 | `secrets-scan` | Gitleaks | parcourt **tout l'historique Git** à la recherche de mots de passe, clés et jetons | un secret supprimé dans un commit récent reste lisible dans l'historique | un secret est trouvé |
| 3 | `build-test` | Maven, JUnit, JaCoCo, CycloneDX | compile, lance les 25 tests, mesure la couverture et génère le **SBOM** | aucune régression ne passe. Le SBOM est l'inventaire exact des composants livrés | test en échec, ou couverture < 80 % des lignes / 60 % des branches (**Coverage Gate**) |
| 4 | `codeql` | GitHub CodeQL | 2e analyse statique, avec les règles `security-extended` | deux moteurs SAST trouvent plus de failles qu'un seul (injections, désérialisation...) | alertes visibles dans Security → Code scanning. Ignoré si le dépôt est privé |
| 5 | `sonarcloud` | SonarCloud | analyse du code (bugs, vulnérabilités, code smells, security hotspots, duplication, couverture) | vue qualité et sécurité suivie dans le temps, sur le « nouveau code » | la **Quality Gate** est rouge |
| 6 | `dependency-check` | OWASP Dependency-Check | compare chaque librairie Maven à la base NVD des CVE | 80 % du code d'une application vient de librairies (OWASP A06) | une dépendance a une CVE de score CVSS ≥ 7 |
| 7 | `dependency-review` | GitHub Dependency Review | sur une PR, liste les dépendances **ajoutées ou modifiées** | bloque une nouvelle librairie vulnérable ou sous licence interdite **avant** la fusion | CVE HIGH, ou licence GPL/AGPL |
| 8 | `docker-scan` | Docker, smoke test, Trivy | construit l'image, la **démarre** (health UP, 401 sans jeton, UID non-root), scanne le Dockerfile puis l'image | prouve que l'image fonctionne et ne contient pas de CVE connues dans l'OS ou le jar | conteneur KO ou en root, mauvaise configuration HIGH, CVE HIGH/CRITICAL corrigeable |
| 9 | `dast` | Docker Compose, OWASP ZAP | lance la vraie pile (API + PostgreSQL), crée un utilisateur et donne son JWT à ZAP, qui attaque chaque endpoint de la spec OpenAPI | trouve les failles visibles **à l'exécution** (injections, en-têtes, erreurs). Le scan est authentifié, donc les routes protégées sont aussi testées | une règle `FAIL` de `.zap/rules.tsv` est déclenchée (injection SQL, XSS, injection de commande, path traversal...) |
| 10 | `publish` | Docker Hub, Buildx, Cosign | pousse l'image (`latest` + SHA), y attache le SBOM et une **provenance SLSA**, puis la **signe** avec Cosign et vérifie la signature | on peut prouver que l'image vient bien de cette pipeline et n'a pas été modifiée (supply chain) | uniquement sur `main`, si tout le reste est vert |
| 11 | `summary` | jq | écrit un tableau ✅ / ❌ / ⏭️ de tous les jobs dans le Summary | lecture du résultat en un coup d'œil | un job est en échec |

### 5.2 Bonnes pratiques appliquées à la pipeline elle-même

- **Moindre privilège** : `permissions: contents: read` par défaut. Seuls les jobs qui en ont besoin reçoivent `security-events: write` (envoi des SARIF), `pull-requests: write` (commentaire de la Dependency Review) ou `id-token: write` (signature Cosign).
- **Aucun secret dans le code** : les secrets sont dans GitHub Secrets. Le job DAST génère des secrets **éphémères** avec `openssl rand`, et le JWT est masqué dans les logs (`::add-mask::`).
- **Concurrence** : un nouveau push annule l'exécution précédente de la même branche.
- **Caches** : dépendances Maven, base NVD, cache SonarCloud et couches Docker.
- **Rapports conservés** en *artifacts*, et publiés au format SARIF dans l'onglet **Security** (dépôt public).
- **Faux positifs documentés** : `.gitleaks.toml`, `dependency-check-suppressions.xml`, `.trivyignore`, `.zap/rules.tsv`. Chaque exception doit être justifiée.
- **Dependabot** ouvre chaque semaine des PR de mise à jour (Maven, image Docker, actions GitHub). Ces PR passent par la même pipeline.

### 5.3 Vérifier soi-même la signature de l'image

Installez [Cosign](https://docs.sigstore.dev/cosign/system_config/installation/), puis :

```bash
cosign verify docker.io/<votre-compte>/securetask:latest \
  --certificate-identity-regexp "^https://github.com/<votre-compte>/securetask/.github/workflows/" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

La commande affiche le certificat Sigstore, qui prouve que l'image a été construite par **votre** workflow GitHub. La signature est *keyless* : il n'y a aucune clé privée à stocker.

### 5.4 Ce que la DAST a permis de corriger

Avant de livrer, j'ai lancé le scan ZAP de la pipeline sur la pile complète. Le premier passage échouait sur **2 alertes FAIL** et renvoyait des **erreurs 500** :

| Constat ZAP | Cause | Correction |
|---|---|---|
| XSS persistant (40014) : `<script>` stocké dans un titre | aucun filtrage du HTML | annotation `@SafeText` : `<`, `>` et les caractères de contrôle sont refusés (400) |
| Injection SQL (40018) sur `/api/auth/register` | faux positif : l'ordre des messages de validation changeait d'un appel à l'autre, et ZAP interprétait cette variation comme une injection | messages d'erreur triés, donc la réponse est stable (test `validationErrorsAreDeterministic`) |
| 500 sur une mauvaise méthode HTTP ou un mauvais Content-Type | le gestionnaire d'erreurs transformait les erreurs Spring (405, 415) en 500 | le gestionnaire hérite de `ResponseEntityExceptionHandler`, qui garde le bon code |
| 500 avec un octet nul (`\u0000`) | PostgreSQL refuse 0x00 dans un texte | refusé en amont par `@SafeText` (400) |
| 500 sur une modification simultanée | suppression et modification concurrentes d'une même tâche | réponse 409 Conflict |

Après correction : **0 FAIL**, et plus aucune erreur 500 liée à l'application.

### 5.5 Reproduire les contrôles en local

```bash
mvn verify                                    # tests + Coverage Gate + SBOM
mvn org.owasp:dependency-check-maven:check    # SCA (export NVD_API_KEY=... avant)
docker run --rm -i hadolint/hadolint < Dockerfile
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:latest dir /repo
```

---

## 6. Choix de sécurité

| Risque (OWASP Top 10) | Mesure |
|---|---|
| A01 Contrôle d'accès défaillant | JWT obligatoire, rôles, requêtes filtrées par propriétaire, 404 sur la tâche d'un autre |
| A02 Défaillances cryptographiques | BCrypt (coût 12), clé JWT ≥ 32 caractères hors du code, HSTS |
| A03 Injection | JPA Criteria (paramètres liés), échappement des jokers LIKE, validation Bean Validation, annotation `@SafeText` (refus des balises HTML et des caractères de contrôle) |
| A04 Conception non sécurisée | blocage après 5 échecs, message d'erreur générique, temps de réponse constant (hash factice) |
| A05 Mauvaise configuration | Actuator limité à health/info/prometheus sur un port séparé, pas de stack trace, en-têtes de sécurité, CORS fermé |
| A06 Composants vulnérables | Dependency-Check, Dependency Review, Trivy, SBOM, Dependabot |
| A07 Authentification | politique de mot de passe, expiration des jetons, vérification de l'émetteur |
| A08 Intégrité du logiciel | image signée avec Cosign, provenance SLSA, SBOM, permissions minimales de la pipeline |
| A09 Journalisation et supervision | métriques de sécurité, alertes Prometheus (force brute, 401/403, API down) |

Côté conteneur : image JRE Alpine, utilisateur non-root (UID 10001), système de fichiers en lecture seule, `cap_drop: ALL`, `no-new-privileges`, limite mémoire. PostgreSQL n'est pas exposé sur l'hôte, et Prometheus et Grafana écoutent uniquement sur 127.0.0.1.

### Limites et améliorations possibles

- Ajouter un reverse proxy HTTPS (Traefik ou Nginx) devant l'API en production.
- Stocker les compteurs de connexion dans Redis pour plusieurs instances.
- Ajouter Alertmanager pour envoyer les alertes par email ou Slack.
- Épingler les actions GitHub par SHA de commit plutôt que par tag (Dependabot sait les mettre à jour).
- Vérifier la signature Cosign au moment du déploiement (politique d'admission Kubernetes, par exemple Kyverno).

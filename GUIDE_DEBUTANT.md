---
title: "Guide débutant : SecureTask, projet final DevSecOps"
subtitle: "Tout comprendre et tout faire fonctionner, étape par étape"
author: "AYMEN KEFI"
date: "26 novembre 2026"
---

# 0. Comment lire ce guide

Ce guide part de zéro. Il explique **ce que fait chaque élément du projet**, **pourquoi il est là**, et **ce que vous devez taper ou cliquer**, dans l'ordre.

- Les parties 1 à 3 expliquent les notions et le projet (à lire une fois).
- Les parties 4 à 7 sont pratiques : installer, lancer en local, créer les comptes, pousser sur GitHub.
- La partie 8 explique les 11 jobs de la pipeline, un par un, et comment lire leur résultat.
- La partie 9 explique la supervision (Prometheus et Grafana).
- La partie 10 aide à résoudre les problèmes, et la partie 11 prépare l'oral.

Les commandes à taper sont dans des blocs comme celui-ci :

```bash
mvn verify
```

> Sous Windows, utilisez **Git Bash** (installé avec Git) pour taper les commandes : il comprend les mêmes commandes que Linux et macOS.

---

# 1. Les notions de base

## 1.1 DevOps

Le **DevOps** rapproche les développeurs (*Dev*) et ceux qui font tourner l'application (*Ops*). L'idée principale est d'**automatiser** : à chaque modification du code, un robot compile, teste et livre l'application. On parle de **CI/CD** :

- **CI** (*Continuous Integration*, intégration continue) : à chaque `git push`, le code est compilé et testé automatiquement.
- **CD** (*Continuous Delivery/Deployment*, livraison continue) : si tout est vert, l'application est empaquetée (ici en image Docker) et publiée automatiquement.

## 1.2 DevSecOps

**DevSecOps** = DevOps + **Sécurité**. Au lieu de vérifier la sécurité une seule fois à la fin du projet, on ajoute des **contrôles de sécurité automatiques à chaque étape** de la pipeline. On dit qu'on « décale la sécurité à gauche » (*shift left*) : une faille trouvée tôt coûte beaucoup moins cher à corriger.

## 1.3 Les familles de contrôles de sécurité

| Sigle | Nom | Ce qu'il regarde | Image simple | Outil dans le projet |
|---|---|---|---|---|
| **Secrets scan** | Détection de secrets | mots de passe ou clés oubliés dans Git | chercher une clé de maison oubliée sur la porte | Gitleaks |
| **SAST** | *Static* Application Security Testing | le **code source**, sans l'exécuter | relire un plan de maison | SonarCloud, CodeQL |
| **SCA** | *Software Composition Analysis* | les **librairies** utilisées (dépendances) | vérifier que les briques achetées ne sont pas défectueuses | OWASP Dependency-Check, Dependency Review |
| **Scan d'image** | Container scanning | le système et les fichiers de l'image Docker | inspecter le camion avant la livraison | Trivy |
| **DAST** | *Dynamic* Application Security Testing | l'application **en fonctionnement**, attaquée de l'extérieur | essayer de cambrioler la maison construite | OWASP ZAP |
| **Supply chain** | Chaîne d'approvisionnement | prouver d'où vient l'image | un sceau officiel sur le colis | SBOM, Cosign |
| **Monitoring** | Supervision | l'application en production | des caméras de surveillance | Prometheus, Grafana |

## 1.4 Petit vocabulaire

| Mot | Signification |
|---|---|
| **API REST** | une application sans interface graphique, qu'on utilise avec des requêtes HTTP (`GET`, `POST`, `PUT`, `DELETE`) qui renvoient du JSON |
| **JWT** | *JSON Web Token* : un « badge » signé que le serveur donne après la connexion. On le renvoie à chaque requête dans l'en-tête `Authorization: Bearer <jeton>` |
| **Docker / image / conteneur** | une **image** est un paquet qui contient l'application et tout ce dont elle a besoin. Un **conteneur** est une image en train de tourner |
| **Docker Compose** | lance plusieurs conteneurs ensemble (ici : API, base de données, Prometheus, Grafana) avec un seul fichier |
| **Pipeline / workflow / job / step** | un **workflow** GitHub Actions est la pipeline complète. Il contient des **jobs** (blocs qui tournent sur une machine virtuelle), eux-mêmes faits de **steps** (étapes) |
| **Artifact** | un fichier produit par la pipeline (rapport, jar...) et téléchargeable depuis GitHub |
| **Secret GitHub** | une valeur confidentielle (jeton, mot de passe) stockée chiffrée dans GitHub, jamais dans le code |
| **CVE** | identifiant public d'une faille connue (ex. `CVE-2021-44228` = Log4Shell). Le score **CVSS** va de 0 à 10 (7 ou plus = grave) |
| **Quality Gate** | une « barrière qualité » : un ensemble de conditions que le code doit remplir pour être accepté |

---

# 2. Ce que fait l'application SecureTask

SecureTask est une **API de gestion de tâches** (comme une to-do list), avec des comptes utilisateurs.

Le parcours d'un utilisateur :

1. Il **s'inscrit** : `POST /api/auth/register` avec nom, email et mot de passe.
2. Il **se connecte** : `POST /api/auth/login`. Le serveur répond avec un **jeton JWT** valable 15 minutes.
3. Il **gère ses tâches** avec le jeton : créer (`POST /api/tasks`), lister (`GET /api/tasks`), modifier (`PUT`), changer le statut (`PATCH .../status`), supprimer (`DELETE`).
4. Un **administrateur** peut aussi voir la liste des utilisateurs et des statistiques (`/api/admin/...`).

Les protections intégrées dans le code, et l'attaque qu'elles empêchent :

| Protection | Attaque empêchée |
|---|---|
| Mots de passe hachés avec BCrypt | vol des mots de passe si la base fuite |
| Politique de mot de passe (12 caractères, majuscule, minuscule, chiffre) | mots de passe trop faciles à deviner |
| Blocage 15 min après 5 échecs de connexion (code 429) | force brute (essayer des milliers de mots de passe) |
| Même message d'erreur pour un mauvais nom et un mauvais mot de passe | découvrir quels comptes existent |
| Chaque utilisateur ne voit que ses tâches (404 sinon) | IDOR : lire les données d'un autre en changeant un numéro dans l'URL |
| Requêtes SQL paramétrées (JPA Criteria) | injection SQL |
| Refus des balises HTML `< >` (`@SafeText`) | XSS stocké (injecter du JavaScript) |
| Validation de toutes les entrées | données malformées, plantages |
| En-têtes HTTP de sécurité (CSP, X-Frame-Options...) | clickjacking, exécution de scripts |
| Erreurs sans détail technique | fuite d'informations utiles à un attaquant |
| Métriques sur le port interne 8081 | exposition de données de supervision sur Internet |

---

# 3. Visite guidée du projet

```
securetask/
├── src/main/java/...        ← le code Java de l'API
├── src/main/resources/      ← configuration (application.yml) + création des tables (Flyway)
├── src/test/java/...        ← les 25 tests automatiques
├── pom.xml                  ← la "recette" Maven : dépendances, plugins, seuils de couverture
├── Dockerfile               ← comment fabriquer l'image Docker
├── docker-compose.yml       ← lance API + PostgreSQL + Prometheus + Grafana
├── .env.example             ← modèle des mots de passe à créer (copié en .env)
├── .github/
│   ├── workflows/devsecops.yml  ← LA PIPELINE (11 jobs)
│   └── dependabot.yml           ← mises à jour automatiques des dépendances
├── monitoring/              ← configuration Prometheus (alertes) et Grafana (dashboard)
├── scripts/demo.sh          ← script de démonstration (génère du trafic et une attaque)
├── .gitleaks.toml           ← réglages Gitleaks
├── .hadolint.yaml           ← réglages Hadolint
├── .trivyignore             ← exceptions Trivy (vide)
├── .zap/rules.tsv           ← quelles alertes ZAP font échouer la pipeline
├── dependency-check-suppressions.xml  ← faux positifs Dependency-Check (vide)
├── README.md                ← documentation technique
└── GUIDE_DEBUTANT.md        ← ce guide
```

**Où est le code Java ?** Dans `src/main/java/com/example/securetask/`, rangé par thème :

| Dossier | Rôle |
|---|---|
| `auth/` | inscription, connexion, création du JWT, blocage anti force brute |
| `task/` | les tâches : entité (table), service (logique), contrôleur (URL) |
| `user/` | utilisateurs, rôles, routes admin |
| `config/` | sécurité (qui a accès à quoi), réglages JWT, Swagger |
| `metrics/` | compteurs envoyés à Prometheus (connexions réussies ou échouées...) |
| `common/` | gestion des erreurs et validation `@SafeText` |

---

# 4. Installer les outils (une seule fois)

| Outil | Pourquoi | Où le trouver | Vérifier l'installation |
|---|---|---|---|
| **Git** (avec Git Bash sous Windows) | versionner le code et l'envoyer sur GitHub | git-scm.com | `git --version` |
| **Java 21** (JDK Temurin) | compiler et lancer l'API | adoptium.net | `java -version` affiche 21 |
| **Maven 3.9** | construire le projet et lancer les tests | maven.apache.org (ou inclus dans IntelliJ) | `mvn -v` |
| **Docker Desktop** | lancer les conteneurs | docker.com | `docker --version` puis `docker compose version` |
| **VS Code** ou IntelliJ | lire et modifier le code | – | – |

> Sous Windows, lancez Docker Desktop **avant** toute commande `docker`, et attendez que la baleine en bas à gauche soit verte.

---

# 5. Lancer le projet sur votre ordinateur

## 5.1 Décompresser le projet

1. Décompressez `securetask.zip`. Vous obtenez un dossier `securetask`.
2. Ouvrez un terminal (Git Bash) **dans ce dossier** :

```bash
cd chemin/vers/securetask
ls          # vous devez voir pom.xml, Dockerfile, docker-compose.yml...
```

## 5.2 Lancer les tests

```bash
mvn verify
```

Ce que fait cette commande : elle télécharge les librairies (la première fois, quelques minutes), compile le code, lance les **25 tests**, mesure la **couverture** et génère le **SBOM**.

**Résultat attendu**, à la fin :

```
[INFO] Tests run: 25, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
```

Pour voir la couverture de code, ouvrez dans un navigateur le fichier `target/site/jacoco/index.html` : chaque classe est colorée en vert (testé) ou en rouge (non testé).

## 5.3 Mode rapide : l'API seule (sans Docker)

```bash
mvn spring-boot:run
```

L'API démarre avec une base H2 **en mémoire** : les données disparaissent à l'arrêt, ce qui est pratique pour tester. Ouvrez :

- http://localhost:8080 : petit message d'accueil en JSON ;
- http://localhost:8080/swagger-ui.html : la **documentation interactive** de l'API.

**Tester l'API avec Swagger UI** (aucune commande à taper) :

1. Ouvrez `POST /api/auth/register` → **Try it out** → remplacez le JSON par :
   ```json
   {"username":"aymen","email":"aymen@example.com","password":"MonMotDePasse2026"}
   ```
   → **Execute**. Réponse attendue : **201**.
2. Ouvrez `POST /api/auth/login` → **Try it out** → `{"username":"aymen","password":"MonMotDePasse2026"}` → **Execute**. Copiez la valeur de `accessToken` (sans les guillemets).
3. Cliquez sur le bouton **Authorize** (cadenas en haut), collez le jeton, **Authorize**, puis **Close**.
4. Essayez `POST /api/tasks` avec `{"title":"Ma première tâche","priority":"HIGH"}`, puis `GET /api/tasks`.
5. Essayez une attaque : `{"title":"<script>alert(1)</script>"}`. Réponse attendue : **400**, le HTML est refusé.

Arrêtez l'API avec **Ctrl + C** dans le terminal.

## 5.4 Mode complet : toute la pile avec Docker Compose

C'est le mode « comme en production » : PostgreSQL, API, Prometheus et Grafana.

**Étape 1 : créer le fichier des mots de passe.**

```bash
cp .env.example .env
```

**Étape 2 : remplir `.env`.** Ouvrez-le dans VS Code et remplacez chaque valeur `change-me...`. Pour générer un secret solide :

```bash
openssl rand -base64 48
```

Copiez le résultat dans `JWT_SECRET=`. Inventez aussi les mots de passe de `POSTGRES_PASSWORD`, `ADMIN_PASSWORD` (au moins 12 caractères, avec majuscule, minuscule et chiffre) et `GRAFANA_ADMIN_PASSWORD`.

> **Important :** le fichier `.env` est listé dans `.gitignore`. Il ne sera **jamais** envoyé sur GitHub. C'est voulu : les mots de passe ne doivent jamais être dans Git.

**Étape 3 : construire et démarrer.**

```bash
docker compose up -d --build
```

- `up` démarre les services, `-d` les lance en arrière-plan, `--build` construit l'image de l'API.
- La première fois, comptez 3 à 5 minutes (téléchargement des images, compilation).

**Étape 4 : vérifier.**

```bash
docker compose ps
```

Attendu : 4 lignes (`db`, `app`, `prometheus`, `grafana`). `app` et `db` doivent afficher **healthy**. Si `app` affiche *starting*, attendez 30 secondes.

**Étape 5 : générer du trafic et une attaque.**

```bash
./scripts/demo.sh
```

Le script crée un utilisateur, des tâches, vérifie les refus (401, 403) puis **simule une attaque par force brute** : 5 réponses 401, puis **429** (compte bloqué). Il envoie ensuite 30 secondes de trafic.

**Étape 6 : regarder la supervision** (voir partie 9) :

- Prometheus : http://localhost:9090
- Grafana : http://localhost:3000 (identifiants : `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` de votre `.env`)

**Arrêter :**

```bash
docker compose down        # arrête tout, garde les données
docker compose down -v     # arrête tout et efface les données
```

---

# 6. Créer les comptes et les secrets (à faire vous-même)

La pipeline a besoin de 6 secrets. Faites ces étapes **dans l'ordre**, et notez chaque valeur dans un fichier temporaire **hors du projet** (à supprimer à la fin).

## 6.1 Créer le dépôt GitHub

1. Sur https://github.com : bouton **New** (nouveau dépôt).
2. Nom : `securetask`. Visibilité : **Public** (CodeQL, l'onglet Security et SonarCloud sont gratuits pour un dépôt public).
3. **Ne cochez rien** (pas de README, pas de .gitignore : le projet les a déjà).
4. **Create repository**. Gardez la page ouverte : elle affiche l'adresse du dépôt.

## 6.2 SonarCloud (3 secrets)

1. Allez sur https://sonarcloud.io → **Log in** → **With GitHub**, et autorisez l'accès.
2. Si c'est la première fois : créez une **organisation** liée à votre compte GitHub (plan gratuit).
3. **+** (en haut à droite) → **Analyze new project** → cochez `securetask` → **Set Up**.
4. Choisissez « *Previous version* » pour la définition du nouveau code si on vous le demande.
5. Notez **l'Organization Key** et **la Project Key** (dans *Information* du projet). Ce sont les secrets `SONAR_ORGANIZATION` et `SONAR_PROJECT_KEY`.
6. **Désactivez l'analyse automatique** : dans le projet, *Administration → Analysis Method* → **Automatic Analysis : OFF**. Sinon, l'analyse de la pipeline est refusée.
7. Jeton : avatar en haut à droite → **My Account → Security** → nom `github-actions` → **Generate Token**. Copiez-le **tout de suite** (il ne sera plus affiché). C'est le secret `SONAR_TOKEN`.

## 6.3 Clé NVD (1 secret)

La base NVD (américaine) liste toutes les failles connues (CVE). OWASP Dependency-Check la télécharge.

1. Allez sur https://nvd.nist.gov/developers/request-an-api-key.
2. Entrez votre email et votre organisation (votre école), puis acceptez les conditions.
3. Cliquez sur le lien reçu par email : la clé s'affiche. Copiez-la. C'est le secret `NVD_API_KEY`.

> Sans cette clé, le premier téléchargement de la base peut durer plus d'une heure.

## 6.4 Docker Hub (2 secrets)

1. Créez un compte sur https://hub.docker.com (si ce n'est pas déjà fait). Votre **nom d'utilisateur** est le secret `DOCKERHUB_USERNAME`.
2. Avatar → **Account settings → Personal access tokens → Generate new token**.
3. Description `github-actions`, permissions **Read & Write** → **Generate**. Copiez le jeton : c'est le secret `DOCKERHUB_TOKEN`.

## 6.5 Ajouter les 6 secrets dans GitHub

Dans votre dépôt GitHub : **Settings** → menu de gauche **Secrets and variables → Actions** → bouton **New repository secret**. Ajoutez-les un par un (nom exact, en majuscules) :

| Name | Secret |
|---|---|
| `SONAR_TOKEN` | jeton SonarCloud |
| `SONAR_ORGANIZATION` | Organization Key |
| `SONAR_PROJECT_KEY` | Project Key |
| `NVD_API_KEY` | clé NVD |
| `DOCKERHUB_USERNAME` | nom d'utilisateur Docker Hub |
| `DOCKERHUB_TOKEN` | jeton Docker Hub |

Vous devez voir les 6 noms dans la liste. Les valeurs, elles, ne sont plus jamais affichées : c'est normal.

> `GITHUB_TOKEN` est créé automatiquement par GitHub à chaque exécution. Ne le créez pas.

---

# 7. Envoyer le code sur GitHub et lancer la pipeline

## 7.1 Premier envoi

Dans le terminal, **dans le dossier `securetask`** :

```bash
git init                                  # transforme le dossier en dépôt Git
git add .                                 # prépare tous les fichiers
git status                                # VÉRIFIEZ : .env ne doit PAS apparaître dans la liste
git commit -m "Initial commit - SecureTask DevSecOps"
git branch -M main                        # nomme la branche principale "main"
git remote add origin https://github.com/<votre-compte>/securetask.git
git push -u origin main                   # envoie le code
```

Remplacez `<votre-compte>` par votre nom d'utilisateur GitHub. Si Git demande un mot de passe, utilisez la connexion par navigateur proposée, ou un *Personal Access Token* GitHub.

## 7.2 Suivre la pipeline

1. Sur GitHub, onglet **Actions**. Une exécution **DevSecOps Pipeline** est en cours (rond jaune).
2. Cliquez dessus : vous voyez le **graphe des jobs**, avec les flèches qui montrent l'ordre.
3. Cliquez sur un job pour voir ses étapes, et sur une étape pour voir ses logs.
4. Symboles : 🟡 en cours, ✅ réussi, ❌ échoué, ⊘ ignoré (*skipped*).

Durée totale : 10 à 15 minutes (le job Dependency-Check est le plus long la première fois).

> Si vous aviez poussé **avant** d'ajouter les secrets, certains jobs échouent : c'est normal. Ajoutez les secrets, puis relancez : **Actions → DevSecOps Pipeline → Run workflow → Run workflow**, ou bouton **Re-run all jobs**.

## 7.3 Où trouver les résultats

| Où | Ce qu'on y trouve |
|---|---|
| Page de l'exécution → section **Summary** (en haut) | le **tableau récapitulatif** ✅/❌, les résultats des tests, la couverture, le résumé ZAP, la confirmation de la signature de l'image |
| Page de l'exécution → bas de page **Artifacts** | rapports téléchargeables (zip) : tests, SBOM, Gitleaks, Dependency-Check, Trivy, ZAP |
| Onglet **Security → Code scanning** du dépôt | alertes CodeQL, Trivy et Dependency-Check, présentées fichier par fichier |
| https://sonarcloud.io → votre projet | Quality Gate, bugs, vulnérabilités, couverture |
| https://hub.docker.com → votre dépôt `securetask` | l'image publiée, tags `latest` et numéro de commit |

## 7.4 Tester une pull request (pour voir le job dependency-review)

```bash
git checkout -b test-pr
echo "" >> README.md
git commit -am "Test de pull request"
git push -u origin test-pr
```

Sur GitHub : bandeau jaune **Compare & pull request** → **Create pull request**. La pipeline tourne sur la PR, avec `dependency-review` mais sans `publish`. Vous pouvez ensuite fusionner (**Merge**).

---

# 8. Les 11 jobs de la pipeline expliqués

Ordre d'exécution :

```
 lint ──────────┐
 secrets-scan ──┤
 build-test ────┼──> codeql
                ├──> sonarcloud
                ├──> dependency-check
                └──> docker-scan ──> dast
 (PR) dependency-review                │
                    publish (main uniquement, si tout est vert)
                                       │
                                    summary
```

Les jobs du haut tournent **en même temps** (en parallèle). Une flèche signifie « attend que le précédent réussisse ».

Pour chaque job : **ce qu'il fait**, **pourquoi c'est utile**, **comment lire le résultat**, et **ce qui le fait échouer**.

## Job 1 : `lint` (actionlint + Hadolint)

- **Ce qu'il fait :** un « linter » est un correcteur orthographique pour le code. **actionlint** vérifie le fichier de la pipeline (syntaxe YAML, expressions `${{ }}`, scripts bash). **Hadolint** vérifie le Dockerfile.
- **Pourquoi :** sans lui, une faute de frappe dans la pipeline ne se voit qu'après plusieurs minutes d'exécution. Hadolint signale aussi les mauvaises pratiques de sécurité (conteneur en root, etc.).
- **Lire le résultat :** si tout va bien, les logs n'affichent rien de particulier. En cas d'erreur, le fichier et le numéro de ligne sont indiqués, par exemple `devsecops.yml:42:9: ...`.
- **Échoue si :** une erreur de syntaxe ou une erreur Hadolint est trouvée.

## Job 2 : `secrets-scan` (Gitleaks)

- **Ce qu'il fait :** il fouille **tout l'historique Git** (tous les commits, pas seulement le dernier) à la recherche de mots de passe, clés d'API ou jetons écrits par erreur.
- **Pourquoi :** un secret supprimé dans un commit récent reste lisible dans l'historique. Des robots parcourent GitHub en permanence pour récupérer ces secrets.
- **Lire le résultat :** `no leaks found` = parfait. Sinon, le log indique le fichier, la ligne, le commit et le type de secret.
- **Échoue si :** un secret est trouvé. **Que faire :** révoquer le secret (le changer sur le site concerné), puis le retirer du code. Le supprimer de Git ne suffit pas.

## Job 3 : `build-test` (Maven, JUnit, JaCoCo, CycloneDX)

- **Ce qu'il fait :** il compile le projet (`mvn verify`), lance les **25 tests**, mesure la **couverture de code** et génère le **SBOM**.
- **La couverture** est le pourcentage du code exécuté par les tests (92,8 % des lignes ici). La **Coverage Gate** fait échouer le build si on descend sous **80 % des lignes** ou **60 % des branches** (les branches sont les chemins `if/else`).
- **Le SBOM** (*Software Bill of Materials*) est la « liste des ingrédients » de l'application : les 105 librairies et leurs versions. Si une nouvelle faille est annoncée demain, on sait tout de suite si on est concerné.
- **Lire le résultat :** dans le **Summary**, une ligne par classe de test et le pourcentage de couverture. Artifacts : `test-reports` (rapport JaCoCo à ouvrir dans un navigateur) et `sbom-cyclonedx`.
- **Échoue si :** un test échoue, ou si la couverture est trop basse.

## Job 4 : `codeql` (GitHub CodeQL)

- **Ce qu'il fait :** une **analyse statique** (SAST) du code Java par GitHub. CodeQL suit le chemin des données, par exemple de l'entrée utilisateur jusqu'à une requête SQL, pour trouver injections, failles de désérialisation, etc.
- **Pourquoi un 2e outil en plus de SonarCloud ?** Deux moteurs différents trouvent des problèmes différents. C'est le principe de défense en profondeur.
- **Lire le résultat :** onglet **Security → Code scanning**. Chaque alerte montre la ligne concernée et une explication.
- **Particularité :** il ne tourne que si le dépôt est **public** (gratuit). Pour un dépôt privé, il est ignoré automatiquement.

## Job 5 : `sonarcloud` (SonarCloud)

- **Ce qu'il fait :** il envoie le code et le rapport de couverture à SonarCloud, qui détecte **bugs**, **vulnérabilités**, **security hotspots** (code sensible à vérifier à la main), **code smells** (code difficile à maintenir) et duplications.
- **La Quality Gate :** par défaut, le « nouveau code » doit avoir 0 nouveau bug et 0 nouvelle vulnérabilité, au moins 80 % de couverture, moins de 3 % de duplication, et 100 % des hotspots revus. Le job **attend** la réponse de SonarCloud (`sonar.qualitygate.wait=true`).
- **Lire le résultat :** sur sonarcloud.io, page du projet : **Passed** (vert) ou **Failed** (rouge), avec le détail par catégorie.
- **Security hotspot attendu :** SonarCloud signale la désactivation de CSRF dans `SecurityConfig`. C'est **voulu** : l'API n'utilise pas de cookie, le jeton est dans l'en-tête. Dans SonarCloud, ouvrez *Security Hotspots*, cliquez sur le hotspot et marquez-le **Safe**, avec cette justification.
- **Échoue si :** la Quality Gate est rouge.

## Job 6 : `dependency-check` (OWASP Dependency-Check)

- **Ce qu'il fait :** il compare chaque librairie du projet (Spring, Hibernate, Tomcat, PostgreSQL...) à la base NVD des failles connues.
- **Pourquoi :** la plus grande partie du code d'une application vient de librairies. Log4Shell (2021) était une faille dans une librairie de logs, et des milliers d'applications étaient touchées sans le savoir.
- **Lire le résultat :** artifact `dependency-check-report` → ouvrez `dependency-check-report.html`. Chaque librairie vulnérable est listée avec ses CVE et leur score CVSS.
- **Échoue si :** une librairie a une CVE de score **CVSS ≥ 7** (grave). **Que faire :** mettre à jour la librairie (souvent via la PR proposée par Dependabot).

## Job 7 : `dependency-review` (GitHub Dependency Review)

- **Ce qu'il fait :** **uniquement sur une pull request**, il regarde les dépendances **ajoutées ou modifiées** par la PR.
- **Pourquoi :** il arrête une nouvelle librairie vulnérable **avant** qu'elle n'arrive sur `main`. Il contrôle aussi les **licences** : une licence GPL ou AGPL peut obliger à publier tout le code source de l'application. Ces licences sont donc refusées.
- **Lire le résultat :** commentaire automatique dans la PR en cas de problème, et détail dans les logs du job.
- **Sur un push vers main :** il apparaît comme *skipped*. C'est normal.

## Job 8 : `docker-scan` (Docker + smoke test + Trivy)

Ce job fait quatre choses :

1. **Construit l'image Docker** à partir du `Dockerfile`. Le build se fait en deux étapes : Maven compile dans une première image, puis seul le `.jar` est copié dans une petite image finale (JRE Alpine), sans compilateur ni code source.
2. **Smoke test** (« test de fumée ») : il démarre réellement le conteneur et vérifie que `/actuator/health` répond `UP`, qu'une route protégée répond **401** sans jeton, et que le processus **ne tourne pas en root** (UID 10001).
3. **Trivy config** : il analyse le Dockerfile comme de l'« infrastructure as code » et cherche les mauvaises configurations.
4. **Trivy image** : il liste les failles (CVE) des paquets du système Alpine et des librairies du `.jar` contenus dans l'image.

- **Lire le résultat :** les logs de l'étape *Smoke test* affichent `Health : UP`, `401` et `UID 10001`. L'étape *Trivy image scan (table)* affiche un tableau des CVE. L'artifact `trivy-report` contient le rapport SARIF, aussi visible dans Security → Code scanning.
- **Échoue si :** le conteneur ne démarre pas ou tourne en root, le Dockerfile a un problème HIGH/CRITICAL, ou l'image contient une CVE HIGH/CRITICAL **qui a déjà un correctif** (`ignore-unfixed` : on ne bloque pas sur une faille que personne ne peut encore corriger).

## Job 9 : `dast` (OWASP ZAP)

- **Ce qu'il fait :** c'est le test le plus « réaliste ». Le job :
  1. crée un fichier `.env` avec des mots de passe **aléatoires** (générés pour ce test uniquement) ;
  2. démarre la vraie pile (API + PostgreSQL) avec Docker Compose ;
  3. crée un utilisateur de test et récupère son **jeton JWT** ;
  4. lance **OWASP ZAP** avec ce jeton. ZAP lit la description de l'API (`/v3/api-docs`) et **attaque chaque route** : injections SQL, XSS, injection de commandes, path traversal, etc.
- **Pourquoi :** SAST et SCA lisent le code. La DAST attaque l'application **qui tourne**, comme un vrai attaquant. Grâce au jeton, même les routes protégées sont testées.
- **Exemple réel :** avant la livraison, ZAP a trouvé dans ce projet une faille **XSS stockée** et des **erreurs 500** que les tests ne voyaient pas. Elles ont été corrigées (détails dans le compte rendu, partie 7).
- **Lire le résultat :** dans le **Summary**, le tableau ZAP (PASS / WARN / FAIL). Rapport complet dans l'artifact `zap-report` (ouvrez `zap-report.html`).
- **Échoue si :** une alerte marquée **FAIL** dans `.zap/rules.tsv` est déclenchée. Les alertes WARN sont affichées mais ne bloquent pas.

## Job 10 : `publish` (Docker Hub + SBOM + provenance + Cosign)

- **Quand :** seulement sur un **push vers `main`** et seulement si **tous** les contrôles précédents sont verts. Une image non contrôlée n'est jamais publiée.
- **Ce qu'il fait :**
  1. pousse l'image sur Docker Hub avec deux tags : `latest` et le numéro du commit ;
  2. attache à l'image son **SBOM** et une **provenance SLSA** (qui l'a construite, à partir de quel commit, avec quelle pipeline) ;
  3. **signe** l'image avec **Cosign**, en mode *keyless* (sans clé privée à garder : l'identité du workflow GitHub sert de preuve) ;
  4. **vérifie** immédiatement la signature.
- **Pourquoi :** c'est la protection contre les attaques de la chaîne d'approvisionnement. N'importe qui peut prouver que l'image vient bien de **votre** pipeline et n'a pas été modifiée en chemin.
- **Lire le résultat :** Summary → « Image publiée et signée ». Vérification depuis votre PC (Cosign installé) :

```bash
cosign verify docker.io/<votre-compte>/securetask:latest \
  --certificate-identity-regexp "^https://github.com/<votre-compte>/securetask/.github/workflows/" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Job 11 : `summary` (récapitulatif)

- **Ce qu'il fait :** il tourne **toujours**, même si un job a échoué, et écrit un tableau avec le résultat de chaque job : ✅ success, ❌ failure, ⏭️ skipped.
- **Pourquoi :** il donne une vue d'ensemble en un coup d'œil, utile aussi pour une capture d'écran du compte rendu.
- **Échoue si :** au moins un job a échoué. La pipeline apparaît alors en rouge.

## Bonus : Dependabot

Le fichier `.github/dependabot.yml` demande à GitHub de vérifier **chaque semaine** si les librairies Maven, l'image Docker de base ou les actions GitHub ont une nouvelle version. Si oui, Dependabot ouvre automatiquement une **pull request**. Cette PR passe par toute la pipeline : si tout est vert, il suffit de la fusionner.

## Les règles de sécurité de la pipeline elle-même

- **Moindre privilège :** par défaut, chaque job peut seulement **lire** le dépôt. Seuls les jobs qui en ont besoin reçoivent un droit en plus : publier une alerte de sécurité, commenter une PR, ou signer l'image.
- **Aucun secret dans le code :** tous les secrets sont dans GitHub Secrets. Le jeton de test du job DAST est masqué (`***`) dans les logs.
- **Concurrence :** si vous poussez deux fois rapidement, la première exécution est annulée pour ne pas gaspiller de temps.
- **Caches :** les librairies Maven et la base NVD sont gardées d'une exécution à l'autre, pour aller plus vite.

---

# 9. La supervision : Prometheus et Grafana

## 9.1 Le principe

1. L'API calcule en permanence des **métriques** (nombre de requêtes, temps de réponse, mémoire, connexions échouées...) et les expose sur `http://app:8081/actuator/prometheus`. Le port 8081 est **interne** : il n'est pas accessible depuis l'extérieur.
2. **Prometheus** lit ces métriques **toutes les 15 secondes** et les stocke. Il vérifie aussi des **règles d'alerte**.
3. **Grafana** interroge Prometheus et affiche des **graphiques**.

## 9.2 Prometheus (http://localhost:9090)

- **Status → Targets :** la cible `securetask` doit être **UP** (en vert).
- **Alerts :** les 6 alertes, avec leur état : *inactive* (tout va bien), *pending* (condition vraie, en attente de confirmation), *firing* (alerte déclenchée).

| Alerte | Se déclenche quand... |
|---|---|
| `SecureTaskDown` | l'API ne répond plus depuis 1 minute |
| `HighServerErrorRate` | plus de 5 % des réponses sont des erreurs 5xx |
| `HighHeapUsage` | la mémoire Java est remplie à plus de 90 % |
| `BruteForceSuspected` | plus de 20 connexions échouées en 5 minutes |
| `AccountLockouts` | au moins un compte a été bloqué |
| `UnauthorizedSpike` | beaucoup de réponses 401/403 (quelqu'un teste des accès) |

Après `./scripts/demo.sh`, l'alerte **AccountLockouts** passe en **firing** : c'est la preuve que la détection d'attaque fonctionne.

- **Graph :** tapez une requête, par exemple `securetask_auth_login_total`, puis **Execute**, pour voir les compteurs de connexion.

## 9.3 Grafana (http://localhost:3000)

1. Connectez-vous avec les identifiants Grafana de votre `.env`.
2. Menu **Dashboards** → dossier **SecureTask** → **SecureTask - DevSecOps**.

Rien n'est à importer à la main : la source de données et le dashboard sont **créés automatiquement** au démarrage (*provisioning*, dossier `monitoring/grafana/`).

Le dashboard a 4 sections :

| Section | Ce qu'on y voit |
|---|---|
| **Vue d'ensemble** | API UP/DOWN, temps depuis le démarrage, requêtes par seconde, taux d'erreurs, nombre de tâches, alertes actives |
| **Sécurité** | connexions réussies (vert), échouées (orange) et bloquées (rouge) ; réponses 401/403/429 ; comptes bloqués |
| **Trafic HTTP** | requêtes par route, temps de réponse (p95 = 95 % des requêtes sont plus rapides que cette valeur), codes HTTP |
| **JVM et base** | mémoire Java, CPU, connexions PostgreSQL, threads, ramasse-miettes |

En haut à droite, choisissez la période (par exemple *Last 15 minutes*). Le rafraîchissement se fait toutes les 10 secondes.

---

# 10. Problèmes fréquents et solutions

| Problème | Solution |
|---|---|
| `mvn : command not found` | Maven n'est pas installé ou pas dans le PATH. Utilisez le Maven intégré à IntelliJ, ou réinstallez-le |
| `docker compose up` : *required variable JWT_SECRET is missing* | le fichier `.env` n'existe pas ou est incomplet (voir 5.4) |
| `docker: Cannot connect to the Docker daemon` | lancez Docker Desktop et attendez qu'il soit prêt |
| `port is already allocated` (8080, 3000 ou 9090) | une autre application utilise ce port. Arrêtez-la (ou l'ancien `mvn spring-boot:run`) |
| `./scripts/demo.sh: Permission denied` | `chmod +x scripts/demo.sh`, ou lancez `bash scripts/demo.sh` |
| Grafana : panneaux vides | lancez `./scripts/demo.sh` puis attendez 30 secondes. Vérifiez que la cible est UP dans Prometheus |
| Job `sonarcloud` : *Automatic Analysis is enabled* | SonarCloud → Administration → Analysis Method → OFF |
| Job `sonarcloud` : *Project not found* | vérifiez les secrets `SONAR_ORGANIZATION` et `SONAR_PROJECT_KEY` (sans espace) |
| Job `secrets-scan` : *missing gitleaks license* | le dépôt appartient à une **organisation** GitHub : créez une licence gratuite sur gitleaks.io et ajoutez le secret `GITLEAKS_LICENSE` |
| Job `dependency-check` très long ou erreur 403 | clé NVD absente ou pas encore activée (cliquez le lien de l'email) |
| Job `dependency-check` : *CVSS score ≥ 7* | une nouvelle faille a été publiée : mettez à jour la librairie (PR Dependabot) |
| Job `docker-scan` : CVE dans Trivy | relancez le job (l'image de base est mise à jour) ou montez la version de Spring Boot dans `pom.xml` |
| Job `publish` : *unauthorized* | jeton Docker Hub faux ou en lecture seule : recréez-le en **Read & Write** |
| `git push` refusé | vérifiez l'adresse du dépôt (`git remote -v`) et connectez-vous à GitHub |

---

# 11. Préparer l'oral : questions probables

**Pourquoi DevSecOps plutôt qu'un audit de sécurité à la fin ?**
Parce qu'une faille trouvée au moment du commit coûte quelques minutes à corriger, alors qu'en production elle peut coûter une fuite de données. Les contrôles automatiques tournent à chaque modification, sans effort humain.

**Quelle différence entre SAST, SCA et DAST ?**
Le SAST lit **notre code** sans l'exécuter (SonarCloud, CodeQL). La SCA vérifie **les librairies des autres** que nous utilisons (Dependency-Check). La DAST attaque **l'application en marche** (ZAP). Ils sont complémentaires : ZAP a trouvé un XSS que les deux autres ne voyaient pas.

**Pourquoi l'image Docker ne tourne pas en root ?**
Si un attaquant prend le contrôle de l'application, il a seulement les droits d'un utilisateur limité (UID 10001), et pas ceux de l'administrateur du conteneur. Le smoke test de la pipeline le vérifie à chaque fois.

**Pourquoi la protection CSRF est-elle désactivée ?**
L'attaque CSRF utilise les **cookies**, que le navigateur envoie automatiquement. Notre API n'utilise pas de cookie : le jeton JWT est dans l'en-tête `Authorization`, qu'un site pirate ne peut pas ajouter. C'est documenté dans le code.

**Pourquoi répondre 404 et pas 403 quand on demande la tâche d'un autre ?**
Un 403 confirmerait que la tâche existe. Le 404 ne donne aucune information à l'attaquant.

**À quoi servent le SBOM et la signature Cosign ?**
Le SBOM est la liste des ingrédients de l'image, et permet de réagir vite à une nouvelle faille. La signature prouve que l'image publiée sort bien de notre pipeline et n'a pas été modifiée. Ce sont des protections de la chaîne d'approvisionnement.

**Qu'est-ce qu'un faux positif, et comment l'avez-vous traité ?**
C'est une alerte qui ne correspond pas à une vraie faille. ZAP a signalé une injection SQL sur l'inscription, mais la vraie cause était une réponse qui variait d'un appel à l'autre. Plutôt que de désactiver la règle, j'ai corrigé la cause : la règle reste active pour détecter une vraie injection.

**Comment détectez-vous une attaque en production ?**
Grâce aux métriques de sécurité (connexions échouées, comptes bloqués, réponses 401/403) affichées dans Grafana, et aux alertes Prometheus `BruteForceSuspected`, `AccountLockouts` et `UnauthorizedSpike`.

---

# 12. Checklist finale

- [ ] `mvn verify` → BUILD SUCCESS, 25 tests
- [ ] `docker compose up -d --build` → 4 services, `app` et `db` healthy
- [ ] `./scripts/demo.sh` → 429 à la 6e tentative
- [ ] Prometheus : cible UP, alerte AccountLockouts en *firing*
- [ ] Grafana : dashboard SecureTask rempli
- [ ] Dépôt GitHub créé et code poussé (sans `.env`)
- [ ] SonarCloud : projet créé, analyse automatique **OFF**
- [ ] 6 secrets GitHub ajoutés
- [ ] Pipeline : tous les jobs verts (dependency-review *skipped* sur main)
- [ ] Image visible sur Docker Hub, `cosign verify` OK
- [ ] Hotspot CSRF marqué *Safe* dans SonarCloud
- [ ] Les 15 captures ajoutées au compte rendu

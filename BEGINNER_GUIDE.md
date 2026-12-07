---
title: "Beginner guide: SecureTask, final DevSecOps project"
subtitle: "Understand everything and get everything working, step by step"
author: "AYMEN KEFI"
date: "November 26, 2026"
---

# 0. How to read this guide

This guide starts from zero. It explains **what each part of the project does**, **why it is there**, and **what you need to type or click**, in order.

- Parts 1 to 3 explain the concepts and the project (read them once).
- Parts 4 to 7 are hands-on: install the tools, run locally, create the accounts, push to GitHub.
- Part 8 explains the 11 pipeline jobs one by one, and how to read their results.
- Part 9 explains monitoring (Prometheus and Grafana).
- Part 10 helps you fix problems, and part 11 prepares you for the oral presentation.

Commands to type are shown in blocks like this one:

```bash
mvn verify
```

> On Windows, use **Git Bash** (installed with Git) to type the commands: it understands the same commands as Linux and macOS.

---

# 1. Basic concepts

## 1.1 DevOps

**DevOps** brings developers (*Dev*) and the people who run the application (*Ops*) together. The main idea is **automation**: every time the code changes, a robot compiles, tests and delivers the application. This is called **CI/CD**:

- **CI** (*Continuous Integration*): on every `git push`, the code is automatically compiled and tested.
- **CD** (*Continuous Delivery/Deployment*): if everything is green, the application is packaged (here as a Docker image) and published automatically.

## 1.2 DevSecOps

**DevSecOps** = DevOps + **Security**. Instead of checking security only once at the end of the project, we add **automatic security checks at every stage** of the pipeline. This is called *shift left*: a flaw found early is much cheaper to fix.

## 1.3 Families of security checks

| Acronym | Name | What it looks at | Simple analogy | Tool in the project |
|---|---|---|---|---|
| **Secrets scan** | Secret detection | passwords or keys left in Git by mistake | looking for a house key left in the door | Gitleaks |
| **SAST** | *Static* Application Security Testing | the **source code**, without running it | reviewing the blueprint of a house | SonarCloud, CodeQL |
| **SCA** | *Software Composition Analysis* | the **libraries** the project uses (dependencies) | checking that the bricks you bought are not defective | OWASP Dependency-Check, Dependency Review |
| **Image scan** | Container scanning | the system and files inside the Docker image | inspecting the truck before delivery | Trivy |
| **DAST** | *Dynamic* Application Security Testing | the **running** application, attacked from outside | trying to break into the finished house | OWASP ZAP |
| **Supply chain** | Software supply chain | proving where the image comes from | an official seal on the package | SBOM, Cosign |
| **Monitoring** | Monitoring | the application in production | security cameras | Prometheus, Grafana |

## 1.4 Short glossary

| Word | Meaning |
|---|---|
| **REST API** | an application with no graphical interface, used through HTTP requests (`GET`, `POST`, `PUT`, `DELETE`) that return JSON |
| **JWT** | *JSON Web Token*: a signed "badge" the server gives you after login. You send it back with every request in the `Authorization: Bearer <token>` header |
| **Docker / image / container** | an **image** is a package containing the application and everything it needs. A **container** is a running image |
| **Docker Compose** | starts several containers together (here: API, database, Prometheus, Grafana) from a single file |
| **Pipeline / workflow / job / step** | a GitHub Actions **workflow** is the whole pipeline. It contains **jobs** (blocks that run on a virtual machine), each made of **steps** |
| **Artifact** | a file produced by the pipeline (report, jar...) that you can download from GitHub |
| **GitHub secret** | a confidential value (token, password) stored encrypted in GitHub, never in the code |
| **CVE** | public identifier of a known vulnerability (e.g. `CVE-2021-44228` = Log4Shell). The **CVSS** score goes from 0 to 10 (7 or more = serious) |
| **Quality Gate** | a set of conditions the code must meet to be accepted |

---

# 2. What the SecureTask application does

SecureTask is a **task management API** (like a to-do list), with user accounts.

A user's journey:

1. They **sign up**: `POST /api/auth/register` with a username, email and password.
2. They **log in**: `POST /api/auth/login`. The server answers with a **JWT token** valid for 15 minutes.
3. They **manage their tasks** with the token: create (`POST /api/tasks`), list (`GET /api/tasks`), edit (`PUT`), change status (`PATCH .../status`), delete (`DELETE`).
4. An **administrator** can also see the list of users and statistics (`/api/admin/...`).

The protections built into the code, and the attack each one prevents:

| Protection | Attack prevented |
|---|---|
| Passwords hashed with BCrypt | password theft if the database leaks |
| Password policy (12 characters, upper case, lower case, digit) | passwords that are too easy to guess |
| 15-minute lock after 5 failed logins (code 429) | brute force (trying thousands of passwords) |
| Same error message for a wrong username and a wrong password | finding out which accounts exist |
| Each user only sees their own tasks (404 otherwise) | IDOR: reading someone else's data by changing a number in the URL |
| Parameterized SQL queries (JPA Criteria) | SQL injection |
| HTML tags `< >` rejected (`@SafeText`) | stored XSS (injecting JavaScript) |
| Validation of every input | malformed data, crashes |
| HTTP security headers (CSP, X-Frame-Options...) | clickjacking, script execution |
| Errors without technical details | leaking information useful to an attacker |
| Metrics on internal port 8081 | exposing monitoring data on the Internet |

---

# 3. Guided tour of the project

```
securetask/
├── src/main/java/...        ← the Java code of the API
├── src/main/resources/      ← configuration (application.yml) + table creation (Flyway)
├── src/test/java/...        ← the 25 automated tests
├── pom.xml                  ← the Maven "recipe": dependencies, plugins, coverage thresholds
├── Dockerfile               ← how to build the Docker image
├── docker-compose.yml       ← starts API + PostgreSQL + Prometheus + Grafana
├── .env.example             ← template of the passwords to create (copied to .env)
├── .github/
│   ├── workflows/devsecops.yml  ← THE PIPELINE (11 jobs)
│   └── dependabot.yml           ← automatic dependency updates
├── monitoring/              ← Prometheus (alerts) and Grafana (dashboard) configuration
├── scripts/demo.sh          ← demo script (generates traffic and an attack)
├── .gitleaks.toml           ← Gitleaks settings
├── .hadolint.yaml           ← Hadolint settings
├── .trivyignore             ← Trivy exceptions (empty)
├── .zap/rules.tsv           ← which ZAP alerts make the pipeline fail
├── dependency-check-suppressions.xml  ← Dependency-Check false positives (empty)
├── README.md                ← technical documentation (in French)
├── GUIDE_DEBUTANT.md        ← this guide, in French
└── BEGINNER_GUIDE.md        ← this guide
```

**Where is the Java code?** In `src/main/java/com/example/securetask/`, organized by topic:

| Folder | Role |
|---|---|
| `auth/` | sign-up, login, JWT creation, anti brute force lock |
| `task/` | tasks: entity (table), service (logic), controller (URLs) |
| `user/` | users, roles, admin routes |
| `config/` | security (who can access what), JWT settings, Swagger |
| `metrics/` | counters sent to Prometheus (successful or failed logins...) |
| `common/` | error handling and `@SafeText` validation |

---

# 4. Install the tools (once)

| Tool | Why | Where to get it | Check the installation |
|---|---|---|---|
| **Git** (with Git Bash on Windows) | version the code and send it to GitHub | git-scm.com | `git --version` |
| **Java 21** (Temurin JDK) | compile and run the API | adoptium.net | `java -version` shows 21 |
| **Maven 3.9** | build the project and run the tests | maven.apache.org (or bundled with IntelliJ) | `mvn -v` |
| **Docker Desktop** | run the containers | docker.com | `docker --version` then `docker compose version` |
| **VS Code** or IntelliJ | read and edit the code | – | – |

> On Windows, start Docker Desktop **before** any `docker` command, and wait until the whale icon at the bottom left is green.

---

# 5. Run the project on your computer

## 5.1 Unzip the project

1. Unzip `securetask.zip`. You get a `securetask` folder.
2. Open a terminal (Git Bash) **in this folder**:

```bash
cd path/to/securetask
ls          # you should see pom.xml, Dockerfile, docker-compose.yml...
```

## 5.2 Run the tests

```bash
mvn verify
```

What this command does: it downloads the libraries (a few minutes the first time), compiles the code, runs the **25 tests**, measures **coverage** and generates the **SBOM**.

**Expected result**, at the end:

```
[INFO] Tests run: 25, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
```

To see code coverage, open `target/site/jacoco/index.html` in a browser: each class is colored green (tested) or red (not tested).

## 5.3 Quick mode: the API alone (no Docker)

```bash
mvn spring-boot:run
```

The API starts with an **in-memory** H2 database: data disappears when you stop it, which is handy for testing. Open:

- http://localhost:8080: a small welcome message in JSON;
- http://localhost:8080/swagger-ui.html: the **interactive documentation** of the API.

**Test the API with Swagger UI** (no command to type):

1. Open `POST /api/auth/register` → **Try it out** → replace the JSON with:
   ```json
   {"username":"aymen","email":"aymen@example.com","password":"MyPassword2026x"}
   ```
   → **Execute**. Expected response: **201**.
2. Open `POST /api/auth/login` → **Try it out** → `{"username":"aymen","password":"MyPassword2026x"}` → **Execute**. Copy the value of `accessToken` (without the quotes).
3. Click the **Authorize** button (padlock at the top), paste the token, **Authorize**, then **Close**.
4. Try `POST /api/tasks` with `{"title":"My first task","priority":"HIGH"}`, then `GET /api/tasks`.
5. Try an attack: `{"title":"<script>alert(1)</script>"}`. Expected response: **400**, the HTML is rejected.

Stop the API with **Ctrl + C** in the terminal.

## 5.4 Full mode: the whole stack with Docker Compose

This is the "like production" mode: PostgreSQL, API, Prometheus and Grafana.

**Step 1: create the password file.**

```bash
cp .env.example .env
```

**Step 2: fill in `.env`.** Open it in VS Code and replace every `change-me...` value. To generate a strong secret:

```bash
openssl rand -base64 48
```

Copy the result into `JWT_SECRET=`. Also make up passwords for `POSTGRES_PASSWORD`, `ADMIN_PASSWORD` (at least 12 characters, with upper case, lower case and a digit) and `GRAFANA_ADMIN_PASSWORD`.

> **Important:** the `.env` file is listed in `.gitignore`. It will **never** be sent to GitHub. This is on purpose: passwords must never be in Git.

**Step 3: build and start.**

```bash
docker compose up -d --build
```

- `up` starts the services, `-d` runs them in the background, `--build` builds the API image.
- The first time, allow 3 to 5 minutes (image downloads, compilation).

**Step 4: check.**

```bash
docker compose ps
```

Expected: 4 lines (`db`, `app`, `prometheus`, `grafana`). `app` and `db` must show **healthy**. If `app` shows *starting*, wait 30 seconds.

**Step 5: generate traffic and an attack.**

```bash
./scripts/demo.sh
```

The script creates a user and some tasks, checks the refusals (401, 403), then **simulates a brute force attack**: 5 responses 401, then **429** (account locked). It then sends 30 seconds of traffic.

> The script's messages are in French ("tentative" = attempt, "Terminé" = done).

**Step 6: look at the monitoring** (see part 9):

- Prometheus: http://localhost:9090
- Grafana: http://localhost:3000 (login: `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` from your `.env`)

**Stop:**

```bash
docker compose down        # stops everything, keeps the data
docker compose down -v     # stops everything and deletes the data
```

---

# 6. Create the accounts and secrets (you must do this yourself)

The pipeline needs 6 secrets. Follow these steps **in order**, and write down each value in a temporary file **outside the project** (delete it at the end).

## 6.1 Create the GitHub repository

1. On https://github.com: **New** button (new repository).
2. Name: `securetask`. Visibility: **Public** (CodeQL, the Security tab and SonarCloud are free for public repositories).
3. **Do not check anything** (no README, no .gitignore: the project already has them).
4. **Create repository**. Keep the page open: it shows the repository address.

## 6.2 SonarCloud (3 secrets)

1. Go to https://sonarcloud.io → **Log in** → **With GitHub**, and allow access.
2. If it is your first time: create an **organization** linked to your GitHub account (free plan).
3. **+** (top right) → **Analyze new project** → tick `securetask` → **Set Up**.
4. Choose "*Previous version*" for the new code definition if asked.
5. Write down the **Organization Key** and the **Project Key** (under the project's *Information*). These are the `SONAR_ORGANIZATION` and `SONAR_PROJECT_KEY` secrets.
6. **Turn off automatic analysis**: in the project, *Administration → Analysis Method* → **Automatic Analysis: OFF**. Otherwise the pipeline's analysis is rejected.
7. Token: avatar at the top right → **My Account → Security** → name `github-actions` → **Generate Token**. Copy it **right away** (it will not be shown again). This is the `SONAR_TOKEN` secret.

## 6.3 NVD key (1 secret)

The (US) NVD database lists all known vulnerabilities (CVEs). OWASP Dependency-Check downloads it.

1. Go to https://nvd.nist.gov/developers/request-an-api-key.
2. Enter your email and organization (your school), then accept the terms.
3. Click the link you receive by email: the key is displayed. Copy it. This is the `NVD_API_KEY` secret.

> Without this key, the first download of the database can take more than an hour.

## 6.4 Docker Hub (2 secrets)

1. Create an account on https://hub.docker.com (if you don't have one). Your **username** is the `DOCKERHUB_USERNAME` secret.
2. Avatar → **Account settings → Personal access tokens → Generate new token**.
3. Description `github-actions`, permissions **Read & Write** → **Generate**. Copy the token: this is the `DOCKERHUB_TOKEN` secret.

## 6.5 Add the 6 secrets to GitHub

In your GitHub repository: **Settings** → left menu **Secrets and variables → Actions** → **New repository secret** button. Add them one by one (exact name, in capitals):

| Name | Secret |
|---|---|
| `SONAR_TOKEN` | SonarCloud token |
| `SONAR_ORGANIZATION` | Organization Key |
| `SONAR_PROJECT_KEY` | Project Key |
| `NVD_API_KEY` | NVD key |
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub token |

You should see the 6 names in the list. The values are never shown again: this is normal.

> `GITHUB_TOKEN` is created automatically by GitHub on every run. Do not create it.

---

# 7. Push the code to GitHub and run the pipeline

## 7.1 First push

In the terminal, **inside the `securetask` folder**:

```bash
git init                                  # turns the folder into a Git repository
git add .                                 # stages all the files
git status                                # CHECK: .env must NOT be in the list
git commit -m "Initial commit - SecureTask DevSecOps"
git branch -M main                        # names the main branch "main"
git remote add origin https://github.com/<your-account>/securetask.git
git push -u origin main                   # sends the code
```

Replace `<your-account>` with your GitHub username. If Git asks for a password, use the browser login it offers, or a GitHub *Personal Access Token*.

## 7.2 Follow the pipeline

1. On GitHub, **Actions** tab. A **DevSecOps Pipeline** run is in progress (yellow circle).
2. Click it: you see the **job graph**, with arrows showing the order.
3. Click a job to see its steps, and a step to see its logs.
4. Symbols: 🟡 running, ✅ passed, ❌ failed, ⊘ skipped.

Total duration: 10 to 15 minutes (the Dependency-Check job is the longest the first time).

> If you pushed **before** adding the secrets, some jobs fail: this is normal. Add the secrets, then rerun: **Actions → DevSecOps Pipeline → Run workflow → Run workflow**, or the **Re-run all jobs** button.

## 7.3 Where to find the results

| Where | What you find there |
|---|---|
| Run page → **Summary** section (at the top) | the ✅/❌ **summary table**, test results, coverage, ZAP summary, confirmation that the image is signed |
| Run page → **Artifacts** at the bottom | downloadable reports (zip): tests, SBOM, Gitleaks, Dependency-Check, Trivy, ZAP |
| Repository **Security → Code scanning** tab | CodeQL, Trivy and Dependency-Check alerts, file by file |
| https://sonarcloud.io → your project | Quality Gate, bugs, vulnerabilities, coverage |
| https://hub.docker.com → your `securetask` repository | the published image, tags `latest` and the commit number |

## 7.4 Test a pull request (to see the dependency-review job)

```bash
git checkout -b test-pr
echo "" >> README.md
git commit -am "Test pull request"
git push -u origin test-pr
```

On GitHub: yellow banner **Compare & pull request** → **Create pull request**. The pipeline runs on the PR, with `dependency-review` but without `publish`. You can then **Merge** it.

---

# 8. The 11 pipeline jobs explained

Execution order:

```
 lint ──────────┐
 secrets-scan ──┤
 build-test ────┼──> codeql
                ├──> sonarcloud
                ├──> dependency-check
                └──> docker-scan ──> dast
 (PR) dependency-review                │
                    publish (main only, if everything is green)
                                       │
                                    summary
```

The jobs at the top run **at the same time** (in parallel). An arrow means "waits for the previous one to succeed".

For each job: **what it does**, **why it is useful**, **how to read the result**, and **what makes it fail**.

## Job 1: `lint` (actionlint + Hadolint)

- **What it does:** a "linter" is a spell checker for code. **actionlint** checks the pipeline file (YAML syntax, `${{ }}` expressions, bash scripts). **Hadolint** checks the Dockerfile.
- **Why:** without it, a typo in the pipeline only shows up after several minutes of running. Hadolint also flags bad security practices (container running as root, etc.).
- **Reading the result:** if all is well, the logs show nothing special. On error, the file and line number are shown, for example `devsecops.yml:42:9: ...`.
- **Fails if:** a syntax error or a Hadolint error is found.

## Job 2: `secrets-scan` (Gitleaks)

- **What it does:** it searches the **whole Git history** (every commit, not only the last one) for passwords, API keys or tokens written by mistake.
- **Why:** a secret deleted in a recent commit is still readable in the history. Bots scan GitHub constantly to collect these secrets.
- **Reading the result:** `no leaks found` = perfect. Otherwise the log shows the file, line, commit and type of secret.
- **Fails if:** a secret is found. **What to do:** revoke the secret (change it on the service concerned), then remove it from the code. Deleting it from Git is not enough.

## Job 3: `build-test` (Maven, JUnit, JaCoCo, CycloneDX)

- **What it does:** it compiles the project (`mvn verify`), runs the **25 tests**, measures **code coverage** and generates the **SBOM**.
- **Coverage** is the percentage of code executed by the tests (92.8% of lines here). The **Coverage Gate** fails the build if coverage drops below **80% of lines** or **60% of branches** (branches are the `if/else` paths).
- **The SBOM** (*Software Bill of Materials*) is the "list of ingredients" of the application: the 105 libraries and their versions. If a new vulnerability is announced tomorrow, you know right away whether you are affected.
- **Reading the result:** in the **Summary**, one line per test class and the coverage percentage. Artifacts: `test-reports` (JaCoCo report to open in a browser) and `sbom-cyclonedx`.
- **Fails if:** a test fails, or coverage is too low.

## Job 4: `codeql` (GitHub CodeQL)

- **What it does:** **static analysis** (SAST) of the Java code by GitHub. CodeQL follows the path of data, for example from user input to a SQL query, to find injections, deserialization flaws, etc.
- **Why a 2nd tool on top of SonarCloud?** Two different engines find different problems. This is the principle of defense in depth.
- **Reading the result:** **Security → Code scanning** tab. Each alert shows the line concerned and an explanation.
- **Note:** it only runs if the repository is **public** (free). For a private repository it is skipped automatically.

## Job 5: `sonarcloud` (SonarCloud)

- **What it does:** it sends the code and the coverage report to SonarCloud, which detects **bugs**, **vulnerabilities**, **security hotspots** (sensitive code to review by hand), **code smells** (code that is hard to maintain) and duplication.
- **The Quality Gate:** by default, "new code" must have no new issues, at least 80% coverage, less than 3% duplication, and 100% of hotspots reviewed. The job **waits** for SonarCloud's answer (`sonar.qualitygate.wait=true`).
- **Reading the result:** on sonarcloud.io, project page: **Passed** (green) or **Failed** (red), with details by category.
- **Expected security hotspot:** SonarCloud flags that CSRF is disabled in `SecurityConfig`. This is **intentional**: the API does not use cookies, the token is in a header. In SonarCloud, open *Security Hotspots*, click the hotspot and mark it **Safe**, with this justification.
- **Fails if:** the Quality Gate is red.

## Job 6: `dependency-check` (OWASP Dependency-Check)

- **What it does:** it compares every library in the project (Spring, Hibernate, Tomcat, PostgreSQL...) with the NVD database of known vulnerabilities.
- **Why:** most of an application's code comes from libraries. Log4Shell (2021) was a flaw in a logging library, and thousands of applications were affected without knowing it.
- **Reading the result:** `dependency-check-report` artifact → open `dependency-check-report.html`. Each vulnerable library is listed with its CVEs and their CVSS scores.
- **Fails if:** a library has a CVE with a **CVSS ≥ 7** (serious). **What to do:** update the library (often through the PR opened by Dependabot).

## Job 7: `dependency-review` (GitHub Dependency Review)

- **What it does:** **only on a pull request**, it looks at the dependencies **added or changed** by the PR.
- **Why:** it stops a new vulnerable library **before** it reaches `main`. It also checks **licenses**: a GPL or AGPL license can force you to publish the whole source code of the application. These licenses are therefore rejected.
- **Reading the result:** an automatic comment on the PR if there is a problem, and details in the job logs.
- **On a push to main:** it shows as *skipped*. This is normal.

## Job 8: `docker-scan` (Docker + smoke test + Trivy)

This job does four things:

1. **Builds the Docker image** from the `Dockerfile`. The build has two stages: Maven compiles in a first image, then only the `.jar` is copied into a small final image (JRE Alpine), with no compiler and no source code.
2. **Smoke test**: it actually starts the container and checks that `/actuator/health` answers `UP`, that a protected route answers **401** without a token, and that the process does **not run as root** (UID 10001).
3. **Trivy config**: it analyzes the Dockerfile as "infrastructure as code" and looks for misconfigurations.
4. **Trivy image**: it lists the vulnerabilities (CVEs) in the Alpine system packages and in the libraries of the `.jar` inside the image.

- **Reading the result:** the *Smoke test* step logs show `Health : UP`, `401` and `UID 10001`. The *Trivy image scan (table)* step shows a table of CVEs. The `trivy-report` artifact contains the SARIF report, also visible in Security → Code scanning.
- **Fails if:** the container does not start or runs as root, the Dockerfile has a HIGH/CRITICAL problem, or the image contains a HIGH/CRITICAL CVE **that already has a fix** (`ignore-unfixed`: we do not block on a flaw nobody can fix yet).

## Job 9: `dast` (OWASP ZAP)

- **What it does:** this is the most "realistic" test. The job:
  1. creates a `.env` file with **random** passwords (generated for this test only);
  2. starts the real stack (API + PostgreSQL) with Docker Compose;
  3. creates a test user and gets their **JWT token**;
  4. runs **OWASP ZAP** with this token. ZAP reads the API description (`/v3/api-docs`) and **attacks every route**: SQL injection, XSS, command injection, path traversal, etc.
- **Why:** SAST and SCA read the code. DAST attacks the **running** application, like a real attacker. Thanks to the token, protected routes are tested too.
- **Real example:** before delivery, ZAP found a **stored XSS** flaw and **500 errors** in this project that the tests did not see. They were fixed (details in the report, part 7).
- **Reading the result:** in the **Summary**, the ZAP table (PASS / WARN / FAIL). Full report in the `zap-report` artifact (open `zap-report.html`).
- **Fails if:** an alert marked **FAIL** in `.zap/rules.tsv` is triggered. WARN alerts are shown but do not block.

## Job 10: `publish` (Docker Hub + SBOM + provenance + Cosign)

- **When:** only on a **push to `main`**, and only if **all** previous checks are green. An unchecked image is never published.
- **What it does:**
  1. pushes the image to Docker Hub with two tags: `latest` and the commit number;
  2. attaches its **SBOM** and a **SLSA provenance** to the image (who built it, from which commit, with which pipeline);
  3. **signs** the image with **Cosign**, in *keyless* mode (no private key to keep: the GitHub workflow's identity is the proof);
  4. **verifies** the signature right away.
- **Why:** this protects against supply chain attacks. Anyone can prove that the image really comes from **your** pipeline and was not modified on the way.
- **Reading the result:** Summary → "Image publiée et signée" (image published and signed). Check from your PC (with Cosign installed):

```bash
cosign verify docker.io/<your-account>/securetask:latest \
  --certificate-identity-regexp "^https://github.com/<your-account>/securetask/.github/workflows/" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Job 11: `summary`

- **What it does:** it **always** runs, even if a job failed, and writes a table with each job's result: ✅ success, ❌ failure, ⏭️ skipped.
- **Why:** it gives an overview at a glance, also useful as a screenshot for the report.
- **Fails if:** at least one job failed. The pipeline then shows red.

## Bonus: Dependabot

The `.github/dependabot.yml` file asks GitHub to check **every week** whether the Maven libraries, the base Docker image or the GitHub actions have a new version. If so, Dependabot automatically opens a **pull request**. This PR goes through the whole pipeline: if everything is green, you just merge it.

## Security rules of the pipeline itself

- **Least privilege:** by default, each job can only **read** the repository. Only the jobs that need it get one extra right: publishing a security alert, commenting on a PR, or signing the image.
- **No secrets in the code:** all secrets are in GitHub Secrets. The DAST job's test token is masked (`***`) in the logs.
- **Concurrency:** if you push twice quickly, the first run is cancelled to save time.
- **Caches:** Maven libraries and the NVD database are kept between runs, to go faster.

> The text the pipeline writes in the Summary is in French, like the rest of the course material.

---

# 9. Monitoring: Prometheus and Grafana

## 9.1 How it works

1. The API constantly computes **metrics** (number of requests, response times, memory, failed logins...) and exposes them on `http://app:8081/actuator/prometheus`. Port 8081 is **internal**: it cannot be reached from outside.
2. **Prometheus** reads these metrics **every 15 seconds** and stores them. It also checks **alert rules**.
3. **Grafana** queries Prometheus and displays **charts**.

## 9.2 Prometheus (http://localhost:9090)

- **Status → Targets:** the `securetask` target must be **UP** (green).
- **Alerts:** the 6 alerts and their state: *inactive* (all good), *pending* (condition true, waiting for confirmation), *firing* (alert triggered).

| Alert | Fires when... |
|---|---|
| `SecureTaskDown` | the API has not answered for 1 minute |
| `HighServerErrorRate` | more than 5% of responses are 5xx errors |
| `HighHeapUsage` | Java memory is more than 90% full |
| `BruteForceSuspected` | more than 20 failed logins in 5 minutes |
| `AccountLockouts` | at least one account has been locked |
| `UnauthorizedSpike` | many 401/403 responses (someone is probing access) |

After `./scripts/demo.sh`, the **AccountLockouts** alert goes to **firing**: this proves that attack detection works.

- **Graph:** type a query, for example `securetask_auth_login_total`, then **Execute**, to see the login counters.

## 9.3 Grafana (http://localhost:3000)

1. Log in with the Grafana credentials from your `.env`.
2. **Dashboards** menu → **SecureTask** folder → **SecureTask - DevSecOps**.

Nothing has to be imported by hand: the data source and the dashboard are **created automatically** at startup (*provisioning*, `monitoring/grafana/` folder).

The dashboard has 4 sections (panel titles are in French):

| Section | What you see |
|---|---|
| **Vue d'ensemble** (overview) | API UP/DOWN, uptime, requests per second, error rate, number of tasks, active alerts |
| **Sécurité** (security) | successful (green), failed (orange) and locked (red) logins; 401/403/429 responses; locked accounts |
| **Trafic HTTP** (HTTP traffic) | requests per route, response time (p95 = 95% of requests are faster than this value), HTTP codes |
| **JVM et base** (JVM and database) | Java memory, CPU, PostgreSQL connections, threads, garbage collector |

At the top right, choose the time range (for example *Last 15 minutes*). The dashboard refreshes every 10 seconds.

---

# 10. Common problems and fixes

| Problem | Fix |
|---|---|
| `mvn: command not found` | Maven is not installed or not in the PATH. Use the Maven bundled with IntelliJ, or reinstall it |
| `docker compose up`: *required variable JWT_SECRET is missing* | the `.env` file does not exist or is incomplete (see 5.4) |
| `docker: Cannot connect to the Docker daemon` | start Docker Desktop and wait until it is ready |
| `port is already allocated` (8080, 3000 or 9090) | another application uses this port. Stop it (or the old `mvn spring-boot:run`) |
| `./scripts/demo.sh: Permission denied` | `chmod +x scripts/demo.sh`, or run `bash scripts/demo.sh` |
| Grafana: empty panels | run `./scripts/demo.sh` and wait 30 seconds. Check that the target is UP in Prometheus |
| `sonarcloud` job: *Automatic Analysis is enabled* | SonarCloud → Administration → Analysis Method → OFF |
| `sonarcloud` job: *Project not found* | check the `SONAR_ORGANIZATION` and `SONAR_PROJECT_KEY` secrets (no spaces) |
| `secrets-scan` job: *missing gitleaks license* | the repository belongs to a GitHub **organization**: get a free license on gitleaks.io and add the `GITLEAKS_LICENSE` secret |
| `dependency-check` job very long or 403 error | NVD key missing or not yet activated (click the link in the email) |
| `dependency-check` job: *CVSS score ≥ 7* | a new vulnerability was published: update the library (Dependabot PR) |
| `docker-scan` job: CVE in Trivy | rerun the job (the base image gets updated) or raise the Spring Boot version in `pom.xml` |
| `publish` job: *unauthorized* | wrong or read-only Docker Hub token: create a new one with **Read & Write** |
| `git push` rejected | check the repository address (`git remote -v`) and log in to GitHub |

---

# 11. Preparing for the oral: likely questions

**Why DevSecOps rather than a security audit at the end?**
Because a flaw found at commit time takes minutes to fix, while in production it can cost a data leak. The automatic checks run on every change, with no human effort.

**What is the difference between SAST, SCA and DAST?**
SAST reads **our code** without running it (SonarCloud, CodeQL). SCA checks **other people's libraries** that we use (Dependency-Check). DAST attacks the **running application** (ZAP). They complement each other: ZAP found an XSS that the other two did not see.

**Why doesn't the Docker image run as root?**
If an attacker takes control of the application, they only get the rights of a limited user (UID 10001), not those of the container's administrator. The pipeline's smoke test checks this every time.

**Why is CSRF protection disabled?**
A CSRF attack relies on **cookies**, which the browser sends automatically. Our API does not use cookies: the JWT is in the `Authorization` header, which a malicious site cannot add. This is documented in the code.

**Why answer 404 and not 403 when someone requests another user's task?**
A 403 would confirm that the task exists. A 404 gives the attacker no information.

**What are the SBOM and the Cosign signature for?**
The SBOM is the list of ingredients of the image, and lets you react quickly to a new vulnerability. The signature proves that the published image really comes from our pipeline and was not modified. These are software supply chain protections.

**What is a false positive, and how did you handle it?**
It is an alert that does not match a real flaw. ZAP reported a SQL injection on sign-up, but the real cause was a response that changed from one call to the next. Instead of disabling the rule, I fixed the cause: the rule stays active to catch a real injection.

**How do you detect an attack in production?**
With the security metrics (failed logins, locked accounts, 401/403 responses) shown in Grafana, and the Prometheus alerts `BruteForceSuspected`, `AccountLockouts` and `UnauthorizedSpike`.

---

# 12. Final checklist

- [ ] `mvn verify` → BUILD SUCCESS, 25 tests
- [ ] `docker compose up -d --build` → 4 services, `app` and `db` healthy
- [ ] `./scripts/demo.sh` → 429 on the 6th attempt
- [ ] Prometheus: target UP, AccountLockouts alert *firing*
- [ ] Grafana: SecureTask dashboard filled with data
- [ ] GitHub repository created and code pushed (without `.env`)
- [ ] SonarCloud: project created, automatic analysis **OFF**
- [ ] 6 GitHub secrets added
- [ ] Pipeline: all jobs green (dependency-review *skipped* on main)
- [ ] Image visible on Docker Hub, `cosign verify` OK
- [ ] CSRF hotspot marked *Safe* in SonarCloud
- [ ] The 15 screenshots added to the report

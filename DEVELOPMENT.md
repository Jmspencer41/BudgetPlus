# Developing Budget+

This guide is for people working on the code. If you just want to run the app, see [README.md](README.md). For a deep tour of how the code fits together (every endpoint, table, rule, and screen), read [CONTEXT.md](CONTEXT.md) first. It is the source of truth for the architecture.

* [Stack and layout](#stack-and-layout)
* [Code conventions](#code-conventions)
* [Linux](#linux)
* [Windows with WSL](#windows-with-wsl)
* [Everyday tasks (both platforms)](#everyday-tasks-both-platforms)
* [Releasing](#releasing)
* [Known issues and roadmap](#known-issues-and-roadmap)

---

## Stack and layout

| Part      | Tech                                                            |
| --------- | --------------------------------------------------------------- |
| Backend   | Java 21, Spring Boot 3.3, Maven, stateless JWT auth             |
| Database  | PostgreSQL 16, Flyway migrations, JPA with `ddl-auto: validate` |
| Frontend  | Flutter (web, Android, iOS, desktop from one codebase)          |
| Packaging | Docker multi stage build, Docker Compose, GitHub Container Registry |

| Path                                   | What it is                                                        |
| -------------------------------------- | ----------------------------------------------------------------- |
| `src/main/java/com/spencerplus/budget` | API code. One package per feature (`user`, `budget`, `category`, `transaction`, `merchant`, `incomesource`, ...) plus `config` for security |
| `src/main/resources/application.yml`   | API config. Reads `DB_USER`, `DB_PASSWORD`, and `JWT_SECRET` from the environment |
| `src/main/resources/db/migration`      | Flyway SQL files (`V1__...sql` to `V8__...sql`)                   |
| `src/test/java`                        | JUnit and Mockito tests (no database or Spring needed)            |
| `src/frontend_app`                     | Flutter client. `lib/api.dart` holds all HTTP calls, `lib/ledger.dart` holds app state |
| `Dockerfile`                           | Stage 1 builds Flutter web, stage 2 builds the jar with the web build in `static/`, stage 3 is the JRE runtime |
| `docker-compose.yml`                   | Builds from source: `db` (Postgres) and `api` (the app)           |
| `docker-compose.release.yml`           | Same stack, but pulls the published image from GHCR               |
| `.github/workflows/release.yml`        | Tests, then publishes the image when a `v*` tag is pushed         |
| `.env.example`                         | Template for `.env` (`DB_USER`, `DB_PASSWORD`, `TZ`, `JWT_SECRET`) |

When the full stack runs in Docker, `http://localhost:8080` serves both the web UI and the API under `/api/...`. The web build is compiled with `API_BASE=same-origin`, so it talks to whatever address the page was loaded from.

---

## Code conventions

* **Layering:** Controller calls Service, Service calls Repository. A Controller never touches a Repository.
* **Feature pattern:** migration, Entity, Repository, Service, Controller, plus a `CreateXRequest` record and an `XResponse` record. Never return an Entity from a controller.
* **Access first:** every service method calls `AccessService` (viewer, editor, owner, or admin check) before it does anything else, including before saying whether a row exists. The signed in user always comes from the token, never from a request field.
* **No Lombok.** Write getters and setters by hand.
* **Plain `for` loops** instead of Streams.
* **Money is `long` cents.** Primary keys are UUIDs. Enums are stored as strings.
* **Derived values** (budget total, category remaining, history, paydays) are calculated on request, never stored.
* **Never edit a migration that has already run.** V1 to V9 are frozen because real servers run them. Add a new one. The next is `V10__description.sql`.
* Keep dependencies minimal. End users should only ever need `docker compose up`.
* Run `mvn test` before every commit. The Docker build skips tests (`-DskipTests`), so a broken test does not stop an image from building (the release workflow does run them).

---

## Linux

Tested on Fedora and Arch. Ubuntu and Debian commands are shown too.

### 1. Install tools

| Tool                    | Needed for                                        |
| ----------------------- | ------------------------------------------------- |
| Git                     | Always                                            |
| Docker Engine + Compose | Always (database and full stack)                  |
| JDK 21 + Maven          | Running or debugging the API outside Docker, running tests |
| Flutter SDK             | Only if you work on the frontend with hot reload, or run the Dart tests without Docker |

Fedora:

```bash
sudo dnf install git java-21-openjdk-devel maven
```

Ubuntu or Debian:

```bash
sudo apt update
sudo apt install git openjdk-21-jdk maven
```

Docker: follow the [Docker Engine install guide](https://docs.docker.com/engine/install/) for your distro, then let your user run it without `sudo`:

```bash
sudo usermod -aG docker "$USER"     # add yourself to the docker group
# log out and back in
docker compose version              # confirm it works
```

Flutter (optional): follow the [Flutter Linux install guide](https://docs.flutter.dev/get-started/install/linux), then run `flutter doctor`.

Check Java:

```bash
java -version    # should say 21
mvn -version     # should also report Java 21
```

### 2. Clone and configure

```bash
git clone git@github.com:Jmspencer41/budget-app.git   # or the https URL
cd budget-app
cp .env.example .env
```

Open `.env` and fill in the two values that have no default:

```bash
openssl rand -base64 24     # paste as DB_PASSWORD
openssl rand -base64 48     # paste as JWT_SECRET (at least 32 characters, required)
```

Without `JWT_SECRET`, `docker compose` refuses to start and the API fails at startup with `Could not resolve placeholder 'JWT_SECRET'`.

### 3. Run it

Pick the mode that fits what you are working on. Commands for all three are below.

| Mode                     | When to use it                                    |
| ------------------------ | ------------------------------------------------- |
| **A. Full stack in Docker** | Trying the app end to end, checking a release build |
| **B. API from your IDE**    | Backend work. Fast restarts, breakpoints          |
| **C. Flutter with hot reload** | Frontend work                                  |

#### A. Full stack in Docker

```bash
docker compose up -d --build      # build both images and start in the background
docker compose logs -f api        # watch startup; Ctrl+C stops watching, not the app
```

Open http://localhost:8080. On a fresh database the app shows **Set up your server**; the account you create there is the admin (see "First run" below).

#### B. API from your IDE or Maven

Postgres is **not** published to the host by default. For local debugging, create `docker-compose.override.yml` next to the main file (it is gitignored, and Compose loads it automatically):

```yaml
services:
  db:
    ports:
      - "127.0.0.1:5432:5432"
```

Run only Postgres in Docker:

```bash
docker compose up -d db
```

Then start the API on your machine. Maven does not read `.env`, so export the values first:

```bash
set -a; source .env; set +a      # load every line of .env into this shell
mvn spring-boot:run
```

In Eclipse or IntelliJ, run `BudgetApplication` and add `DB_USER`, `DB_PASSWORD`, and `JWT_SECRET` to the run configuration's environment. (`application.yml` falls back to `budgetapp` / `localdev` for the database login, but `JWT_SECRET` has no default.)

If the `api` container is also running, stop it first so port 8080 is free: `docker compose stop api`.

When run on the host, the API uses your machine's time zone for "today" (category periods), not the `TZ` in `.env`.

#### C. Flutter with hot reload

Start the backend with mode A or B, then:

```bash
cd src/frontend_app
flutter pub get
flutter run -d chrome --dart-define=API_BASE=http://localhost:8080
```

In the `flutter run` terminal: `r` hot reload, `R` hot restart, `q` quit.

Other targets: `flutter run -d linux --dart-define=API_BASE=http://localhost:8080`, or on an Android emulator `--dart-define=API_BASE=http://10.0.2.2:8080` (`10.0.2.2` is the emulator's name for your computer).

Leaving out `--dart-define=API_BASE=...` puts the app in **local only mode**: everything is stored on the device and nothing is sent to the API. Local only mode has no category periods and keeps the password in plain text on the device.

### First run (every fresh database)

There is no public signup. On an empty database the app opens on **Set up your server**, and the first account becomes the **admin**. The admin then adds accounts in **Settings** (the initials button on the Overview tab, admins only). To script it instead:

```bash
curl -s -X POST http://localhost:8080/api/users/setup -H "Content-Type: application/json" \
  -d '{"firstName":"Test","lastName":"Admin","email":"admin@example.com","password":"password123"}'
```

---

## Windows with WSL

On Windows, do all development inside WSL (Ubuntu). You get the same commands as Linux, and Docker runs natively.

### 1. Install WSL and Ubuntu

In PowerShell **as Administrator**:

```powershell
wsl --install -d Ubuntu      # installs WSL2 and Ubuntu
```

Reboot, open **Ubuntu** from the Start menu, and create your Linux user.

### 2. Install Docker

Choose one:

* **Docker Desktop (easier):** install [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/). In *Settings > Resources > WSL integration*, turn on your Ubuntu distro. `docker` then works inside Ubuntu.
* **Docker Engine inside WSL (lighter, no Desktop license questions):** follow the Ubuntu steps from the [Docker Engine install guide](https://docs.docker.com/engine/install/ubuntu/) inside the Ubuntu terminal. Recent WSL has systemd on by default, so the Docker service starts normally.

Check from the Ubuntu terminal:

```bash
docker compose version
```

### 3. Install the rest inside Ubuntu

```bash
sudo apt update
sudo apt install git openjdk-21-jdk maven
```

Flutter (optional): install it inside Ubuntu with the [Flutter Linux install guide](https://docs.flutter.dev/get-started/install/linux). For the Windows desktop target only, install Flutter on Windows instead.

### 4. Clone into the Linux file system

Clone into your Ubuntu home folder, **not** under `/mnt/c/...`. Builds on the Windows drive are many times slower and file watching breaks.

```bash
cd ~
git config --global core.autocrlf input    # keep LF line endings so scripts and SQL stay clean
git clone git@github.com:Jmspencer41/budget-app.git
cd budget-app
cp .env.example .env                       # then fill in DB_PASSWORD and JWT_SECRET (see Linux step 2)
```

You can open the folder from Windows Explorer at `\\wsl$\Ubuntu\home\<your-linux-user>\budget-app`.

### 5. Editor

* **VS Code:** install the *WSL* extension, then run `code .` from the repo folder in Ubuntu.
* **IntelliJ IDEA:** open the project from the `\\wsl$\...` path; IntelliJ detects WSL and uses the JDK inside it.

### 6. Run it

Every command in the Linux section works unchanged in the Ubuntu terminal. WSL forwards `localhost`, so open http://localhost:8080 in your normal Windows browser.

Flutter web from inside WSL has no Chrome to launch, so serve it and open it from Windows:

```bash
cd src/frontend_app
flutter pub get
flutter run -d web-server --web-port 5000 --dart-define=API_BASE=http://localhost:8080
```

Then browse to http://localhost:5000 in Windows. Press `r` in the terminal to hot reload, then refresh the browser.

### Windows troubleshooting

| Problem                                    | Fix                                                                 |
| ------------------------------------------ | ------------------------------------------------------------------- |
| `docker: command not found` in Ubuntu       | Turn on WSL integration in Docker Desktop, or install Docker Engine in WSL |
| Port 8080 or 5432 already in use            | Something on Windows is using it. Stop it, or change the left port in `docker-compose.yml` (`"8081:8080"`) |
| Very slow builds                            | Repo is under `/mnt/c`. Move it to `~`                               |
| `bad interpreter: /bin/bash^M`              | CRLF line endings. Set `core.autocrlf input` and reclone            |

---

## Everyday tasks (both platforms)

All commands run from the repo root unless noted.

### Start, stop, rebuild

```bash
docker compose up -d --build     # rebuild after code changes and restart
docker compose ps                # what's running and healthy
docker compose logs -f api       # follow the API log
docker compose stop              # stop, keep containers and data
docker compose down              # remove containers, keep data
docker compose down -v           # remove containers AND wipe the database
```

After `down -v`, the app notices the server needs setup again and drops its old saved session by itself. If the UI still looks stale, clear the site data for `localhost:8080` (DevTools, Application, Clear site data) and hard refresh (Ctrl+Shift+R); browsers cache the favicon and Flutter's service worker caches assets.

If a Docker build fails, the previous image keeps running, so read the build output. If every step says `CACHED` after you changed a file, the change was not saved to disk.

### Get the latest code

```bash
git checkout main
git pull
docker compose up -d --build
```

### Work on a branch

```bash
git checkout -b feature/short-name     # new branch from main
# ...edit, then:
git add -A
git commit -m "Short description of the change"
git push -u origin feature/short-name  # then open a pull request on GitHub
```

Before `git add -A`, run `git status` and make sure no `.env`, `target/`, or other secrets and build output are staged.

### Test

Backend (JUnit 5 and Mockito; no database, no Docker, and no Spring context needed):

```bash
mvn test                              # every test
mvn test -Dtest=UserServiceTest       # one class
```

Frontend, with Flutter installed:

```bash
cd src/frontend_app
flutter test
```

Frontend, without Flutter installed (runs in the Flutter Docker image; nothing is written back to your folder; the `z` on the volume is for SELinux on Fedora):

```bash
docker run --rm -v "$PWD/src/frontend_app":/src:ro,z ghcr.io/cirruslabs/flutter:stable \
  sh -c "cp -r /src /app && cd /app && flutter pub get && flutter test"
```

Current coverage: eight Java test classes (`UserServiceTest`, `BudgetMemberServiceTest`, `CategoryPeriodTest`, `TemporaryCategoryTest`, `TemporaryCategoryServiceTest`, `BudgetServiceTotalsTest`, `IncomeSourcePayDatesTest`, `MerchantServiceTest`, 61 tests) and five Dart test files (`widget_test`, `pay_dates_test`, `account_session_test`, `temporary_category_test`, `temporary_screens_test`, 38 tests). Testcontainers is in the pom but unused. Nothing yet covers the controllers, the security filters, the update endpoint for transactions, or database behavior. Tests here are very welcome.

Quick API smoke test (every route except setup and login needs a token):

```bash
# 1. On a fresh database, create the admin and keep the token
TOKEN=$(curl -s -X POST http://localhost:8080/api/users/setup -H "Content-Type: application/json" \
  -d '{"firstName":"Ada","lastName":"Lovelace","email":"ada@example.com","password":"secret123"}' \
  | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")

# Later, log in instead:
# TOKEN=$(curl -s -X POST http://localhost:8080/api/users/login -H "Content-Type: application/json" \
#   -d '{"email":"ada@example.com","password":"secret123"}' | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")

# 2. Use it
curl -s -H "Authorization: Bearer $TOKEN" http://localhost:8080/api/budgets     # [] on a fresh install
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/api/budgets      # 401 without a token
```

CONTEXT.md section 8 has a longer curl walkthrough (budget, category, expense, income). Save IDs from responses into shell variables instead of pasting placeholders literally.

### Look at the database

Postgres is not published to the host, so use the container:

```bash
docker exec -it budget-db psql -U budgetapp -d budgetapp   # use your DB_USER
```

Useful inside psql:

```sql
\dt                                    -- list tables
select version, description, success from flyway_schema_history order by installed_rank;
select email, is_admin from users;
```

Press `q` to leave the pager and `\q` to exit.

### Add a database change

1. Create `src/main/resources/db/migration/V10__what_it_does.sql` (two underscores).
2. Update the Entity to match, since Hibernate validates the schema on startup and the app refuses to start on a mismatch.
3. Rebuild: `docker compose up -d --build`.

If Flyway reports a checksum mismatch, an applied migration was edited. Revert the edit and put the change in a new migration instead. On a throwaway local database you can also wipe with `docker compose down -v`.

### Add a feature (the usual order)

1. Migration (if the schema changes), Entity, Repository.
2. Request and response records, Service (with the `AccessService` check first), Controller.
3. A JUnit test for the service (see `BudgetMemberServiceTest` for the Mockito style).
4. Client: `api.dart` call, `ledger.dart` method (local and remote mode), then the screen or dialog.
5. Update CONTEXT.md (endpoint tables, relevant section, change log).

### API reference

The full table (methods, bodies, who may call each route, status codes) is in [CONTEXT.md section 8](CONTEXT.md#8-api-reference). In short:

| Area         | Endpoints |
| ------------ | --------- |
| Users        | `GET/POST /api/users/setup` (open, first run only), `POST /api/users/login` (open), `POST /api/users` (admin only), `GET /api/users/by-email?email=` |
| Budgets      | `POST`, `GET`, `PUT /{id}`, `DELETE /{id}` on `/api/budgets`, plus `/{id}/total`, `/{id}/remaining`, `/{id}/income?asOf=` |
| Members      | `POST /api/budgetmembers`, `GET /api/budgetmembers/budget/{budgetId}`, `DELETE /api/budgetmembers/{id}` |
| Categories   | `POST`, `PUT /{id}`, `DELETE /{id}`, `GET /budget/{budgetId}`, `GET /{id}/remaining`, `GET /{id}/history?periods=` on `/api/categories` |
| Transactions | `POST`, `PUT /{id}`, `DELETE /{id}`, `GET /category/{categoryId}?from=&to=` on `/api/transactions` |
| Stores       | `GET /api/merchants/budget/{budgetId}` (stores are created through transactions) |
| Income       | `/api/incomesources` (`POST`, `PUT /{id}`, `DELETE /{id}`, `GET /budget/{budgetId}?asOf=`) and `/api/incomeentries` (`POST`, `DELETE /{id}`, `GET /source/{incomeSourceId}`) |

---

## Releasing

Releases are driven by git tags. The **Release image** workflow (`.github/workflows/release.yml`) runs `mvn test`, then builds the Dockerfile and pushes `ghcr.io/jmspencer41/budget-app` with the version tag and `latest`. The full steps are in the "Releasing a new version" section of [README.md](README.md#releasing-a-new-version-maintainers). Note that the workflow does not run the Dart tests, so run them yourself first.

---

## Known issues and roadmap

The complete, current lists are in [CONTEXT.md](CONTEXT.md) sections 14 (known limitations) and 15 (roadmap). The highlights:

### Known issues

**Backend**

* Editing a category rewrites its past periods: history uses the category's current limit and schedule for every period. Fixing it needs stored limit versions (a V10 migration).
* Editors can change or delete anyone's expenses and income (decision pending).
* No way to change a member's role, transfer ownership, leave a budget, change a password, or delete a user or account. The admin resets passwords from the server.
* `GET /api/users/by-email` lets any signed in user look up any email.
* Tokens last 7 days and cannot be revoked; CORS allows any origin; the server has no password minimum or `@Email` validation.
* Income entries can be logged against scheduled paychecks through the API and are then never counted.
* Scheduled paychecks are calculated from the schedule, not stored or generated, and every paycheck is assumed to be the same amount.
* Test coverage is thin (see Test above).

**Frontend**

* Some screens do not yet hide every action a viewer cannot do. The server still blocks them.
* Many sequential requests on every load.
* Local only mode has no category periods and stores its password in plain text.
* Android package is still `com.example.frontend_app` and cleartext HTTP is allowed; iOS and macOS need a Mac and still have default icons.

**Deployment**

* The runtime image runs as root, `flutter:stable` is not pinned, and the image is amd64 only.
* Every release, including betas, moves the `latest` tag.

### Roadmap

1. Decide how edited categories should affect history; add tests for the update endpoints.
2. Account tools: change password, admin list and remove accounts, lock down `by-email`, stricter validation.
3. Member roles: change role, transfer ownership, leave a budget, invites.
4. Deleting a user (needs a decision for shared budgets).
5. Fewer requests on load; hide role-restricted actions everywhere.
6. Testcontainers tests for controllers, cascades, and access rules; Dart tests in CI.
7. Android build; iOS needs a Mac.
8. Pick the final app name (Budget+ for now).

Stretch goals: charts and analytics, receipt uploads, investment and retirement accounts. Suggestions are welcome as [GitHub issues](https://github.com/Jmspencer41/budget-app/issues).

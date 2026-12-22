# Project Context

This document explains how the whole project works: what each piece does, how the pieces talk to each other, how data moves from a button tap in the app to a row in Postgres, and what is still missing. It is written so a new contributor (or an AI assistant) can read it once and understand the codebase without opening every file.

Last reviewed against the code: December 21, 2026 (Java packages, controllers, migrations, tests, the Docker and CI files, and the Flutter `lib/` folder), after adding temporary categories. See [section 17](#17-change-log) for what changed.

**Status:** version `1.0.0-beta.4` in `pom.xml` and `pubspec.yaml` (the latest published tag is `v1.0.0-beta.3.1` until beta 4 is tagged). The launch fix list is finished (section 15.1), the Docker image is published to GHCR on every `v*` tag, categories and expenses can be edited, and categories can be **temporary** (a window of dates, once or every year). What is left is the stretch goals in section 15.3 and a few open design decisions (section 14).

**Quick orientation for a new AI agent:** read sections 1, 3, 5.4, 5.6, and 13 first (what it is, the layers, the access rules, the conventions). Then look at section 14 (what is deliberately missing) before proposing changes. Rules that are easy to break: never edit Flyway migrations V1 to V9 (next is V10), never return entities from controllers, every service method calls `AccessService` first, money is whole cents, and the signed in user always comes from the token.

---

## Table of contents

1. [What this project is](#1-what-this-project-is)
2. [Repository layout](#2-repository-layout)
3. [How the pieces fit together](#3-how-the-pieces-fit-together)
4. [Running the project](#4-running-the-project)
5. [Backend (Spring Boot)](#5-backend-spring-boot)
6. [Database (Postgres and Flyway)](#6-database-postgres-and-flyway)
7. [Backend features, one by one](#7-backend-features-one-by-one)
8. [API reference](#8-api-reference)
9. [Derived values, category periods, and income](#9-derived-values-category-periods-and-income)
10. [Frontend (Flutter)](#10-frontend-flutter)
11. [How the frontend maps to the backend](#11-how-the-frontend-maps-to-the-backend)
12. [Docker build and deployment](#12-docker-build-and-deployment)
13. [Project conventions and rules](#13-project-conventions-and-rules)
14. [Known limitations](#14-known-limitations)
15. [Roadmap](#15-roadmap)
16. [Handy commands](#16-handy-commands)
17. [Change log](#17-change-log)

---

## 1. What this project is

An open source, self hosted budgeting app. The main idea is **shared budgets**: a household can keep one budget that several people work on, each with a role (`OWNER`, `EDITOR`, or `VIEWER`), while each person still logs their own spending and income under it.

- **Owner**: manages the budget itself (rename, delete) and its people (add, remove). Also does everything an editor can.
- **Editor**: adds and removes categories, expenses, income sources, and income entries.
- **Viewer**: reads only.

Separate from budget roles, each server has one **admin account**: the first account created on a fresh install. The admin uses the app like anyone else and is the only one who can create accounts for other people (Settings). There is no public signup.

Inside a budget:

- **Categories** are either a **recurring spending limit** (for example, $400 a month for groceries) or a **savings goal** (for example, $2,000 for a vacation). Recurring categories reset on their own schedule (daily through yearly), and every past period can be looked back at.
- **Temporary categories** are one limit for a window of dates, for example a $600 Christmas fund from October 1 to December 31, or a $2,000 gaming PC budget that ends on the date you want it bought by. **Every temporary category has an end date** (the server refuses one without), so it always moves to Past and upcoming on its own. A temporary category either runs once or **comes back every year** on the same dates. It only shows in the main list while it is running; before it starts and after it ends it moves to **Past and upcoming**, where it can still be opened, edited, and logged against. Spending outside its dates does not count toward it (the app warns before logging it).
- **Transactions** are purchases logged against a category by a specific user. They count against a limit or toward a goal.
- **Income sources** are things like a paycheck or a side job. Each one belongs to one user and sends money to one budget. A scheduled paycheck has a frequency and an **anchor date** (one real payday), and every payday is calculated from it, so the app can show how much has actually come in this month so far, not a monthly average.
- **Income entries** are individual payments logged by hand for irregular income (a side hustle).

It is **API first**. The backend is a Spring Boot REST API that returns JSON and requires a sign in token. The client is a Flutter app that can build for web, Android, iOS, Linux, macOS, and Windows from one codebase. No client ever talks to the database directly.

It ships as **Docker Compose**: one container for the app (the API plus the compiled Flutter web app) and one container for Postgres. The first deployment runs at `budget.spencerplus.com` behind Nginx Proxy Manager and Cloudflare. A prebuilt image is published to GHCR (`ghcr.io/jmspencer41/budget-app`) by GitHub Actions on every `v*` tag (section 12.3), and `docker-compose.release.yml` runs that image instead of building from source.

The final app name is still officially undecided, but "Budget+" is now used everywhere users see it (docs, the Flutter app title, the web manifest, the Android label). "Budget Buddy" survives only in internal identifiers: the device storage keys `budget_buddy_ledger_v2` / `_v1` (leave them alone, renaming would drop saved local data) and the old README "name note".

License: **AGPL-3.0**.

---

## 2. Repository layout

```
budget-app/
├── pom.xml                      Maven build for the backend (like package.json for Java)
├── Dockerfile                   3-stage build: Flutter web → Maven jar → JRE runtime
├── docker-compose.yml           Builds from source: Postgres (budget-db) and the app (budget-api)
├── docker-compose.release.yml   Same stack but pulls the published GHCR image (attached to each GitHub Release)
├── .github/workflows/release.yml  On a `v*` tag: run `mvn test`, then build and push the image to GHCR
├── .dockerignore                Keeps .git, target/, Flutter build output, and *.md out of the Docker context
├── .env.example                 Template for DB_USER, DB_PASSWORD, TZ, JWT_SECRET (copy to .env)
├── .env                         Real values. Gitignored. Never commit.
├── .gitignore                   Secrets, build output, IDE files, and Flutter's per-machine generated files
├── CONTEXT.md                   This file
├── DEVELOPMENT.md               Contributor setup (Linux and WSL), tests, releasing
├── README.md                    End user install, deployment, and maintainer release guide
├── LICENSE                      AGPL-3.0
├── docs/
│   ├── sql_table_diagram.drawio Database diagram (open with draw.io; may not show `merchants` yet)
│   └── .$sql_table_diagram.drawio.bkp   Accidentally committed draw.io lock file (safe to delete)
└── src/
    ├── test/java/com/spencerplus/budget/
    │   ├── budgetmembers/BudgetMemberServiceTest.java   Mockito tests for adding members
    │   ├── category/CategoryPeriodTest.java             Period date math
    │   ├── category/TemporaryCategoryTest.java          Window math and validation rules for temporary categories
    │   ├── category/TemporaryCategoryServiceTest.java   Remaining amount and history for temporary categories (Mockito)
    │   ├── budget/BudgetServiceTotalsTest.java          Budget totals skip goals and inactive temporary categories
    │   ├── merchant/MerchantServiceTest.java            Store name keys, cleaning, find-or-create
    │   ├── incomesource/IncomeSourcePayDatesTest.java   Pay date math
    │   └── user/UserServiceTest.java                    Setup, admin-only account creation, login
    ├── main/
    │   ├── java/com/spencerplus/budget/
    │   │   ├── BudgetApplication.java     Spring Boot entry point (main method)
    │   │   ├── config/                    SecurityConfig, JwtService, JwtAuthFilter, AccessService, ApiExceptionHandler
    │   │   ├── user/                      Accounts, first run setup, login, token response
    │   │   ├── budget/                    Budgets, rename, totals, income summary
    │   │   ├── budgetmembers/             Who is on which budget, with what role
    │   │   ├── category/                  Spending limits, savings goals, periods and history
    │   │   ├── transaction/               Purchases logged against categories
    │   │   ├── merchant/                  Stores (where a purchase was from), one list per budget
    │   │   ├── incomesource/              Paychecks and side jobs
    │   │   └── incomeentry/               Individual payments received
    │   └── resources/
    │       ├── application.yml            Port, database, JPA, Flyway, JWT secret
    │       ├── db/migration/V1..V9        Flyway SQL files that build the schema
    │       └── static/                    (Only exists during the Docker build) the Flutter web app
    └── frontend_app/                      The Flutter client (see section 10)
        ├── pubspec.yaml
        ├── lib/                           ALL the app's Dart code lives here
        │   └── screens/                   account, setup, settings, overview, budgets, category history, income
        ├── assets/fonts/                  Bundled Inter font (Regular, Medium, SemiBold, Bold; OFL license)
        ├── test/                          widget_test, pay_dates_test, account_session_test, temporary_category_test, temporary_screens_test
        ├── web/                           index.html, manifest, favicon, icons, logo source images
        ├── android/ ios/ linux/ macos/ windows/   Native shells per platform (mostly generated)
        └── analysis_options.yaml          Lint rules
```

The earlier helper scripts and extra guides (`start-server.sh`, `start.ps1`, `linuxInstructions.md`, `windowsInstructions.md`, `scripts/seed_test_data.sql`, `docs/overview.md`) were deleted from the repo. Older change log entries still mention them. Use `docker compose` directly and `README.md` for setup.

Not committed (see `.gitignore`): `target/`, `.env`, `docker-compose.override.yml`, `android/local.properties`, every `Flutter/ephemeral/` folder, `ios/Flutter/Generated.xcconfig`, `ios/Flutter/flutter_export_environment.sh`, and the generated plugin registrants for Android and iOS. Those files hold machine-specific paths.

---

## 3. How the pieces fit together

```
┌────────────────────────────────────────────────────────────────┐
│ Flutter app (web, Android, desktop)                            │
│                                                                │
│   screens/*.dart  ──calls──►  Ledger (ledger.dart)             │
│                               │  holds all app state            │
│                               │  saves a copy to the device     │
│                               ▼                                 │
│                          BudgetApi (api.dart)                   │
│                               │  only when API_BASE is set      │
│                               │  sends Authorization: Bearer    │
└───────────────────────────────┼────────────────────────────────┘
                                │ HTTP + JSON
                                ▼
┌────────────────────────────────────────────────────────────────┐
│ budget-api container (Spring Boot, port 8080)                  │
│                                                                │
│   Security filter chain: CORS, JwtAuthFilter, /api/** needs     │
│   a valid token (except first run setup and login)              │
│        ▼                                                       │
│   Controller   receives the request, validates the body         │
│        ▼                                                       │
│   Service      AccessService role check, then business logic    │
│        ▼                                                       │
│   Repository   Spring Data JPA, generates SQL                    │
│        ▼                                                       │
│   Entity       Java object that maps to one table row           │
└───────────────────────────────┼────────────────────────────────┘
                                │ JDBC (internal Docker network only)
                                ▼
┌────────────────────────────────────────────────────────────────┐
│ budget-db container (Postgres 16, not published to the host)   │
│   data lives in the db_data Docker volume                       │
│   schema created by Flyway migrations on API startup            │
└────────────────────────────────────────────────────────────────┘
```

In the Docker build, the compiled Flutter web app is copied into the jar's `static/` folder, so **one container serves both the web UI and the API** on port 8080. Spring Boot automatically serves anything in `static/` at the root path. Those static files are outside `/api/**`, so they load without a token. The web build talks to the same address the page was loaded from (`API_BASE=same-origin`), so it works at `http://localhost:8080`, a LAN address, or `https://budget.spencerplus.com` without rebuilding.

### A request, start to finish

Here is what happens when a signed in user adds a $42.50 grocery expense:

1. The user fills in the expense dialog (`dialogs.dart`) and taps **Add**. The dialog returns an `Expense` object.
2. `CategoryScreen` calls `ledger.addExpense(budgetId, categoryId, expense)`.
3. `Ledger` sees that it is in remote mode, so it calls `_api.addExpense(...)` inside `_remoteAction`.
4. `BudgetApi` converts dollars to cents (`42.50` → `4250`), formats the date as `YYYY-MM-DD`, and sends `POST /api/transactions` with a JSON body and `Authorization: Bearer <token>`.
5. `JwtAuthFilter` checks the token's signature and expiry and puts the user's ID in the security context. A missing or bad token makes the request **401** (`{"message":"Sign in required"}`). CORS headers are added.
6. `TransactionController.createTransaction` receives the body as a `CreateTransactionRequest` record. `@Valid` checks it. A failure returns **400**.
7. `TransactionService.createTransaction` calls `accessService.requireCategoryEditor(categoryId)`: **404** if the category does not exist, **403** if the signed in user is not an owner or editor of its budget. Then it builds a `Transaction` with the **signed in user's ID from the token** and saves it.
8. Hibernate generates a UUID and runs `INSERT INTO transactions ...`.
9. The controller converts the entity to a `TransactionResponse` record and Spring turns it into JSON.
10. Back in the app, `_remoteAction` calls `_refreshFromApi()`, which reloads every budget, member, category (with its current period and this month's transactions), income source, and income entry, replaces the in memory lists, saves a copy to the device, and tells the UI to redraw. If the server answered **401** because the token expired, the app signs out and asks the user to sign in again.

Deletes follow the same path: the **×** or trash icon calls a `Ledger` remove method, which sends `DELETE /api/<entity>/{id}` through `_remoteAction`, then reloads everything.

---

## 4. Running the project

### With Docker (the normal way)

```bash
cp .env.example .env        # then fill in DB_PASSWORD and JWT_SECRET (see README.md)
docker compose up -d --build
```

- `http://localhost:8080` serves the web app and the API. On a fresh database the app opens on **Set up your server**, which creates the admin account.
- Postgres is only reachable inside the Docker network. Use `docker exec ... psql` (section 16) to look at it.
- `TZ` in `.env` sets the API container's time zone (for example `America/New_York`). It decides what "today" is for category periods. See 12.2.
- `JWT_SECRET` is required. If it is missing or empty, `docker compose` refuses to start and prints `Set JWT_SECRET in .env`.
- To run the published image instead of building, download `docker-compose.release.yml` as `docker-compose.yml` and use `docker compose up -d` (no `--build`). `README.md` has the full server walkthrough.

After a rebuild, browsers cache the old favicon and Flutter's service worker caches assets. If the UI looks stale, open DevTools → Application → Clear site data, then hard refresh (Ctrl+Shift+R). After a database wipe the app notices the server needs setup again and drops the old saved session on its own.

### Backend on the host (for debugging in Eclipse)

Postgres is not published to the host by default. For local debugging, create a `docker-compose.override.yml` next to the main file (it is gitignored, and Compose loads it automatically):

```yaml
services:
  db:
    ports:
      - "127.0.0.1:5432:5432"
```

Then:

```bash
docker compose up -d db                  # only the database
set -a; source .env; set +a              # load DB_USER, DB_PASSWORD, JWT_SECRET into this shell
mvn spring-boot:run                      # or run BudgetApplication from Eclipse
```

In Eclipse, add `DB_USER`, `DB_PASSWORD`, and `JWT_SECRET` to the run configuration's Environment tab. Without `JWT_SECRET` the app stops at startup with `Could not resolve placeholder 'JWT_SECRET'`. Stop the `api` container first (`docker compose stop api`) so port 8080 is free.

`application.yml` points at `jdbc:postgresql://localhost:5432/budgetapp` and falls back to `budgetapp` / `localdev` for the database login if those env vars are missing. In Docker, `SPRING_DATASOURCE_URL` overrides the host to `db`. Run on the host, the API uses the host machine's time zone.

### Flutter client on its own

The Flutter SDK is needed for this. The Docker build compiles the web app, so most changes can be tested without it.

```bash
cd src/frontend_app
flutter pub get
flutter run -d chrome --dart-define=API_BASE=http://localhost:8080   # web
flutter run -d linux  --dart-define=API_BASE=http://localhost:8080   # Linux desktop
flutter run -d emulator-5554 --dart-define=API_BASE=http://10.0.2.2:8080  # Android emulator
```

- On the Android emulator, `10.0.2.2` is the emulator's alias for the host machine.
- Leaving out `--dart-define=API_BASE=...` runs the app in **local only mode** (see 10.3).
- iOS and macOS builds need a Mac with Xcode.

Dart compile errors also show up in the `flutter build web` step of `docker compose up -d --build`.

### Running the tests

- **Java (JUnit):** in Eclipse, right click a test class → **Run As → JUnit Test**. With Maven, `mvn test` runs them all, or `mvn test -Dtest=BudgetMemberServiceTest` runs one class. None need a database. The Docker build skips tests (`-DskipTests`), so a broken test does **not** stop the image from building; run `mvn test` before committing. The pom's `maven-surefire-plugin` passes `-XX:+EnableDynamicAgentLoading -Xshare:off` to hide Mockito's Java 21 warnings.
- **Dart:** run inside the Flutter image (the folder is mounted read only and copied, so nothing is written back):

```bash
docker run --rm -v "$PWD/src/frontend_app":/src:ro,z ghcr.io/cirruslabs/flutter:stable \
  sh -c "cp -r /src /app && cd /app && flutter pub get && flutter test"
```

The `z` on the volume is for SELinux on Fedora.

---

## 5. Backend (Spring Boot)

### 5.1 Stack

| Piece | Version / detail |
| --- | --- |
| Java | 21 |
| Spring Boot | 3.3.4 (`spring-boot-starter-parent`) |
| Build tool | Maven |
| Web | `spring-boot-starter-web` (embedded Tomcat, Jackson) |
| Database access | `spring-boot-starter-data-jpa` (Hibernate) |
| Database driver | `org.postgresql:postgresql` |
| Migrations | `flyway-core` + `flyway-database-postgresql` |
| Security | `spring-boot-starter-security` (BCrypt, stateless JWT filter, CORS) |
| Validation | `spring-boot-starter-validation` (`@NotNull`, `@NotBlank`, `@Positive`, `@Min`, `@Size`) |
| JWT | `jjwt-api`, `jjwt-impl`, `jjwt-jackson` 0.12.6. Used by `JwtService`. |
| Testing | `spring-boot-starter-test` (JUnit 5, Mockito), `spring-security-test`, Testcontainers 1.20.1 (in the pom, not used yet). Eight test classes, none start Spring or need a database (5.8). |
| Packaging | `spring-boot-maven-plugin` builds one fat jar: `budget-app-0.0.1-SNAPSHOT.jar` |

No Lombok. Getters and setters are written by hand.

### 5.2 Configuration (`application.yml`)

```yaml
spring:
  datasource:
    url: jdbc:postgresql://localhost:5432/budgetapp
    username: ${DB_USER:budgetapp}
    password: ${DB_PASSWORD:localdev}
  jpa:
    hibernate:
      ddl-auto: validate                # Hibernate never changes the schema, it only checks it
  flyway:
    enabled: true                       # run migrations on startup
server:
  port: 8080
  error:
    include-message: always             # put ResponseStatusException messages in error bodies
budget:
  jwt-secret: ${JWT_SECRET}             # no default: the app will not start without one
```

`ddl-auto: validate` means that on startup Hibernate compares every `@Entity` against the real tables, and **the app refuses to start** if they do not match. All schema changes go through Flyway.

`JWT_SECRET` has no default on purpose. `docker-compose.yml` passes it with `${JWT_SECRET:?...}`, so Compose stops with a clear message if `.env` does not set it. `Keys.hmacShaKeyFor` also refuses a secret shorter than 32 bytes (`WeakKeyException` at startup). `openssl rand -base64 48` gives a 64 character secret.

### 5.3 Startup sequence

1. `BudgetApplication.main` calls `SpringApplication.run`.
2. Spring connects to Postgres.
3. **Flyway** runs any migrations that have not run yet, in version order, and checks that ones already run have not been edited (checksum). An edited migration stops startup.
4. **Hibernate** validates the entities against the schema.
5. Spring creates every service, controller, repository, and filter and wires them through their constructors. `JwtService` reads the secret here.
6. Tomcat starts listening on port 8080.

The log line `Using generated security password: ...` is printed by Spring Boot because no user store is configured for its built in login. It is harmless; the JWT filter does not use it.

### 5.4 Package layout and the five-part pattern

Package root: `com.spencerplus.budget`. Every feature lives in its own subpackage:

| File | Job |
| --- | --- |
| `V#__create_x_table.sql` | Flyway migration that creates the table |
| `X.java` | `@Entity`. One object = one row. Private fields, hand-written getters and setters. |
| `XRepository.java` | Interface extending `JpaRepository<X, UUID>`. Spring generates SQL from method names. |
| `XService.java` | `@Service`. Access check, then business logic. The only layer that touches repositories. |
| `XController.java` | `@RestController`. Maps URLs to service calls. Never touches a repository. |
| `CreateXRequest.java` | `record` for the incoming JSON body, with validation annotations. |
| `XResponse.java` | `record` for the outgoing JSON, with a static `fromEntity(...)` method. |

**Entities are never returned directly.** This keeps internal fields (most importantly `User.passwordHash`) out of responses.

**Layering rule:** Controller → Service → Repository. A Service may use another feature's repository or service. `AccessService` (in `config`) is a service that reads `BudgetMemberRepository`, `CategoryRepository`, `IncomeSourceRepository`, and `UserRepository` to look up roles and the admin flag.

**Delete pattern:** the controller has `@DeleteMapping("/{id}")` returning `void` (empty 200). The service checks access **before** saying whether something exists:

- When the ID is the budget's own ID (`deleteBudget`, `updateBudget`), `requireOwner` runs first, so a missing budget and someone else's budget both get the same 403.
- When the budget is only known after looking up the row (a transaction, income entry, or membership), the service looks the row up and then calls an `...OrNotFound` access check. Someone who is not on the budget gets the same **404** as for a row that does not exist, so IDs cannot be probed. Members who can see the row but lack the role get a real 403.

Child rows are removed by the database cascade (V8).

**Computed values in responses:** the service computes them and passes them into `fromEntity`. `IncomeSourceService.toResponse(source, asOf)` builds the whole income response.

### 5.5 How entities relate in Java

Entities store foreign keys as **plain `UUID` fields** (`budgetId`, `userId`, `categoryId`), not JPA relationships. Services look up related rows themselves, and cascading deletes are handled **in the database** (V8).

IDs: `@Id @GeneratedValue private UUID id;`. Hibernate generates the UUID before the insert. The SQL `DEFAULT gen_random_uuid()` only applies to rows inserted by hand in `psql`.

Timestamps: `createdAt = LocalDateTime.now()` in Java (container time zone from `TZ`). The SQL `DEFAULT now()` only applies to manual inserts.

Enums are stored as strings (`@Enumerated(EnumType.STRING)`).

Budgeting dates (`transaction_date`, `anchor_date`, `received_date`) are `LocalDate`, with no time or time zone.

### 5.6 Security and authentication

Files in `config/`:

- **`SecurityConfig`**
  - `PasswordEncoder` bean: `BCryptPasswordEncoder` (default strength 10).
  - `SecurityFilterChain`: CSRF disabled (tokens are sent in a header, not a cookie), CORS enabled, **stateless** sessions, anonymous authentication disabled.
  - Open routes: `GET /api/users/setup`, `POST /api/users/setup`, `POST /api/users/login`. Every other `/api/**` route needs a valid token, including `POST /api/users` (admin only). Everything outside `/api/**` (the web app's static files) is open.
  - A missing or bad token returns **401** with `{"message":"Sign in required"}` from the authentication entry point.
  - `JwtAuthFilter` is added before `UsernamePasswordAuthenticationFilter`. A `FilterRegistrationBean` with `setEnabled(false)` stops Spring Boot from also registering it as a plain servlet filter (which would run it twice).
  - `CorsConfigurationSource`: any origin (`setAllowedOriginPatterns("*")`), methods `GET, POST, PUT, PATCH, DELETE, OPTIONS`, any header. Safe enough with bearer tokens (no cookies to steal), but can be tightened later.
- **`JwtService`**: `issue(userId)` makes a token with the user ID as the subject, issued now, **expiring in 7 days**. jjwt picks the strongest HMAC the key allows (HS512 for a 64 character secret). `parse(token)` checks the signature and expiry and returns the user ID. There is no refresh token and no way to revoke one token; signing out only forgets it on the device. Changing `JWT_SECRET` signs everyone out.
- **`JwtAuthFilter`**: reads `Authorization: Bearer <token>`. A valid token puts the user's `UUID` in the security context as the principal. An invalid or expired token clears the context and the request continues unauthenticated, so the rules above turn it into a 401.
- **`AccessService`**: every service calls one of these before doing anything.

| Method | Passes when | Otherwise |
| --- | --- | --- |
| `currentUserId()` | there is a signed in user | 401 |
| `requireAdmin()` | the signed in user's `is_admin` is true, read from the database on every call | 401 if the user no longer exists, 403 "Only the server admin can do that" |
| `requireMember(budgetId)` | the signed in user has any membership row on the budget | 403 "You are not a member of this budget" (also for a budget that does not exist) |
| `requireEditor(budgetId)` | member with role `OWNER` or `EDITOR` | 403 "Viewers cannot change this budget" |
| `requireOwner(budgetId)` | member with role `OWNER` | 403 "Only the owner can do that" |
| `requireCategoryMember/Editor(categoryId)` | looks up the category (404 if missing), then member/editor of its budget | 404 or 403 |
| `requireIncomeMember/Editor(incomeSourceId)` | looks up the source (404 if missing), then member/editor of its budget | 404 or 403 |
| `requireEditorOrNotFound(budgetId, msg)`, `requireOwnerOrNotFound(budgetId, msg)` | member with the role | **404 `msg`** for a non-member, 403 for a member without the role |
| `requireCategoryEditorOrNotFound(categoryId, msg)`, `requireIncomeEditorOrNotFound(sourceId, msg)` | the parent exists and the user is an editor of its budget | **404 `msg`** for a missing parent or a non-member, 403 for a viewer |

Who can do what:

| Action | Viewer | Editor | Owner |
| --- | --- | --- | --- |
| Read a budget and everything in it | yes | yes | yes |
| Add or delete categories, expenses, income sources, income entries; edit income sources | no | yes | yes |
| Rename or delete the budget | no | no | yes |
| Add or remove members | no | no | yes |

Editors can change or delete **anyone's** expenses and income on the budget, not only their own.

Server wide: only the **admin** can create accounts (`POST /api/users`). The admin has no special access to other people's budgets; budget roles still apply.

### 5.7 Validation and errors

- Request records use Jakarta validation. `@Size` matches the column sizes (100 for names, titles, and store names, 255 for email and description; password max 100). A bad body returns **400**.
- An unknown enum value, badly formatted UUID, or bad date fails JSON parsing and returns **400**.
- `ApiExceptionHandler` (`@RestControllerAdvice`):
  - `MethodArgumentNotValidException` → **400** `{"message": "<first field error>"}`.
  - `DataIntegrityViolationException` → **409** `{"message": "That conflicts with data already saved"}`. This also catches CHECK constraint failures, which are really bad input.
- Services throw `ResponseStatusException`:
  - **400**: recurring category without `frequency` and `anchorDate`, or a goal with either; `periods` outside 1 to 60; history for a goal; `from` after `to`; income schedule rules (7.6); adding a member with role `OWNER`.
  - **401**: no token or a bad token; login with an unknown email **or** a wrong password (same message, "Invalid email or password", and about the same time, see 7.1).
  - **403**: any `AccessService` check (5.6), including a non-admin creating an account.
  - **404**: a row that does not exist, or (for the `...OrNotFound` checks) a row on a budget you are not part of.
  - **409**: first run setup when accounts already exist; deleting the `OWNER` membership; a duplicate member; a duplicate account email.
- `ResponseStatusException` bodies are Spring's default shape (`timestamp, status, error, message, path`); `ApiExceptionHandler` bodies only have `message`. The client reads `message` from either.

### 5.8 Tests

| Class | Tests | What |
| --- | --- | --- |
| `IncomeSourcePayDatesTest` | 8 | Pay date math, received, expected, next payday. Service built with `null` dependencies. |
| `CategoryPeriodTest` | 3 | Jan 31 monthly anchor, weekly boundaries, a date before the anchor. |
| `BudgetMemberServiceTest` | 6 | Every branch of `createBudgetMember`, with Mockito mocks. `nonOwnerIsForbidden` makes the `AccessService` mock throw and checks that nothing else is looked up or saved. |
| `TemporaryCategoryTest` | 18 | Temporary window math (yearly, crossing new year, Feb 29 end, one time, first and last day, the server's open-ended math kept as a safety net) and every validation rule (400s). Service built with `null` dependencies. |
| `TemporaryCategoryServiceTest` | 7 | Remaining amount (window only, and the open-ended safety net), yearly history (newest first, count honored), no history for one-time, current window of recurring categories and goals. Mockito. |
| `BudgetServiceTotalsTest` | 2 | `getTotal` and `getRemainingBalance` skip goals and temporary categories that are not active. Mockito. |
| `MerchantServiceTest` | 7 | Store key rules (`toKey`, `cleanName`) and `findOrCreate` behavior, including the duplicate-insert race. |
| `UserServiceTest` | 10 | First account becomes admin; setup refused once accounts exist (409); non-admin cannot create accounts (403); admin creates a normal account with a trimmed, lowercased email; duplicate email and the save race (409); password stored hashed; unknown email and wrong password both 401 (and the dummy BCrypt check runs); right password signs in. |

There are **no tests yet for `updateTransaction`**, the controllers, the security filter chain, or database behavior (cascades, CHECK constraints).

`AccessService` is a mock in the service tests, so it passes unless a test makes it throw (`doThrow(...).when(accessService).requireX(...)`).

### 5.9 JSON format

- Field names are the Java record component names in camelCase.
- `UUID` → string. `LocalDate` → `"2026-10-27"`. `LocalDateTime` → `"2026-10-27T23:24:29.508124"` (no time zone). Enums → their name.
- Money → whole number of cents (`4250` = $42.50).
- Missing optional values → `null`.
- Endpoints that return a single `long` (totals, remaining) return a bare number.
- Deletes return an empty body with status 200.
- Query parameter dates (`from`, `to`, `asOf`) use `yyyy-MM-dd`.
- Unknown JSON fields in a request body are ignored.

---

## 6. Database (Postgres and Flyway)

### 6.1 Migrations

Located in `src/main/resources/db/migration/`. **Never edit a migration that has already run on a database you care about.** Add a new file instead. **The next one is `V10__...sql`.** File name format: `V<number>__<description>.sql` (two underscores).

| File | What it does |
| --- | --- |
| `V1__create_users_table.sql` | `users`, with `is_admin`, plus a unique index on `lower(email)` |
| `V2__create_budget_table.sql` | `budgets` (owner is a user) |
| `V3__create_budget_members_table.sql` | `budget_members` (unique per budget and user), plus an index on `user_id` |
| `V4__create_income_sources_table.sql` | `income_sources`, with `anchor_date`, `second_pay_day`, three CHECK constraints, and an index on `budget_id` |
| `V5__create_income_entries_table.sql` | `income_entries`, plus an index on `(income_source_id, received_date)` |
| `V6__create_categories_table.sql` | `categories`, with `anchor_date` and its CHECK constraint, plus an index on `budget_id` |
| `V7__create_transactions_table.sql` | `merchants` (stores, unique per budget and `name_key`), then `transactions` with an optional `merchant_id`, plus indexes on `(category_id, transaction_date)` and `merchant_id` |
| `V8__cascade_deletes.sql` | Replaces five foreign keys with `ON DELETE CASCADE` versions |
| `V9__temporary_categories.sql` | Adds `categories.end_date` and `categories.repeats_yearly`, and replaces the V6 CHECK constraint with `chk_categories_schedule` (adds the `TEMPORARY` type). Needs no data changes: every existing row stays valid. |

Income tables (V4, V5) come before categories (V6) because of the Budget and Category redesign partway through the project.

**Pre-release edits, made on purpose while every database was still disposable** (each time every database was wiped with `docker compose down -v`): V6 on November 3 (category `anchor_date`), V4 on November 4 (income anchor and CHECK constraints), V1 and V3 to V7 on November 28 (lowercase email index and foreign key indexes), V1 on November 29 (`is_admin`), and V7 on November 30 (`merchants` table and `transactions.merchant_id`, replacing the unused `merchant` text column; the beta server's database was wiped too, since only the developer was using it).

**From v1.0.0-beta.2 on, V1 to V8 are frozen for good**, and V9 joins them once beta 4 ships. Every later schema change goes in a new file, starting with V10. Beta 3 (editable categories and expenses) needed no schema change. V9 (beta 4) is the first migration that runs against real data, and it cannot be undone by going back to an older image, so back up first. It was checked by upgrading a beta 3.1 database (created with that release's jar) to beta 4 on a real Postgres.

### 6.2 Tables

All primary keys are `UUID`. All tables have `created_at TIMESTAMP NOT NULL DEFAULT now()`.

**`users`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `first_name` | VARCHAR(100) | NOT NULL |
| `last_name` | VARCHAR(100) | NOT NULL |
| `email` | VARCHAR(255) | NOT NULL, UNIQUE. Stored trimmed and lowercased; also `UNIQUE INDEX ux_users_email_lower ON users (lower(email))` as a database level guarantee. |
| `password_hash` | VARCHAR(255) | NOT NULL, BCrypt hash |
| `birthday` | DATE | optional |
| `is_admin` | BOOLEAN | NOT NULL, default false. True only for the account made by first run setup. |

**`budgets`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `title` | VARCHAR(100) | NOT NULL |
| `owner_id` | UUID | NOT NULL, FK → `users.id` (no cascade) |

**`budget_members`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `budget_id` | UUID | NOT NULL, FK → `budgets.id` **ON DELETE CASCADE** |
| `user_id` | UUID | NOT NULL, FK → `users.id`. Indexed. |
| `role` | VARCHAR(20) | `OWNER`, `EDITOR`, `VIEWER` |
| | | `UNIQUE (budget_id, user_id)` (also serves lookups by `budget_id`) |

**`categories`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `budget_id` | UUID | NOT NULL, FK → `budgets.id` **ON DELETE CASCADE**. Indexed. |
| `name` | VARCHAR(100) | NOT NULL |
| `category_type` | VARCHAR(20) | `RECURRING`, `GOAL`, or `TEMPORARY` |
| `frequency` | VARCHAR(20) | nullable. `DAILY, WEEKLY, BIWEEKLY, MONTHLY, QUARTERLY, SEMIANNUALLY, YEARLY`. Required for recurring, null for goals and temporary categories (enforced by the service). |
| `amount_cents` | BIGINT | NOT NULL. Limit per period (recurring), target (goal), or limit for the whole window (temporary). |
| `anchor_date` | DATE | nullable. First day of the first period (recurring) or of the window (temporary). Null for goals. |
| `end_date` | DATE | nullable in the database, but **required by the service for temporary categories**. Temporary only: last day of the window. Added in V9. |
| `repeats_yearly` | BOOLEAN | NOT NULL, default false. Temporary only: the same window comes back every year. Added in V9. |
| | | `chk_categories_schedule` (V9): recurring needs an anchor and no end or repeat; a goal has no anchor, end, or repeat; temporary needs an anchor and no frequency, its end (if present) is not before the anchor, and repeating needs an end date. |

**`transactions`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `category_id` | UUID | NOT NULL, FK → `categories.id` **ON DELETE CASCADE** |
| `user_id` | UUID | NOT NULL, FK → `users.id` (who logged it) |
| `merchant_id` | UUID | nullable, FK → `merchants.id` **ON DELETE SET NULL** (deleting a store keeps its transactions). Indexed. |
| `description` | VARCHAR(255) | optional |
| `amount_cents` | BIGINT | NOT NULL |
| `transaction_date` | DATE | NOT NULL. Decides which period it counts toward. Indexed with `category_id`. |

`description` is "what was it"; the store is "where was it from".

**`merchants`** (stores)

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `budget_id` | UUID | NOT NULL, FK → `budgets.id` **ON DELETE CASCADE**. Each budget has its own store list. |
| `name` | VARCHAR(100) | NOT NULL. Shown to people, spelled the way it was first entered ("Wal-Mart"). |
| `name_key` | VARCHAR(100) | NOT NULL. Only for matching: lowercase, letters and digits only ("walmart"). |
| | | `ux_merchants_budget_name_key UNIQUE (budget_id, name_key)` (also serves lookups by `budget_id`) |

**`income_sources`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `user_id` | UUID | NOT NULL, FK → `users.id` (who earns it) |
| `budget_id` | UUID | NOT NULL, FK → `budgets.id` **ON DELETE CASCADE**. Indexed. |
| `name` | VARCHAR(100) | NOT NULL |
| `amount_cents` | BIGINT | NOT NULL. Amount of each paycheck (0 for irregular). |
| `frequency` | VARCHAR(20) | NOT NULL. `WEEKLY, BIWEEKLY, SEMIMONTHLY, MONTHLY, IRREGULAR` |
| `auto_generate` | BOOLEAN | NOT NULL, default false. Means "scheduled paycheck" to the client. Nothing runs on a schedule. |
| `anchor_date` | DATE | nullable. One real payday. Required except for `IRREGULAR`, which must be null. |
| `second_pay_day` | INTEGER | nullable. Second day of the month (1 to 31) for `SEMIMONTHLY` only. |
| | | `chk_income_sources_frequency`, `chk_income_sources_anchor_date`, `chk_income_sources_second_pay_day` (the last includes an explicit `IS NOT NULL`, because `NULL BETWEEN 1 AND 31` is NULL and a CHECK passes on NULL) |

**`income_entries`**

| Column | Type | Notes |
| --- | --- | --- |
| `id` | UUID | PK |
| `income_source_id` | UUID | NOT NULL, FK → `income_sources.id` **ON DELETE CASCADE**. Indexed with `received_date`. |
| `amount_cents` | BIGINT | NOT NULL |
| `received_date` | DATE | NOT NULL |

Flyway also creates `flyway_schema_history`.

### 6.3 Relationships and cascades

```
users ─┬─< budgets (owner_id)
       ├─< budget_members >─┐
       ├─< transactions     │
       └─< income_sources   │
                            │
budgets ─┬─< budget_members ┘        (CASCADE)
         ├─< categories ─< transactions          (CASCADE, CASCADE)
         ├─< merchants ─< transactions.merchant_id (CASCADE, SET NULL)
         └─< income_sources ─< income_entries    (CASCADE, CASCADE)
```

Deleting a budget removes its members, categories, their transactions, its stores, its income sources, and their entries in one statement.

Foreign keys pointing at `users` have **no cascade**, and there is no endpoint to delete a user. See 15.2 for the open design question.

### 6.4 Design decisions

- **Money is `BIGINT` cents**, never floating point.
- **Derived values are never stored.** Budget totals, category remaining, every period, and every month's income are calculated on request.
- **One anchor date per category** defines all its periods. The client turns friendly choices ("1st of the month", "weeks start Friday") into that one date.
- **Temporary categories** reuse `anchor_date` as the window start and add `end_date` and `repeats_yearly`. Whether one is active, upcoming, or ended is **worked out from today's date on every read and never stored**, so nothing needs a scheduler and nothing is ever archived or deleted automatically. A yearly window must be shorter than a year so one year's window cannot touch the next.
- **Categories can be edited** (since beta 3): name, type, frequency, amount, and anchor. Transactions stay attached. **Consequence:** history is computed from the category's *current* amount and anchor, so editing a limit or schedule silently rewrites every past period's numbers (limit, and which period each transaction falls in). This is accepted for now; a fix would need stored limit versions (a V10 migration). See 14.2.
- **One income source has exactly one destination budget.** A split paycheck is two sources.
- **Scheduled income is calculated, not logged**; **irregular income is logged.**
- **The anchor is a fixed payday, not a "next" payday**, so it never goes stale.
- **Creating a budget also creates the owner's `OWNER` membership**, in one transaction. That membership cannot be deleted on its own (409), and `POST /api/budgetmembers` rejects role `OWNER` (400).
- **Duplicates are checked in Java and guaranteed by the database** (members and account emails). A race past the Java check hits the UNIQUE constraint and becomes the same 409.
- **The server decides who did it.** Budgets, expenses, and income sources are saved with the signed in user's ID from the token. No request carries a user ID for "who am I".
- **Emails are trimmed and lowercased** before saving and before every lookup.
- **No public signup.** The first account on a fresh server is the admin; everyone else is created by the admin.

---

## 7. Backend features, one by one

### 7.1 `user`

- **Entity** `User`: `id, firstName, lastName, email, passwordHash, birthday, admin, createdAt`.
- **Repository** `UserRepository`: `findByEmail(String)` (exact match; callers pass a normalized email), plus `count()` from `JpaRepository`.
- **Service** `UserService` (depends on `UserRepository`, `PasswordEncoder`, `AccessService`):
  - `needsSetup()`: true while the `users` table is empty.
  - `createFirstAdmin(...)`: `synchronized`. 409 "This server is already set up" unless there are no users; otherwise saves the account with `admin = true`.
  - `createUser(...)`: `accessService.requireAdmin()`, then saves a normal account (`admin = false`).
  - Both go through `saveNewUser`: trim and lowercase the email; 409 if it exists (checked before hashing, since BCrypt is slow on purpose); hash; `saveAndFlush`; a `DataIntegrityViolationException` (race) becomes the same 409.
  - `findByEmail(email)`: normalizes, then 404 if missing. Only used by the `by-email` lookup.
  - `login(email, rawPassword)`: normalizes and looks up the user itself. An unknown email still runs one BCrypt check against a fixed `DUMMY_HASH`, then returns the same **401 "Invalid email or password"** as a wrong password, so neither the answer nor its timing reveals which emails have accounts.
- **Controller** `UserController` at `/api/users`:
  - `GET /api/users/setup` (open): `SetupStatusResponse(needsSetup)`.
  - `POST /api/users/setup` (open, works only with no accounts): `CreateUserRequest(firstName, lastName, email, password, birthday?)`. Returns `AuthResponse`, so the admin is signed in right away.
  - `POST /api/users` (admin only): same body. Returns `UserResponse` (no token; the admin stays signed in as themselves).
  - `POST /api/users/login` (open) with `LoginRequest(email, password)`. Returns `AuthResponse`.
  - `GET /api/users/by-email?email=` (token required). Returns `UserLookupResponse(id, firstName, lastName)`. Any signed in user can look up any email. The app uses it to turn an email into a user ID when adding a member.
- **`AuthResponse`**: `token, id, firstName, lastName, email, birthday, admin, createdAt`.
- **`UserResponse`**: same without `token`.
- No update, password change, password reset, or delete for users. An admin can reset a password from the server (section 16).

### 7.2 `budget`

- **Entity** `Budget`: `id, title, ownerId, createdAt`.
- **Repository** `BudgetRepository`: `findByOwnerId` (unused).
- **Service** `BudgetService`:
  - `createBudget(title)`: the owner is `currentUserId()`; `@Transactional` save of the budget and the `OWNER` membership.
  - `listForUser()`: every budget the signed in user is a member of.
  - `deleteBudget(id)`: `requireOwner` first (403 for missing and not yours alike), then delete (cascade).
  - `updateBudget(id, title)`: `requireOwner` first, then rename.
  - `getTotal(id)`: `requireMember`; sum of the limits of **recurring** categories and **active temporary** ones (goals and upcoming or ended temporary categories skipped).
  - `getRemainingBalance(id)`: `requireMember`; sum of each of those categories' current remainder.
  - `getIncome(id, asOf)`: `requireMember`, then received and expected for every source.
- **Controller** `BudgetController` at `/api/budgets`: `POST` with `CreateBudgetRequest(title)`, `GET`, `PUT /{id}` with `UpdateBudgetRequest(title)`, `DELETE /{id}`, `GET /{id}/total`, `GET /{id}/remaining`, `GET /{id}/income?asOf=`.
- **Responses**: `BudgetResponse(id, title, ownerId, createdAt)`, `BudgetIncomeResponse(budgetId, asOf, receivedThisMonthCents, expectedThisMonthCents)`.

### 7.3 `budgetmembers`

- **Entity** `BudgetMember`: `id, budgetId, userId, role, createdAt`. Nested enum `Role { OWNER, EDITOR, VIEWER }`.
- **Repository**: `findByUserId`, `findByBudgetId`, `findByBudgetIdAndUserId`.
- **Service** `BudgetMemberService`:
  - `createBudgetMember(budgetId, userId, role)`, in this order: `requireOwner(budgetId)` (403, also for a budget that does not exist); role `OWNER` → 400; budget missing → 404 (cannot be reached anymore, since `requireOwner` already failed; harmless); user missing → 404; already a member → 409; `saveAndFlush`, with a constraint race → 409.
  - `deleteBudgetMember(memberId)`: 404 if missing, then `requireOwnerOrNotFound` (404 for outsiders, 403 for members who are not the owner), 409 for the `OWNER` row, then delete. The ID is the **membership row's ID**.
  - `listForBudget(budgetId)`: `requireMember`, then each member with a display name. Returns `BudgetMemberView`.
- **Records**: `BudgetMemberView(id, budgetId, userId, name, role)`, `BudgetMemberResponse(id, budgetId, userId, role)` (POST response).
- **Controller** at `/api/budgetmembers`: `POST`, `GET /budget/{budgetId}`, `DELETE /{id}`.

There is no way to change a member's role, transfer ownership, or leave a budget.

### 7.4 `category`

- **Entity** `Category`: `id, budgetId, name, categoryType, frequency, amountCents, createdAt, anchorDate, endDate, repeatsYearly`. Nested enums `CategoryType { RECURRING, GOAL, TEMPORARY }` and `Frequency { DAILY, WEEKLY, BIWEEKLY, MONTHLY, QUARTERLY, SEMIANNUALLY, YEARLY }`.
- **Records**: `CreateCategoryRequest(budgetId, name, categoryType, frequency?, amountCents @Positive, anchorDate?, endDate?, repeatsYearly)` (a missing `repeatsYearly` means false, so older clients keep working), `CategoryResponse(... , anchorDate, periodStart, periodEnd, endDate, repeatsYearly, status)`, `CategoryPeriod(start, end)` (internal; `end` is null for a temporary category with no end date), `CategoryWindow(period, status, index)` (internal: the period being shown, its status, and which yearly window it is), enum `CategoryStatus { ACTIVE, UPCOMING, ENDED }`, `CategoryPeriodResponse(periodStart, periodEnd, limitCents, spentCents, remainingCents)`.
- **Service** `CategoryService`:
  - `createCategory`: `requireEditor(budgetId)`, then the schedule rules (400), then save.
  - `updateCategory(id, name, type, frequency, amountCents, anchorDate, endDate, repeatsYearly)`: `requireCategoryEditor` (404/403), the same `validateSchedule` rules as create, then save. Everything but the budget can change, and transactions stay attached, so switching a recurring limit to a goal (or back) just changes how the same transactions are counted.
  - `deleteCategory`: `requireCategoryEditor` (404/403), then delete (cascade).
  - `getCategory`: `requireCategoryMember` (404/403). Used by remaining and history.
  - `validateSchedule` (package private, 400s): only temporary categories may have an end date or repeat; recurring needs a frequency and anchor; a goal has neither; **temporary** needs an anchor (its start) and no frequency, its end cannot be before its start, and repeating needs an end date and a window **shorter than a year**.
  - `getRemainingAmount`: goals subtract every transaction; recurring subtract the current period's; temporary subtract the transactions inside the window being shown (everything from its start if a row somehow has no end date; the service refuses to save one).
  - `getCurrentWindow(category)`: the period containing the **server's** today plus the status. Goals have no period and are always `ACTIVE`; recurring categories are always `ACTIVE`; temporary ones go through `getTemporaryWindow`.
  - `getTemporaryWindow(start, end, repeatsYearly, today)`: public pure date math (tested), see 9.4.
  - `getHistory(id, periods)`: newest first, back to the anchor or `periods` rows. Recurring categories list periods; **yearly temporary categories** list their windows (one row per year); 400 for goals and one-time temporary categories, or `periods` outside 1 to 60.
  - `getPeriodContaining(frequency, anchor, date)`: public pure date math (tested).
  - `getCategoriesForBudget`: `requireMember`.
- **Controller** at `/api/categories`: `POST`, `PUT /{id}` with `UpdateCategoryRequest(name, categoryType, frequency?, amountCents, anchorDate?, endDate?, repeatsYearly)` (everything but the budget; same schedule rules as create, checked by the shared `validateSchedule`; returns `CategoryResponse` with the current period), `GET /budget/{budgetId}`, `GET /{id}/remaining`, `GET /{id}/history?periods=` (default 6), `DELETE /{id}`.

### 7.5 `transaction`

- **Entity** `Transaction`: `id, categoryId, userId, merchantId, description, amountCents, transactionDate, createdAt`.
- **Repository**: `findByCategoryId`, `findByUserId` (unused), `findByCategoryIdAndTransactionDateBetween`, `...GreaterThanEqual`, `...LessThanEqual`.
- **Service** `TransactionService`:
  - `createTransaction(categoryId, merchantName, description, amountCents, transactionDate)`: `requireCategoryEditor` (which returns the category), then `MerchantService.findOrCreate(category.budgetId, merchantName)`, then saves with `userId = currentUserId()` and the store's ID (or null). Returns the `TransactionResponse`. Not `@Transactional`, so the store lookup can retry after a duplicate insert.
  - `updateTransaction(id, categoryId, merchantName, description, amountCents, transactionDate)`: 404 if missing, then `requireCategoryEditorOrNotFound` on its current category. A different `categoryId` moves it: the caller must be an editor of the new category too, and it must be on the **same budget** (else 400). The store is found or created on the target budget; a null or blank store clears it. `userId` stays the person who logged it, so editors can rewrite other people's expenses (14.2). Not `@Transactional`, for the same store-retry reason as create.
  - `deleteTransaction`: 404 if missing, then `requireCategoryEditorOrNotFound` (404 for outsiders, 403 for viewers).
  - `getTransactionForCategory(categoryId, from?, to?)`: `requireCategoryMember`; branches on which bounds are given (no `LocalDate.MIN`/`MAX`, which Postgres cannot store); `from` after `to` → 400. Loads the budget's store names once and returns `TransactionResponse`s with `merchantName` filled in.
- **Controller** at `/api/transactions`: `POST` with `CreateTransactionRequest(categoryId, merchantName? @Size(max = 100), description?, amountCents, transactionDate)`, `PUT /{id}` with `UpdateTransactionRequest` (same fields; a different `categoryId` moves it, same budget only, else 400; a blank store clears it; `userId` keeps the person who logged it), `GET /category/{categoryId}?from=&to=`, `DELETE /{id}`.
- **Response** `TransactionResponse(id, categoryId, userId, merchantId, merchantName, description, amountCents, transactionDate, createdAt)`. `fromEntity(transaction, merchantName)` takes the name from the service.

No check that `transactionDate` is not in the future.

### 7.5.1 `merchant` (stores)

- **Entity** `Merchant`: `id, budgetId, name, nameKey, createdAt`.
- **Repository**: `findByBudgetIdAndNameKey`, `findByBudgetIdOrderByNameAsc`.
- **Service** `MerchantService`:
  - `toKey(rawName)` (static, tested): lowercase (`Locale.ROOT`), keep only letters and digits (`Character.isLetterOrDigit`, by code point). "Wal-Mart", " walmart ", "WAL MART" → `walmart`; "7-Eleven" → `7eleven`; "Kroger #452" → `kroger452`. Null when nothing is left, which means no store.
  - `cleanName(rawName)` (static, tested): trim and collapse spaces. Becomes the display name.
  - `findOrCreate(budgetId, rawName)`: null for no key; otherwise the existing store with that key, or a new one (`saveAndFlush`). A duplicate insert (two people adding the same new store at once) is caught and the other row is returned. **No access check**: only called by `TransactionService` after its own check.
  - `getNamesForBudget(budgetId)`: map of store ID to name. **No access check** (same reason).
  - `listForBudget(budgetId)`: `requireMember`, then the stores sorted by name.
- **Controller** at `/api/merchants`: `GET /budget/{budgetId}` → `MerchantResponse(id, name)[]`. Stores are created through `POST /api/transactions`; there is no create, rename, merge, or delete endpoint yet.
- **Reports (later)**: spending by store is `transactions` joined to `merchants`, filtered by `budget_id` and a date range, summed by `merchant_id`. Renaming or merging stores is a new service method, not a schema change.

### 7.6 `incomesource`

- **Entity** `IncomeSource`: `id, userId, budgetId, name, amountCents, frequency, autoGenerate, anchorDate, secondPayDay, createdAt`. Nested enum `Frequency { WEEKLY, BIWEEKLY, SEMIMONTHLY, MONTHLY, IRREGULAR }`.
- **Records**: `CreateIncomeSourceRequest(budgetId, name, amountCents @Min(0), frequency, autoGenerate, anchorDate?, secondPayDay?)`, `UpdateIncomeSourceRequest(name, amountCents, frequency, anchorDate?, secondPayDay?)`, `IncomeSourceResponse(..., receivedThisMonthCents, expectedThisMonthCents, nextPayDate, createdAt)`.
- **Service** `IncomeSourceService`:
  - `createIncomeSource(budgetId, ...)`: `requireEditor(budgetId)`, `validateSchedule`, saves with `userId = currentUserId()`.
  - `updateIncomeSource`: `requireIncomeEditor` (404/403), `validateSchedule`, save. Cannot change the person, budget, or `autoGenerate`.
  - `deleteIncomeSource`: `requireIncomeEditor`, delete (cascade).
  - `listForBudget`: `requireMember`.
  - `toResponse(source, asOf)`, `getReceivedCents`, `getExpectedCents`, `getNextPayDate`, `getPayDates`, and helpers `addEveryNDays`, `addMonthly`, `addSemimonthly` (section 9.5).
  - `validateSchedule` (400s): `IRREGULAR` has no anchor and no second day; every other frequency needs an anchor; `SEMIMONTHLY` needs a second day 1 to 31 that differs from the anchor's day; no other frequency may have a second day.
- **Controller** at `/api/incomesources`: `GET /budget/{budgetId}?asOf=` (defaults to the server's today), `POST`, `PUT /{id}`, `DELETE /{id}`. POST and PUT answer with the server's today.

### 7.7 `incomeentry`

- **Entity** `IncomeEntry`: `id, incomeSourceId, amountCents, receivedDate, createdAt`.
- **Repository**: `findByIncomeSourceId`, `findByIncomeSourceIdAndReceivedDateBetween`.
- **Service** `IncomeEntryService`: `createIncomeEntry` (`requireIncomeEditor`), `deleteIncomeEntry` (404 if missing, then `requireIncomeEditorOrNotFound`), `listForSource` (`requireIncomeMember`), `getTotalCentsBetween` (no access check; only called from `IncomeSourceService` after its own check).
- **Controller** at `/api/incomeentries`: `POST`, `GET /source/{incomeSourceId}` (plain for loop), `DELETE /{id}`.

An entry can be logged against a **scheduled paycheck**, not only irregular income. It is saved, but paycheck totals come from the schedule, so the entry is never counted anywhere. The app only shows the Log button for side hustles, so this can only happen through curl (stretch: reject it with a 400).

---

## 8. API reference

Base URL: `http://localhost:8080` locally, or your public address. All bodies are JSON. **Every route except the two setup routes and login needs `Authorization: Bearer <token>`.** The "Who" column is the minimum role on the budget involved.

| Method | Path | Body / params | Who | Returns |
| --- | --- | --- | --- | --- |
| GET | `/api/users/setup` | | anyone | `{needsSetup}` |
| POST | `/api/users/setup` | `firstName, lastName, email, password, birthday?` | anyone, **only while no accounts exist** | `AuthResponse` (admin), 409 once set up |
| POST | `/api/users` | `firstName, lastName, email, password, birthday?` | **server admin** | `UserResponse`, 403 not admin, 409 duplicate email |
| POST | `/api/users/login` | `email, password` | anyone | `AuthResponse`, 401 for unknown email or wrong password |
| GET | `/api/users/by-email?email=` | | any signed in user | `{id, firstName, lastName}` or 404 |
| POST | `/api/budgets` | `title` | signed in | `BudgetResponse` (you are the owner) |
| GET | `/api/budgets` | | signed in | `BudgetResponse[]` you are a member of |
| PUT | `/api/budgets/{id}` | `title` | owner | `BudgetResponse` |
| DELETE | `/api/budgets/{id}` | | owner | empty 200, 403 |
| GET | `/api/budgets/{id}/total` | | viewer | cents (recurring limits only) |
| GET | `/api/budgets/{id}/remaining` | | viewer | cents (recurring only) |
| GET | `/api/budgets/{id}/income?asOf=` | `asOf` optional | viewer | `BudgetIncomeResponse` |
| POST | `/api/budgetmembers` | `budgetId, userId, role` (`EDITOR`/`VIEWER`) | owner | `BudgetMemberResponse`, 400, 404, 409 |
| GET | `/api/budgetmembers/budget/{budgetId}` | | viewer | `[{id, budgetId, userId, name, role}]` |
| DELETE | `/api/budgetmembers/{id}` | membership ID | owner | empty 200, 404, 409 (owner row) |
| POST | `/api/categories` | `budgetId, name, categoryType, frequency?, amountCents, anchorDate?, endDate?, repeatsYearly?` | editor | `CategoryResponse`, 400 |
| GET | `/api/categories/budget/{budgetId}` | | viewer | `CategoryResponse[]` with current period and status |
| GET | `/api/categories/{id}/remaining` | | viewer | cents |
| GET | `/api/categories/{id}/history?periods=` | 1 to 60, default 6 | viewer | `CategoryPeriodResponse[]` newest first (400 for goals and one-time temporary categories) |
| PUT | `/api/categories/{id}` | `name, categoryType, frequency?, amountCents, anchorDate?, endDate?, repeatsYearly?` | editor | `CategoryResponse`, 400, 404 |
| DELETE | `/api/categories/{id}` | | editor | empty 200, 404 |
| POST | `/api/transactions` | `categoryId, merchantName?, description?, amountCents, transactionDate` | editor | `TransactionResponse` (with `merchantId`, `merchantName`) |
| PUT | `/api/transactions/{id}` | `categoryId, merchantName?, description?, amountCents, transactionDate` | editor (of the old and, if moving, the new category) | `TransactionResponse`, 400 (other budget), 404 |
| GET | `/api/transactions/category/{categoryId}?from=&to=` | both optional | viewer | `TransactionResponse[]`, 400 if from > to |
| DELETE | `/api/transactions/{id}` | | editor | empty 200, 404 |
| GET | `/api/merchants/budget/{budgetId}` | | viewer | `[{id, name}]` sorted by name |
| POST | `/api/incomesources` | `budgetId, name, amountCents, frequency, autoGenerate, anchorDate?, secondPayDay?` | editor | `IncomeSourceResponse`, 400 |
| GET | `/api/incomesources/budget/{budgetId}?asOf=` | `asOf` optional | viewer | `IncomeSourceResponse[]` |
| PUT | `/api/incomesources/{id}` | `name, amountCents, frequency, anchorDate?, secondPayDay?` | editor | `IncomeSourceResponse`, 400, 404 |
| DELETE | `/api/incomesources/{id}` | | editor | empty 200, 404 |
| POST | `/api/incomeentries` | `incomeSourceId, amountCents, receivedDate` | editor | `IncomeEntryResponse` |
| GET | `/api/incomeentries/source/{incomeSourceId}` | | viewer | `IncomeEntryResponse[]` |
| DELETE | `/api/incomeentries/{id}` | | editor | empty 200, 404 |

Any route can also return 401 (no token or bad token) and 403 (not allowed).

**Not implemented:** updates for members and income entries (categories, transactions, budgets, and income sources can be edited); changing roles, transferring ownership, leaving a budget; changing or resetting a password in the app; deleting a user; listing accounts.

### JSON examples

A recurring category from `GET /api/categories/budget/{budgetId}`:

```json
{
  "id": "4915fdae-...",
  "budgetId": "4532940b-...",
  "name": "Dining Out",
  "categoryType": "RECURRING",
  "frequency": "WEEKLY",
  "amountCents": 7500,
  "createdAt": "2026-11-03T22:20:11.120391",
  "anchorDate": "2026-09-04",
  "periodStart": "2026-10-30",
  "periodEnd": "2026-11-05"
}
```

A goal has `null` for `frequency`, `anchorDate`, `periodStart`, and `periodEnd`. Every category also carries `endDate`, `repeatsYearly`, and `status` (`ACTIVE` unless it is a temporary category that has not started or has ended).

A temporary category that repeats every year (Christmas, October 1 to December 31, started in 2025, read on December 21, 2026):

```json
{
  "id": "ac540030-...",
  "budgetId": "64004aa3-...",
  "name": "Christmas",
  "categoryType": "TEMPORARY",
  "frequency": null,
  "amountCents": 60000,
  "createdAt": "2026-12-21T22:00:19.864200748",
  "anchorDate": "2025-10-01",
  "periodStart": "2026-10-01",
  "periodEnd": "2026-12-31",
  "endDate": "2025-12-31",
  "repeatsYearly": true,
  "status": "ACTIVE"
}
```

`anchorDate` and `endDate` are the saved dates of the **first** window; `periodStart` and `periodEnd` are the window being shown now. A temporary category always has an `endDate` and a `periodEnd`.

One history row: `{ "periodStart": "2026-08-01", "periodEnd": "2026-08-31", "limitCents": 100000, "spentCents": 117120, "remainingCents": -17120 }`

A biweekly paycheck from `GET /api/incomesources/budget/{budgetId}?asOf=2026-11-04`:

```json
{
  "id": "138c5d4c-...",
  "userId": "e74bf673-...",
  "budgetId": "fd7b50c8-...",
  "name": "Paycheck",
  "amountCents": 200000,
  "frequency": "BIWEEKLY",
  "autoGenerate": true,
  "anchorDate": "2026-10-24",
  "secondPayDay": null,
  "receivedThisMonthCents": 0,
  "expectedThisMonthCents": 400000,
  "nextPayDate": "2026-11-07",
  "createdAt": "2026-11-04T20:43:22.581626"
}
```

`AuthResponse` from setup or login:

```json
{ "token": "eyJhbGciOiJIUzUxMiJ9...", "id": "e74bf673-...", "firstName": "Ada", "lastName": "Lovelace", "email": "ada@example.com", "birthday": null, "admin": true, "createdAt": "2026-11-22T18:02:11.4" }
```

### Example walkthrough with curl

Setup and login print a token. Save it in a shell variable and send it on every other call. Store IDs the same way instead of pasting placeholders (pasting a placeholder literally is a common slip).

```bash
# 1. First run on a fresh database: create the admin and keep the token
RESP=$(curl -s -X POST http://localhost:8080/api/users/setup \
  -H "Content-Type: application/json" \
  -d '{"firstName":"Ada","lastName":"Lovelace","email":"ada@example.com","password":"secret123"}')
TOKEN=$(echo "$RESP" | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")
AUTH="Authorization: Bearer $TOKEN"

# Later, log in instead
TOKEN=$(curl -s -X POST http://localhost:8080/api/users/login -H "Content-Type: application/json" \
  -d '{"email":"ada@example.com","password":"secret123"}' | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")

# 2. The admin adds a second account
curl -s -X POST http://localhost:8080/api/users -H "$AUTH" -H "Content-Type: application/json" \
  -d '{"firstName":"Grace","lastName":"Hopper","email":"grace@example.com","password":"secret456"}'; echo

# 3. Create a budget (you become the owner)
BUDGET=$(curl -s -X POST http://localhost:8080/api/budgets -H "$AUTH" -H "Content-Type: application/json" \
  -d '{"title":"Household"}' | python3 -c "import sys,json;print(json.load(sys.stdin)['id'])")

# 4. A $400/month grocery limit that resets on the 1st
CAT=$(curl -s -X POST http://localhost:8080/api/categories -H "$AUTH" -H "Content-Type: application/json" \
  -d "{\"budgetId\":\"$BUDGET\",\"name\":\"Groceries\",\"categoryType\":\"RECURRING\",\"frequency\":\"MONTHLY\",\"amountCents\":40000,\"anchorDate\":\"2026-11-01\"}" \
  | python3 -c "import sys,json;print(json.load(sys.stdin)['id'])")

# 5. Log a $42.50 purchase
curl -s -X POST http://localhost:8080/api/transactions -H "$AUTH" -H "Content-Type: application/json" \
  -d "{\"categoryId\":\"$CAT\",\"merchantName\":\"Kroger\",\"description\":\"Groceries\",\"amountCents\":4250,\"transactionDate\":\"2026-11-03\"}"; echo

# 6. Remaining this period, and the last 6 periods
curl -s -H "$AUTH" http://localhost:8080/api/categories/$CAT/remaining; echo
curl -s -H "$AUTH" "http://localhost:8080/api/categories/$CAT/history?periods=6"; echo

# 7. A $2,000 paycheck every 2 weeks, with Oct 24 as a real payday
curl -s -X POST http://localhost:8080/api/incomesources -H "$AUTH" -H "Content-Type: application/json" \
  -d "{\"budgetId\":\"$BUDGET\",\"name\":\"Paycheck\",\"amountCents\":200000,\"frequency\":\"BIWEEKLY\",\"autoGenerate\":true,\"anchorDate\":\"2026-10-24\"}"; echo

# 8. Income as of a given day
curl -s -H "$AUTH" "http://localhost:8080/api/budgets/$BUDGET/income?asOf=2026-11-07"; echo

# 9. No token → 401
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/api/budgets

# 10. Delete the budget (cascades to everything under it)
curl -i -X DELETE -H "$AUTH" http://localhost:8080/api/budgets/$BUDGET
```

Responses that return one object end without a newline; `; echo` adds one.

---

## 9. Derived values, category periods, and income

Everything here is calculated on request in the service layer, using plain for loops. Nothing is stored.

### 9.1 How periods work

Period `0` starts on the anchor. Period `n` starts at `anchor + n × step` and ends the day before period `n + 1`. Both ends are inclusive.

| Frequency | Start of period `n` |
| --- | --- |
| DAILY | `anchor.plusDays(n)` |
| WEEKLY | `anchor.plusWeeks(n)` |
| BIWEEKLY | `anchor.plusWeeks(2n)` |
| MONTHLY | `anchor.plusMonths(n)` |
| QUARTERLY | `anchor.plusMonths(3n)` |
| SEMIANNUALLY | `anchor.plusMonths(6n)` |
| YEARLY | `anchor.plusYears(n)` |

`getPeriodIndex` estimates `n` with `ChronoUnit`, then corrects it with two small loops.

- **Always measured from the anchor, never chained.** A Jan 31 anchor gives Feb 28 (or 29), Mar 31, Apr 30.
- **A date before the anchor** is treated as period 0.
- **"Today" is `LocalDate.now()`** in the API container (`TZ`). Without `TZ` the container is UTC and flips to the next day at 7 PM Eastern.

### 9.2 The calculations

```
category remaining (recurring) = amountCents − sum(transactions in the current period)
category remaining (goal)      = amountCents − sum(all transactions)
history row                    = limit, spent in that period, limit − spent
budget total                   = sum(amountCents of RECURRING categories)          (goals skipped)
budget remaining               = sum(current period remaining of RECURRING categories)
```

### 9.3 Limitations

- Budget level totals still add periods of different lengths (a weekly limit plus a monthly one, or a whole Christmas window). The client does not call these endpoints.
- History runs one query per period (up to 60), and uses the category's current `amountCents` and anchor for every past period. Since categories became editable (beta 3) this means **editing a category rewrites its past periods** (14.2).
- Category periods use the server's today; income uses the client's `asOf`. Near midnight for someone in another time zone, the two can disagree.

### 9.4 Temporary category windows

A temporary category is one limit for a window of dates, and `CategoryService.getTemporaryWindow(start, end, repeatsYearly, today)` says which window it is showing and whether it is running. `start` is the saved `anchor_date` and `end` is `end_date` (null = no end yet). `today` is the **server's** date.

| Kind | Before `start` | `start` to `end` (both days included) | After `end` |
| --- | --- | --- | --- |
| One time | `UPCOMING` (shows its window) | `ACTIVE` | `ENDED` (still shows its window) |
| One time, no end date (cannot be saved; handled only as a safety net) | `UPCOMING` | `ACTIVE` | never ends |
| Repeats yearly | `UPCOMING` (first window) | `ACTIVE` (this year's window) | `UPCOMING`, showing **next year's** window |

For a yearly category, window `i` is `start.plusYears(i)` to `end.plusYears(i)`, always measured from the saved dates and never chained (so a Feb 29 end becomes Feb 28 in other years, like the recurring periods). The window being shown is the newest one that has started. A window can cross the new year (November 15 to February 15). `index` is `i`, and history walks it backward.

What counts toward a temporary category is every transaction **dated inside the window being shown** (everything from `start` in the unreachable no-end case). An expense dated outside the window is still saved but belongs to no window, so the apps warn before it is logged. Remaining is `amountCents` minus that sum, and it can go negative like any other category.

Budget totals (`getTotal`, `getRemainingBalance`) count a temporary category only while it is `ACTIVE`.

### 9.5 Income paydays and month totals

All in `IncomeSourceService`.

| Frequency | Paydays |
| --- | --- |
| WEEKLY | `anchor.plusDays(7n)` |
| BIWEEKLY | `anchor.plusDays(14n)` |
| MONTHLY | `anchor.plusMonths(n)` (Jan 31 → Feb 28 → Mar 31) |
| SEMIMONTHLY | The anchor's day and `secondPayDay` each month, earlier first; days past the month's end use the last day; the same date twice counts once |
| IRREGULAR | none |

Nothing is paid before the anchor. Weekly and biweekly find the first index with rounded up division.

```
received this month = amountCents × paydays from the 1st through asOf
expected this month = amountCents × paydays in all of asOf's month
next pay date       = first payday after asOf (the anchor if it is in the future; null for irregular)

irregular: received = entries from the 1st through asOf; expected = entries in the whole month
```

The payday itself counts as received. A biweekly $2,000 paycheck expects $4,000 in most months and $6,000 in months with three paydays.

Example, $2,000 biweekly anchored Oct 24, 2026:

| asOf | Received | Expected | Next |
| --- | --- | --- | --- |
| Nov 6 | 0 | 400000 | Nov 7 |
| Nov 7 | 200000 | 400000 | Nov 21 |
| Nov 21 | 400000 | 400000 | Dec 5 |
| Jan 31, 2027 | 600000 | 600000 | Feb 13 |

The client sends its own date as `asOf`. The same math exists in Dart (`payDatesBetween` in `models.dart`) for local only mode and offline use, tested against the same cases.

---

## 10. Frontend (Flutter)

### 10.1 What Flutter is, briefly

Flutter is Google's UI toolkit. You write the app once in **Dart**, and it compiles for each platform. Everything on screen is a **widget**. A `StatefulWidget` has a `State` that calls `setState` to redraw. A `FutureBuilder` shows one thing while a request loads and another when it finishes.

Dart notes for Java developers: a leading underscore makes something **private to its file**. `is!` means "is not an instance of". `...[a, b]` spreads a list, and `if (x) widget` inside a list adds the widget only when `x` is true.

### 10.2 Folder roles

- **`lib/`**: all of the app's real code.
- **`pubspec.yaml`**: package `frontend_app`, version `1.0.0+1` (not kept in step with the release tags; the real release version is `<version>` in `pom.xml`), Dart SDK `^3.11.5`, dependencies `http`, `shared_preferences`, `cupertino_icons`; dev `flutter_test`, `flutter_lints`. The bundled Inter font is declared under `flutter: fonts:`.
- **`test/`**: `widget_test.dart` (4 widget tests, local only mode, including the store field and suggestions), `pay_dates_test.dart` (7 tests), `account_session_test.dart` (a remote account is saved with its token and without its password).
- **`web/`**: `index.html` and `manifest.json` (title and name Budget+, theme color `#070B14`), the Spencer+ favicon and icons, and the logo source images.
- **`android/`, `ios/`, `linux/`, `macos/`, `windows/`**: native shells. Their per-machine generated files are gitignored (section 2).

### 10.3 Two modes: local only and remote

`api.dart` reads `--dart-define=API_BASE=...` at build time:

| `API_BASE` | Mode |
| --- | --- |
| empty (the default) | **Local only**: no network |
| `same-origin` | **Remote**, talking to the address the page was loaded from. Used by the Docker web build. Outside a browser there is no page address, so it falls back to local only instead of crashing. |
| a full URL (`http://localhost:8080`) | **Remote**, talking to that server. Used for `flutter run` and future mobile builds. |

`apiBaseUrl` is a top level `final` (not `const`), because the page address is only known at runtime.

- **Temporary categories need the server** (it works out whether one is running today). `Ledger.supportsTemporaryCategories` is true only in remote mode, and the category dialog hides the Temporary type otherwise.
- **Local only mode**: everything is saved on the device with `shared_preferences`, including the account's password in plain text (it is only a device lock). No category periods (the server computes them), so categories show all time totals; income works through the Dart payday math. Kept for a future simple single user mobile app.
- **Remote mode**: adds and deletes go to the API with the saved token, then everything is reloaded. A copy of the last data is cached on the device. The server's income numbers are not saved in that copy.

### 10.4 `lib/` file by file

**`main.dart`**: `BudgetApp` creates one `Ledger` and calls `load()`. `HomeShell` shows, in order: a spinner until loaded; **`SetupScreen`** when the server needs setup; **`AccountScreen`** when not signed in; otherwise three tabs (Overview, Budgets, Income) in an `IndexedStack`. When `ledger.error` is set, a red banner shows above the tabs.

**`ledger.dart`**: `Ledger extends ChangeNotifier`, the app's state.

State: `budgets`, `incomes`, `account`, `signedIn`, `loaded`, `needsSetup` (remote only), `error`, and a private `BudgetApi _api` (which holds the current token).

| Method | Local only mode | Remote mode |
| --- | --- | --- |
| `load()` | Reads the saved JSON (`budget_buddy_ledger_v2`, falls back to `_v1`) | Same, then asks `GET /api/users/setup`. If the server needs setup, drops any saved account and data (it belongs to an old database). Otherwise, if signed in with a saved token, calls `_refreshFromApi()`; a **401** calls `_expireSession()`; any other failure keeps the cached data and shows "Could not reach the budget API." |
| `setupAdmin` | | `POST /api/users/setup`; saves the admin account with its token, signs in, clears `needsSetup` |
| `createAccount` | Saves the device account | Does nothing (there is no public signup) |
| `addAccount` | | Admin only. `POST /api/users`; returns `null` on success or a message to show. A 401 expires the session. |
| `signIn` | Compares to the device's saved account | `POST /api/users/login`; saves the account **with the token and without the password**. Returns `true` right away; failures show in `error` |
| `signOut` | `signedIn = false` | Also clears the token and **empties `budgets` and `incomes`** before saving; keeps only the email for the sign in form |
| `addBudget` | Inserts locally | `POST /api/budgets`, then `addMember` for each extra person that has an email |
| `deleteBudget`, `addCategory`, `removeCategory`, `addExpense`, `removeExpense`, `addIncome`, `logSideHustle`, `removePayment`, `removeIncome` | Local change | The matching API call |
| `updateCategory(budgetId, category)` | Replaces the category in place (keeps its expenses) | `PUT /api/categories/{id}` |
| `updateExpense(budgetId, fromCategoryId, toCategoryId, expense)` | Edits, or moves between categories | `PUT /api/transactions/{id}` (the category in the body moves it) |
| `addMember` | Adds locally (unique name) | Looks up the email, then `POST /api/budgetmembers`. Email required. |
| `removeMember` | Removes locally (never the owner) | `DELETE /api/budgetmembers/{member.id}` |
| `updatePaycheck` | Edits locally | Edits the object first, then `PUT /api/incomesources/{id}` |
| `loadHistory`, `loadExpenses` | Empty list | `GET` history or filtered transactions; not stored |
| `expectedIncomeDuring`, `receivedIncomeDuring`, `receivedIncomeFor`, `expectedIncomeFor`, `spentDuring` | Sums | Sums |

Private helpers:

- `_remoteAction(action)`: runs the API call in the background; on success `_refreshFromApi()` and `_touch()`. On failure: a **401 while signed in** (token expired mid-session) calls `_expireSession()`; anything else, including a 401 from a wrong password at sign in, puts the message in `error`.
- `_expireSession()`: `signOut()`, then sets "Sign in again. The saved session is no longer valid."
- `_refreshFromApi()`: `loadBudgets()` and `loadIncome(budgets)`, replacing both lists.
- `_touch()`: notifies listeners and saves a snapshot to `shared_preferences`, chained so saves stay in order.
- `_withoutSecret(account, keepToken)`: copy of the account with the password blanked (and the token too when `keepToken` is false). Keeps `isAdmin`.

**`api.dart`**: `BudgetApi`, the HTTP client.

- `ApiException(message, statusCode)`, with `isUnauthorized` (status 401). Callers check the status number, never the message text. The message is the server's own message when it sent one ("Invalid email or password"), or `API <method> <path> failed (<status>)`.
- Every request sends `Content-Type: application/json` and, when a token is set, `Authorization: Bearer <token>`.
- `needsSetup()`, `setupAdmin(account)` (409 → "This server is already set up. Sign in instead."), `addAccount(...)` (409 → "An account with X already exists.", 403 → "Only the server admin can add accounts."), `login(...)`. Accounts are built from `AuthResponse`, including `token` and `admin`.
- `addMember` looks up the user by email (`by-email`; 404 becomes "No account found for X...") and turns a 409 into "That person is already on this budget."
- `createBudget(title)`, `addExpense(...)`, and `addIncome(source)` send no user IDs; the server uses the token. `addCategory` and `updateCategory` share `_categoryFields` (goals send `null` frequency and anchor); `addExpense` and `updateExpense` share `_expenseFields`. `addExpense` sends the store as `merchantName` (null when blank) and the label as `description`. `loadMerchants(budgetId)` lists the budget's store names for the expense dialog. `addIncome` and `updateIncome` share `_incomeSchedule`.
- Edits: `updateCategory`, `updateExpense`, `updateIncome`.
- Deletes: `deleteBudget`, `deleteCategory`, `deleteExpense`, `deleteMember`, `deleteIncome`, `deletePayment`.
- `loadBudgets()`: `GET /api/budgets`, then per budget its members and categories. `_categories` loads each recurring category's transactions from **the earlier of the period start and the 1st of this month to the later of the period end and the end of this month**, so both the category screen (current period) and the Overview (calendar month) are complete. Goals load every transaction.
- `loadIncome(budgets)`: per budget the sources with `?asOf=<device date>`, then per source its entries.
- One request per budget, category, and income source, one after another.
- Conversions: `_cents`, `_dollars`, `_date`, `_apiFrequency`, `_payFrequency`, `_categoryFrequency`, `_role`.

**`models.dart`**: data classes with `toJson`/`fromJson`.

| Class | Fields | Computed |
| --- | --- | --- |
| `Account` | `id?, firstName, lastName, email, password, token?, isAdmin` | `displayName`. `toJson` leaves out an empty password. |
| `Budget` | `id, name, members, categories` | `totalLimit`, `totalSpent` (recurring, current period), `spentDuring(month)` (recurring, calendar month) |
| `Member` | `name, role, id?, userId?, email?` | |
| `BudgetCategory` | `id, name, kind, frequency, anchorDate?, periodStart?, periodEnd?, endDate?, repeatsYearly, status, target, expenses` | `hasPeriod`, `hasHistory`, `periodExpenses` (filters to the current period or window), `current`, `remaining`, `isOver`, `limitReached`, `fraction`, `periodLabel`, `scheduleLabel`, `statusNote`, `windowLabel`, `countsTowardLimits`, `windowContains(date)`, `suggestedExpenseDate(today)` |
| `Expense` | `id, label, amount, date` | |
| `PeriodSummary` | `start, end, limit, spent` | `remaining`, `isOver`, `fraction` |
| `IncomeSource` | `id, budgetId, name, kind, frequency?, paycheckAmount, anchorDate?, secondPayDay?, payments`, server values `receivedThisMonth?, expectedThisMonth?, nextPayDate?` | `totalLogged`, `receivedDuring`, `expectedDuring`, `upcomingPayDate` |
| `IncomePayment` | `id, amount, date` | |

Enums: `BudgetRole`, `CategoryKind { recurring, goal, temporary }`, `CategoryStatus { active, upcoming, ended }`, `CategoryFrequency` (7 values), `IncomeKind { paycheck, sideHustle }`, `PayFrequency { weekly, biweekly, semimonthly, monthly }`.

`addYears(date, years)` is the Dart copy of the server's `plusYears` (Feb 29 becomes Feb 28). `payDatesBetween(...)` is the Dart copy of `getPayDates`. It clamps month ends by hand and builds dates from year, month, and day (not `Duration`) so daylight saving cannot shift a day.

Money in the client is a `double` of dollars; the API layer converts to and from cents.

**`screens/setup_screen.dart`**: first run only. Name, email, password, and confirm password; "Create admin account" calls `ledger.setupAdmin`.

**`screens/account_screen.dart`**:

- **Remote mode: sign in only**, with a note to ask the server's admin for an account. The saved email is prefilled.
- **Local only mode:** Create account the first time, then Sign in to the device account.
- Shows `ledger.error` (for example "Sign in again...") in red, including a message set just before the screen appeared.

**`screens/settings_screen.dart`**: opened from the gear icon on Overview (admins only). One section for now, **Add an account** (first name, last name, email, starting password), with success and error messages. Built as a list of sections so more settings can be added below.

**`screens/overview_screen.dart`**: "This month" (every limit counts as spending, recurring and running or past temporary ones alike; savings goals do not; "Over the limit" lists only categories that are running): a summary card (Left this month as the hero number, a ring for spent vs income received, and Income / Spent / Over limit underneath), Over the limit (only when something is), Recent spending (10 newest, tap to edit), Income rows. Includes every budget the user belongs to, view only ones too. The initials button in the header opens a menu with the account, Settings (admins only), and **Sign out**.

**`screens/budgets_screen.dart`**:

- `BudgetsScreen`: one `GlassCard` per budget with an icon, category and people counts, an `AvatarStack`, and spent of limit with a `FillBar`.
- `categoryListRow(category, onTap:)` (public): the row used for a category everywhere (name, schedule or dates, "Limit reached", spent of limit; dimmed when not running).
- `BudgetDetailScreen`: summary card (spent against limits with a ring, then this month, income so far, expected), then Categories, People, and Income, each in one `GroupCard`. Categories lists only **running** categories, with a **Past and upcoming (n)** row when any temporary category is not running; creating a temporary category that starts later shows a message saying where it went. Delete budget, add buttons, and removing a person are hidden for viewers; deletes ask first.
- `CategoryScreen`: summary card, this period's (or window's) entries (tap one to edit, move, or delete it; adding or moving an expense dated outside a temporary category's dates asks first, and the date defaults to the nearest day inside the dates when it is not running), plus **Past periods** (recurring and yearly temporary categories) (requests 4 from `/history`, drops the current one). Edit and Delete category are in the app bar.

**`screens/inactive_categories_screen.dart`**: `InactiveCategoriesScreen`, opened from the **Past and upcoming** row: the budget's temporary categories that are `upcoming` (soonest first) or `ended` (most recent first). Rows open `CategoryScreen`.

**`screens/category_history_screen.dart`**: `CategoryHistoryScreen` (12 periods at a time, up to 60; reloads when the ledger changes), `PeriodRow` (a `ListRow`, so lists wrap it in a `GroupCard`), and `PeriodDetailScreen` (tap an entry to edit or delete it).

**`screens/income_screen.dart`**: `IncomeScreen` (glass cards), `IncomeRow` ("Budget · Every 2 weeks · next Nov 7" and "$0.00 so far · $4,000.00 this month"; tap a paycheck to edit, a side hustle to open it; Log button for side hustles only), `SideHustleScreen`.

**`dialogs.dart`**: `showCreateBudgetDialog`, `showAddMemberDialog`, `showCategoryDialog` (frequency specific start options turned into one anchor date; date pickers allow today or earlier; pass `existing:` to edit, which keeps the saved anchor until the type, frequency, or start is changed; `allowTemporary:` offers the **Temporary** type, with a start date, a required end date (it defaults to 30 days after the start), and a "Repeats every year" switch, whose pickers allow future dates), `confirmExpenseDate` (the "Outside its dates" question before logging an expense a temporary category would not count; `editExpense` uses it too when the date or category changed), `showExpenseDialog` (dates 2000 to 2100; `initialDate:` pre-fills the date), `showEditExpenseDialog` (adds a category picker for moving it and a Delete button; returns an `ExpenseResult` with the edited expense, the target category, or a delete flag) and `editExpense` (the whole edit flow, used by every expense list: loads store suggestions, shows the dialog, then calls `ledger.removeExpense` or `ledger.updateExpense`; the Delete button only shows when `ledger.canEdit(budget)`), `showConfirmDialog`, `showIncomeDialog` (payday picker up to a year ahead; second payday for twice a month; blocks the same day twice), `showLogIncomeDialog`.

**`format.dart`**: `money`, `dateShort`, `monthYear`, `sameMonth`, `parseMoney`, `periodRange`.

**`theme.dart`** (about 1,100 lines; the beta 3 redesign replaced the old light paper look): dark "space" theme with the bundled Inter font (`assets/fonts`, Latin subset, OFL), `AppColors` (moss / gold / rust are status only; sky, violet, pink, teal are for avatars and icons), `Space` (the spacing scale), `spendColor`, `ledgerNumber` (tabular figures). Widgets: `SpaceBackground` (also centers content at `maxContentWidth` 680), `PageHeader`, `CircleAction`, `SectionHeader`, `GlassCard` (neutral unless given a status `tint`; no blur on purpose), `GroupCard` (one card, rows with dividers), `ListRow`, `AmountText`, `IconBadge`, `LetterBadge`, `AvatarStack`, `FillBar`, `ProgressRing`, `RoleBadge`, `RowAction`, `EmptyNote`, `EmptyState`, `HelperText`, `DateField`, `Overline`, `StatBlock`, `BrandMark`. `categoryIcon` guesses an icon from a category's name.

### 10.5 How the UI redraws

A screen calls a `Ledger` method; in remote mode the API call runs in the background and `_refreshFromApi()` replaces the lists; `_touch()` notifies; every listening screen calls `setState`. Detail screens re-find their object by ID, because the refresh replaced every object, and pop themselves only when it is gone. History screens fetch once when opened. Settings pops itself if the session expires while it is open.

### 10.6 Accounts on the device

- **Remote mode** saves the account with its **token** and `isAdmin`, not the password. Signing out clears the token and the cached budgets and income, keeping only the email. On the web, this is the browser's local storage for the site, which any script on the page could read.
- **Local only mode** saves the password in plain text.
- After a database wipe, the app sees that the server needs setup and drops the stale saved session on its own.

### 10.7 Android, iOS, and desktop specifics

- Application id `com.spencerplus.budget`, label "Budget+", Spencer+ launcher icon. The Kotlin package folder is still `com.example.frontend_app`.
- The main manifest has the `INTERNET` permission and `usesCleartextTraffic="true"` (plain `http://` to every address, for a home server).
- iOS and macOS launcher icons are still Flutter's defaults and need a Mac to build.

### 10.8 Running Flutter without Android Studio

Flutter, the Android command line tools, and the emulator all work from the terminal; VSCodium with the Dart and Flutter extensions is an open source editor option. When replacing a whole Dart file from the terminal, `cat > file <<'EOF' ... EOF` keeps the shell away from `$` in Dart strings. If the file is open in Eclipse, paste into the editor and save instead, or close the tab first, so Eclipse does not write its old copy back.

---

## 11. How the frontend maps to the backend

| Client concept | Server concept | Conversion |
| --- | --- | --- |
| `Account` | `AuthResponse` / `User` | token and `admin` saved, password not (remote) |
| `Budget.name` | `Budget.title` | |
| `Member` | `BudgetMemberView` | role lowercase ↔ uppercase; `Member.id` = membership row ID |
| `BudgetCategory` | `Category` | `kind` ↔ `categoryType` (`temporary` ↔ `TEMPORARY`); `target` dollars ↔ `amountCents`; `endDate`, `repeatsYearly`, and `status` (read only) map to the same names; created with POST, edited with PUT |
| `CategoryFrequency` | `Category.Frequency` | same names; goals send `null` |
| `BudgetCategory.anchorDate`, `periodStart`, `periodEnd` | same names | `"yyyy-MM-dd"`; periods are read only |
| `BudgetCategory.expenses` | transactions in the current period **and** the current calendar month | `GET /api/transactions/category/{id}?from=&to=` |
| `PeriodSummary` | `CategoryPeriodResponse` | cents ↔ dollars |
| `Expense` | `Transaction` | created with POST, edited or moved with PUT; `label` ↔ `description`; `merchant` ↔ `merchantName` (the server finds or creates the store) |
| `IncomeSource` (paycheck) | `IncomeSource`, `autoGenerate: true` | frequency, anchor, second day |
| `IncomeSource` (side hustle) | `IncomeSource`, `autoGenerate: false`, `IRREGULAR`, `0`, `null` anchor | |
| `IncomeSource.receivedThisMonth`, `expectedThisMonth`, `nextPayDate` | `IncomeSourceResponse` | read only, for the device's date |
| `IncomePayment` | `IncomeEntry` | `date` ↔ `receivedDate` |

The client does not call `/total`, `/remaining`, or `/income` on budgets, or `/remaining` on categories; it calculates its own.

---

## 12. Docker build and deployment

### 12.1 `Dockerfile` (three stages)

```dockerfile
FROM ghcr.io/cirruslabs/flutter:stable AS web
WORKDIR /web
COPY src/frontend_app/ .
RUN flutter pub get && flutter build web --release --dart-define=API_BASE=same-origin

FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml .
COPY src ./src
COPY --from=web /web/build/web ./src/main/resources/static
RUN mvn -q -DskipTests package

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/budget-app-0.0.1-SNAPSHOT.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

Nobody needs Flutter, Java, or Maven installed; Docker is enough. If a build fails, Docker keeps the **previous** image running, so check the build output. If every step says `CACHED` after you changed a file, the change was not saved to disk.

Known (stretch): the `flutter:stable` tag is not pinned, so builds can change on their own; the runtime image runs as root.

### 12.2 `docker-compose.yml`

- **`db`**: `postgres:16`, container `budget-db`, `POSTGRES_DB=budgetapp`, user and password from `.env`, **no published port** (only the API can reach it, over the internal network), volume `db_data`, `pg_isready` healthcheck every 5 seconds up to 10 retries, `restart: unless-stopped`.
- **`api`**: built from the `Dockerfile`, container `budget-api`, waits for `db` to be healthy, gets `DB_USER`, `DB_PASSWORD`, `TZ`, `JWT_SECRET` (`${JWT_SECRET:?...}`, required), and `SPRING_DATASOURCE_URL=jdbc:postgresql://db:5432/budgetapp`. Port `8080:8080`. `restart: unless-stopped`.

`.env` is required. Postgres reads `DB_PASSWORD` only when it first creates the volume; changing it later breaks the API's login unless you wipe or change the password inside Postgres too. `TZ` has no fallback; an empty value runs the container in UTC. YAML rejects tab characters; `docker compose config` checks the file. `restart: unless-stopped` brings both containers back after a reboot as long as the Docker service is enabled (`systemctl is-enabled docker`).

`docker-compose.override.yml` (gitignored) is for local only changes, such as publishing Postgres on `127.0.0.1` for Eclipse (section 4).

### 12.3 Release pipeline (GitHub Actions)

`.github/workflows/release.yml` runs when a tag matching `v*` is pushed:

1. **`test` job:** Java 21 (Temurin), `mvn -B test`. Nothing is published if a test fails. (The Dart tests are **not** run in CI.)
2. **`publish` job** (needs `test`): logs in to GHCR with the built in `GITHUB_TOKEN` and builds the `Dockerfile` with Buildx (GitHub Actions layer cache). Tags: the semver version (for `v1.0.0-beta.3.1`, the tag `1.0.0-beta.3.1`) **and** `latest`. Every release, including betas, moves `latest`.

The image is `ghcr.io/jmspencer41/budget-app` (lowercase is required). It is a single-arch build (the runner's architecture, amd64). The maintainer steps (bump `<version>` in `pom.xml` and the `image:` line in `docker-compose.release.yml`, merge to `main`, tag, push the tag, create a GitHub Release with the compose file and `.env.example` attached) are in `README.md` under "Releasing a new version". Note that `docker-compose.release.yml` currently points at `:latest`, while the README tells maintainers to pin a version tag there.

Releases so far: `v1.0.0-beta.1` (admin first run setup, JWT hardening), `v1.0.0-beta.2` (stores), `v1.0.0-beta.3` and `v1.0.0-beta.3.1` (edit categories and expenses, UI redesign, GHCR `latest` tag).

### 12.4 Production setup

```
Internet → Cloudflare (DNS, HTTPS, protection) → Nginx Proxy Manager (homelab) → budget-api:8080 → budget-db
```

at `budget.spencerplus.com`. Step by step instructions are in `README.md`. In short:

- Fresh `.env` on the server with its own secrets (never reuse the laptop's).
- Bring the stack up and do first run setup **before** pointing DNS at it, so nobody else can claim the admin account.
- NPM proxy host to port 8080 with HTTPS forced.
- A rate limit on `POST /api/users/login` and `POST /api/users/setup` (Cloudflare rate limiting rule, or `limit_req` in NPM).
- Do not forward port 8080 on the router; only the proxy should be public.

Other self-hosters can skip the build entirely with `docker-compose.release.yml` (see 12.3).


---

## 13. Project conventions and rules

- **Layering:** Controller → Service → Repository. Controllers never touch repositories.
- **No Lombok.** Hand-written getters and setters.
- **Plain for loops** instead of Streams (Java and new Dart code).
- **Never return entities.** Always a `Response` record.
- **Money as `long` cents.** UUID primary keys. Enums stored as strings.
- **Derived values are calculated, never stored.**
- **Every service method checks access first** through `AccessService`, before saying whether a row exists. Expected problems are `ResponseStatusException` (400, 401, 403, 404, 409), never a plain `RuntimeException`.
- **The signed in user comes from the token**, never from a request field.
- **Emails are trimmed and lowercased** (`Locale.ROOT`) before saving or looking up.
- **Never edit a Flyway migration that has already run on a real database.** Next is **V10**. V1 to V9 are frozen permanently once released (real servers run them).
- **Schedules are anchored**: one stored date, every occurrence calculated from it.
- **"Today" comes from the client** when it matters (`asOf`).
- **Categories and expenses are editable** (beta 3), but past period history is recomputed from the current category settings (14.2).
- **Secrets and settings come from env vars** (`DB_USER`, `DB_PASSWORD`, `TZ`, `JWT_SECRET`). `.env` is gitignored; `.env.example` is committed and ends with a newline.
- **No personal data in the repo.** Test data uses `@example.com` addresses.
- **Minimal dependencies and tooling.** End users should only need `docker compose up`.
- **Keep UI code simple.**
- **Open source, privacy first, self hosted.**
- **Working style:** backend code is written by hand and reviewed for bugs rather than rewritten. For Dart, whole file replacements are preferred over piecemeal edits. Big features go in phases on a feature branch, each tested before the next. Instructions say exactly which file and line to change. Run `mvn test` before committing, since the Docker build skips tests (the release workflow does run them). Releases are tag driven (12.3).

---

## 14. Known limitations

Everything here is a stretch goal or a deliberate decision for after launch (see 15.3). None of it blocks deployment.

### 14.1 Security

- Any signed in user can look up any email with `GET /api/users/by-email`.
- Tokens last 7 days and one token cannot be revoked (changing `JWT_SECRET` signs everyone out).
- CORS allows any origin (safe with bearer tokens, but could be tightened).
- No password change or reset in the app; the admin resets passwords from the server (section 16).
- Only one admin, set at first run. Making another admin is a manual `UPDATE` (section 16).
- Weak password rules: the client asks for 4 characters; the server has no minimum.

### 14.2 Backend

- Deleting a user: no endpoint, and no decision on shared budgets (15.2).
- Validation is loose: no `@Email`, no upper limit on amounts, any year allowed in dates.
- Income entries can be logged against scheduled paychecks and are never counted (7.7).
- Temporary categories: a window cannot be a year or longer if it repeats; an end date is required and there is no "end now" button (to end one early, Edit it and set the end date to today or earlier); only the saved first window is stored, so editing the dates of a yearly category changes every year's window. The server decides "running" with its own date.
- Editors can change or delete anyone's expenses and income (decision pending). Since beta 3 this includes rewriting amounts and moving expenses.
- **Editing a category rewrites history.** `getHistory` and `getRemainingAmount` use the category's current `amountCents`, `frequency`, and `anchorDate` for every period. Change the limit, or move the anchor, and every past period's limit and the period each transaction lands in change with it. Switching a category between recurring and goal changes how all its existing transactions are counted. Fixing this properly needs stored limit and schedule versions (a V10 migration), or an "effective from" model.
- No tests cover `updateCategory` or `updateTransaction`.
- `ApiExceptionHandler` turns CHECK constraint failures into 409 instead of 400.
- No way to change a member's role, transfer ownership, or leave a budget; no invite or accept step.
- No update for members or income entries.
- Every paycheck is assumed to be the same amount; `autoGenerate` is just a flag.
- POST and PUT for income sources answer with the server's today (the client reloads with `asOf`, so it does not show).
- `deleteCategory`, `deleteIncomeSource`, and `updateIncomeSource` still answer 404 before 403 (through `requireCategoryEditor` / `requireIncomeEditor`); the `...OrNotFound` helpers could replace them in one line each.
- `BudgetMemberService.createBudgetMember` still has an unreachable `budgetRepository.existsById` check.
- No admin screen to list or remove accounts.

### 14.3 Frontend

- Edit and delete buttons are hidden for viewers by `Ledger.canEdit` (matches the member's `userId` to the signed in account). The server still enforces it. The README still says every delete button shows for every role, which is out of date for budget, category, and expense screens.
- After editing an expense in a past period, `PeriodDetailScreen` reloads its list, but its summary numbers stay as they were until you go back.
- A future dated expense does not show until its period arrives.
- The income dialog edits the paycheck before the server answers.
- The Overview counts view only budgets, and Spent counts future dated expenses in the month while Income stops at today (decision pending).
- Many sequential requests on every load (one more per category, including temporary ones that are not running, because the Past and upcoming screen shows their spending).
- Local only mode has no category periods and no temporary categories.
- `BudgetCategory.periodLabel` duplicates `periodRange`.
- Dart tests are not run by the release workflow, only by hand.
- `usesCleartextTraffic` allows plain HTTP to every address; the Kotlin package is still `com.example.frontend_app`.
- If first run setup is finished from another device while the setup screen is open, the 409 leaves the screen showing until a reload.

### 14.4 Deployment and repo

- The release image is amd64 only, and every release (including betas) moves `latest`.
- `docker-compose.release.yml` uses `:latest` while the README release steps say to pin a version.
- `docs/.$sql_table_diagram.drawio.bkp` is a committed draw.io lock file, and the diagram may be missing `merchants`.
- `flutter:stable` is not pinned; the runtime image runs as root.
- `TZ` has no fallback in compose (`.env.example` sets it).
- The helper scripts and extra install guides were removed from the repo; `README.md` is the only setup guide.
- Only `v1.0.0-beta.1` has a GitHub Release object; later versions exist as git tags and GHCR images only. The README therefore downloads the compose file from `main` rather than from a release asset.
- Early commits in the public history contain personal email addresses that were later removed from the files; removing them from history would need a history rewrite.

---

## 15. Roadmap

### 15.1 Launch fix list (done)

Finished November 28 to 29, 2026, in this order. Kept here as a record of what changed and why.

| # | Fix | Result |
| --- | --- | --- |
| 1 | Real JWT secret | No default in `application.yml`; compose requires `JWT_SECRET`; `.env.example` documents it |
| 2 | Web app uses its own address | `API_BASE=same-origin`; works from any device on the LAN and behind the proxy |
| 3 | Overview "this month" spending | `_categories` loads the current period plus the calendar month |
| 4 | Compose hardening | Postgres not published; `restart: unless-stopped` on both services |
| 5 | Lowercase emails and indexes | Emails normalized in `UserService`; unique `lower(email)` index and five foreign key indexes, added to V1 and V3 to V7 before any real data existed (instead of a V9) |
| 6 | Login does not reveal which emails exist | Same 401 and similar timing (dummy BCrypt check) |
| 7 | Signup switch | Added as `ALLOW_SIGNUP`, then **replaced** by first run admin setup and admin-created accounts (November 29) |
| 8 | User from the token | No `userId`/`ownerId` in requests; `api.dart` and `ledger.dart` updated together |
| 9 | `BudgetMemberServiceTest` | Unreachable 404 test replaced with a non-owner 403 test |
| 10 | Access check first | Budget owner checks first; `...OrNotFound` helpers for child rows |
| 11 | Account recovery, minimum | Admin password reset documented (section 16) |
| 12 | Handle a 401 anywhere | `ApiException.statusCode`; a 401 mid-session signs out |
| 13 | Sign out clears cached data | Budgets and income emptied on sign out |
| 14 | Create account always reachable | Replaced by admin-created accounts: remote mode is sign in only |
| 15 | Proxy and DNS | Instructions in `README.md` |

### 15.2 Later: deleting a user

Not part of launch. Open questions: budgets the user owns (delete, hand to another member, or block until transferred) and their transactions and income on budgets other people still use (keep them under a "former member" placeholder, or delete them). Shared budgets are what make this hard. Needs a migration (V10 or later) whichever way it goes.

### 15.3 Stretch goals

Release and repo (next):

- Run the Dart tests in the release workflow; consider multi-arch (arm64) images.
- Pin the Flutter image version; run the runtime image as a non-root user; `TZ` fallback in compose.
- Delete the stray `.bkp` file and refresh the database diagram.
- Choose the final app name ("Budget+" is used everywhere for now) and rename the `budget_buddy_ledger_v*` storage keys with a migration of saved data.

Accounts and security:

- Settings: change my password; admin list of accounts, reset a password, remove an account, grant admin.
- Limit `by-email` lookups (for example only people you already share a budget with, or an invite flow).
- Server side validation: password minimum (8+), `@Email`, upper limit on amounts, sensible date ranges.
- Shorter tokens with refresh, or a way to revoke them; tighten CORS.

Backend:

- Reject income entries on scheduled paychecks with a 400.
- Decide whether editors may change other people's expenses and income.
- Map CHECK constraint failures to 400.
- Use the `...OrNotFound` helpers in `deleteCategory`, `deleteIncomeSource`, and `updateIncomeSource`; drop the unreachable check in `createBudgetMember`.
- Change a member's role, transfer ownership, leave a budget; invite and accept.
- Update endpoints for members and income entries. Decide how edited categories should affect history (14.2), and add tests for `updateCategory` and `updateTransaction`.
- A scheduler that writes an income entry on each payday, if per paycheck edits (bonus, overtime) are needed.
- Tests with Testcontainers for services, controllers, cascades, and access rules.

Frontend:

- Finish hiding actions the user's role cannot do (some screens already do, via `Ledger.canEdit`).
- Decide what the Overview counts (view only budgets, future dated expenses).
- Budget level history: a date stepper on the budget screen; needs an optional `asOf` on `GET /api/categories/budget/{id}`.
- Fewer sequential requests on load.
- Flutter tests for remote mode, setup, settings, and the category dialog.
- Shorten `periodLabel` to use `periodRange`.
- Clear `needsSetup` when setup returns 409.

Platforms:

- Android: limit cleartext traffic, rename the Kotlin package; iOS needs a Mac.

Bigger ideas:

- Charts and analytics (history data from `/history` is a natural source).
- Uploading receipts and documents.
- A separate investment or retirement account table with a stored balance.

---

## 16. Handy commands

```bash
# Docker
docker compose up -d --build          # rebuild and start everything
docker compose up -d                  # apply .env or compose changes without rebuilding
docker compose up -d db               # only Postgres (for running the API from Eclipse)
docker compose ps                     # container status
docker compose logs -f api            # follow the API log (wait for "Started BudgetApplication")
docker compose config                 # check docker-compose.yml and print the final values
docker compose down                   # stop, keep data
docker compose down -v                # stop and WIPE all data
docker exec budget-api date           # the API container's clock and time zone
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/   # 200 once the app is up

# Postgres shell (use your DB_USER from .env)
docker exec -it budget-db psql -U budgetapp -d budgetapp
#   \dt                list tables
#   \d users           describe a table
#   \di                list indexes
#   select version, description, success from flyway_schema_history order by installed_rank;
#   q                  leave the pager
#   \q                 exit psql

# Is the server set up yet?
curl -s http://localhost:8080/api/users/setup; echo

# Get a token into a variable
TOKEN=$(curl -s -X POST http://localhost:8080/api/users/login -H "Content-Type: application/json" \
  -d '{"email":"admin@example.com","password":"yourpassword"}' | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")
AUTH="Authorization: Bearer $TOKEN"

# Status code only (checking 400, 401, 403, 404)
curl -s -o /dev/null -w "%{http_code}\n" -H "$AUTH" http://localhost:8080/api/budgets

# ---------- Test data ----------
# 1. Fresh database: create the test admin (or use the setup screen in the app)
curl -s -X POST http://localhost:8080/api/users/setup -H "Content-Type: application/json" \
  -d '{"firstName":"Test","lastName":"Admin","email":"admin@example.com","password":"password123"}'; echo
# 2. Log in as the admin (TOKEN command above), then add the test member
curl -s -X POST http://localhost:8080/api/users -H "$AUTH" -H "Content-Type: application/json" \
  -d '{"firstName":"Test","lastName":"Member","email":"member@example.com","password":"password123"}'; echo
# 3. Create budgets, categories, and so on through the app or the curl walkthrough in section 8.
# (The old scripts/seed_test_data.sql was removed from the repo.)

# Look up an ID into a shell variable, then use it
CAT=$(docker exec budget-db psql -U budgetapp -d budgetapp -tAc "SELECT id FROM categories WHERE name='Groceries'")
curl -s -H "$AUTH" "http://localhost:8080/api/categories/$CAT/history?periods=6"; echo

# Every table at once
for t in users budgets budget_members categories merchants transactions income_sources income_entries; do
  echo "===== $t ====="; docker exec budget-db psql -U budgetapp -d budgetapp -c "SELECT * FROM $t;"
done

# ---------- Admin tasks on the server ----------
# Reset a forgotten password (no reset feature in the app yet)
read -rs -p "New password: " NEWPASS; echo                                        # hidden, not saved in history
HASH=$(printf '%s' "$NEWPASS" | docker run --rm -i httpd:2.4-alpine htpasswd -niBC 10 "" | tr -d ':\n')
unset NEWPASS
echo "$HASH"                                                                       # starts with $2y$10$, 60 characters
docker exec budget-db psql -U budgetapp -d budgetapp -c \
  "UPDATE users SET password_hash = '$HASH' WHERE email = 'person@example.com';"  # expect UPDATE 1
# Tokens already issued stay valid until they expire (7 days). To sign everyone out now,
# change JWT_SECRET in .env and run: docker compose up -d

# Make another account an admin, or see who is admin
docker exec budget-db psql -U budgetapp -d budgetapp -c "UPDATE users SET is_admin = true WHERE email = 'person@example.com';"
docker exec budget-db psql -U budgetapp -d budgetapp -c "SELECT email, is_admin FROM users ORDER BY created_at;"

# Back up and restore (see README.md)
docker exec budget-db pg_dump -U budgetapp -d budgetapp > budget-backup-$(date +%F).sql

# ---------- Tests ----------
mvn test                                      # every JUnit test
mvn test -Dtest=UserServiceTest               # one class
docker run --rm -v "$PWD/src/frontend_app":/src:ro,z ghcr.io/cirruslabs/flutter:stable \
  sh -c "cp -r /src /app && cd /app && flutter pub get && flutter test"

# Generate secrets
openssl rand -base64 48                       # JWT_SECRET
openssl rand -base64 24                       # DB_PASSWORD

# Git
git branch --show-current
git switch -c name
git push -u origin name
git log --oneline -5
git status                                    # before every commit: no .env, no target/

# Backend on the host (needs docker-compose.override.yml, section 4)
set -a; source .env; set +a
mvn spring-boot:run
mvn -DskipTests package

# Find tab characters (YAML rejects them)
grep -nP '\t' docker-compose.yml

# Regenerate web icons from the logo (from src/frontend_app/web, needs ImageMagick)
magick logo_clean.png -resize 32x32 -background none -gravity center -extent 32x32 favicon.png
for s in 192 512; do
  magick logo_clean.png -resize ${s}x${s} -background none -gravity center -extent ${s}x${s} icons/Icon-$s.png
  magick logo_clean.png -resize $((s*8/10))x$((s*8/10)) -background white -gravity center -extent ${s}x${s} icons/Icon-maskable-$s.png
done
```

---

## 17. Change log

**December 21, 2026: temporary categories, beta 4**

- Database: V9 adds `categories.end_date` and `categories.repeats_yearly` and replaces the CHECK constraint with `chk_categories_schedule`. Tested by upgrading a beta 3.1 database (made with that release's jar) on a real Postgres: V9 applied to existing rows, Hibernate's schema check passed, and old categories kept their data and report `ACTIVE`.
- Backend: new `TEMPORARY` category type with a start (`anchor_date`), a required end, and an optional yearly repeat. New `CategoryStatus` and `CategoryWindow`, `CategoryService.getCurrentWindow` (replaces `getCurrentPeriod`) and `getTemporaryWindow`; remaining amount and history understand windows; `validateSchedule` has the temporary rules; `CategoryResponse` adds `endDate`, `repeatsYearly`, and `status`; `BudgetService` totals skip temporary categories that are not active. Tests: `TemporaryCategoryTest` (18), `TemporaryCategoryServiceTest` (7), `BudgetServiceTotalsTest` (2). 61 Java tests in all.
- Client: `CategoryKind.temporary`, `CategoryStatus`, and window rules in `models.dart`; the Temporary type in the category dialog (server only); running categories only in the budget's list with a **Past and upcoming** screen for the rest; "Limit reached" at exactly 100%; a warning before logging an expense outside a temporary category's dates, with the date pre-filled inside the dates; Overview and budget totals count every running limit, not savings goals. 38 Dart tests in all (new: `temporary_category_test.dart`, `temporary_screens_test.dart`).
- Versions: `pom.xml` `1.0.0-beta.4`, `pubspec.yaml` `1.0.0-beta.4+4`.
- Docs: this file, `README.md`, and `DEVELOPMENT.md`.

**December 15 to 21, 2026: beta 3 and 3.1 (edit categories and expenses, UI redesign, release pipeline); CONTEXT.md refreshed**

- Backend: `PUT /api/categories/{id}` (`UpdateCategoryRequest`, `CategoryService.updateCategory`, shared `validateSchedule`) and `PUT /api/transactions/{id}` (`UpdateTransactionRequest`, `TransactionService.updateTransaction`, which can move an expense to another category on the same budget and find, create, or clear its store). No schema change. Categories are no longer fixed, which makes past-period history follow the category's current settings (14.2).
- Client: edit category (`showCategoryDialog(existing:)`), edit, move, and delete an expense (`showEditExpenseDialog` and `editExpense`, reachable from the Overview's recent spending, the category screen, and the period detail screen), `Ledger.updateCategory` and `updateExpense` in both local and remote mode, matching `BudgetApi.updateCategory` and `updateExpense`. Delete category now asks for confirmation.
- UI: a full dark "space" redesign of `theme.dart` and every screen (glass and group cards, progress rings, avatar stacks, summary cards), with the Inter font bundled in `assets/fonts`. The app is renamed Budget+ in the title, web manifest, and Android label.
- Release: `.github/workflows/release.yml` (tests, then publish to GHCR on `v*` tags, with a `latest` tag), `docker-compose.release.yml`, and a maintainer release checklist in `README.md`. Tags `v1.0.0-beta.3` and `v1.0.0-beta.3.1`. `pom.xml` is at `1.0.0-beta.3.1`.
- Repo: the helper scripts, install guides, `scripts/seed_test_data.sql`, and `docs/overview.md` are gone.
- Docs: this file rewritten against the code (editable categories and expenses, release pipeline, removed files, new known issues). `DEVELOPMENT.md` rewritten (JWT and first run setup, Postgres not published, override file, test commands, releasing, current issues). `README.md` updated (version, editing, Budget+ name, compose download from `main`, Settings location, limitations, release steps).

**November 30, 2026: stores ("where was it from"), v1.0.0-beta.2**

- Database: V7 edited (with a wipe of every database, including the beta server): new `merchants` table (per budget, unique `name_key`), and `transactions.merchant_id` (nullable, ON DELETE SET NULL) replaces the unused `merchant` text column. V1 to V8 are frozen from here on.
- Backend: new `merchant` package (`Merchant`, `MerchantRepository`, `MerchantService`, `MerchantResponse`, `MerchantController` with `GET /api/merchants/budget/{budgetId}`). `CreateTransactionRequest.merchantName` replaces `merchant`; the service finds or creates the store by key. `TransactionResponse` has `merchantId` and `merchantName`; the service builds responses.
- Client: the expense dialog asks Where (optional, with up to 5 tap-to-fill store suggestions), What, Amount, Date. `Expense.merchant` and `headline`; `merchantKey` and `cleanMerchantName` match the server's rules; local only mode keeps the first spelling of each store. Expense rows show the store in bold with what it was underneath.
- Tests: `MerchantServiceTest` (7 tests); a widget test for the store field and suggestions.

**November 29, 2026: first run admin setup, Settings, repo cleanup, docs**

- Accounts work like other homelab apps: on a fresh server the app shows **Set up your server**, and the first account becomes the admin. Public signup is gone; the admin adds accounts in **Settings** (gear icon on Overview, admins only).
- Backend: `users.is_admin` (added to V1 before any real data existed). `GET` and `POST /api/users/setup` (open; setup works only with no accounts, `synchronized`, 409 afterwards). `POST /api/users` is admin only and returns `UserResponse`. `AccessService.requireAdmin()` reads the flag from the database on every call. `AuthResponse` and `UserResponse` include `admin`. New `SetupStatusResponse`. `ALLOW_SIGNUP` removed from `application.yml`, compose, and `.env.example`.
- Client: `SetupScreen` and `SettingsScreen`; `HomeShell` routes to setup first; `Account.isAdmin`; `Ledger.needsSetup`, `setupAdmin`, `addAccount`; `AccountScreen` is sign in only in remote mode; a fresh server drops a stale saved session.
- Tests: `UserServiceTest` rewritten (10 tests).
- Repo: new `.gitignore` (secrets, `target/`, IDE files, Flutter per-machine files); generated files with local paths untracked; personal email addresses replaced with `@example.com` in the seed script and this file.
- Docs: this file brought up to date; `README.md` rewritten as a deployment guide.

**November 28, 2026: launch fix list, steps 1 to 14**

- **Secrets:** `JWT_SECRET` required (no default in `application.yml`, `${JWT_SECRET:?...}` in compose, documented in `.env.example`). Old tokens signed with the public dev secret now get 401.
- **Web address:** `API_BASE=same-origin` in the Dockerfile; `api.dart` resolves it to the page's own origin. Tested from a phone on the LAN.
- **Overview spending:** `_categories` loads the current period plus the current calendar month, so "Spent", "Spending", and "$X this month" are complete.
- **Compose:** Postgres no longer published; `restart: unless-stopped` on both services; `docker-compose.override.yml` documented for local Postgres access.
- **Emails and indexes:** `UserService` trims and lowercases emails (`Locale.ROOT`). Unique `lower(email)` index and foreign key indexes added to V1 and V3 to V7, with a database wipe, instead of a V9.
- **Login:** unknown email and wrong password both return 401 "Invalid email or password", with a dummy BCrypt check so the timing matches.
- **Signup switch:** `ALLOW_SIGNUP` added (replaced the next day by admin setup).
- **User from the token:** `userId` removed from `CreateTransactionRequest` and `CreateIncomeSourceRequest`, `ownerId` from `CreateBudgetRequest`, and the `userId` parameter from `GET /api/budgets`. `AccessService.requireSelf` removed.
- **Tests:** `BudgetMemberServiceTest.missingBudgetIsNotFound` replaced by `nonOwnerIsForbidden`; `UserServiceTest` tests for login.
- **Access first:** `deleteBudget` and `updateBudget` check ownership before existence. New `AccessService` helpers `requireEditorOrNotFound`, `requireOwnerOrNotFound`, `requireCategoryEditorOrNotFound`, `requireIncomeEditorOrNotFound`, used by `deleteTransaction`, `deleteIncomeEntry`, and `deleteBudgetMember`. Tested with an outsider account: 404 for real and random IDs alike, 403 for a viewer.
- **Account recovery:** admin password reset with a throwaway `httpd` container and `psql` (section 16).
- **Client sessions:** `ApiException.statusCode` replaces text matching; a 401 while signed in signs out with "Sign in again"; signing out clears cached budgets and income; error messages no longer end in "(401)".

**November 24, 2026: full review, docs brought up to date, launch fix list**

No code changed. Every Java file, migration, test, Docker file, and the main Flutter files were reviewed against this document. The sections describing the old open API were rewritten for the token and role checks, and the ordered launch fix list (15.1) was written.

**November 22, 2026: sign-in token**

The API requires a bearer token except for signup and login. `JwtService`, `JwtAuthFilter`, and `AccessService`. Signup and login return `AuthResponse`. `GET /api/users/by-email` returns `UserLookupResponse`. `PUT /api/budgets/{id}` renames a budget. `@Size` on the request records. `ApiExceptionHandler` maps validation to 400 and constraint failures to 409. Budget totals skip `GOAL` categories. The Flutter app stores the token instead of the password and shows API errors on the home screen. Android application id is `com.spencerplus.budget`.

**November 5, 2026: budget member and signup checks**

Adding a member: 400 for role `OWNER`, 404 for a missing budget or user, 409 for a duplicate (including a race). Signup: 409 for a duplicate email, checked before hashing. `BudgetMemberServiceTest` (6) and `UserServiceTest` (3).

**November 4, 2026: income paydays**

V4 edited pre-release: `anchor_date`, `second_pay_day`, three CHECK constraints. Anchored pay date math, received so far, expected this month, next payday; `asOf` on the income list; `GET /api/budgets/{id}/income`; `PUT /api/incomesources/{id}`; `IncomeSourcePayDatesTest` (8). Client payday picker and the same math in Dart (`pay_dates_test.dart`, 7). `scripts/seed_test_data.sql`.

**November 3, 2026: category periods and history**

V6 edited pre-release: `anchor_date` and its CHECK constraint. Period math for all seven frequencies, remaining scoped to the current period, `GET /api/categories/{id}/history`, `from`/`to` on transactions, `TZ` in compose. Client period aware category cards, Past periods, `CategoryHistoryScreen`, `PeriodDetailScreen`.

**November 1, 2026**

Delete endpoints for categories, transactions, members, income sources, and income entries; removing the owner returns 409. Client deletes wired to the API. `GlassCard`; Spencer+ favicon and web icons.
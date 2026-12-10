# Used Vehicle History Database Management System

AutoTrace is a local coursework web application for browsing vehicle identity,
ownership, service, accident, and document history. Website accounts are
stored separately in `app_users`; vehicle owners are stored in `owner`.

## Technology

- Frontend: HTML, CSS, browser JavaScript
- Backend: Node.js, Express, `mysql2`
- Database: MySQL 8.0 with InnoDB
- Password hashing: `bcryptjs`
- SQL design/query documentation: Mermaid ER diagram and MySQL scripts

## Prerequisites

- Windows 10/11 and VS Code
- Node.js 18 or newer and npm
- MySQL Server 8.0.16 or newer (for enforced CHECK constraints)
- MySQL Workbench

## Database and environment setup

1. Start MySQL Server and open MySQL Workbench.
2. Open `database/database_setup.sql`, review it, and run it against a
   coursework/test schema. It creates missing objects and adds only
   clearly-marked synthetic demo rows. It does not drop tables or overwrite
   existing rows. Back up important data before running SQL setup.
3. The existing `backend/.env` is local configuration; do not replace or paste
   its values into source control, screenshots, or chat. If setting up a new
   copy and no `.env` exists, create `backend/.env` with your own local values:

   ```dotenv
   DB_HOST=localhost
   DB_PORT=3306
   DB_USER=root
   DB_PASSWORD=your_local_mysql_password
   DB_NAME=used_vehicle_history
   PORT=3000
   NODE_ENV=development
   ```

   `backend/.gitignore` excludes `.env`. Never commit credentials. The
   application does not require a token secret: its local HttpOnly login
   sessions are held in memory and expire after 12 hours; restarting the
   server signs users out.

## Install and run on Windows

Open PowerShell and run:

```powershell
Set-Location C:\Users\tbiju\OneDrive\Desktop\adbms_project\backend
npm ci
npm start
```

If the project has been moved, replace that path with its current location.
The server serves the frontend at **http://localhost:3000**. Open the
registration page at http://localhost:3000/register.html, create an account,
and sign in. Data endpoints require the HttpOnly session cookie set at login.
The account whose username is `admin` is routed to `admin.html`; the server
protects that page and its admin summary API. Other signed-in accounts use the
regular `user.html`. Shared user-facing scripts and styles are
`frontend/js/user.js` and `frontend/css/user.css`; the admin page adds
`frontend/js/admin.js` and `frontend/css/admin.css`.
The admin sidebar also provides separate vehicle, ownership, service, accident,
and document record pages. Each page and its data endpoint is restricted to
the account whose username is `admin`. On the Vehicle History page, the admin
can edit and save vehicle details or delete a vehicle that has no linked
ownership, service, accident, or document records. Database uniqueness and
field constraints are enforced when saving.

## Academic phase scripts

Run scripts in MySQL Workbench, in this order:

1. `database/database_setup.sql` - database/table creation and safe synthetic
   sample dataset.
2. `database/phase2_queries.sql` - inspection, optional-value checks,
   aggregates, and Nexon/Innova ownership validation.
3. `database/phase3_queries.sql` - joins, nested queries, views, EXPLAIN, and
   stored functions/procedure. This replaces two existing views and recreates
   its project-specific routines; ensure the MySQL account has routine
   privileges.
4. `database/phase4_transactions.sql` - UUID-marked COMMIT and separate
   cleanup, rollback/savepoint and atomicity demonstrations, expected
   constraint rejection tests, concurrency concepts and integrity validation.
   Run the full script so its marker-scoped committed test rows are cleaned up.

The project schema and normalization are explained in
[`documentation/phase1_data_model.md`](documentation/phase1_data_model.md);
the phase guides and diagram are in [`documentation/`](documentation/).

## Validation and troubleshooting

From PowerShell:

```powershell
Set-Location C:\Users\tbiju\OneDrive\Desktop\adbms_project\backend
node --check .\server.js
node --check ..\frontend\js\main.js
Invoke-RestMethod http://localhost:3000/api/health
```

The health endpoint performs only `SELECT 1` and reports database connectivity.
If it fails, confirm MySQL is running, the selected schema exists, and the
private values in `backend/.env` are correct. Do not paste credentials into
error reports. If `npm ci` fails, verify the Node.js/npm installation and
network access to the configured package registry.

After signing in, test vehicle search using a registration number, chassis
number, numeric vehicle ID, brand, or model; open a result and inspect the
ownership, service, accident, and document sections. A NULL ownership end date
is displayed as **Current**. Use `database/phase2_queries.sql` to check target
ownership rows; the configured database was verified read-only to contain
Tata Nexon Vehicle_ID 204 and Toyota Innova Vehicle_ID 205 with one current
ownership row each. IDs can differ in another installation.

The phase SQL scripts are not automatically run by the backend. For
compatibility with older installations, the existing registration/login path
does ensure the `app_users` table and its username column/index are available;
the health endpoint itself is read-only. The Phase 3/4 scripts have not been
executed against the populated database as part of this change; do so
deliberately in a backup or isolated coursework database. Phase 4 performs
temporary marked writes and cleanup, so use an isolated coursework database.
Login/registration
and browser behavior should be manually tested with a local account after
startup.

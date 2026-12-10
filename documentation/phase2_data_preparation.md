# Phase 2 - Database Creation and Data Preparation

## Run order and scope

Use a coursework/test MySQL schema. First run `database/database_setup.sql`, then run `database/phase2_queries.sql`. The setup file contains the actual `CREATE DATABASE IF NOT EXISTS used_vehicle_history` and all seven `CREATE TABLE IF NOT EXISTS` statements, followed by clearly marked synthetic sample inserts. The Phase 2 query file begins with `USE used_vehicle_history` and ends with `SHOW CREATE DATABASE` / `SHOW CREATE TABLE` output checks. The DDL is not repeated in the query file, so there is one authoritative definition of the existing schema.

`IF NOT EXISTS` avoids replacing existing databases/tables; it does not migrate an existing table to match changed DDL. Do not run schema migrations as part of these demonstrations. `database_setup.sql` does not drop tables or overwrite existing rows, and its demo data is synthetic rather than verified vehicle history. No front-end, back-end, infrastructure, table, or column changes are part of Phase 2.

## Query demonstrations and expected output

Results depend on the contents of the selected database. The notes below describe expected shapes or invariants, not fabricated result counts.

| Demonstration | SQL location / operation | Expected output |
|---|---|---|
| Database and table creation | `database/database_setup.sql`: `CREATE DATABASE IF NOT EXISTS`, then seven `CREATE TABLE IF NOT EXISTS` statements | MySQL reports successful creation or that existing objects were retained. The statements create the existing `owner`, `vehicle`, `ownership_history`, `service_history`, `accident_history`, `vehicle_document`, and `app_users` schema. |
| DDL verification | End of `database/phase2_queries.sql`: `SELECT DATABASE()`, `SHOW CREATE DATABASE`, and `SHOW CREATE TABLE` for every table | Current database should be `used_vehicle_history`; each SHOW statement returns the object's DDL. An existing object may have a definition that differs from the setup file because `IF NOT EXISTS` is not a migration. |
| `SELECT`, `WHERE`, `ORDER BY` | Vehicle listing, fuel/mileage filtering and sorted history queries | Rows matching the filters in the chosen database, ordered by the requested columns. No fixed row count is assumed. |
| `DISTINCT` | Distinct `Fuel_Type` values | One row per fuel type represented in `vehicle`, sorted by fuel type. |
| `COUNT`, `SUM`, `AVG`, `MIN`, `MAX` | Mileage by fuel type; service totals by vehicle; accident counts and known repair-cost totals | Aggregate result rows grouped by the requested key. `COALESCE(Repair_Cost, 0)` means unknown repair cost contributes zero to the reported *known* sum; it does not update the unknown source value. |
| `GROUP BY` and `HAVING` | Fuel/service aggregate queries | One row per group that passes its `HAVING` condition. Exact totals depend on installed data. |
| Duplicate vehicle identification | Groups `Registration_Number`, `Chassis_Number`, and `Engine_Number`, returning groups with count greater than one | Normally no rows because these identifiers have UNIQUE constraints. Rows would identify duplicate values in legacy or imported data; do not merge/delete records without verifying identity. |
| Invalid mileage / negative service cost | Filters `vehicle.Current_Mileage < 0`, `service_history.Mileage_At_Service < 0`, and `service_history.Cost < 0` | Normally no rows because CHECK constraints prohibit these values. The queries are useful audits for legacy/imported data or environments where constraint enforcement was bypassed. They identify records but do not repair them. |
| NULL and blank inspection | Existing `IS NULL` checks and a blank profile using `IS NOT NULL AND TRIM(column) = ''` | NULL and blank counts are separate. Optional NULLs can be legitimate; a zero blank count is valid. `ownership_history.End_Date IS NULL` identifies current ownership and is intentionally left unchanged. |
| Isolated cleaning before/after | Marked synthetic `vehicle` row with whitespace-only optional `Color`; SELECT before, UPDATE to NULL, SELECT after, then ROLLBACK | Before: one row, `Is_Null_Before = 0`, `Is_Blank_Before = 1`. After: same row, `Color = NULL`, `Is_Null_After = 1`. The update only changes this synthetic test row and invents no replacement value. |
| Cleaning rollback verification | Marker-registration count after rollback | `Cleaning_Test_Vehicles_After_Rollback = 0`; the synthetic row is absent. No pre-existing vehicle was modified. |
| `INSERT`, `UPDATE`, `DELETE` | Marker-based synthetic owner and vehicle CRUD transaction | INSERT creates one test owner and vehicle, confirmed by a SELECT. UPDATE changes that test vehicle's mileage from 100 to 101, shown by its verification SELECT. DELETE returns zero matching vehicle and owner counts inside the transaction. The final ROLLBACK leaves no test records. |
| CRUD rollback verification | The final SELECT counts for the marker IDs before rollback, and the absence of rows after rollback (the transaction's final state) | The in-transaction post-DELETE counts are both zero, and the explicit post-ROLLBACK verification counts are also both zero. Auto-increment counters may advance despite rollback; this does not indicate surviving rows. |
| Target vehicle ownership | Tata Nexon / Toyota Innova summary and linked owner history | Uses live `Vehicle_ID` values. On the intended demo data, each matching vehicle has ownership history and one current interval; IDs and counts may vary on another installation. A `NULL End_Date` is valid and must not be replaced with a guessed date. |

## Safe test transactions

The optional-value cleanup example does not mass-update live owner, vehicle, or accident rows. It inserts one isolated vehicle whose optional color is deliberately whitespace, displays the before state, canonicalizes that test value to NULL, displays the after state, and rolls back. A marker-based count then verifies no test vehicle remains.

The CRUD example likewise uses unique UUID-derived synthetic identifiers and a transaction. It demonstrates insertion, an update to the inserted vehicle, deletion of the test rows, and a final rollback. If execution is interrupted before the explicit `ROLLBACK`, issue `ROLLBACK` in the same connection before doing other work. Do not substitute a real vehicle/owner identifier in either test.

No unknown owner details, vehicle details, service costs, or repair costs are filled in. The demonstrations do not change legitimate NULL ownership `End_Date` values. Negative-value and duplicate checks are identification queries only; a result requires source verification before any correction.

## Workbench evidence

Capture the successful setup/DDL messages, `SHOW CREATE` results, SELECT/filter/aggregate grids, duplicate and invalid-value audits, NULL/blank profile, and the before/after cleaning rows plus zero post-rollback count. For CRUD, capture the inserted test-row SELECT, updated mileage (`101`), zero post-DELETE counts, and zero post-ROLLBACK counts. Keep credentials out of screenshots. These are expected outputs from the SQL design; do not claim execution or observed database results unless you ran the scripts and captured them.


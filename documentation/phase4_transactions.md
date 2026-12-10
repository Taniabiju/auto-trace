# Phase 4 - Integrity, Transactions, and Concurrency

## Scope and execution status

`database/phase4_transactions.sql` contains the transaction, rollback, savepoint, atomicity, constraint-failure, and integrity-audit statements. It uses UUID-derived identifiers and writes only synthetic rows. It does not update existing owner, vehicle, or history rows. Its COMMIT test is removed by a separate marker-scoped cleanup transaction; all other transaction test rows are rolled back.

Execution status: the complete SQL file was executed against the local `used_vehicle_history` database on MySQL `8.0.46` using a delimiter-aware MySQL driver runner. All 64 parsed SQL statements completed. Transaction outputs matched their expected values, and follow-up checks confirmed no test rows remained. This verifies SQL execution in that database; the manual two-session concurrency examples below are prepared instructions and have not been executed. No Workbench screenshots were captured. The expected outputs below describe intended behavior; actual observations are listed separately.

For a repeatable coursework run, run `database/database_setup.sql` first in a coursework/test database, then execute the full Phase 4 file with a MySQL Workbench script runner that processes `DELIMITER`. Do not run only the COMMIT section without its cleanup section. If execution stops before cleanup, use the marker values printed by the script to identify and remove only the corresponding synthetic rows, in a transaction.

## Transaction demonstrations and expected output

| Demonstration | What the script does | Expected result |
|---|---|---|
| COMMIT | Inserts a synthetic owner, vehicle, and ownership row, selects them inside the transaction, and commits. A subsequent join reads the committed rows. | One linked test owner/vehicle/ownership record is visible after COMMIT. The generated registration and proof identifiers are unique to the run. |
| Separate cleanup transaction | Starts a new transaction and deletes the ownership row, vehicle, and owner by the generated registration/proof marker, then commits cleanup. | The three `Remaining_Committed_Test_*` counts are all `0`. No unrelated row matches those generated identifiers. |
| ROLLBACK | Inserts synthetic owner, vehicle, and ownership rows, then rolls back the transaction. | Post-rollback counts for the test vehicle, owner, and ownership row are each `0`. Auto-increment counters may advance; gaps do not mean records remain. |
| SAVEPOINT | After the synthetic rows exist, records a savepoint, increments that test vehicle's mileage, reads it, rolls back to the savepoint, and reads it again. | The first read shows `501`; after `ROLLBACK TO SAVEPOINT`, mileage is back to `500`. The later full ROLLBACK removes all test rows. |
| Multi-table atomicity | A stored procedure starts a transaction, inserts a marked owner and vehicle, then deliberately inserts an ownership row referencing a nonexistent owner. It handles only MySQL error `1452`, rolls back, and re-signals every other SQL error. | `Expected_FK_Failure_Caught = 1`; remaining owner, vehicle, and ownership counts are `0`. The valid parent inserts do not persist when the child insert fails. The temporary procedure is dropped after the call. |
| Constraint rejection | A rollback-only procedure attempts five invalid writes, each inside a scoped handler that accepts only its expected MySQL error number. A final handler rolls back and re-signals unexpected errors. | `Expected_Rejected_Constraints = 5`; `Test_Transaction_Rolled_Back = 1`; marker-scoped owner, vehicle, and ownership counts are `0`. A different error is not counted as a successful rejection and propagates. |

Constraint/error mapping:

| Constraint | Invalid operation | Expected MySQL error |
|---|---|---:|
| PRIMARY KEY | Reuse the synthetic owner's primary key | `1062` duplicate entry |
| UNIQUE | Reuse the test owner's `ID_Proof_Number` | `1062` duplicate entry |
| NOT NULL | Insert NULL into required `Owner_Name` | `1048` column cannot be NULL |
| CHECK | Insert vehicle with `Current_Mileage = -1` | `3819` check constraint violation (MySQL 8.0.16+) |
| FOREIGN KEY | Insert ownership row with a nonexistent owner ID | `1452` referenced parent is absent |

The SQL catches errors within nested blocks using `GET DIAGNOSTICS` and compares the actual error number with the expected one. A mismatch executes `RESIGNAL`; the outer transaction handler rolls back and propagates that unexpected error. If CHECK enforcement or the expected SQL mode differs, the test should fail visibly instead of reporting five expected rejections.

## Results observed in the MySQL verification run

| Check | Observed output |
|---|---|
| COMMIT followed by separate cleanup | `Ownership_Rows_Before_Commit = 1`; all three `Remaining_Committed_Test_*` counts were `0` after cleanup |
| Atomicity | `Expected_FK_Failure_Caught = 1`; remaining test owner, vehicle, and ownership counts were all `0` |
| ROLLBACK and SAVEPOINT | One ownership row was visible in the transaction; mileage was `501` after update and `500` after rollback to savepoint; final vehicle, owner, and ownership counts were all `0` |
| Constraint failures | `Expected_Rejected_Constraints = 5`; `Test_Transaction_Rolled_Back = 1`; remaining marker owner, vehicle, and ownership counts were all `0` |
| Final marker postconditions | All checked COMMIT, atomicity, rollback, and constraint owner/vehicle/history counts were `0` |

Follow-up integrity audits returned zero orphan ownership rows, duplicate identifier groups, invalid ownership/document dates, negative current/service mileage, negative service costs, and negative accident repair costs. The missing-ownership-history audit returned zero vehicles. Vehicle row count after the test was `5`. These are observations from this configured database at execution time, not guarantees for another dataset. The concurrency exercises were not included in this run.

## Integrity audits

The final SELECTs are read-only. Each returns offending rows; an empty result means only that the particular check found no rows in the selected database.

| Audit | What it detects |
|---|---|
| Orphan ownership references | `ownership_history` vehicle or owner IDs without a matching parent row |
| Duplicate identifiers | Repeated vehicle registration/chassis/engine, owner proof number, or document number |
| Invalid dates | Ownership end earlier than its start; document expiry earlier than issue date |
| Negative measures/costs | Negative current vehicle mileage, service mileage, service cost, or accident repair cost |
| Missing ownership history | Vehicles with no row in `ownership_history`, plus a focused check for Tata Nexon/Toyota Innova |

These audit queries identify data for review; they do not repair it. A missing history row can indicate incomplete data and is not grounds to invent an owner or interval. `End_Date IS NULL` is valid for a current ownership interval and is never treated as an invalid date or filled by this script.

## Practical concurrency exercises (two sessions)

Run these exercises manually in two MySQL Workbench query tabs connected to the same test database. They use one dedicated synthetic vehicle and change only its mileage. Do not substitute a production vehicle ID. Leave Session A open until cleanup. If a step is interrupted, `ROLLBACK` both sessions before continuing.

### Prepare a shared synthetic row (Session A only)

Execute once in Session A and keep that tab open. This is setup for the manual concurrency examples, separate from the automatically cleaned rows in the SQL script. Copy the displayed registration and generated IDs if another session needs the literal registration.

```sql
USE used_vehicle_history;
SET @c4_marker = REPLACE(UUID(), '-', '');
START TRANSACTION;
INSERT INTO owner
    (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
VALUES ('Phase 4 Concurrency Demo', CONCAT('C4', LEFT(@c4_marker, 13)),
        CONCAT('c4.', LEFT(@c4_marker, 20), '@example.invalid'),
        'Synthetic concurrency test', 'PAN', CONCAT('C4-', LEFT(@c4_marker, 20)));
SET @c4_owner_id = LAST_INSERT_ID();
INSERT INTO vehicle
    (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
     Manufacture_Year, Current_Mileage, Fuel_Type, Color)
VALUES (CONCAT('C4-', LEFT(@c4_marker, 12)),
        CONCAT('C4-CH-', LEFT(@c4_marker, 12)),
        CONCAT('C4-EN-', LEFT(@c4_marker, 12)),
        'Demo', 'Concurrency Test', 2024, 500, 'Petrol', 'Grey');
SET @c4_vehicle_id = LAST_INSERT_ID();
INSERT INTO ownership_history
    (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
VALUES (@c4_vehicle_id, @c4_owner_id, CURRENT_DATE(), NULL, 'Sale');
COMMIT;
SELECT @c4_marker AS Copy_This_Marker,
       @c4_vehicle_id AS Synthetic_Vehicle_ID,
       CONCAT('C4-', LEFT(@c4_marker, 12)) AS Synthetic_Registration;
```

Session B uses the literal registration displayed by Session A. For shorter SQL below, replace `C4-<copied 12 characters>` with that exact value. The same session variables are not shared between tabs.

### Lost Update

Both sessions should use `READ COMMITTED`. Run each statement group in the listed order, pausing at each comment. First both sessions read `500`; Session A then updates to `510` and commits; only then Session B writes its stale decision (`520`) and commits. Both initially read the same value, and B's later absolute write overwrites A's value.

```sql
-- Session A
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT Current_Mileage FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>';
-- After Session B has also read 500:
UPDATE vehicle SET Current_Mileage = 510
WHERE Registration_Number = 'C4-<copied 12 characters>';
COMMIT;
```

```sql
-- Session B, step 2: run this read after Session A's read; pause before UPDATE.
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT Current_Mileage FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>';
-- Session B, step 4: after Session A commits, write the stale decision:
UPDATE vehicle SET Current_Mileage = 520
WHERE Registration_Number = 'C4-<copied 12 characters>';
COMMIT;
SELECT Current_Mileage FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>';
```

Expected final mileage is `520`; A's change is lost. An application can prevent this by using an atomic increment (`SET Current_Mileage = Current_Mileage + 10`) when semantically valid, or optimistic concurrency (`... WHERE Current_Mileage = 500`) and checking that exactly one row was affected. For this demo reset the synthetic vehicle to `500` before the next anomaly, using a transaction in either session.

### Dirty Read

Reset the test mileage to `500` first. Start Session A's transaction and update to `777` without committing. While it remains open, Session B performs its read at `READ UNCOMMITTED`.

```sql
-- Session A
START TRANSACTION;
UPDATE vehicle SET Current_Mileage = 777
WHERE Registration_Number = 'C4-<copied 12 characters>';
-- Leave this transaction uncommitted while Session B reads.
```

```sql
-- Session B
SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
START TRANSACTION;
SELECT Current_Mileage FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>';
-- In InnoDB this may expose the uncommitted value 777.
ROLLBACK;
```

Then roll back Session A and read again. The value returns to `500`. At `READ COMMITTED` or stronger, Session B does not read A's uncommitted `777`; it sees the last committed value instead. `READ UNCOMMITTED` is shown to explain the anomaly, not recommended for vehicle history.

### Non-repeatable Read

Use `READ COMMITTED`. Session A reads once and remains open. Session B updates and commits. Session A repeats the same ordinary SELECT and can see the committed change.

```sql
-- Session A
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;
SELECT Current_Mileage FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>';
-- Run Session B between the two SELECTs, then repeat this SELECT.
SELECT Current_Mileage FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>';
COMMIT;
```

```sql
-- Session B
START TRANSACTION;
UPDATE vehicle SET Current_Mileage = 550
WHERE Registration_Number = 'C4-<copied 12 characters>';
COMMIT;
```

Expected: Session A's first and second reads can differ under `READ COMMITTED`. With InnoDB `REPEATABLE READ`, ordinary consistent reads in the same transaction use the same snapshot and ordinarily return the first committed value both times. Reset the synthetic test mileage before the locking example as needed.

### Isolation levels and `SELECT ... FOR UPDATE`

InnoDB supports `READ UNCOMMITTED`, `READ COMMITTED`, `REPEATABLE READ`, and `SERIALIZABLE`; `REPEATABLE READ` is the default. Higher isolation can reduce anomalies but may increase locking and retries. Ordinary reads under `REPEATABLE READ` use a consistent snapshot. Locking reads such as `SELECT ... FOR UPDATE` read the latest available row and acquire exclusive locks; they must be run inside a transaction. InnoDB locks index records and, depending on isolation level and access path, may also use gap/next-key locks. A unique-key predicate narrows the intended lock scope.

```sql
-- Session A: lock the synthetic vehicle while checking and changing it.
START TRANSACTION;
SELECT Vehicle_ID, Current_Mileage
FROM vehicle
WHERE Registration_Number = 'C4-<copied 12 characters>'
FOR UPDATE;
UPDATE vehicle SET Current_Mileage = Current_Mileage + 1
WHERE Registration_Number = 'C4-<copied 12 characters>';
COMMIT;
```

```sql
-- Session B: run while Session A holds the lock; this UPDATE waits.
START TRANSACTION;
UPDATE vehicle SET Current_Mileage = Current_Mileage + 1
WHERE Registration_Number = 'C4-<copied 12 characters>';
-- After Session A commits, this proceeds.
COMMIT;
```

The row lock serializes these changes; both increments are applied instead of one overwriting a stale absolute value. Keep such transactions short and handle deadlock/lock-timeout errors by rolling back and retrying the complete unit where safe.

### Remove the manual concurrency fixture (Session A)

After both sessions have committed or rolled back all work, use the variables retained in Session A to remove only the synthetic fixture. Verify all three counts are zero.

```sql
START TRANSACTION;
DELETE FROM ownership_history
WHERE Vehicle_ID = @c4_vehicle_id AND Owner_ID = @c4_owner_id;
DELETE FROM vehicle WHERE Vehicle_ID = @c4_vehicle_id;
DELETE FROM owner WHERE Owner_ID = @c4_owner_id;
COMMIT;
SELECT (SELECT COUNT(*) FROM ownership_history WHERE Vehicle_ID = @c4_vehicle_id)
           AS Test_Ownership_Remaining,
       (SELECT COUNT(*) FROM vehicle WHERE Vehicle_ID = @c4_vehicle_id)
           AS Test_Vehicle_Remaining,
       (SELECT COUNT(*) FROM owner WHERE Owner_ID = @c4_owner_id)
           AS Test_Owner_Remaining;
```

Expected output: all three counts are `0`. If setup or cleanup fails, roll back and use the copied unique marker/IDs to inspect the synthetic fixture before retrying cleanup. Do not delete by make/model or by a non-unique descriptive value.

## Screenshots and evidence to capture

After actually running the prepared script, capture:

1. COMMIT test rows visible after commit, followed by the three zero cleanup counts.
2. ROLLBACK test counts including the ownership row, plus savepoint mileage `501` then `500`.
3. Atomicity status `1` and zero owner, vehicle, and ownership counts.
4. Constraint results: rejected count `5`, rollback status `1`, and zero remaining marker rows; retain any unexpected MySQL error text.
5. Constraint inventory and each integrity audit result grid.
6. For concurrency, both sessions' isolation settings and ordered statements/results showing the lost update, dirty read (only at `READ UNCOMMITTED`), non-repeatable read at `READ COMMITTED`, and a blocked `UPDATE` while `FOR UPDATE` holds the row lock.
7. Manual concurrency fixture cleanup with all three counts at zero.

If an error interrupts a transaction, issue `ROLLBACK` in that same session before continuing. If execution stops after creating a helper procedure, inspect and remove only the named Phase 4 helper routines. Do not report concurrency examples as observed until both sessions have actually run and their results have been captured.



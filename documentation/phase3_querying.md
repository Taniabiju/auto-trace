# Phase 3 - Querying and Analytical Operations

## Scope and run order

Run `database/phase3_queries.sql` after `database/database_setup.sql` and Phase 2 in a MySQL 8.0 session connected to `used_vehicle_history`. The script keeps the existing query implementations and routine names. Its SELECT and EXPLAIN statements are read-only. Its `CREATE OR REPLACE VIEW` statements replace the definitions of the four named project views; its routine section drops and recreates the two named functions and procedure. Run it only where you intend those database objects to be installed or refreshed, and use an account with view and stored-routine privileges.

Workbench's SQL script runner supports `DELIMITER`. The script switches from `;` to `$$` only while defining the functions, procedure, and temporary invalid-ID verifier, then switches back to `;` before calling them. The `DELIMITER` commands are client directives, not SQL sent to the MySQL server. This is MySQL 8.0 syntax; `CREATE OR REPLACE VIEW` is used for views, while MySQL routines are explicitly dropped and recreated because stored routines do not support `CREATE OR REPLACE`.

The expected outputs below describe query behavior. They are not claims that this script has been executed successfully against MySQL. Actual row counts, costs, and plans depend on the selected database and its data.

## Query demonstrations and expected output

| Demonstration | Query behavior | Expected output |
|---|---|---|
| `INNER JOIN` | Joins `vehicle`, `ownership_history`, and `owner` on their keys | One result row per matching ownership interval, with vehicle and owner details. A vehicle without an ownership row is omitted. |
| `LEFT JOIN` | Starts with `vehicle` and left-joins `ownership_history` | Every vehicle is retained. A vehicle with no ownership row has NULL ownership columns. |
| Multiple-table JOIN | The ownership query joins three tables; the complete-history query also correlates owner details with ownership rows | Matching vehicle/owner/interval columns. The JSON query returns one JSON object per vehicle with separate ownership, service, accident, and document arrays. Missing child collections become empty arrays. |
| Independent child summaries | Aggregates service and accident rows separately, then joins both summaries to vehicles | One row per vehicle with separate service and accident counts/totals. This avoids multiplying counts/costs by a raw service-by-accident join. Unknown accident repair costs are treated as zero only in the labeled known-cost sum. |
| Nested uncorrelated subquery | Compares mileage to `(SELECT AVG(Current_Mileage) FROM vehicle)` | Vehicles above the table-wide average mileage, ordered from highest mileage down. |
| Correlated subquery | Counts ownership intervals for each owner and compares each vehicle's service total to the mean service-row cost | Owners with more than one recorded interval; vehicles whose service total exceeds the average single service cost. An owner or vehicle with no matching child rows does not satisfy these filters. |
| `EXISTS` | Tests whether each vehicle has an accident of severity `Severe` or `Total Loss` | Only vehicles with at least one such accident; each vehicle appears once regardless of how many matching accidents it has. |
| `WHERE` vs `HAVING` | One query filters individual service rows with `WHERE Cost >= 5000`; another groups by vehicle and applies `HAVING SUM(Cost) >= 10000` | First result: qualifying service events. Second result: vehicle groups whose total service cost meets the threshold. `WHERE` filters rows before grouping; `HAVING` filters groups after aggregation. |

## Four view definitions and verification calls

The script defines or refreshes each view by its established name and follows it with `SELECT *` as a verification call. Expected result rows depend on available data.

| View | Meaning | Expected output |
|---|---|---|
| `vw_vehicle_overview` | One row per vehicle, with ownership, service, and accident counts | Vehicles remain present even when they have no history; missing counts display as zero. |
| `vw_current_vehicle_owners` | Vehicle and owner details for rows with `ownership_history.End_Date IS NULL` | One row per open ownership interval. It can return multiple rows for a vehicle if data contains multiple open intervals; this view does not enforce temporal business rules. |
| `vw_vehicle_service_summary` | One row per vehicle with service count, total cost, and latest service date | Vehicles without services remain present, with count and total equal to zero and last date NULL. |
| `vw_vehicle_accident_summary` | One row per vehicle with accident count, known repair-cost total, and latest accident date | Vehicles without accidents remain present, with count and total equal to zero and last date NULL. NULL repair costs are not imputed in source rows; `SUM` ignores them. |

The `SELECT * FROM ... ORDER BY Vehicle_ID` statements verify each view by returning its rows after its definition has been created or replaced. An empty result from `vw_current_vehicle_owners` means no ownership interval currently has a NULL end date in the selected data; the call itself still verifies that the view resolves.

## EXPLAIN plans

Two `EXPLAIN` statements request plans for a vehicle primary-key lookup and a service-history lookup by `Vehicle_ID`. Each returns plan metadata such as selected table, access type, possible/selected key, estimated rows, and extra operations. The service query can use the vehicle/date index defined in the existing schema. The optimizer may choose a table scan on a small dataset; that is not necessarily a defect. Plans vary with MySQL version, statistics, indexes, and data volume. `EXPLAIN` reports a plan and does not return the query's vehicle/service rows.

## Stored routine definitions and verification

The routine names and implementations are preserved. After routine DDL, the script selects the lowest existing `Vehicle_ID` and passes it to both functions and the procedure. This is a valid ID when the database contains at least one vehicle, as expected after setup.

| Routine | Valid-ID call and expected output | Invalid-ID behavior and verification |
|---|---|---|
| `fn_vehicle_ownership_transfer_count(p_vehicle_id)` | The SELECT returns the count of ownership rows whose `End_Date` is non-NULL. It counts closed intervals, not the current open interval. | For `-1` (absent from the normal auto-increment ID domain), it returns NULL. The `Missing_Vehicle_Transfer_Count` output column verifies this behavior. |
| `fn_vehicle_total_service_cost(p_vehicle_id)` | The SELECT returns the sum of recorded service `Cost`; for a real vehicle with no service rows, it returns 0. | For missing ID `-1`, it returns NULL in `Missing_Vehicle_Service_Cost`. |
| `sp_vehicle_service_history(p_vehicle_id)` | `CALL` returns the selected vehicle's service rows ordered newest first, with `Service_ID` breaking date ties. A valid vehicle with no services returns an empty result set. | Missing ID `-1` signals SQLSTATE `45000` with message `Vehicle ID does not exist`. The temporary `sp_phase3_verify_invalid_service_history` catches only that expected SQLSTATE and emits `Invalid_Vehicle_ID_Rejected = 1`. Any other SQL error is not handled by that verifier. It is dropped after the verification call. |

The script's valid-ID query uses `MIN(Vehicle_ID)`, so it does not hard-code an installation-specific identifier. If `vehicle` is empty, the variable is NULL and the valid-call demonstration cannot run; execute setup first. The missing-ID calls and verifier are separate checks and do not modify vehicle/history rows.

## Workbench evidence

To document actual execution, run the script in the intended coursework database and capture the join/subquery result grids, all four view result grids, both EXPLAIN plans, valid function outputs, valid procedure result, missing-ID function values, and the verifier output `1`. Also retain any MySQL errors rather than describing an unexecuted statement as successful. This documentation describes expected behavior only; successful execution has not been asserted here.


# ADBMS Phase Completion Checklist

## Scope and verification boundary

Only database SQL and phase documentation were changed for this completion.
The HTML/CSS/JavaScript frontend, Node/Express backend, schema definitions,
existing records, and application behavior were not edited. SQL was reviewed
statically; no MySQL statements were executed, so runtime results require
manual Workbench verification.

## Requirement-wise status

| Phase / requirement | Status | Notes |
|---|---|---|
| Phase 1: dataset, synthetic-data distinction, entities, attributes, PK/FK, cardinality, dependencies, normalization, final schema | Completed | See `phase1_data_model.md` and `er_diagram.mmd`; no external real-world dataset is claimed. |
| Phase 2: CREATE DATABASE/TABLE, inserts, updates/deletes, filters, aggregates, constraints | Completed in scripts | Setup DDL and safe query examples are documented; execution remains manual. |
| Phase 2: optional NULL/blank inspection and cleaning | Completed in scripts | Blank optional values are normalized to NULL inside a transaction and rolled back; no source facts are invented. |
| Phase 3: joins, subqueries, EXISTS, views, EXPLAIN, WHERE/HAVING | Completed in scripts | Four named views are created/selected. |
| Phase 3: functions/procedure and verification | Completed in scripts | Names preserved; missing vehicle handling documented; valid-ID verification calls included. Run to verify results. |
| Phase 4: COMMIT, marker-only cleanup, ROLLBACK, SAVEPOINT, atomicity | Completed in scripts | UUID-marked synthetic records; separate committed cleanup; expected FK failure is specifically handled. |
| Phase 4: primary key, UNIQUE, NOT NULL, CHECK, FK demonstrations | Completed in scripts | Only expected MySQL error numbers are caught; unexpected errors propagate. |
| Phase 4: concurrency and final integrity validation | Completed in docs/scripts | Includes all requested duplicate, orphan, date, negative-value, and missing-history checks; legitimate NULL `End_Date` is allowed. |
| Documentation: objective, concepts, commands, expected output, Workbench steps, evidence | Completed | Included for each phase. |
| Workbench runtime verification | Requires manual MySQL execution | No execution results are claimed here. Use an isolated coursework database and capture the evidence listed in each phase guide. |

## Exact execution order

1. `database/database_setup.sql`
2. `database/phase2_queries.sql`
3. `database/phase3_queries.sql`
4. `database/phase4_transactions.sql`

Use MySQL Workbench script execution so `DELIMITER` procedure/function bodies
are handled. Confirm the selected schema and inspect each result grid. In
particular, complete Phase 4 through its marker-matched cleanup and verify
remaining counts are zero. Capture manual evidence only after each successful
execution. No app-side verification is required because application files
were not modified.

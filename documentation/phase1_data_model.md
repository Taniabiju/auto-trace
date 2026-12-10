# Phase 1 - Data Model and Normalization

## Dataset and scope

A suitable real-world source for vehicle identity, test and mileage history is the UK Driver and Vehicle Standards Agency (DVSA) MOT History API. It provides Great Britain and Northern Ireland vehicle test data, including test dates, mileage readings, results, expiry dates, failures and advisories, as well as vehicle data and safety recall information. API access requires an application and approval; it is not an unrestricted bulk download. See the [official MOT History API catalogue entry](https://www.api.gov.uk/dvsa/mot-history-api/) and [Department for Transport dataset description](https://findtransportdata.dft.gov.uk/dataset/mot-history-api).

This API is a **real-world source suitable for informing or populating a vehicle-history system**, but it is not the data loaded by this coursework project. Its UK MOT scope does not supply every field modeled here: in particular, it does not represent this schema's owner identities and ownership intervals, workshop service events, accident history, or uploaded vehicle documents. Those require other authorized sources or user-provided records. Do not infer these missing facts from MOT data.

The rows inserted by `database/database_setup.sql` are explicitly **synthetic demonstration records**. Values such as `DEMO-TN-001`, `DEMO-PAN-0001`, and the associated names/events are illustrative coursework data, not records obtained from DVSA or verified real-world histories. The conceptual real-world source above and these synthetic sample rows are distinct.

The application is AutoTrace, a local coursework web application. `app_users` stores website accounts and is intentionally separate from people recorded in `owner`. The editable ER diagram is [er_diagram.mmd](./er_diagram.mmd); SQL DDL in [database_setup.sql](../database/database_setup.sql) is the executable schema source. This document describes the existing design and does not change its tables or relationships.

## Seven entities and their relationships

The seven entities below correspond to the seven tables in the SQL. Table names are written with the exact spelling used in SQL.

| Entity / table | Purpose and relationship |
|---|---|
| `owner` | A person or organization recorded as a vehicle owner. One `owner` can have zero or many `ownership_history` rows over time. This is not a website login account. |
| `vehicle` | One vehicle identity and its current descriptive attributes. One `vehicle` can have zero or many `ownership_history`, `service_history`, `accident_history`, and `vehicle_document` rows. |
| `ownership_history` | An ownership interval joining exactly one `owner` to exactly one `vehicle`, with start/end dates and transfer type. This resolves the many-to-many relationship between vehicles and owners across time: each side can be associated with many interval records. `End_Date IS NULL` denotes a current interval. |
| `service_history` | One dated service event for exactly one `vehicle`. A vehicle can have many service events. |
| `accident_history` | One dated accident record for exactly one `vehicle`. A vehicle can have many accident records. |
| `vehicle_document` | One document record for exactly one `vehicle`. A vehicle can have many documents. |
| `app_users` | One application login account, independent from vehicle ownership. The current ER diagram has no relationship from this table to `owner` or `vehicle`; the application uses it for authentication. |

Every history/document foreign key points to an existing parent row. The ER diagram expresses one-to-many relationships from `owner` to `ownership_history`, from `vehicle` to each of its four history/document tables, and no relationship for `app_users`.

## Keys and functional dependencies

- A **primary key (PK)** uniquely identifies each row in its table and cannot be NULL. The PKs are `owner.Owner_ID`, `vehicle.Vehicle_ID`, `ownership_history.Ownership_ID`, `service_history.Service_ID`, `accident_history.Accident_ID`, `vehicle_document.Document_ID`, and `app_users.user_id`.
- A **foreign key (FK)** is an attribute (or set of attributes) that references a key in another table. `ownership_history.Vehicle_ID` references `vehicle.Vehicle_ID`; `ownership_history.Owner_ID` references `owner.Owner_ID`; each of `service_history.Vehicle_ID`, `accident_history.Vehicle_ID`, and `vehicle_document.Vehicle_ID` references `vehicle.Vehicle_ID`.
- A **candidate key** is a minimal attribute set that uniquely identifies a row; one candidate key is selected as the PK. In addition to their PKs, the schema declares these unique candidate keys: `owner.Contact_Number`, `owner.ID_Proof_Number`, and `owner.Email` when non-NULL; `vehicle.Registration_Number`, `vehicle.Chassis_Number`, and `vehicle.Engine_Number`; `vehicle_document.Document_Number`; `app_users.username` and `app_users.email`. The SQL permits multiple NULL `owner.Email` values, so only a present email identifies an owner. No extra candidate key is assumed for the history tables beyond their declared PKs.
- A **functional dependency (FD)** `X -> Y` means that, in the modeled relation, a value of attribute set X determines one value of attribute set Y. A candidate key functionally determines all attributes of its row. For example, `vehicle.Vehicle_ID -> Registration_Number, Chassis_Number, Engine_Number, Brand, Model, Manufacture_Year, Current_Mileage, Fuel_Type, Color`. The declared unique identifiers also determine the corresponding row's other attributes. Similarly, `service_history.Service_ID -> Vehicle_ID, Service_Date, Service_Type, Workshop_Name, Mileage_At_Service, Cost`.

Complete key dependencies in this schema are:

| Table | Key dependency (PK -> remaining attributes) | Other declared candidate keys |
|---|---|---|
| `owner` | `Owner_ID -> Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number` | `Contact_Number`, `ID_Proof_Number`, present/non-NULL `Email` |
| `vehicle` | `Vehicle_ID -> Registration_Number, Chassis_Number, Engine_Number, Brand, Model, Manufacture_Year, Current_Mileage, Fuel_Type, Color` | `Registration_Number`, `Chassis_Number`, `Engine_Number` |
| `ownership_history` | `Ownership_ID -> Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type` | None declared beyond PK |
| `service_history` | `Service_ID -> Vehicle_ID, Service_Date, Service_Type, Workshop_Name, Mileage_At_Service, Cost` | None declared beyond PK |
| `accident_history` | `Accident_ID -> Vehicle_ID, Accident_Date, Location, Severity, Description, Repair_Cost` | None declared beyond PK |
| `vehicle_document` | `Document_ID -> Vehicle_ID, Document_Type, Document_Number, Issue_Date, Expiry_Date` | `Document_Number` |
| `app_users` | `user_id -> name, username, email, password_hash, created_at` | `username`, `email` |

These dependencies follow declared keys and unique constraints. No dependency such as `(Vehicle_ID, Start_Date) -> Owner_ID` is asserted: the schema does not declare or enforce it, and a same-day correction or transfer is not ruled out by the DDL.

## Normalization: one illustrative example, from UNF to 3NF

The following rows are a **small synthetic teaching example**, using the `DEMO-*` identifiers from the SQL script. They demonstrate the shape of a denormalized report; they are not real DVSA data and are not a claim that the database currently stores this combined relation. Repeating lists in a cell are shown in braces for the UNF illustration only.

### UNF: repeating groups in one vehicle record

A report row attempts to store vehicle facts alongside lists of owners, service events, accident events, and documents. Each list can have a different number of members.

| Registration_Number | Brand | Model | Owners (repeating group) | Services (repeating group) | Accidents (repeating group) | Documents (repeating group) |
|---|---|---|---|---|---|---|
| `DEMO-TN-001` | Tata | Nexon | `{(DEMO-PAN-0006, previous owner), (DEMO-PAN-0001, current owner)}` | `{(S1, 2025-02-12, Routine, 6800.00)}` | `{(A1, 2023-08-16, Minor)}` | `{(D1, Insurance), (D2, Pollution Certificate)}` |

This is unnormalized because the owner, service, accident, and document attributes contain repeating groups rather than one scalar value per field. It is also a poor storage shape: independently sized lists must be unpacked before individual facts can be queried or constrained.

### 1NF: atomic values, but a deliberately flattened relation

To reach 1NF, make each field atomic and represent each combination in an individual row. For a concrete flattening, the conceptual relation below has columns for a vehicle, one owner interval, and one service event. The sample illustrates two owners for one vehicle and one service event; the service details repeat for each owner. `Service_ID` and `Ownership_ID` are example row identifiers, not values loaded from the database by this document.

| Registration_Number | Brand | Model | ID_Proof_Number | Owner_Name | Ownership_ID | Start_Date | Service_ID | Service_Date | Service_Type | Cost |
|---|---|---|---|---|---:|---|---|---|---|---:|
| `DEMO-TN-001` | Tata | Nexon | `DEMO-PAN-0006` | Demo Nexon Previous Owner | 1 | 2019-04-01 | 1 | 2025-02-12 | Routine | 6800.00 |
| `DEMO-TN-001` | Tata | Nexon | `DEMO-PAN-0001` | Demo Nexon Current Owner | 2 | 2022-06-14 | 1 | 2025-02-12 | Routine | 6800.00 |

All cells here have one value, so the relation is in 1NF. Treating this report as a single relation with candidate key `(Registration_Number, Ownership_ID, Service_ID)` makes the dependencies visible. In particular, `Registration_Number -> Brand, Model`; `Ownership_ID -> Registration_Number, ID_Proof_Number, Owner_Name, Start_Date`; and `Service_ID -> Registration_Number, Service_Date, Service_Type, Cost`. These are **partial dependencies** in this example: non-key facts depend on only part of the compound key. The relation also repeats the same service facts once per owner. This flattened relation is a teaching intermediate, not the final schema.

### 2NF: remove partial dependencies

A relation is in 2NF when it is in 1NF and every non-key attribute depends on the whole candidate key, not only a proper subset of a composite candidate key. Decompose the 1NF relation so ownership facts and service facts are stored independently, and the vehicle's descriptive facts are stored with the vehicle identifier.

| 2NF relation | Example rows / attributes | Why this removes the partial dependency |
|---|---|---|
| `VEHICLE_2NF` | `(Registration_Number, Brand, Model)` = (`DEMO-TN-001`, Tata, Nexon) | Vehicle facts stored once by vehicle identifier. |
| `OWNERSHIP_2NF` | `(Ownership_ID, Registration_Number, ID_Proof_Number, Start_Date)` = `(1, DEMO-TN-001, DEMO-PAN-0006, 2019-04-01)`; `(2, DEMO-TN-001, DEMO-PAN-0001, 2022-06-14)` | One row per ownership interval; no service columns depend only on `Service_ID`. |
| `SERVICE_2NF` | `(Service_ID, Registration_Number, Service_Date, Service_Type, Cost)` = `(1, DEMO-TN-001, 2025-02-12, Routine, 6800.00)` | One row per service; no owner facts depend only on `Ownership_ID`. |

In the flattened 1NF relation, vehicle descriptors depended on `Registration_Number`, owner/interval facts depended on `Ownership_ID`, and service facts depended on `Service_ID`, rather than on the whole compound key. Splitting the relation removes those partial dependencies and avoids multiplying one service by the number of owners. The listed 2NF relations are simplified teaching relations; the final database uses surrogate IDs and the complete attributes in the relational schema below.

### 3NF: remove transitive dependencies

A relation is in 3NF when it is in 2NF and non-key attributes do not depend transitively on a key through another non-key determinant. For example, suppose an expanded ownership table carries both the owner proof identifier and the owner's name:

| 2NF `OWNERSHIP_2NF_EXPANDED` before 3NF | Ownership_ID | ID_Proof_Number | Owner_Name | Start_Date |
|---|---:|---|---|---|
| Before | 1 | `DEMO-PAN-0006` | Demo Nexon Previous Owner | 2019-04-01 |
| Before | 2 | `DEMO-PAN-0001` | Demo Nexon Current Owner | 2022-06-14 |

With `Ownership_ID` as the key and `ID_Proof_Number` unique, the dependencies are `Ownership_ID -> ID_Proof_Number, Owner_Name, Start_Date` and `ID_Proof_Number -> Owner_Name`. Therefore `Ownership_ID -> ID_Proof_Number -> Owner_Name` is transitive: the name depends on the owner identifier, not directly on the ownership interval. 2NF alone does not prohibit this because the key is a single attribute, so there is no partial dependency to remove.

| 3NF relation after decomposition | Attributes and sample mapping |
|---|---|
| `owner` | `Owner_ID, Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number`; one row per owner (sample name/proof pairs as above) |
| `ownership_history` | `Ownership_ID, Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type`; rows reference `owner` by `Owner_ID`, with owner name kept out of this interval table |

This decomposition replaces the repeated owner descriptor with `Owner_ID` in the ownership relation and keeps owner facts in `owner`. A similar transitive pattern would occur if service details stored `Vehicle_ID` and also copied `Brand`/`Model`: `Service_ID -> Vehicle_ID -> Brand, Model`. The existing design keeps those vehicle facts in `vehicle`. The final schema also keeps each accident and document in its own relation instead of combining independent one-to-many facts into a report row.

### Normalization result for the existing schema

- **1NF:** stored columns contain individual values; multiple ownership intervals, services, accidents, and documents are represented by separate rows.
- **2NF:** every declared primary key in the current schema is a single column, so no non-key attribute can depend on only part of a primary key. The composite key in the teaching flattening was used to expose partial dependencies; the final schema removes that flattened report structure.
- **3NF:** the design stores descriptive owner facts in `owner`, vehicle facts in `vehicle`, account facts in `app_users`, and each ownership/service/accident/document fact in its relevant table. The illustrated owner and vehicle transitive dependencies are removed. This assessment applies to the declared attributes and dependencies; it does not assert unmodeled business rules.

## Final relational schema

`PK` denotes primary key, `FK` foreign key, `UQ` unique constraint, and `NULL` marks an optional column. Names and table spellings below match `database/database_setup.sql`.

| Relation | Attributes and constraints |
|---|---|
| `owner` | `Owner_ID` PK; `Owner_Name` NOT NULL; `Contact_Number` NOT NULL UQ; `Email` NULL UQ; `Address` NULL; `ID_Proof_Type` NOT NULL CHECK; `ID_Proof_Number` NOT NULL UQ |
| `vehicle` | `Vehicle_ID` PK; `Registration_Number`, `Chassis_Number`, `Engine_Number` NOT NULL UQ; `Brand`, `Model`, `Manufacture_Year`, `Current_Mileage`, `Fuel_Type` NOT NULL; `Color` NULL; mileage and fuel CHECK constraints |
| `ownership_history` | `Ownership_ID` PK; `Vehicle_ID` FK -> `vehicle.Vehicle_ID`; `Owner_ID` FK -> `owner.Owner_ID`; `Start_Date` NOT NULL; `End_Date` NULL; `Transfer_Type` NOT NULL; transfer/date CHECK constraints |
| `service_history` | `Service_ID` PK; `Vehicle_ID` FK -> `vehicle.Vehicle_ID`; `Service_Date`, `Service_Type`, `Workshop_Name`, `Mileage_At_Service`, `Cost` NOT NULL; service type, nonnegative mileage and cost CHECK constraints |
| `accident_history` | `Accident_ID` PK; `Vehicle_ID` FK -> `vehicle.Vehicle_ID`; `Accident_Date`, `Location`, `Severity` NOT NULL; `Description`, `Repair_Cost` NULL; severity and nonnegative repair-cost CHECK constraints |
| `vehicle_document` | `Document_ID` PK; `Vehicle_ID` FK -> `vehicle.Vehicle_ID`; `Document_Type`, `Document_Number`, `Issue_Date`, `Expiry_Date` NOT NULL; `Document_Number` UQ; type/date CHECK constraints |
| `app_users` | `user_id` PK; `name`, `username`, `email`, `password_hash` NOT NULL; `username`, `email` UQ; `created_at` defaults to current timestamp |

All IDs are auto-incrementing primary keys in a fresh installation. The foreign keys use InnoDB's default `RESTRICT` behavior on delete/update. The relational schema, seven entities, ER diagram relationships, and application architecture are unchanged.

## Integrity and business rules

- A history or document row cannot reference a nonexistent owner or vehicle.
- `NULL End_Date` means current ownership; a non-NULL end date cannot precede its start date. Preventing overlapping intervals or multiple simultaneous current owners also requires application-level validation; the schema does not enforce those temporal rules.
- Registration, chassis, engine, owner proof, and document identifiers are unique; service and accident rows are independently identified by their primary keys.
- Costs and mileage are nonnegative; controlled type columns accept only values listed in their CHECK constraints.
- Document expiry cannot precede issue date.
- Contact and document numbers are identifiers, stored as strings so leading zeroes are retained.
- `app_users.password_hash` stores a one-way bcrypt hash, never a plaintext password. It is distinct from owner proof/contact data.

## Execution and evidence

Phase 1 is a design/documentation phase; no SQL execution is needed for the ER diagram or normalization tables. In Workbench, optional schema evidence is `SHOW CREATE TABLE` for each relation after running the setup file in a coursework schema. Capture the ER diagram, relational schema, before-and-after normalization tables, and those DDL definitions. Do not claim that the setup DDL was executed unless it was run and verified.

-- Phase 2: data preparation and SQL demonstrations.
-- Run after database_setup.sql. Includes read-only checks and rollback-only synthetic tests.
USE used_vehicle_history;

-- 1. Inspect the prepared dataset.
SELECT Vehicle_ID, Registration_Number, Brand, Model, Manufacture_Year,
       Current_Mileage, Fuel_Type
FROM vehicle
ORDER BY Brand, Model, Vehicle_ID;

SELECT DISTINCT Fuel_Type
FROM vehicle
ORDER BY Fuel_Type;

SELECT Registration_Number, Brand, Model, Current_Mileage
FROM vehicle
WHERE Current_Mileage >= 50000
ORDER BY Current_Mileage DESC;

-- 2. Optional-value/null checks. These report; they do not change data.
SELECT Vehicle_ID, Registration_Number
FROM vehicle
WHERE Color IS NULL OR TRIM(Color) = '';

SELECT Owner_ID
FROM owner
WHERE Email IS NULL OR Address IS NULL;

SELECT Accident_ID, Vehicle_ID, Accident_Date
FROM accident_history
WHERE Description IS NULL OR TRIM(Description) = '';

SELECT Accident_ID, Vehicle_ID, Accident_Date
FROM accident_history
WHERE Repair_Cost IS NULL;

-- NULL End_Date is intentionally used to identify current ownership.
SELECT Vehicle_ID, Owner_ID, Start_Date
FROM ownership_history
WHERE End_Date IS NULL;

-- 3. Aggregate examples: COUNT, SUM, AVG, MIN, MAX, GROUP BY, HAVING.
SELECT Fuel_Type,
       COUNT(*) AS Vehicle_Count,
       MIN(Current_Mileage) AS Minimum_Mileage,
       MAX(Current_Mileage) AS Maximum_Mileage,
       ROUND(AVG(Current_Mileage), 1) AS Average_Mileage
FROM vehicle
GROUP BY Fuel_Type
HAVING COUNT(*) >= 1
ORDER BY Vehicle_Count DESC, Fuel_Type;

SELECT Vehicle_ID,
       COUNT(*) AS Service_Count,
       SUM(Cost) AS Total_Service_Cost,
       ROUND(AVG(Cost), 2) AS Average_Service_Cost,
       MIN(Cost) AS Minimum_Service_Cost,
       MAX(Cost) AS Maximum_Service_Cost
FROM service_history
GROUP BY Vehicle_ID
HAVING SUM(Cost) > 0
ORDER BY Total_Service_Cost DESC;

SELECT Vehicle_ID, COUNT(*) AS Accident_Count,
       SUM(COALESCE(Repair_Cost, 0)) AS Known_Repair_Cost
FROM accident_history
GROUP BY Vehicle_ID
ORDER BY Accident_Count DESC, Vehicle_ID;

-- 3a. Identify duplicate vehicle identifiers. The schema declares each of
-- these columns UNIQUE; results normally remain empty. These checks can still
-- identify duplicates imported into a legacy table or loaded with checks off.
SELECT 'Registration_Number' AS Identifier_Type, Registration_Number AS Identifier_Value,
       COUNT(*) AS Duplicate_Count
FROM vehicle
GROUP BY Registration_Number
HAVING COUNT(*) > 1
UNION ALL
SELECT 'Chassis_Number', Chassis_Number, COUNT(*)
FROM vehicle
GROUP BY Chassis_Number
HAVING COUNT(*) > 1
UNION ALL
SELECT 'Engine_Number', Engine_Number, COUNT(*)
FROM vehicle
GROUP BY Engine_Number
HAVING COUNT(*) > 1
ORDER BY Identifier_Type, Identifier_Value;

-- 3b. Identify invalid negative mileage/cost. Enforced CHECK constraints
-- normally prevent these values; the queries also audit legacy/imported data.
SELECT Vehicle_ID, Registration_Number, Current_Mileage AS Invalid_Mileage
FROM vehicle
WHERE Current_Mileage < 0;

SELECT Service_ID, Vehicle_ID, Mileage_At_Service AS Invalid_Mileage
FROM service_history
WHERE Mileage_At_Service < 0;

SELECT Service_ID, Vehicle_ID, Cost AS Negative_Service_Cost
FROM service_history
WHERE Cost < 0;
-- 4. Verify the two named models using their live Vehicle_ID values.
-- Zero ownership records is an issue to investigate. End_Date NULL is valid
-- for the current owner and must not be filled in with a fabricated date.
SELECT v.Vehicle_ID, v.Brand, v.Model,
       COUNT(oh.Ownership_ID) AS Ownership_Records,
       COALESCE(SUM(oh.End_Date IS NULL), 0) AS Current_Owner_Records
FROM vehicle v
LEFT JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
WHERE (LOWER(v.Brand) = 'tata' AND LOWER(v.Model) = 'nexon')
   OR (LOWER(v.Brand) = 'toyota' AND LOWER(v.Model) = 'innova')
GROUP BY v.Vehicle_ID, v.Brand, v.Model
ORDER BY v.Vehicle_ID;

SELECT v.Vehicle_ID, v.Brand, v.Model, o.Owner_ID, o.Owner_Name,
       oh.Start_Date, oh.End_Date, oh.Transfer_Type
FROM vehicle v
JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
JOIN owner o ON o.Owner_ID = oh.Owner_ID
WHERE (LOWER(v.Brand) = 'tata' AND LOWER(v.Model) = 'nexon')
   OR (LOWER(v.Brand) = 'toyota' AND LOWER(v.Model) = 'innova')
ORDER BY v.Vehicle_ID, oh.Start_Date;

-- 5. Blank-value profile (read-only) and isolated cleaning demonstration.
-- Profile existing rows; NULL optional values remain legitimate and are not
-- treated as blanks. These counts are observational and may be zero.
SELECT 'owner.Email' AS Column_Name, COUNT(*) AS Blank_Values
FROM owner WHERE Email IS NOT NULL AND TRIM(Email) = ''
UNION ALL
SELECT 'owner.Address', COUNT(*)
FROM owner WHERE Address IS NOT NULL AND TRIM(Address) = ''
UNION ALL
SELECT 'vehicle.Color', COUNT(*)
FROM vehicle WHERE Color IS NOT NULL AND TRIM(Color) = ''
UNION ALL
SELECT 'accident_history.Description', COUNT(*)
FROM accident_history
WHERE Description IS NOT NULL AND TRIM(Description) = '';

-- Use only a uniquely marked synthetic row for the before/after cleaning
-- demonstration. The blank optional Color has no known value to restore;
-- canonicalize it to NULL, inspect the result, then roll back the test row.
SET @phase2_clean_marker = REPLACE(UUID(), '-', '');
START TRANSACTION;
INSERT INTO vehicle
    (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
     Manufacture_Year, Current_Mileage, Fuel_Type, Color)
VALUES (CONCAT('CL-', LEFT(@phase2_clean_marker, 12)),
    CONCAT('CL-CH-', LEFT(@phase2_clean_marker, 12)),
    CONCAT('CL-EN-', LEFT(@phase2_clean_marker, 12)),
    'Demo', 'Phase 2 Cleaning Test', 2024, 0, 'Petrol', '   ');
SET @phase2_clean_vehicle_id = LAST_INSERT_ID();

-- Before: exactly one isolated row, with Color containing only whitespace.
SELECT Vehicle_ID, Registration_Number, CONCAT('[', Color, ']') AS Color_Before,
       Color IS NULL AS Is_Null_Before,
       TRIM(Color) = '' AS Is_Blank_Before
FROM vehicle WHERE Vehicle_ID = @phase2_clean_vehicle_id;

UPDATE vehicle
SET Color = NULL
WHERE Vehicle_ID = @phase2_clean_vehicle_id
  AND TRIM(Color) = '';

-- After: the same test row now has NULL Color; no vehicle facts are invented.
SELECT Vehicle_ID, Registration_Number, Color AS Color_After,
       Color IS NULL AS Is_Null_After
FROM vehicle WHERE Vehicle_ID = @phase2_clean_vehicle_id;
ROLLBACK;

-- Output verification: after rollback the marker registration is absent.
SELECT COUNT(*) AS Cleaning_Test_Vehicles_After_Rollback
FROM vehicle
WHERE Registration_Number = CONCAT('CL-', LEFT(@phase2_clean_marker, 12));
-- Filling a missing required value is appropriate only after confirming an
-- authoritative source and matching a specific row. Example template:
-- UPDATE owner SET Email = '<verified source email>'
-- WHERE Owner_ID = <confirmed owner id> AND Email IS NULL;
-- Do not use this template with placeholder values. Never change NULL End_Date.

-- 6. INSERT / UPDATE / DELETE syntax on isolated synthetic test rows.
-- The full transaction is rolled back, leaving no demonstration rows behind.
SET @phase2_marker = REPLACE(UUID(), '-', '');
START TRANSACTION;
INSERT INTO owner
    (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
VALUES ('Phase 2 Synthetic Owner', CONCAT('P2', LEFT(@phase2_marker, 13)),
    CONCAT('p2.', LEFT(@phase2_marker, 20), '@example.invalid'),
    'Synthetic phase 2 example', 'PAN', CONCAT('P2-', LEFT(@phase2_marker, 20)));
SET @phase2_owner_id = LAST_INSERT_ID();
INSERT INTO vehicle
    (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
     Manufacture_Year, Current_Mileage, Fuel_Type, Color)
VALUES (CONCAT('P2-', LEFT(@phase2_marker, 12)),
    CONCAT('P2-CH-', LEFT(@phase2_marker, 12)),
    CONCAT('P2-EN-', LEFT(@phase2_marker, 12)),
    'Demo', 'Phase 2 Test', 2024, 100, 'Petrol', 'Grey');
SET @phase2_vehicle_id = LAST_INSERT_ID();

-- Verify the synthetic INSERTs before changing or deleting them.
SELECT v.Vehicle_ID, v.Registration_Number, v.Current_Mileage,
       o.Owner_ID, o.ID_Proof_Number
FROM vehicle v
JOIN owner o ON o.Owner_ID = @phase2_owner_id
WHERE v.Vehicle_ID = @phase2_vehicle_id;

UPDATE vehicle
SET Current_Mileage = 101
WHERE Vehicle_ID = @phase2_vehicle_id;
SELECT Vehicle_ID, Current_Mileage
FROM vehicle WHERE Vehicle_ID = @phase2_vehicle_id;

DELETE FROM vehicle WHERE Vehicle_ID = @phase2_vehicle_id;
DELETE FROM owner WHERE Owner_ID = @phase2_owner_id;
SELECT (SELECT COUNT(*) FROM vehicle WHERE Vehicle_ID = @phase2_vehicle_id)
           AS Test_Vehicles_After_Delete,
       (SELECT COUNT(*) FROM owner WHERE Owner_ID = @phase2_owner_id)
           AS Test_Owners_After_Delete;
ROLLBACK;


-- Verify that rollback removed both marker rows (expected counts: zero).
SELECT (SELECT COUNT(*) FROM vehicle WHERE Vehicle_ID = @phase2_vehicle_id)
           AS Test_Vehicles_After_Rollback,
       (SELECT COUNT(*) FROM owner WHERE Owner_ID = @phase2_owner_id)
           AS Test_Owners_After_Rollback;
-- 7. Output verification: DDL definitions are created by database_setup.sql.
-- These metadata queries confirm the selected database and table definitions.
SELECT DATABASE() AS Current_Database;
SHOW CREATE DATABASE used_vehicle_history;
SHOW CREATE TABLE owner;
SHOW CREATE TABLE vehicle;
SHOW CREATE TABLE ownership_history;
SHOW CREATE TABLE service_history;
SHOW CREATE TABLE accident_history;
SHOW CREATE TABLE vehicle_document;
SHOW CREATE TABLE app_users;


-- Phase 4: transaction, savepoint, failure rollback, and integrity examples.
-- This script uses unique synthetic rows. Its COMMIT demonstration immediately
-- runs a separate marker-scoped cleanup transaction; rollback examples remain
-- rollback-only. Review and run only in a coursework/test schema.
USE used_vehicle_history;

-- A. COMMIT demonstration. Unique marker values isolate these synthetic rows.
-- The committed rows are removed by the immediately following cleanup unit.
SET @phase4_commit_marker = REPLACE(UUID(), '-', '');
START TRANSACTION;
INSERT INTO owner
    (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
VALUES
    ('Commit Demo Owner', CONCAT('CM', LEFT(@phase4_commit_marker, 13)),
     CONCAT('cm.', LEFT(@phase4_commit_marker, 20), '@example.invalid'),
     'Synthetic commit test', 'PAN', CONCAT('CM-', LEFT(@phase4_commit_marker, 20)));
SET @phase4_commit_owner_id = LAST_INSERT_ID();
INSERT INTO vehicle
    (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
     Manufacture_Year, Current_Mileage, Fuel_Type, Color)
VALUES
    (CONCAT('CM-', LEFT(@phase4_commit_marker, 12)),
     CONCAT('CM-CH-', LEFT(@phase4_commit_marker, 12)),
     CONCAT('CM-EN-', LEFT(@phase4_commit_marker, 12)),
     'Demo', 'Commit Test', 2024, 10, 'Petrol', 'Grey');
SET @phase4_commit_vehicle_id = LAST_INSERT_ID();
INSERT INTO ownership_history
    (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
VALUES (@phase4_commit_vehicle_id, @phase4_commit_owner_id, CURRENT_DATE(), NULL, 'Sale');
SELECT @phase4_commit_owner_id AS Synthetic_Owner,
       @phase4_commit_vehicle_id AS Synthetic_Vehicle,
       COUNT(*) AS Ownership_Rows_Before_Commit
FROM ownership_history WHERE Vehicle_ID = @phase4_commit_vehicle_id;
COMMIT;

SELECT v.Vehicle_ID, o.Owner_ID, oh.Ownership_ID
FROM vehicle v
JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
JOIN owner o ON o.Owner_ID = oh.Owner_ID
WHERE v.Registration_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 12))
  AND o.ID_Proof_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 20));

-- Cleanup is a separate committed transaction and is limited to marker keys.
START TRANSACTION;
DELETE oh FROM ownership_history oh
JOIN vehicle v ON v.Vehicle_ID = oh.Vehicle_ID
JOIN owner o ON o.Owner_ID = oh.Owner_ID
WHERE v.Registration_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 12))
  AND o.ID_Proof_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 20));
DELETE FROM vehicle
WHERE Registration_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 12));
DELETE FROM owner
WHERE ID_Proof_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 20));
COMMIT;
SELECT (SELECT COUNT(*) FROM vehicle
        WHERE Registration_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 12)))
       AS Remaining_Committed_Test_Vehicles,
       (SELECT COUNT(*) FROM owner
        WHERE ID_Proof_Number = CONCAT('CM-', LEFT(@phase4_commit_marker, 20)))
       AS Remaining_Committed_Test_Owners,
       (SELECT COUNT(*) FROM ownership_history
        WHERE Vehicle_ID = @phase4_commit_vehicle_id)
       AS Remaining_Committed_Test_Ownership_Rows;

-- D. Atomicity: the deliberately invalid ownership FK must undo both valid
-- parent inserts. Only the expected FK error (1452) is handled; others bubble.
DROP PROCEDURE IF EXISTS sp_phase4_atomicity_demo;
DELIMITER $$
CREATE PROCEDURE sp_phase4_atomicity_demo(IN p_marker CHAR(32))
BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_missing_owner_id INT DEFAULT -2147483648;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        IF v_errno = 1452 THEN
            SET @phase4_atomicity_expected_fk_failure = 1;
        ELSE
            RESIGNAL;
        END IF;
    END;

    SET @phase4_atomicity_expected_fk_failure = 0;
    WHILE EXISTS (
        SELECT 1 FROM owner WHERE Owner_ID = v_missing_owner_id
    ) DO
        SET v_missing_owner_id = v_missing_owner_id + 1;
    END WHILE;
    START TRANSACTION;
    INSERT INTO owner
        (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
    VALUES ('Atomicity Demo Owner', CONCAT('AT', LEFT(p_marker, 13)),
        CONCAT('at.', LEFT(p_marker, 20), '@example.invalid'),
        'Synthetic atomicity test', 'PAN', CONCAT('AT-', LEFT(p_marker, 20)));
    SET @phase4_atomicity_owner_id = LAST_INSERT_ID();
    INSERT INTO vehicle
        (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
         Manufacture_Year, Current_Mileage, Fuel_Type, Color)
    VALUES (CONCAT('AT-', LEFT(p_marker, 12)),
        CONCAT('AT-CH-', LEFT(p_marker, 12)), CONCAT('AT-EN-', LEFT(p_marker, 12)),
        'Demo', 'Atomicity Test', 2024, 10, 'Petrol', 'Grey');
    SET @phase4_atomicity_vehicle_id = LAST_INSERT_ID();

    -- Failure after both parent inserts; neither parent may persist.
    INSERT INTO ownership_history
        (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
    VALUES (@phase4_atomicity_vehicle_id, v_missing_owner_id, CURRENT_DATE(), NULL, 'Sale');
    COMMIT;
END$$
DELIMITER ;

SET @phase4_atomicity_marker = REPLACE(UUID(), '-', '');
CALL sp_phase4_atomicity_demo(@phase4_atomicity_marker);
SELECT @phase4_atomicity_expected_fk_failure AS Expected_FK_Failure_Caught,
       (SELECT COUNT(*) FROM owner
        WHERE ID_Proof_Number = CONCAT('AT-', LEFT(@phase4_atomicity_marker, 20)))
           AS Atomicity_Test_Owners_Remaining,
       (SELECT COUNT(*) FROM vehicle
        WHERE Registration_Number = CONCAT('AT-', LEFT(@phase4_atomicity_marker, 12)))
           AS Atomicity_Test_Vehicles_Remaining,
       (SELECT COUNT(*) FROM ownership_history
        WHERE Vehicle_ID = @phase4_atomicity_vehicle_id)
           AS Atomicity_Test_Ownership_Rows_Remaining;
DROP PROCEDURE IF EXISTS sp_phase4_atomicity_demo;

-- A successful set of related writes is visible inside its transaction, then
-- the final ROLLBACK proves that all three inserts are atomic.
SET @phase4_marker = REPLACE(UUID(), '-', '');

START TRANSACTION;

INSERT INTO owner
    (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
VALUES
    ('Transaction Demo Owner',
     CONCAT('TX', LEFT(@phase4_marker, 13)),
     CONCAT('tx.', LEFT(@phase4_marker, 20), '@example.invalid'),
     'Temporary transaction test',
     'PAN',
     CONCAT('TX-', LEFT(@phase4_marker, 20)));

SET @phase4_owner_id = LAST_INSERT_ID();

INSERT INTO vehicle
    (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
     Manufacture_Year, Current_Mileage, Fuel_Type, Color)
VALUES
    (CONCAT('TX-', LEFT(@phase4_marker, 12)),
     CONCAT('TX-CH-', LEFT(@phase4_marker, 12)),
     CONCAT('TX-EN-', LEFT(@phase4_marker, 12)),
     'Demo', 'Transaction Test', 2024, 500, 'Petrol', 'Grey');

SET @phase4_vehicle_id = LAST_INSERT_ID();

INSERT INTO ownership_history
    (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
VALUES
    (@phase4_vehicle_id, @phase4_owner_id, CURRENT_DATE(), NULL, 'Sale');

SELECT @phase4_vehicle_id AS Test_Vehicle_ID,
       @phase4_owner_id AS Test_Owner_ID,
       COUNT(*) AS Ownership_Rows_Visible_Before_Rollback
FROM ownership_history
WHERE Vehicle_ID = @phase4_vehicle_id;

SAVEPOINT before_test_update;

UPDATE vehicle
SET Current_Mileage = Current_Mileage + 1
WHERE Vehicle_ID = @phase4_vehicle_id;

SELECT Vehicle_ID, Current_Mileage AS Mileage_After_Update
FROM vehicle
WHERE Vehicle_ID = @phase4_vehicle_id;

ROLLBACK TO SAVEPOINT before_test_update;

SELECT Vehicle_ID, Current_Mileage AS Mileage_After_Savepoint_Rollback
FROM vehicle
WHERE Vehicle_ID = @phase4_vehicle_id;

ROLLBACK;

-- These counts should both be zero after the transaction rollback.
SELECT COUNT(*) AS Remaining_Test_Vehicles
FROM vehicle
WHERE Registration_Number = CONCAT('TX-', LEFT(@phase4_marker, 12));

SELECT COUNT(*) AS Remaining_Test_Owners
FROM owner
WHERE ID_Proof_Number = CONCAT('TX-', LEFT(@phase4_marker, 20));

SELECT COUNT(*) AS Remaining_Test_Ownership_Rows
FROM ownership_history
WHERE Vehicle_ID = @phase4_vehicle_id;

-- Constraint-failure demonstration. Each failed statement is isolated by a
-- scoped CONTINUE handler; all successful test inserts are rolled back.
-- The output should count all five rejected invalid writes.
DROP PROCEDURE IF EXISTS sp_phase4_constraint_rollback_demo;

DELIMITER $$

CREATE PROCEDURE sp_phase4_constraint_rollback_demo(
    IN p_marker CHAR(32),
    OUT p_rejected_constraints INT,
    OUT p_rolled_back BOOLEAN
)
BEGIN
    DECLARE v_owner_id INT;
    DECLARE v_vehicle_id INT;
    DECLARE v_missing_owner_id INT DEFAULT -2147483648;
    DECLARE v_statement_failed BOOLEAN DEFAULT FALSE;
    DECLARE v_expected_errno INT DEFAULT 0;
    DECLARE v_actual_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_rolled_back = TRUE;
        RESIGNAL;
    END;

    SET p_rejected_constraints = 0;
    SET p_rolled_back = FALSE;
    START TRANSACTION;

    INSERT INTO owner
        (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
    VALUES
        ('Constraint Test Owner',
         CONCAT('CT', LEFT(p_marker, 13)),
         CONCAT('ct.', LEFT(p_marker, 20), '@example.invalid'),
         'Temporary constraint test',
         'PAN',
         CONCAT('CT-', LEFT(p_marker, 20)));
    SET v_owner_id = LAST_INSERT_ID();

    INSERT INTO vehicle
        (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
         Manufacture_Year, Current_Mileage, Fuel_Type, Color)
    VALUES
        (CONCAT('CT-', LEFT(p_marker, 12)),
         CONCAT('CT-CH-', LEFT(p_marker, 12)),
         CONCAT('CT-EN-', LEFT(p_marker, 12)),
         'Demo', 'Constraint Test', 2024, 500, 'Petrol', 'Grey');
    SET v_vehicle_id = LAST_INSERT_ID();

    -- Duplicate primary key.
    SET v_expected_errno = 1062;
    SET v_statement_failed = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            GET DIAGNOSTICS CONDITION 1 v_actual_errno = MYSQL_ERRNO;
            IF v_actual_errno <> v_expected_errno THEN RESIGNAL; END IF;
            SET v_statement_failed = TRUE;
        END;
        INSERT INTO owner
            (Owner_ID, Owner_Name, Contact_Number, Email, Address,
             ID_Proof_Type, ID_Proof_Number)
        VALUES
            (v_owner_id, 'Duplicate PK Test', CONCAT('PK', LEFT(p_marker, 13)),
             CONCAT('pk.', LEFT(p_marker, 20), '@example.invalid'),
             'Temporary constraint test', 'PAN', CONCAT('PK-', LEFT(p_marker, 20)));
    END;
    IF v_statement_failed THEN
        SET p_rejected_constraints = p_rejected_constraints + 1;
    END IF;

    -- Duplicate unique identifier.
    SET v_expected_errno = 1062;
    SET v_statement_failed = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            GET DIAGNOSTICS CONDITION 1 v_actual_errno = MYSQL_ERRNO;
            IF v_actual_errno <> v_expected_errno THEN RESIGNAL; END IF;
            SET v_statement_failed = TRUE;
        END;
        INSERT INTO owner
            (Owner_Name, Contact_Number, Email, Address,
             ID_Proof_Type, ID_Proof_Number)
        VALUES
            ('Duplicate UNIQUE Test', CONCAT('UK', LEFT(p_marker, 13)),
             CONCAT('uk.', LEFT(p_marker, 20), '@example.invalid'),
             'Temporary constraint test', 'PAN',
             CONCAT('CT-', LEFT(p_marker, 20)));
    END;
    IF v_statement_failed THEN
        SET p_rejected_constraints = p_rejected_constraints + 1;
    END IF;

    -- NOT NULL violation.
    SET v_expected_errno = 1048;
    SET v_statement_failed = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            GET DIAGNOSTICS CONDITION 1 v_actual_errno = MYSQL_ERRNO;
            IF v_actual_errno <> v_expected_errno THEN RESIGNAL; END IF;
            SET v_statement_failed = TRUE;
        END;
        INSERT INTO owner
            (Owner_Name, Contact_Number, Email, Address,
             ID_Proof_Type, ID_Proof_Number)
        VALUES
            (NULL, CONCAT('NN', LEFT(p_marker, 13)),
             CONCAT('nn.', LEFT(p_marker, 20), '@example.invalid'),
             'Temporary constraint test', 'PAN',
             CONCAT('NN-', LEFT(p_marker, 20)));
    END;
    IF v_statement_failed THEN
        SET p_rejected_constraints = p_rejected_constraints + 1;
    END IF;

    -- CHECK violation.
    SET v_expected_errno = 3819;
    SET v_statement_failed = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            GET DIAGNOSTICS CONDITION 1 v_actual_errno = MYSQL_ERRNO;
            IF v_actual_errno <> v_expected_errno THEN RESIGNAL; END IF;
            SET v_statement_failed = TRUE;
        END;
        INSERT INTO vehicle
            (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
             Manufacture_Year, Current_Mileage, Fuel_Type, Color)
        VALUES
            (CONCAT('CK-', LEFT(p_marker, 12)),
             CONCAT('CK-CH-', LEFT(p_marker, 12)),
             CONCAT('CK-EN-', LEFT(p_marker, 12)),
             'Demo', 'Invalid Mileage Test', 2024, -1, 'Petrol', 'Grey');
    END;
    IF v_statement_failed THEN
        SET p_rejected_constraints = p_rejected_constraints + 1;
    END IF;

    WHILE EXISTS (
        SELECT 1 FROM owner WHERE Owner_ID = v_missing_owner_id
    ) DO
        SET v_missing_owner_id = v_missing_owner_id + 1;
    END WHILE;

    -- FOREIGN KEY violation.
    SET v_expected_errno = 1452;
    SET v_statement_failed = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            GET DIAGNOSTICS CONDITION 1 v_actual_errno = MYSQL_ERRNO;
            IF v_actual_errno <> v_expected_errno THEN RESIGNAL; END IF;
            SET v_statement_failed = TRUE;
        END;
        INSERT INTO ownership_history
            (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
        VALUES
            (v_vehicle_id, v_missing_owner_id, CURRENT_DATE(), NULL, 'Sale');
    END;
    IF v_statement_failed THEN
        SET p_rejected_constraints = p_rejected_constraints + 1;
    END IF;

    ROLLBACK;
    SET p_rolled_back = TRUE;
END$$

DELIMITER ;

SET @phase4_constraint_marker = REPLACE(UUID(), '-', '');
CALL sp_phase4_constraint_rollback_demo(
    @phase4_constraint_marker,
    @phase4_rejected_constraints,
    @phase4_rolled_back
);

SELECT @phase4_rejected_constraints AS Expected_Rejected_Constraints,
       @phase4_rolled_back AS Test_Transaction_Rolled_Back;

-- Expected zero rows: failed statements left no partial test data.
SELECT COUNT(*) AS Remaining_Constraint_Test_Owners
FROM owner
WHERE ID_Proof_Number = CONCAT('CT-', LEFT(@phase4_constraint_marker, 20));

SELECT COUNT(*) AS Remaining_Constraint_Test_Vehicles
FROM vehicle
WHERE Registration_Number = CONCAT('CT-', LEFT(@phase4_constraint_marker, 12));

SELECT COUNT(*) AS Remaining_Constraint_Test_Ownership_Rows
FROM ownership_history oh
JOIN vehicle v ON v.Vehicle_ID = oh.Vehicle_ID
WHERE v.Registration_Number = CONCAT('CT-', LEFT(@phase4_constraint_marker, 12));

DROP PROCEDURE IF EXISTS sp_phase4_constraint_rollback_demo;

-- Constraint inventory (metadata only; no intentionally invalid writes).
SELECT tc.TABLE_NAME, tc.CONSTRAINT_TYPE, tc.CONSTRAINT_NAME
FROM information_schema.TABLE_CONSTRAINTS tc
WHERE tc.CONSTRAINT_SCHEMA = DATABASE()
  AND tc.TABLE_NAME IN (
      'owner', 'vehicle', 'ownership_history', 'service_history',
      'accident_history', 'vehicle_document', 'app_users'
  )
ORDER BY tc.TABLE_NAME, tc.CONSTRAINT_TYPE, tc.CONSTRAINT_NAME;

-- Integrity validation queries: empty results indicate no detected issue.
SELECT oh.Ownership_ID, oh.Vehicle_ID, oh.Owner_ID
FROM ownership_history oh
LEFT JOIN vehicle v ON v.Vehicle_ID = oh.Vehicle_ID
LEFT JOIN owner o ON o.Owner_ID = oh.Owner_ID
WHERE v.Vehicle_ID IS NULL OR o.Owner_ID IS NULL;

SELECT Registration_Number, COUNT(*) AS Duplicate_Count
FROM vehicle
GROUP BY Registration_Number
HAVING COUNT(*) > 1;

SELECT Chassis_Number, COUNT(*) AS Duplicate_Count
FROM vehicle GROUP BY Chassis_Number HAVING COUNT(*) > 1;

SELECT Engine_Number, COUNT(*) AS Duplicate_Count
FROM vehicle GROUP BY Engine_Number HAVING COUNT(*) > 1;

SELECT ID_Proof_Number, COUNT(*) AS Duplicate_Count
FROM owner
GROUP BY ID_Proof_Number
HAVING COUNT(*) > 1;

SELECT Document_Number, COUNT(*) AS Duplicate_Count
FROM vehicle_document GROUP BY Document_Number HAVING COUNT(*) > 1;

SELECT Ownership_ID, Start_Date, End_Date
FROM ownership_history
WHERE End_Date IS NOT NULL AND End_Date < Start_Date;

SELECT Document_ID, Issue_Date, Expiry_Date
FROM vehicle_document
WHERE Expiry_Date < Issue_Date;

SELECT Service_ID, Mileage_At_Service, Cost
FROM service_history
WHERE Mileage_At_Service < 0 OR Cost < 0;

SELECT Vehicle_ID, Current_Mileage
FROM vehicle WHERE Current_Mileage < 0;

SELECT Service_ID, Cost FROM service_history WHERE Cost < 0;

SELECT Accident_ID, Repair_Cost
FROM accident_history
WHERE Repair_Cost < 0;

SELECT v.Vehicle_ID, v.Registration_Number
FROM vehicle v
LEFT JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
WHERE oh.Ownership_ID IS NULL;

-- Inspect expected ownership coverage for the named vehicle models.
SELECT v.Vehicle_ID, v.Brand, v.Model, COUNT(oh.Ownership_ID) AS History_Rows
FROM vehicle v
LEFT JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
WHERE (LOWER(v.Brand) = 'tata' AND LOWER(v.Model) = 'nexon')
   OR (LOWER(v.Brand) = 'toyota' AND LOWER(v.Model) = 'innova')
GROUP BY v.Vehicle_ID, v.Brand, v.Model
HAVING COUNT(oh.Ownership_ID) = 0;


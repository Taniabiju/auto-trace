-- Phase 3: joins, subqueries, views, query plans, and stored routines.
USE used_vehicle_history;

-- 1. INNER JOIN: each row represents one recorded ownership interval.
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       o.Owner_ID, o.Owner_Name,
       oh.Start_Date, oh.End_Date, oh.Transfer_Type
FROM vehicle v
INNER JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
INNER JOIN owner o ON o.Owner_ID = oh.Owner_ID
ORDER BY v.Vehicle_ID, oh.Start_Date;

-- 2. LEFT JOIN: vehicles remain visible even when a history is absent.
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       oh.Ownership_ID, oh.Owner_ID, oh.Start_Date, oh.End_Date
FROM vehicle v
LEFT JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
ORDER BY v.Vehicle_ID, oh.Start_Date;

-- Service and accident summaries are aggregated separately so joining both
-- raw child tables cannot multiply counts or costs.
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       COALESCE(s.Service_Count, 0) AS Service_Count,
       COALESCE(s.Total_Service_Cost, 0) AS Total_Service_Cost,
       COALESCE(a.Accident_Count, 0) AS Accident_Count,
       COALESCE(a.Known_Repair_Cost, 0) AS Known_Repair_Cost
FROM vehicle v
LEFT JOIN (
    SELECT Vehicle_ID, COUNT(*) AS Service_Count, SUM(Cost) AS Total_Service_Cost
    FROM service_history
    GROUP BY Vehicle_ID
) s ON s.Vehicle_ID = v.Vehicle_ID
LEFT JOIN (
    SELECT Vehicle_ID, COUNT(*) AS Accident_Count,
           SUM(COALESCE(Repair_Cost, 0)) AS Known_Repair_Cost
    FROM accident_history
    GROUP BY Vehicle_ID
) a ON a.Vehicle_ID = v.Vehicle_ID
ORDER BY v.Vehicle_ID;

-- 3. Complete history for each vehicle in one result. Correlated subqueries
-- keep each child collection separate and avoid a many-to-many join product.
SELECT JSON_OBJECT(
    'vehicle', JSON_OBJECT(
        'Vehicle_ID', v.Vehicle_ID,
        'Registration_Number', v.Registration_Number,
        'Brand', v.Brand,
        'Model', v.Model,
        'Manufacture_Year', v.Manufacture_Year,
        'Current_Mileage', v.Current_Mileage,
        'Fuel_Type', v.Fuel_Type,
        'Color', v.Color
    ),
    'ownership', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
            'Owner_ID', o.Owner_ID,
            'Owner_Name', o.Owner_Name,
            'Start_Date', oh.Start_Date,
            'End_Date', oh.End_Date,
            'Transfer_Type', oh.Transfer_Type
        ))
        FROM ownership_history oh
        JOIN owner o ON o.Owner_ID = oh.Owner_ID
        WHERE oh.Vehicle_ID = v.Vehicle_ID
    ), JSON_ARRAY()),
    'services', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
            'Service_Date', s.Service_Date,
            'Service_Type', s.Service_Type,
            'Workshop_Name', s.Workshop_Name,
            'Mileage_At_Service', s.Mileage_At_Service,
            'Cost', s.Cost
        ))
        FROM service_history s
        WHERE s.Vehicle_ID = v.Vehicle_ID
    ), JSON_ARRAY()),
    'accidents', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
            'Accident_Date', a.Accident_Date,
            'Location', a.Location,
            'Severity', a.Severity,
            'Description', a.Description,
            'Repair_Cost', a.Repair_Cost
        ))
        FROM accident_history a
        WHERE a.Vehicle_ID = v.Vehicle_ID
    ), JSON_ARRAY()),
    'documents', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
            'Document_Type', d.Document_Type,
            'Document_Number', d.Document_Number,
            'Issue_Date', d.Issue_Date,
            'Expiry_Date', d.Expiry_Date
        ))
        FROM vehicle_document d
        WHERE d.Vehicle_ID = v.Vehicle_ID
    ), JSON_ARRAY())
) AS Complete_Vehicle_History
FROM vehicle v
ORDER BY v.Vehicle_ID;

-- 4. Nested and correlated queries.
SELECT Vehicle_ID, Registration_Number, Brand, Model, Current_Mileage
FROM vehicle
WHERE Current_Mileage > (SELECT AVG(Current_Mileage) FROM vehicle)
ORDER BY Current_Mileage DESC;

SELECT o.Owner_ID, o.Owner_Name,
       (SELECT COUNT(*)
        FROM ownership_history oh
        WHERE oh.Owner_ID = o.Owner_ID) AS Ownership_Record_Count
FROM owner o
WHERE (SELECT COUNT(*)
       FROM ownership_history oh
       WHERE oh.Owner_ID = o.Owner_ID) > 1
ORDER BY Ownership_Record_Count DESC, o.Owner_ID;

-- Compare each vehicle's recorded service total with the mean service cost.
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       (SELECT COALESCE(SUM(s.Cost), 0)
        FROM service_history s
        WHERE s.Vehicle_ID = v.Vehicle_ID) AS Total_Service_Cost
FROM vehicle v
WHERE (SELECT COALESCE(SUM(s.Cost), 0)
       FROM service_history s
       WHERE s.Vehicle_ID = v.Vehicle_ID)
      > (SELECT AVG(Cost) FROM service_history)
ORDER BY Total_Service_Cost DESC;

-- EXISTS example: vehicles with at least one severe accident.
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model
FROM vehicle v
WHERE EXISTS (
    SELECT 1
    FROM accident_history a
    WHERE a.Vehicle_ID = v.Vehicle_ID
      AND a.Severity IN ('Severe', 'Total Loss')
);

-- 5. Views. The first two replace the existing views without changing their
-- established names/column meanings; the other two are additional summaries.
CREATE OR REPLACE VIEW vw_vehicle_overview AS
SELECT v.Vehicle_ID, v.Registration_Number, v.Chassis_Number,
       v.Brand, v.Model, v.Manufacture_Year, v.Current_Mileage,
       v.Fuel_Type, v.Color,
       COALESCE(oh.Ownership_Records, 0) AS Ownership_Records,
       COALESCE(sh.Total_Services, 0) AS Total_Services,
       COALESCE(ah.Total_Accidents, 0) AS Total_Accidents
FROM vehicle v
LEFT JOIN (
    SELECT Vehicle_ID, COUNT(*) AS Ownership_Records
    FROM ownership_history
    GROUP BY Vehicle_ID
) oh ON oh.Vehicle_ID = v.Vehicle_ID
LEFT JOIN (
    SELECT Vehicle_ID, COUNT(*) AS Total_Services
    FROM service_history
    GROUP BY Vehicle_ID
) sh ON sh.Vehicle_ID = v.Vehicle_ID
LEFT JOIN (
    SELECT Vehicle_ID, COUNT(*) AS Total_Accidents
    FROM accident_history
    GROUP BY Vehicle_ID
) ah ON ah.Vehicle_ID = v.Vehicle_ID;

CREATE OR REPLACE VIEW vw_current_vehicle_owners AS
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       v.Current_Mileage, o.Owner_ID, o.Owner_Name,
       oh.Start_Date AS Ownership_Start_Date
FROM vehicle v
JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
JOIN owner o ON o.Owner_ID = oh.Owner_ID
WHERE oh.End_Date IS NULL;

CREATE OR REPLACE VIEW vw_vehicle_service_summary AS
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       COUNT(s.Service_ID) AS Total_Services,
       COALESCE(SUM(s.Cost), 0) AS Total_Service_Cost,
       MAX(s.Service_Date) AS Last_Service_Date
FROM vehicle v
LEFT JOIN service_history s ON s.Vehicle_ID = v.Vehicle_ID
GROUP BY v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model;

CREATE OR REPLACE VIEW vw_vehicle_accident_summary AS
SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model,
       COUNT(a.Accident_ID) AS Total_Accidents,
       COALESCE(SUM(a.Repair_Cost), 0) AS Known_Repair_Cost,
       MAX(a.Accident_Date) AS Last_Accident_Date
FROM vehicle v
LEFT JOIN accident_history a ON a.Vehicle_ID = v.Vehicle_ID
GROUP BY v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model;

-- Verify vw_vehicle_overview: one row per vehicle, with history counts.
SELECT * FROM vw_vehicle_overview ORDER BY Vehicle_ID;
-- Verify vw_current_vehicle_owners: one row per open ownership interval.
SELECT * FROM vw_current_vehicle_owners ORDER BY Vehicle_ID;
-- Verify vw_vehicle_service_summary: service count, cost total and last date.
SELECT * FROM vw_vehicle_service_summary ORDER BY Vehicle_ID;
-- Verify vw_vehicle_accident_summary: accident count, known cost and last date.
SELECT * FROM vw_vehicle_accident_summary ORDER BY Vehicle_ID;

-- 6. EXPLAIN: primary-key lookup and foreign-key-column lookup.
EXPLAIN
SELECT Vehicle_ID, Registration_Number, Brand, Model
FROM vehicle
WHERE Vehicle_ID = (SELECT MIN(Vehicle_ID) FROM vehicle);

EXPLAIN
SELECT Service_ID, Service_Date, Cost
FROM service_history
WHERE Vehicle_ID = (SELECT MIN(Vehicle_ID) FROM vehicle);

-- WHERE filters rows before grouping; HAVING filters aggregate groups.
SELECT Vehicle_ID, Service_Date, Cost
FROM service_history
WHERE Cost >= 5000
ORDER BY Cost DESC;

SELECT Vehicle_ID, SUM(Cost) AS Total_Cost
FROM service_history
GROUP BY Vehicle_ID
HAVING SUM(Cost) >= 10000
ORDER BY Total_Cost DESC;

-- 7. Stored routines. The names are project-specific. MySQL stored routines
-- do not support CREATE OR REPLACE; only these explicitly named routines are
-- dropped before recreation.
DROP FUNCTION IF EXISTS fn_vehicle_ownership_transfer_count;
DROP FUNCTION IF EXISTS fn_vehicle_total_service_cost;
DROP PROCEDURE IF EXISTS sp_vehicle_service_history;

DELIMITER $$

CREATE FUNCTION fn_vehicle_ownership_transfer_count(p_vehicle_id INT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_count INT DEFAULT 0;

    IF p_vehicle_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM vehicle WHERE Vehicle_ID = p_vehicle_id
    ) THEN
        RETURN NULL;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM ownership_history
    WHERE Vehicle_ID = p_vehicle_id
      AND End_Date IS NOT NULL;

    RETURN v_count;
END$$

CREATE FUNCTION fn_vehicle_total_service_cost(p_vehicle_id INT)
RETURNS DECIMAL(12, 2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(12, 2) DEFAULT 0;

    IF p_vehicle_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM vehicle WHERE Vehicle_ID = p_vehicle_id
    ) THEN
        RETURN NULL;
    END IF;

    SELECT COALESCE(SUM(Cost), 0) INTO v_total
    FROM service_history
    WHERE Vehicle_ID = p_vehicle_id;

    RETURN v_total;
END$$

CREATE PROCEDURE sp_vehicle_service_history(IN p_vehicle_id INT)
READS SQL DATA
BEGIN
    IF p_vehicle_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM vehicle WHERE Vehicle_ID = p_vehicle_id
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Vehicle ID does not exist';
    END IF;

    SELECT Service_ID, Vehicle_ID, Service_Date, Service_Type,
           Workshop_Name, Mileage_At_Service, Cost
    FROM service_history
    WHERE Vehicle_ID = p_vehicle_id
    ORDER BY Service_Date DESC, Service_ID DESC;
END$$

DELIMITER ;

-- Verification calls use an ID selected from this database rather than a
-- hard-coded example. The routine results are visible in Workbench.
SET @phase3_existing_vehicle_id = (SELECT MIN(Vehicle_ID) FROM vehicle);
SELECT @phase3_existing_vehicle_id AS Verification_Vehicle_ID,
       fn_vehicle_ownership_transfer_count(@phase3_existing_vehicle_id)
           AS Closed_Ownership_Intervals,
       fn_vehicle_total_service_cost(@phase3_existing_vehicle_id)
           AS Total_Service_Cost;
CALL sp_vehicle_service_history(@phase3_existing_vehicle_id);

-- Missing-ID function behavior: both return NULL. The procedure verifier below
-- catches its expected SQLSTATE 45000 and reports whether rejection occurred.
SELECT fn_vehicle_ownership_transfer_count(-1) AS Missing_Vehicle_Transfer_Count,
       fn_vehicle_total_service_cost(-1) AS Missing_Vehicle_Service_Cost;
-- Invalid procedure-ID verification. Catch only the expected SQLSTATE 45000
-- so the script continues and reports a result; any other error is not hidden.
DROP PROCEDURE IF EXISTS sp_phase3_verify_invalid_service_history;
DELIMITER $$
CREATE PROCEDURE sp_phase3_verify_invalid_service_history()
BEGIN
    DECLARE v_expected_error_caught INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        SET v_expected_error_caught = 1;

    CALL sp_vehicle_service_history(-1);
    SELECT v_expected_error_caught AS Invalid_Vehicle_ID_Rejected;
END$$
DELIMITER ;

CALL sp_phase3_verify_invalid_service_history();
DROP PROCEDURE IF EXISTS sp_phase3_verify_invalid_service_history;





-- AutoTrace / Used Vehicle History Database Management System
-- MySQL 8.0.16+ (CHECK constraints are enforced from 8.0.16).
-- This script creates missing tables and adds clearly synthetic demo rows.
-- It never drops tables or overwrites existing rows. Review on a backup/test
-- database before using it with important records.

CREATE DATABASE IF NOT EXISTS used_vehicle_history
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;
USE used_vehicle_history;

CREATE TABLE IF NOT EXISTS owner (
    Owner_ID INT NOT NULL AUTO_INCREMENT,
    Owner_Name VARCHAR(100) NOT NULL,
    Contact_Number VARCHAR(15) NOT NULL,
    Email VARCHAR(100) NULL,
    Address VARCHAR(200) NULL,
    ID_Proof_Type VARCHAR(30) NOT NULL,
    ID_Proof_Number VARCHAR(30) NOT NULL,
    PRIMARY KEY (Owner_ID),
    CONSTRAINT uq_owner_contact UNIQUE (Contact_Number),
    CONSTRAINT uq_owner_email UNIQUE (Email),
    CONSTRAINT uq_owner_id_proof UNIQUE (ID_Proof_Number),
    CONSTRAINT chk_owner_id_proof
        CHECK (ID_Proof_Type IN ('Aadhaar', 'PAN', 'Passport', 'Driving License'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS vehicle (
    Vehicle_ID INT NOT NULL AUTO_INCREMENT,
    Registration_Number VARCHAR(20) NOT NULL,
    Chassis_Number VARCHAR(30) NOT NULL,
    Engine_Number VARCHAR(30) NOT NULL,
    Brand VARCHAR(50) NOT NULL,
    Model VARCHAR(50) NOT NULL,
    Manufacture_Year YEAR NOT NULL,
    Current_Mileage INT NOT NULL,
    Fuel_Type VARCHAR(20) NOT NULL,
    Color VARCHAR(30) NULL,
    PRIMARY KEY (Vehicle_ID),
    CONSTRAINT uq_vehicle_registration UNIQUE (Registration_Number),
    CONSTRAINT uq_vehicle_chassis UNIQUE (Chassis_Number),
    CONSTRAINT uq_vehicle_engine UNIQUE (Engine_Number),
    CONSTRAINT chk_vehicle_mileage CHECK (Current_Mileage >= 0),
    CONSTRAINT chk_vehicle_fuel
        CHECK (Fuel_Type IN ('Petrol', 'Diesel', 'CNG', 'Electric', 'Hybrid'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS ownership_history (
    Ownership_ID INT NOT NULL AUTO_INCREMENT,
    Vehicle_ID INT NOT NULL,
    Owner_ID INT NOT NULL,
    Start_Date DATE NOT NULL,
    End_Date DATE NULL,
    Transfer_Type VARCHAR(30) NOT NULL,
    PRIMARY KEY (Ownership_ID),
    KEY idx_ownership_vehicle_start (Vehicle_ID, Start_Date),
    KEY idx_ownership_owner (Owner_ID),
    CONSTRAINT fk_ownership_vehicle
        FOREIGN KEY (Vehicle_ID) REFERENCES vehicle (Vehicle_ID),
    CONSTRAINT fk_ownership_owner
        FOREIGN KEY (Owner_ID) REFERENCES owner (Owner_ID),
    CONSTRAINT chk_ownership_transfer
        CHECK (Transfer_Type IN ('Sale', 'Inheritance', 'Gift', 'Lease')),
    CONSTRAINT chk_ownership_dates
        CHECK (End_Date IS NULL OR End_Date >= Start_Date)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS service_history (
    Service_ID INT NOT NULL AUTO_INCREMENT,
    Vehicle_ID INT NOT NULL,
    Service_Date DATE NOT NULL,
    Service_Type VARCHAR(50) NOT NULL,
    Workshop_Name VARCHAR(100) NOT NULL,
    Mileage_At_Service INT NOT NULL,
    Cost DECIMAL(10, 2) NOT NULL,
    PRIMARY KEY (Service_ID),
    KEY idx_service_vehicle_date (Vehicle_ID, Service_Date),
    CONSTRAINT fk_service_vehicle
        FOREIGN KEY (Vehicle_ID) REFERENCES vehicle (Vehicle_ID),
    CONSTRAINT chk_service_type
        CHECK (Service_Type IN ('Routine', 'Repair', 'Part Replacement', 'Oil Change')),
    CONSTRAINT chk_service_mileage CHECK (Mileage_At_Service >= 0),
    CONSTRAINT chk_service_cost CHECK (Cost >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS accident_history (
    Accident_ID INT NOT NULL AUTO_INCREMENT,
    Vehicle_ID INT NOT NULL,
    Accident_Date DATE NOT NULL,
    Location VARCHAR(100) NOT NULL,
    Severity VARCHAR(20) NOT NULL,
    Description VARCHAR(250) NULL,
    Repair_Cost DECIMAL(10, 2) NULL,
    PRIMARY KEY (Accident_ID),
    KEY idx_accident_vehicle_date (Vehicle_ID, Accident_Date),
    CONSTRAINT fk_accident_vehicle
        FOREIGN KEY (Vehicle_ID) REFERENCES vehicle (Vehicle_ID),
    CONSTRAINT chk_accident_severity
        CHECK (Severity IN ('Minor', 'Moderate', 'Severe', 'Total Loss')),
    CONSTRAINT chk_accident_repair_cost
        CHECK (Repair_Cost IS NULL OR Repair_Cost >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS vehicle_document (
    Document_ID INT NOT NULL AUTO_INCREMENT,
    Vehicle_ID INT NOT NULL,
    Document_Type VARCHAR(30) NOT NULL,
    Document_Number VARCHAR(50) NOT NULL,
    Issue_Date DATE NOT NULL,
    Expiry_Date DATE NOT NULL,
    PRIMARY KEY (Document_ID),
    UNIQUE KEY uq_document_number (Document_Number),
    KEY idx_document_vehicle_expiry (Vehicle_ID, Expiry_Date),
    CONSTRAINT fk_document_vehicle
        FOREIGN KEY (Vehicle_ID) REFERENCES vehicle (Vehicle_ID),
    CONSTRAINT chk_document_type
        CHECK (Document_Type IN ('Insurance', 'Registration', 'Pollution Certificate')),
    CONSTRAINT chk_document_dates CHECK (Expiry_Date >= Issue_Date)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS app_users (
    user_id INT NOT NULL AUTO_INCREMENT,
    name VARCHAR(100) NOT NULL,
    username VARCHAR(30) NOT NULL,
    email VARCHAR(150) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    UNIQUE KEY uq_app_users_username (username),
    UNIQUE KEY uq_app_users_email (email)
) ENGINE=InnoDB;

-- The following identities and vehicle identifiers are synthetic demo data.
-- Unique proof/registration values are checked before insert so reruns do not
-- create duplicates. Other unique-key conflicts remain visible as SQL errors.
INSERT INTO owner
    (Owner_Name, Contact_Number, Email, Address, ID_Proof_Type, ID_Proof_Number)
SELECT sample.Owner_Name, sample.Contact_Number, sample.Email, sample.Address,
       sample.ID_Proof_Type, sample.ID_Proof_Number
FROM (
    SELECT 'Demo Nexon Current Owner' AS Owner_Name, '0000000001' AS Contact_Number,
           'nexon.current@example.invalid' AS Email, 'Demo address 1' AS Address,
           'PAN' AS ID_Proof_Type, 'DEMO-PAN-0001' AS ID_Proof_Number
    UNION ALL SELECT 'Demo Innova Current Owner', '0000000002',
           'innova.current@example.invalid', 'Demo address 2',
           'PAN', 'DEMO-PAN-0002'
    UNION ALL SELECT 'Demo City Owner', '0000000003',
           'city.owner@example.invalid', 'Demo address 3',
           'PAN', 'DEMO-PAN-0003'
    UNION ALL SELECT 'Demo Swift Owner', '0000000004',
           'swift.owner@example.invalid', 'Demo address 4',
           'PAN', 'DEMO-PAN-0004'
    UNION ALL SELECT 'Demo Thar Owner', '0000000005',
           'thar.owner@example.invalid', 'Demo address 5',
           'PAN', 'DEMO-PAN-0005'
    UNION ALL SELECT 'Demo Nexon Previous Owner', '0000000006',
           'nexon.previous@example.invalid', 'Demo address 6',
           'PAN', 'DEMO-PAN-0006'
    UNION ALL SELECT 'Demo Innova Previous Owner', '0000000007',
           'innova.previous@example.invalid', 'Demo address 7',
           'PAN', 'DEMO-PAN-0007'
) AS sample
WHERE NOT EXISTS (
    SELECT 1 FROM owner existing
    WHERE existing.ID_Proof_Number = sample.ID_Proof_Number
);

INSERT INTO vehicle
    (Registration_Number, Chassis_Number, Engine_Number, Brand, Model,
     Manufacture_Year, Current_Mileage, Fuel_Type, Color)
SELECT sample.Registration_Number, sample.Chassis_Number, sample.Engine_Number,
       sample.Brand, sample.Model, sample.Manufacture_Year,
       sample.Current_Mileage, sample.Fuel_Type, sample.Color
FROM (
    SELECT 'DEMO-TN-001' AS Registration_Number, 'DEMO-CHASSIS-TN001' AS Chassis_Number,
           'DEMO-ENGINE-TN001' AS Engine_Number, 'Tata' AS Brand, 'Nexon' AS Model,
           2022 AS Manufacture_Year, 38500 AS Current_Mileage, 'Diesel' AS Fuel_Type,
           'Blue' AS Color
    UNION ALL SELECT 'DEMO-KA-002', 'DEMO-CHASSIS-KA002', 'DEMO-ENGINE-KA002',
           'Toyota', 'Innova', 2019, 64200, 'Diesel', 'White'
    UNION ALL SELECT 'DEMO-MH-003', 'DEMO-CHASSIS-MH003', 'DEMO-ENGINE-MH003',
           'Honda', 'City', 2018, 51800, 'Petrol', 'Silver'
    UNION ALL SELECT 'DEMO-DL-004', 'DEMO-CHASSIS-DL004', 'DEMO-ENGINE-DL004',
           'Maruti', 'Swift', 2021, 27600, 'Petrol', 'Red'
    UNION ALL SELECT 'DEMO-KL-005', 'DEMO-CHASSIS-KL005', 'DEMO-ENGINE-KL005',
           'Mahindra', 'Thar', 2023, 14900, 'Diesel', 'Green'
) AS sample
WHERE NOT EXISTS (
    SELECT 1 FROM vehicle existing
    WHERE existing.Registration_Number = sample.Registration_Number
       OR (existing.Brand = sample.Brand AND existing.Model = sample.Model)
);

-- Ownership chronology for demo vehicles; NULL End_Date marks current owner.
INSERT INTO ownership_history
    (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
SELECT v.Vehicle_ID, o.Owner_ID, sample.Start_Date, sample.End_Date, sample.Transfer_Type
FROM (
    SELECT 'DEMO-TN-001' AS Registration_Number, 'DEMO-PAN-0006' AS ID_Proof_Number,
           CAST('2019-04-01' AS DATE) AS Start_Date, CAST('2022-06-14' AS DATE) AS End_Date,
           'Sale' AS Transfer_Type
    UNION ALL SELECT 'DEMO-TN-001', 'DEMO-PAN-0001', '2022-06-14', NULL, 'Sale'
    UNION ALL SELECT 'DEMO-KA-002', 'DEMO-PAN-0007', '2019-09-20', '2021-03-08', 'Sale'
    UNION ALL SELECT 'DEMO-KA-002', 'DEMO-PAN-0002', '2021-03-08', NULL, 'Sale'
    UNION ALL SELECT 'DEMO-MH-003', 'DEMO-PAN-0003', '2020-01-15', NULL, 'Sale'
    UNION ALL SELECT 'DEMO-DL-004', 'DEMO-PAN-0004', '2021-05-10', NULL, 'Sale'
    UNION ALL SELECT 'DEMO-KL-005', 'DEMO-PAN-0005', '2023-02-18', NULL, 'Sale'
) AS sample
JOIN vehicle v ON v.Registration_Number = sample.Registration_Number
JOIN owner o ON o.ID_Proof_Number = sample.ID_Proof_Number
WHERE NOT EXISTS (
    SELECT 1
    FROM ownership_history existing
    WHERE existing.Vehicle_ID = v.Vehicle_ID
      AND existing.Owner_ID = o.Owner_ID
      AND existing.Start_Date = sample.Start_Date
);

-- For a matching Tata Nexon or Toyota Innova already present in this database,
-- insert a synthetic current owner only if that vehicle has no history at all.
INSERT INTO ownership_history
    (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
SELECT v.Vehicle_ID, o.Owner_ID, '2022-06-14', NULL, 'Sale'
FROM vehicle v
JOIN owner o ON o.ID_Proof_Number = 'DEMO-PAN-0001'
WHERE LOWER(v.Brand) = 'tata' AND LOWER(v.Model) = 'nexon'
  AND NOT EXISTS (
      SELECT 1 FROM ownership_history existing
      WHERE existing.Vehicle_ID = v.Vehicle_ID
  );

INSERT INTO ownership_history
    (Vehicle_ID, Owner_ID, Start_Date, End_Date, Transfer_Type)
SELECT v.Vehicle_ID, o.Owner_ID, '2021-03-08', NULL, 'Sale'
FROM vehicle v
JOIN owner o ON o.ID_Proof_Number = 'DEMO-PAN-0002'
WHERE LOWER(v.Brand) = 'toyota' AND LOWER(v.Model) = 'innova'
  AND NOT EXISTS (
      SELECT 1 FROM ownership_history existing
      WHERE existing.Vehicle_ID = v.Vehicle_ID
  );

-- One or more service entries for each synthetic demo vehicle.
INSERT INTO service_history
    (Vehicle_ID, Service_Date, Service_Type, Workshop_Name, Mileage_At_Service, Cost)
SELECT v.Vehicle_ID, sample.Service_Date, sample.Service_Type, sample.Workshop_Name,
       sample.Mileage_At_Service, sample.Cost
FROM (
    SELECT 'DEMO-TN-001' AS Registration_Number, CAST('2025-02-12' AS DATE) AS Service_Date,
           'Routine' AS Service_Type, 'Demo Auto Care' AS Workshop_Name,
           35000 AS Mileage_At_Service, CAST(6800.00 AS DECIMAL(10, 2)) AS Cost
    UNION ALL SELECT 'DEMO-KA-002', '2025-01-20', 'Part Replacement',
           'Demo Motor Works', 61000, 14200.00
    UNION ALL SELECT 'DEMO-MH-003', '2024-11-05', 'Oil Change',
           'Demo Auto Care', 50000, 4200.00
    UNION ALL SELECT 'DEMO-DL-004', '2025-04-19', 'Routine',
           'Demo Motor Works', 25000, 5100.00
    UNION ALL SELECT 'DEMO-KL-005', '2025-06-03', 'Repair',
           'Demo Auto Care', 12000, 18500.00
) AS sample
JOIN vehicle v ON v.Registration_Number = sample.Registration_Number
WHERE NOT EXISTS (
    SELECT 1 FROM service_history existing
    WHERE existing.Vehicle_ID = v.Vehicle_ID
      AND existing.Service_Date = sample.Service_Date
      AND existing.Service_Type = sample.Service_Type
);

INSERT INTO accident_history
    (Vehicle_ID, Accident_Date, Location, Severity, Description, Repair_Cost)
SELECT v.Vehicle_ID, sample.Accident_Date, sample.Location, sample.Severity,
       sample.Description, sample.Repair_Cost
FROM (
    SELECT 'DEMO-TN-001' AS Registration_Number, CAST('2023-08-16' AS DATE) AS Accident_Date,
           'Pune, Maharashtra' AS Location, 'Minor' AS Severity,
           'Low-speed rear bumper damage; repaired.' AS Description,
           CAST(18500.00 AS DECIMAL(10, 2)) AS Repair_Cost
    UNION ALL SELECT 'DEMO-KA-002', '2022-12-04', 'Mysuru, Karnataka',
           'Moderate', 'Side panel damage; repairs recorded.', 64000.00
    UNION ALL SELECT 'DEMO-KL-005', '2024-07-21', 'Kochi, Kerala',
           'Minor', 'Front lamp and trim replaced.', 12000.00
) AS sample
JOIN vehicle v ON v.Registration_Number = sample.Registration_Number
WHERE NOT EXISTS (
    SELECT 1 FROM accident_history existing
    WHERE existing.Vehicle_ID = v.Vehicle_ID
      AND existing.Accident_Date = sample.Accident_Date
      AND existing.Location = sample.Location
);

INSERT INTO vehicle_document
    (Vehicle_ID, Document_Type, Document_Number, Issue_Date, Expiry_Date)
SELECT v.Vehicle_ID, sample.Document_Type, sample.Document_Number,
       sample.Issue_Date, sample.Expiry_Date
FROM (
    SELECT 'DEMO-TN-001' AS Registration_Number, 'Insurance' AS Document_Type,
           'DEMO-DOC-TN-001' AS Document_Number,
           CAST('2025-01-01' AS DATE) AS Issue_Date, CAST('2026-01-01' AS DATE) AS Expiry_Date
    UNION ALL SELECT 'DEMO-TN-001', 'Pollution Certificate', 'DEMO-DOC-TN-002',
           '2025-01-01', '2026-01-01'
    UNION ALL SELECT 'DEMO-KA-002', 'Registration', 'DEMO-DOC-KA-001',
           '2019-09-20', '2034-09-20'
    UNION ALL SELECT 'DEMO-MH-003', 'Insurance', 'DEMO-DOC-MH-001',
           '2024-10-01', '2025-10-01'
    UNION ALL SELECT 'DEMO-DL-004', 'Pollution Certificate', 'DEMO-DOC-DL-001',
           '2025-03-01', '2026-03-01'
    UNION ALL SELECT 'DEMO-KL-005', 'Insurance', 'DEMO-DOC-KL-001',
           '2025-02-01', '2026-02-01'
) AS sample
JOIN vehicle v ON v.Registration_Number = sample.Registration_Number
WHERE NOT EXISTS (
    SELECT 1 FROM vehicle_document existing
    WHERE existing.Document_Number = sample.Document_Number
      AND existing.Vehicle_ID = v.Vehicle_ID
      AND existing.Document_Type = sample.Document_Type
      AND existing.Issue_Date = sample.Issue_Date
      AND existing.Expiry_Date = sample.Expiry_Date
);

-- Target ownership validation. The current vehicle IDs are looked up from the
-- database; do not assume IDs on another installation. Current End_Date NULLs
-- are expected. See phase2_queries.sql for the corresponding validation.
SELECT v.Vehicle_ID, v.Brand, v.Model, COUNT(oh.Ownership_ID) AS Ownership_Records,
       COALESCE(SUM(oh.End_Date IS NULL), 0) AS Current_Owner_Records
FROM vehicle v
LEFT JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
WHERE (LOWER(v.Brand) = 'tata' AND LOWER(v.Model) = 'nexon')
   OR (LOWER(v.Brand) = 'toyota' AND LOWER(v.Model) = 'innova')
GROUP BY v.Vehicle_ID, v.Brand, v.Model
ORDER BY v.Vehicle_ID;

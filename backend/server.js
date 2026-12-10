
require("dotenv").config();

const express = require("express");
const path = require("path");
const bcrypt = require("bcryptjs");
const crypto = require("crypto");
const pool = require("./db");

const app = express();
const PORT = Number(process.env.PORT || 3000);
const FRONTEND = path.join(__dirname, "..", "frontend");
const SESSION_COOKIE = "autotrace_session";
const SESSION_TTL_MS = 12 * 60 * 60 * 1000;
const ADMIN_USERNAME = "admin";
const ADMIN_PAGES = new Set([
    "/admin.html",
    "/adminvehicle.html",
    "/adminownership.html",
    "/adminservice.html",
    "/adminaccident.html",
    "/admindocuments.html"
]);
const sessions = new Map();

app.use(express.json({ limit: "50kb" }));
app.use(express.urlencoded({ extended: false }));

let usersTableSetup;

function readSessionCookie(req) {
    const cookies = String(req.headers.cookie || "").split(";");
    const sessionCookie = cookies
        .map(cookie => cookie.trim())
        .find(cookie => cookie.startsWith(`${SESSION_COOKIE}=`));

    return sessionCookie ? sessionCookie.slice(SESSION_COOKIE.length + 1) : "";
}

function setSessionCookie(res, token, maxAge) {
    const secure = process.env.NODE_ENV === "production" ? "; Secure" : "";
    res.setHeader(
        "Set-Cookie",
        `${SESSION_COOKIE}=${token}; HttpOnly; SameSite=Strict; Path=/; Max-Age=${maxAge}${secure}`
    );
}

function requireAuthentication(req, res, next) {
    const token = readSessionCookie(req);
    const session = sessions.get(token);

    if (!token || !session || session.expiresAt <= Date.now()) {
        if (token) sessions.delete(token);
        setSessionCookie(res, "", 0);
        return res.status(401).json({
            error: "Please sign in to access vehicle records."
        });
    }

    req.sessionToken = token;
    next();
}

function requireAdmin(req, res, next) {
    const token = readSessionCookie(req);
    const session = sessions.get(token);

    if (!token || !session || session.expiresAt <= Date.now()) {
        if (token) sessions.delete(token);
        setSessionCookie(res, "", 0);

        if (ADMIN_PAGES.has(req.path)) {
            return res.redirect("/login.html");
        }

        return res.status(401).json({
            error: "Please sign in with the admin account to access this resource."
        });
    }

    if (session.username !== ADMIN_USERNAME) {
        if (ADMIN_PAGES.has(req.path)) {
            return res.redirect("/user.html");
        }

        return res.status(403).json({
            error: "Only the admin account can access this resource."
        });
    }

    req.sessionToken = token;
    next();
}

app.get("/", (req, res) => {
    res.sendFile(path.join(FRONTEND, "index.html"));
});

app.get("/admin.html", requireAdmin, (req, res) => {
    res.sendFile(path.join(FRONTEND, "admin.html"));
});

for (const page of ADMIN_PAGES) {
    if (page === "/admin.html") continue;
    app.get(page, requireAdmin, (req, res) => {
        res.sendFile(path.join(FRONTEND, page.slice(1)));
    });
}

app.get("/dashboard.html", (req, res) => {
    res.redirect(301, "/user.html");
});

app.use(express.static(FRONTEND));

function ensureUsersTable() {
    if (!usersTableSetup) {
        usersTableSetup = (async () => {
            await pool.query(`
                CREATE TABLE IF NOT EXISTS app_users (
                    user_id INT AUTO_INCREMENT PRIMARY KEY,
                    name VARCHAR(100) NOT NULL,
                    username VARCHAR(30) NULL,
                    email VARCHAR(150) NOT NULL UNIQUE,
                    password_hash VARCHAR(255) NOT NULL,
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            `);

            const [columns] = await pool.query(
                "SHOW COLUMNS FROM app_users LIKE 'username'"
            );
            if (columns.length === 0) {
                await pool.query(
                    "ALTER TABLE app_users ADD COLUMN username VARCHAR(30) NULL AFTER name"
                );
            }

            await pool.query(
                `UPDATE app_users
                 SET username = CONCAT('legacy_', user_id)
                 WHERE username IS NULL OR username = ''`
            );

            const [indexes] = await pool.query(
                "SHOW INDEX FROM app_users WHERE Column_name = 'username' AND Non_unique = 0"
            );
            if (indexes.length === 0) {
                await pool.query(
                    "ALTER TABLE app_users ADD UNIQUE INDEX app_users_username_unique (username)"
                );
            }

            await pool.query(
                "ALTER TABLE app_users MODIFY username VARCHAR(30) NOT NULL"
            );
        })();
    }

    return usersTableSetup.catch(error => {
        usersTableSetup = null;
        throw error;
    });
}

app.get("/api/health", async (req, res) => {
    try {
        await pool.query("SELECT 1");

        res.json({
            status: "ok",
            database: "connected"
        });
    } catch (error) {
        console.error("HEALTH CHECK ERROR:", error.code, error.message);
        res.status(500).json({
            error: "Database connection failed. Check backend/.env."
        });
    }
});

// REGISTER
app.post("/api/auth/register", async (req, res) => {
    const { name, username, email, password } = req.body || {};

    if (
        typeof name !== "string" ||
        !name.trim() ||
        name.trim().length > 100 ||
        typeof username !== "string" ||
        !/^[a-zA-Z0-9._-]{3,30}$/.test(username.trim()) ||
        typeof email !== "string" ||
        email.trim().length > 150 ||
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()) ||
        typeof password !== "string" ||
        password.length < 8
    ) {
        return res.status(400).json({
            error: "Enter a valid name, username, email, and password of at least 8 characters."
        });
    }

    try {
        await ensureUsersTable();

        const normalizedUsername = username.trim().toLowerCase();
        const normalizedEmail = email.trim().toLowerCase();
        const passwordHash = await bcrypt.hash(password, 12);

        await pool.execute(
            `INSERT INTO app_users (name, username, email, password_hash)
             VALUES (?, ?, ?, ?)`,
            [name.trim(), normalizedUsername, normalizedEmail, passwordHash]
        );

        res.status(201).json({
            message: "Account created successfully. You can now sign in."
        });
    } catch (error) {
        console.error("REGISTRATION ERROR:", error.code, error.message);

        if (error.code === "ER_DUP_ENTRY") {
            return res.status(409).json({
                error: "This username or email is already in use."
            });
        }

        res.status(500).json({
            error: "Registration failed. Check the VS Code terminal."
        });
    }
});

// LOGIN
app.post("/api/auth/login", async (req, res) => {
    const { username, password } = req.body || {};

    if (
        typeof username !== "string" ||
        !username.trim() ||
        typeof password !== "string" ||
        !password
    ) {
        return res.status(400).json({
            error: "Enter your username and password."
        });
    }

    try {
        await ensureUsersTable();

        const [users] = await pool.execute(
            `SELECT user_id, name, username, email, password_hash
             FROM app_users WHERE username = ? OR email = ?`,
            [username.trim().toLowerCase(), username.trim().toLowerCase()]
        );

        if (
            users.length === 0 ||
            !(await bcrypt.compare(password, users[0].password_hash))
        ) {
            return res.status(401).json({
                error: "Incorrect username or password."
            });
        }

        const token = crypto.randomBytes(32).toString("hex");
        const expiresAt = Date.now() + SESSION_TTL_MS;
        sessions.set(token, {
            userId: users[0].user_id,
            username: String(users[0].username).toLowerCase(),
            expiresAt
        });
        for (const [sessionToken, session] of sessions) {
            if (session.expiresAt <= Date.now()) sessions.delete(sessionToken);
        }
        setSessionCookie(res, token, Math.floor(SESSION_TTL_MS / 1000));

        res.json({
            message: "Login successful.",
            user: {
                id: users[0].user_id,
                name: users[0].name,
                username: users[0].username,
                email: users[0].email,
                isAdmin: String(users[0].username).toLowerCase() === ADMIN_USERNAME
            }
        });
    } catch (error) {
        console.error("LOGIN ERROR:", error.code, error.message);

        res.status(500).json({
            error: "Login failed. Check the VS Code terminal."
        });
    }
});

app.post("/api/auth/logout", requireAuthentication, (req, res) => {
    sessions.delete(req.sessionToken);
    setSessionCookie(res, "", 0);
    res.json({ message: "Signed out." });
});

// DASHBOARD COUNTS
app.get("/api/summary", requireAuthentication, async (req, res) => {
    try {
        const [[vehicles]] = await pool.query(
            "SELECT COUNT(*) AS total FROM vehicle"
        );
        const [[owners]] = await pool.query(
            "SELECT COUNT(*) AS total FROM owner"
        );
        const [[services]] = await pool.query(
            "SELECT COUNT(*) AS total FROM service_history"
        );
        const [[accidents]] = await pool.query(
            "SELECT COUNT(*) AS total FROM accident_history"
        );

        res.json({
            totalVehicles: vehicles.total,
            totalOwners: owners.total,
            totalServices: services.total,
            totalAccidents: accidents.total
        });
    } catch (error) {
        console.error("SUMMARY ERROR:", error.code, error.message);
        res.status(500).json({
            error: "Could not load dashboard statistics."
        });
    }
});

app.get("/api/admin/summary", requireAdmin, async (req, res) => {
    try {
        const [summaryRows] = await pool.query(`
            SELECT
                (SELECT COUNT(*) FROM vehicle) AS totalVehicles,
                (SELECT COUNT(*) FROM owner) AS totalOwners,
                (SELECT COUNT(*) FROM app_users) AS totalUsers,
                (SELECT COUNT(*) FROM ownership_history) AS totalOwnershipRecords,
                (SELECT COUNT(*) FROM service_history) AS totalServices,
                (SELECT COUNT(*) FROM accident_history) AS totalAccidents
        `);

        const summary = summaryRows[0] || {};

        const [activityRows] = await pool.query(`
            (
                SELECT 'Ownership' AS type, oh.Start_Date AS eventDate,
                       CONCAT(v.Brand, ' ', v.Model) AS vehicleName,
                       CONCAT(o.Owner_Name, ' • ', oh.Transfer_Type) AS detail
                FROM ownership_history oh
                JOIN vehicle v ON v.Vehicle_ID = oh.Vehicle_ID
                JOIN owner o ON o.Owner_ID = oh.Owner_ID
                ORDER BY oh.Start_Date DESC
                LIMIT 5
            )
            UNION ALL
            (
                SELECT 'Service' AS type, sh.Service_Date AS eventDate,
                       CONCAT(v.Brand, ' ', v.Model) AS vehicleName,
                       CONCAT(sh.Service_Type, ' • ', sh.Workshop_Name) AS detail
                FROM service_history sh
                JOIN vehicle v ON v.Vehicle_ID = sh.Vehicle_ID
                ORDER BY sh.Service_Date DESC
                LIMIT 5
            )
            UNION ALL
            (
                SELECT 'Accident' AS type, ah.Accident_Date AS eventDate,
                       CONCAT(v.Brand, ' ', v.Model) AS vehicleName,
                       CONCAT(ah.Severity, ' • ', COALESCE(ah.Location, 'Unspecified')) AS detail
                FROM accident_history ah
                JOIN vehicle v ON v.Vehicle_ID = ah.Vehicle_ID
                ORDER BY ah.Accident_Date DESC
                LIMIT 5
            )
            ORDER BY eventDate DESC
            LIMIT 8
        `);

        const [missingOwnershipRows] = await pool.query(`
            SELECT v.Vehicle_ID, v.Registration_Number, v.Brand, v.Model
            FROM vehicle v
            LEFT JOIN ownership_history oh ON oh.Vehicle_ID = v.Vehicle_ID
            WHERE oh.Vehicle_ID IS NULL
            ORDER BY v.Vehicle_ID DESC
            LIMIT 5
        `);

        const [expiringDocumentRows] = await pool.query(`
            SELECT v.Vehicle_ID, v.Registration_Number, vd.Document_Type, vd.Expiry_Date
            FROM vehicle_document vd
            JOIN vehicle v ON v.Vehicle_ID = vd.Vehicle_ID
            WHERE vd.Expiry_Date <= DATE_ADD(CURDATE(), INTERVAL 30 DAY)
            ORDER BY vd.Expiry_Date ASC
            LIMIT 5
        `);

        res.json({
            totalVehicles: Number(summary.totalVehicles || 0),
            totalOwners: Number(summary.totalOwners || 0),
            totalUsers: Number(summary.totalUsers || 0),
            totalOwnershipRecords: Number(summary.totalOwnershipRecords || 0),
            totalServices: Number(summary.totalServices || 0),
            totalAccidents: Number(summary.totalAccidents || 0),
            recentActivity: activityRows,
            alerts: {
                missingOwnership: missingOwnershipRows,
                expiringDocuments: expiringDocumentRows
            },
            notes: {
                websiteUsers: "The app_users table has no role column, so the website user count includes all registered application accounts."
            }
        });
    } catch (error) {
        console.error("SUMMARY ERROR:", error.code, error.message);
        res.status(500).json({
            error: "Could not load dashboard statistics."
        });
    }
});

async function sendAdminRecords(res, query, label) {
    try {
        const [rows] = await pool.query(query);
        res.json(rows);
    } catch (error) {
        console.error(`ADMIN ${label.toUpperCase()} ERROR:`, error.code, error.message);
        res.status(500).json({
            error: `Could not load ${label.toLowerCase()} from the database.`
        });
    }
}

app.get("/api/admin/records/vehicles", requireAdmin, async (req, res) => {
    await sendAdminRecords(res, `
        SELECT Vehicle_ID, Registration_Number, Chassis_Number, Engine_Number,
               Brand, Model, Manufacture_Year, Current_Mileage, Fuel_Type, Color
        FROM vehicle
        ORDER BY Registration_Number ASC
    `, "vehicle details");
});

app.put("/api/admin/records/vehicles/:id", requireAdmin, async (req, res) => {
    const vehicleId = Number(req.params.id);
    const {
        Registration_Number,
        Chassis_Number,
        Engine_Number,
        Brand,
        Model,
        Manufacture_Year,
        Current_Mileage,
        Fuel_Type,
        Color
    } = req.body || {};
    const requiredFields = [
        ["Registration_Number", Registration_Number, 20],
        ["Chassis_Number", Chassis_Number, 30],
        ["Engine_Number", Engine_Number, 30],
        ["Brand", Brand, 50],
        ["Model", Model, 50]
    ];

    if (!Number.isSafeInteger(vehicleId) || vehicleId <= 0) {
        return res.status(400).json({ error: "Enter a valid vehicle ID." });
    }

    const normalizedFields = {};
    for (const [name, value, maxLength] of requiredFields) {
        if (typeof value !== "string" || !value.trim() || value.trim().length > maxLength) {
            return res.status(400).json({
                error: `${name.replaceAll("_", " ")} is required and must be at most ${maxLength} characters.`
            });
        }
        normalizedFields[name] = value.trim();
    }

    const numericInput = value =>
        (typeof value === "number" && Number.isFinite(value)) ||
        (typeof value === "string" && value.trim() !== "");
    const year = numericInput(Manufacture_Year)
        ? Number(Manufacture_Year)
        : Number.NaN;
    const mileage = numericInput(Current_Mileage)
        ? Number(Current_Mileage)
        : Number.NaN;
    const fuelTypes = ["Petrol", "Diesel", "CNG", "Electric", "Hybrid"];
    if (Color !== undefined && Color !== null && typeof Color !== "string") {
        return res.status(400).json({ error: "Color must be text." });
    }
    const color = typeof Color === "string" ? Color.trim() : "";

    if (!Number.isInteger(year) || year < 1901 || year > 2155) {
        return res.status(400).json({ error: "Manufacture year must be between 1901 and 2155." });
    }
    if (!Number.isSafeInteger(mileage) || mileage < 0 || mileage > 2147483647) {
        return res.status(400).json({
            error: "Mileage must be a whole number between 0 and 2147483647."
        });
    }
    if (!fuelTypes.includes(Fuel_Type)) {
        return res.status(400).json({ error: "Choose a valid fuel type." });
    }
    if (color.length > 30) {
        return res.status(400).json({ error: "Color must be at most 30 characters." });
    }

    try {
        const [result] = await pool.execute(
            `UPDATE vehicle
             SET Registration_Number = ?, Chassis_Number = ?, Engine_Number = ?,
                 Brand = ?, Model = ?, Manufacture_Year = ?, Current_Mileage = ?,
                 Fuel_Type = ?, Color = ?
             WHERE Vehicle_ID = ?`,
            [
                normalizedFields.Registration_Number,
                normalizedFields.Chassis_Number,
                normalizedFields.Engine_Number,
                normalizedFields.Brand,
                normalizedFields.Model,
                year,
                mileage,
                Fuel_Type,
                color || null,
                vehicleId
            ]
        );

        if (result.affectedRows === 0) {
            const [rows] = await pool.execute(
                "SELECT Vehicle_ID FROM vehicle WHERE Vehicle_ID = ?",
                [vehicleId]
            );
            if (rows.length === 0) {
                return res.status(404).json({ error: "Vehicle not found." });
            }
        }

        res.json({ message: "Vehicle details saved." });
    } catch (error) {
        if (error.code === "ER_DUP_ENTRY") {
            return res.status(409).json({
                error: "Registration, chassis, and engine numbers must each be unique."
            });
        }
        console.error("ADMIN VEHICLE UPDATE ERROR:", error.code, error.message);
        res.status(500).json({ error: "Could not save vehicle details." });
    }
});

app.delete("/api/admin/records/vehicles/:id", requireAdmin, async (req, res) => {
    const vehicleId = Number(req.params.id);
    if (!Number.isSafeInteger(vehicleId) || vehicleId <= 0) {
        return res.status(400).json({ error: "Enter a valid vehicle ID." });
    }

    try {
        const [result] = await pool.execute(
            "DELETE FROM vehicle WHERE Vehicle_ID = ?",
            [vehicleId]
        );
        if (result.affectedRows === 0) {
            return res.status(404).json({ error: "Vehicle not found." });
        }
        res.json({ message: "Vehicle deleted." });
    } catch (error) {
        if (error.code === "ER_ROW_IS_REFERENCED_2") {
            return res.status(409).json({
                error: "This vehicle has linked ownership, service, accident, or document records. Remove those records before deleting it."
            });
        }
        console.error("ADMIN VEHICLE DELETE ERROR:", error.code, error.message);
        res.status(500).json({ error: "Could not delete vehicle." });
    }
});

app.get("/api/admin/records/ownership", requireAdmin, async (req, res) => {
    await sendAdminRecords(res, `
        SELECT v.Registration_Number,
               CONCAT(v.Brand, ' ', v.Model) AS Vehicle,
               oh.Ownership_ID, o.Owner_Name, oh.Start_Date, oh.End_Date,
               oh.Transfer_Type
        FROM ownership_history oh
        JOIN vehicle v ON v.Vehicle_ID = oh.Vehicle_ID
        JOIN owner o ON o.Owner_ID = oh.Owner_ID
        ORDER BY v.Registration_Number ASC, oh.Start_Date DESC,
                 oh.Ownership_ID DESC
    `, "ownership history");
});

app.get("/api/admin/records/services", requireAdmin, async (req, res) => {
    await sendAdminRecords(res, `
        SELECT v.Registration_Number,
               CONCAT(v.Brand, ' ', v.Model) AS Vehicle,
               sh.Service_ID, sh.Service_Date, sh.Service_Type,
               sh.Workshop_Name, sh.Mileage_At_Service, sh.Cost
        FROM service_history sh
        JOIN vehicle v ON v.Vehicle_ID = sh.Vehicle_ID
        ORDER BY v.Registration_Number ASC, sh.Service_Date DESC,
                 sh.Service_ID DESC
    `, "service history");
});

app.get("/api/admin/records/accidents", requireAdmin, async (req, res) => {
    await sendAdminRecords(res, `
        SELECT v.Registration_Number,
               CONCAT(v.Brand, ' ', v.Model) AS Vehicle,
               ah.Accident_ID, ah.Accident_Date, ah.Location, ah.Severity,
               ah.Description, ah.Repair_Cost
        FROM accident_history ah
        JOIN vehicle v ON v.Vehicle_ID = ah.Vehicle_ID
        ORDER BY v.Registration_Number ASC, ah.Accident_Date DESC,
                 ah.Accident_ID DESC
    `, "accident history");
});

app.get("/api/admin/records/documents", requireAdmin, async (req, res) => {
    await sendAdminRecords(res, `
        SELECT v.Registration_Number,
               CONCAT(v.Brand, ' ', v.Model) AS Vehicle,
               vd.Document_ID, vd.Document_Type, vd.Document_Number,
               vd.Issue_Date, vd.Expiry_Date
        FROM vehicle_document vd
        JOIN vehicle v ON v.Vehicle_ID = vd.Vehicle_ID
        ORDER BY v.Registration_Number ASC, vd.Expiry_Date ASC,
                 vd.Document_ID DESC
    `, "vehicle documents");
});

// SEARCH VEHICLES
app.get("/api/vehicles", requireAuthentication, async (req, res) => {
    const searchText = String(req.query.search || "").trim();
    const search = `%${searchText}%`;
    const parsedVehicleId = /^\d+$/.test(searchText) ? Number(searchText) : null;
    const vehicleId = Number.isSafeInteger(parsedVehicleId) && parsedVehicleId > 0
        ? parsedVehicleId
        : null;

    try {
        const [rows] = await pool.execute(
            `SELECT Vehicle_ID, Registration_Number, Brand, Model,
                    Manufacture_Year, Current_Mileage, Fuel_Type, Color
             FROM vehicle
             WHERE Registration_Number LIKE ?
                OR Chassis_Number LIKE ?
                OR Brand LIKE ?
                OR Model LIKE ?
                OR Fuel_Type LIKE ?
                OR (? IS NOT NULL AND Vehicle_ID = ?)
             ORDER BY Vehicle_ID DESC`,
            [search, search, search, search, search, vehicleId, vehicleId]
        );

        res.json(rows);
    } catch (error) {
        console.error("VEHICLE SEARCH ERROR:", error.code, error.message);
        res.status(500).json({
            error: "Vehicle search failed. Check the VEHICLE table."
        });
    }
});

// VEHICLE HISTORY
app.get("/api/vehicles/:id", requireAuthentication, async (req, res) => {
    const id = Number(req.params.id);

    if (!Number.isInteger(id) || id < 1) {
        return res.status(400).json({ error: "Invalid vehicle ID." });
    }

    try {
        const [vehicles] = await pool.execute(
            `SELECT Vehicle_ID, Registration_Number, Chassis_Number, Brand,
                    Model, Manufacture_Year, Current_Mileage, Fuel_Type, Color
             FROM vehicle WHERE Vehicle_ID = ?`,
            [id]
        );

        if (vehicles.length === 0) {
            return res.status(404).json({ error: "Vehicle not found." });
        }

        const [ownership] = await pool.execute(
            `SELECT oh.Owner_ID, oh.Start_Date, oh.End_Date, oh.Transfer_Type,
                    o.Owner_Name
             FROM ownership_history oh
             JOIN owner o ON o.Owner_ID = oh.Owner_ID
             WHERE oh.Vehicle_ID = ?
             ORDER BY oh.Start_Date DESC`,
            [id]
        );

        const [services] = await pool.execute(
            `SELECT Service_Date, Service_Type, Workshop_Name,
                    Mileage_At_Service, Cost
             FROM service_history
             WHERE Vehicle_ID = ?
             ORDER BY Service_Date DESC`,
            [id]
        );

        const [accidents] = await pool.execute(
            `SELECT Accident_Date, Location, Severity,
                    Description, Repair_Cost
             FROM accident_history
             WHERE Vehicle_ID = ?
             ORDER BY Accident_Date DESC`,
            [id]
        );

        const [documents] = await pool.execute(
            `SELECT Document_Type, Document_Number, Issue_Date, Expiry_Date
             FROM vehicle_document
             WHERE Vehicle_ID = ?
             ORDER BY Expiry_Date DESC`,
            [id]
        );

        res.json({
            vehicle: vehicles[0],
            ownership,
            services,
            accidents,
            documents
        });
    } catch (error) {
        console.error("VEHICLE HISTORY ERROR:", error.code, error.message);
        res.status(500).json({
            error: "Could not load vehicle history. Check your database columns."
        });
    }
});

// INVALID JSON HANDLING
app.use((error, req, res, next) => {
    if (error instanceof SyntaxError && error.status === 400 && "body" in error) {
        return res.status(400).json({ error: "Invalid JSON request." });
    }

    console.error("SERVER ERROR:", error.message);
    res.status(500).json({ error: "Unexpected server error." });
});

app.listen(PORT, () => {
    console.log(`AutoTrace running at http://localhost:${PORT}`);
    console.log(`Database test: http://localhost:${PORT}/api/health`);
});

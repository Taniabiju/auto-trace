
"use strict";

async function api(url, options = {}) {
    let response;

    try {
        response = await fetch(url, {
            ...options,
            credentials: "same-origin",
            headers: {
                ...(options.body ? { "Content-Type": "application/json" } : {}),
                ...(options.headers || {})
            }
        });
    } catch (error) {
        throw new Error(
            "Cannot reach the backend. Start the server with npm start."
        );
    }

    let data;

    try {
        data = await response.json();
    } catch {
        throw new Error(
            "The server returned an invalid response. Check the backend terminal."
        );
    }

    if (!response.ok) {
        if (
            response.status === 401 &&
            !["login.html", "register.html"].includes(
                window.location.pathname.split("/").pop()
            )
        ) {
            window.location.href = "login.html";
        }

        throw new Error(data.error || `Request failed (${response.status}).`);
    }

    return data;
}

function showMessage(id, text, isError = false) {
    const element = document.getElementById(id);

    if (!element) return;

    element.textContent = text;
    element.classList.toggle("error", isError);
    element.classList.toggle("success", !isError);
}

function escapeHTML(value) {
    return String(value ?? "").replace(/[&<>"']/g, character => ({
        "&": "&amp;",
        "<": "&lt;",
        ">": "&gt;",
        '"': "&quot;",
        "'": "&#39;"
    })[character]);
}

function renderTable(rows, columns) {
    if (!rows || rows.length === 0) {
        return '<p class="muted">No records available.</p>';
    }

    return `
        <div class="table-wrap">
            <table>
                <thead>
                    <tr>
                        ${columns.map(column =>
                            `<th>${escapeHTML(column.replaceAll("_", " "))}</th>`
                        ).join("")}
                    </tr>
                </thead>
                <tbody>
                    ${rows.map(row => `
                        <tr>
                            ${columns.map(column =>
                                `<td>${escapeHTML(
                                    row[column] ?? (column === "End_Date" ? "Current" : "—")
                                )}</td>`
                            ).join("")}
                        </tr>
                    `).join("")}
                </tbody>
            </table>
        </div>`;
}

/* REGISTER */
const registerForm = document.getElementById("registerForm");

if (registerForm) {
    registerForm.addEventListener("submit", async event => {
        event.preventDefault();

        const button = document.getElementById("registerButton");
        const form = new FormData(registerForm);

        const name = String(form.get("name") || "").trim();
        const username = String(form.get("username") || "").trim().toLowerCase();
        const email = String(form.get("email") || "").trim();
        const password = String(form.get("password") || "");
        const confirmPassword = String(form.get("confirmPassword") || "");

        if (!/^[a-z0-9._-]{3,30}$/.test(username)) {
            showMessage(
                "formMessage",
                "Username must be 3–30 characters and use only letters, numbers, dots, underscores or hyphens.",
                true
            );
            return;
        }

        if (password !== confirmPassword) {
            showMessage("formMessage", "Passwords do not match.", true);
            return;
        }

        if (password.length < 8) {
            showMessage(
                "formMessage",
                "Your password must contain at least 8 characters.",
                true
            );
            return;
        }

        button.disabled = true;
        button.textContent = "Creating account...";
        showMessage("formMessage", "Connecting to the server...");

        try {
            const result = await api("/api/auth/register", {
                method: "POST",
                body: JSON.stringify({ name, username, email, password })
            });

            showMessage(
                "formMessage",
                result.message || "Account created successfully."
            );

            registerForm.reset();

            setTimeout(() => {
                window.location.href = "login.html";
            }, 1200);
        } catch (error) {
            showMessage("formMessage", error.message, true);
        } finally {
            button.disabled = false;
            button.textContent = "Create account";
        }
    });
}

/* LOGIN */
const loginForm = document.getElementById("loginForm");

if (loginForm) {
    loginForm.addEventListener("submit", async event => {
        event.preventDefault();

        const form = new FormData(loginForm);
        const username = String(form.get("username") || "").trim().toLowerCase();
        const password = String(form.get("password") || "");
        const button = loginForm.querySelector('button[type="submit"]');

        button.disabled = true;

        try {
            const result = await api("/api/auth/login", {
                method: "POST",
                body: JSON.stringify({ username, password })
            });

            showMessage("formMessage", result.message);

            setTimeout(() => {
                window.location.href = result.user?.isAdmin
                    ? "admin.html"
                    : "user.html";
            }, 700);
        } catch (error) {
            showMessage("formMessage", error.message, true);
        } finally {
            button.disabled = false;
        }
    });
}

const logoutButton = document.getElementById("logoutButton");

if (logoutButton) {
    logoutButton.addEventListener("click", async () => {
        logoutButton.disabled = true;

        try {
            await api("/api/auth/logout", { method: "POST" });
            window.location.href = "login.html";
        } catch (error) {
            showMessage("dashboardMessage", error.message, true);
            logoutButton.disabled = false;
        }
    });
}

/* USER DASHBOARD */
async function loadDashboard() {
    const targets = {
        totalVehicles: document.getElementById("totalVehicles"),
        totalOwners: document.getElementById("totalOwners"),
        totalServices: document.getElementById("totalServices"),
        totalAccidents: document.getElementById("totalAccidents")
    };

    if (!Object.values(targets).some(Boolean)) return;

    try {
        const data = await api("/api/summary");

        for (const [key, element] of Object.entries(targets)) {
            if (element) {
                element.textContent = Number(data[key] || 0).toLocaleString();
            }
        }
    } catch (error) {
        const message = document.getElementById("dashboardMessage");
        if (message) message.textContent = error.message;
    }
}

/* VEHICLE SEARCH */
const searchForm = document.getElementById("searchForm");

function renderBrandCatalog(vehicles) {
    const catalog = document.getElementById("brandCatalog");
    const count = document.getElementById("brandCount");
    if (!catalog) return;

    const brands = new Map();
    for (const vehicle of vehicles) {
        const brand = String(vehicle.Brand || "").trim();
        if (!brand) continue;
        const key = brand.toLowerCase();
        const current = brands.get(key) || { name: brand, count: 0 };
        current.count += 1;
        brands.set(key, current);
    }

    const sortedBrands = Array.from(brands.values())
        .sort((first, second) => first.name.localeCompare(second.name));
    if (count) {
        count.textContent = `${sortedBrands.length} ${sortedBrands.length === 1 ? "brand" : "brands"}`;
    }
    if (sortedBrands.length === 0) {
        catalog.innerHTML = '<section class="panel empty">No vehicle brands are available yet.</section>';
        return;
    }

    catalog.innerHTML = sortedBrands.map(brand => `
        <article class="brand-card">
            <button class="brand-card-select" type="button"
                    data-brand="${escapeHTML(brand.name)}"
                    aria-label="Browse ${escapeHTML(brand.name)} vehicles">
                <span class="brand-card-info">
                    <strong>${escapeHTML(brand.name)}</strong>
                    <span>${brand.count} ${brand.count === 1 ? "vehicle" : "vehicles"}</span>
                </span>
                <span class="brand-card-arrow" aria-hidden="true">→</span>
            </button>
        </article>
    `).join("");
}

async function searchVehicles() {
    const output = document.getElementById("searchResults");
    const input = document.getElementById("query");

    if (!output || !input) return;

    const query = input.value.trim();
    const adminReturn = new URLSearchParams(window.location.search).get("return") === "admin";
    output.innerHTML = '<section class="panel empty">Searching vehicle records…</section>';

    try {
        const vehicles = await api(
            "/api/vehicles?search=" + encodeURIComponent(query)
        );

        if (!query) {
            renderBrandCatalog(vehicles);
            output.innerHTML = '<section class="panel empty">Select a brand above to see its vehicles and history.</section>';
            return;
        }

        if (!vehicles.length) {
            output.innerHTML =
                '<section class="panel empty">No vehicles found.</section>';
            return;
        }

        output.innerHTML = vehicles.map(vehicle => `
            <article class="vehicle-result-card">
                <div class="vehicle-result-content">
                    <div class="panel-head">
                        <h2>${escapeHTML(vehicle.Brand)} ${escapeHTML(vehicle.Model)}</h2>
                        <span class="badge">${escapeHTML(vehicle.Registration_Number)}</span>
                    </div>
                    <p class="muted">
                        Year: ${escapeHTML(vehicle.Manufacture_Year)}
                        · Mileage: ${Number(vehicle.Current_Mileage).toLocaleString()} km
                        · Fuel: ${escapeHTML(vehicle.Fuel_Type)}
                    </p>
                    <a class="btn btn-primary"
                       href="vehicle.html?id=${encodeURIComponent(vehicle.Vehicle_ID)}${adminReturn ? "&return=admin" : ""}">
                        View history
                    </a>
                </div>
            </article>
        `).join("");
    } catch (error) {
        output.innerHTML = `<section class="panel message error">${escapeHTML(error.message)}</section>`;
    }
}

if (searchForm) {
    const adminReturn = new URLSearchParams(window.location.search).get("return") === "admin";
    const dashboardReturnLink = document.getElementById("dashboardReturnLink");
    if (dashboardReturnLink && adminReturn) {
        dashboardReturnLink.href = "admin.html";
        dashboardReturnLink.textContent = "Admin dashboard";
    }

    searchForm.addEventListener("submit", event => {
        event.preventDefault();
        searchVehicles();
    });

    document.getElementById("brandCatalog")?.addEventListener("click", event => {
        const button = event.target.closest("[data-brand]");
        if (!button) return;

        document.getElementById("query").value = button.dataset.brand;
        searchVehicles();
        document.getElementById("searchResults").scrollIntoView({
            behavior: "smooth",
            block: "start"
        });
    });

    const params = new URLSearchParams(window.location.search);
    document.getElementById("query").value = params.get("q") || "";
    searchVehicles();
}

/* VEHICLE HISTORY */
async function loadVehicleHistory() {
    const output = document.getElementById("vehicleDetails");
    if (!output) return;

    const params = new URLSearchParams(window.location.search);
    const id = params.get("id");
    const adminReturn = params.get("return") === "admin";
    const dashboardLink = document.getElementById("vehicleDashboardLink");
    const searchLink = document.getElementById("vehicleSearchLink");
    const backLink = document.getElementById("vehicleBackLink");

    if (adminReturn) {
        if (dashboardLink) {
            dashboardLink.href = "admin.html";
            dashboardLink.innerHTML = "▦ <span>Admin Overview</span>";
        }
        if (searchLink) searchLink.href = "search.html?return=admin";
        if (backLink) backLink.href = "search.html?return=admin";
    }

    if (!id) {
        output.textContent = "Choose a vehicle from the Search Vehicles page.";
        return;
    }

    try {
        const data = await api("/api/vehicles/" + encodeURIComponent(id));
        const vehicle = data.vehicle;

        output.innerHTML = `
            <section class="panel vehicle-history-hero">
                <div class="vehicle-history-copy">
                    <p class="eyebrow">COMPLETE VEHICLE HISTORY</p>
                    <div class="panel-head">
                        <h2>${escapeHTML(vehicle.Brand)} ${escapeHTML(vehicle.Model)}</h2>
                        <span class="badge">${escapeHTML(vehicle.Registration_Number)}</span>
                    </div>
                    <p>Year: ${escapeHTML(vehicle.Manufacture_Year)}</p>
                    <p>Fuel: ${escapeHTML(vehicle.Fuel_Type)}</p>
                    <p>Mileage: ${Number(vehicle.Current_Mileage).toLocaleString()} km</p>
                    <p>Color: ${escapeHTML(vehicle.Color || "Not provided")}</p>
                    <p>Chassis number: ${escapeHTML(vehicle.Chassis_Number)}</p>
                </div>
            </section>

            <section class="panel">
                <h2>Ownership History</h2>
                ${renderTable(data.ownership, [
                    "Owner_Name", "Start_Date", "End_Date", "Transfer_Type"
                ])}
            </section>

            <section class="panel">
                <h2>Service History</h2>
                ${renderTable(data.services, [
                    "Service_Date", "Service_Type", "Workshop_Name",
                    "Mileage_At_Service", "Cost"
                ])}
            </section>

            <section class="panel">
                <h2>Accident History</h2>
                ${renderTable(data.accidents, [
                    "Accident_Date", "Location", "Severity",
                    "Description", "Repair_Cost"
                ])}
            </section>

            <section class="panel">
                <h2>Vehicle Documents</h2>
                ${renderTable(data.documents, [
                    "Document_Type", "Document_Number", "Issue_Date", "Expiry_Date"
                ])}
            </section>
        `;
    } catch (error) {
        output.innerHTML = `<section class="panel message error">${escapeHTML(error.message)}</section>`;
    }
}

loadDashboard();
loadVehicleHistory();

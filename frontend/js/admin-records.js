"use strict";

const recordDefinitions = {
    vehicles: {
        endpoint: "vehicles",
        columns: [
            ["Vehicle ID", "Vehicle_ID"],
            ["Registration", "Registration_Number"],
            ["Chassis number", "Chassis_Number"],
            ["Engine number", "Engine_Number"],
            ["Brand", "Brand"],
            ["Model", "Model"],
            ["Year", "Manufacture_Year"],
            ["Mileage", "Current_Mileage"],
            ["Fuel", "Fuel_Type"],
            ["Color", "Color"]
        ]
    },
    ownership: {
        endpoint: "ownership",
        columns: [
            ["Registration", "Registration_Number"],
            ["Vehicle", "Vehicle"],
            ["Record ID", "Ownership_ID"],
            ["Owner", "Owner_Name"],
            ["Start date", "Start_Date", "date"],
            ["End date", "End_Date", "date"],
            ["Transfer type", "Transfer_Type"]
        ]
    },
    services: {
        endpoint: "services",
        columns: [
            ["Registration", "Registration_Number"],
            ["Vehicle", "Vehicle"],
            ["Record ID", "Service_ID"],
            ["Service date", "Service_Date", "date"],
            ["Service type", "Service_Type"],
            ["Workshop", "Workshop_Name"],
            ["Mileage", "Mileage_At_Service"],
            ["Cost", "Cost", "currency"]
        ]
    },
    accidents: {
        endpoint: "accidents",
        columns: [
            ["Registration", "Registration_Number"],
            ["Vehicle", "Vehicle"],
            ["Record ID", "Accident_ID"],
            ["Accident date", "Accident_Date", "date"],
            ["Location", "Location"],
            ["Severity", "Severity"],
            ["Description", "Description"],
            ["Repair cost", "Repair_Cost", "currency"]
        ]
    },
    documents: {
        endpoint: "documents",
        columns: [
            ["Registration", "Registration_Number"],
            ["Vehicle", "Vehicle"],
            ["Document ID", "Document_ID"],
            ["Document type", "Document_Type"],
            ["Document number", "Document_Number"],
            ["Issue date", "Issue_Date", "date"],
            ["Expiry date", "Expiry_Date", "date"]
        ]
    }
};

function formatRecordValue(value, format, key) {
    if (value === null || value === undefined || value === "") {
        if (key === "End_Date") return "Current";
        return "—";
    }

    if (format === "date") {
        const date = new Date(value);
        return Number.isNaN(date.getTime())
            ? String(value)
            : date.toLocaleDateString(undefined, {
                year: "numeric",
                month: "short",
                day: "numeric",
                timeZone: "UTC"
            });
    }

    if (format === "currency") {
        return Number(value).toLocaleString(undefined, {
            minimumFractionDigits: 2,
            maximumFractionDigits: 2
        });
    }

    return String(value);
}

let currentVehicleRows = [];
let editingVehicleId = null;

function renderVehicleField(row, key) {
    const value = row[key] ?? "";
    const escapedValue = escapeHTML(value);

    if (key === "Fuel_Type") {
        const fuelTypes = ["Petrol", "Diesel", "CNG", "Electric", "Hybrid"];
        return `
            <select data-field="${key}" aria-label="Fuel type">
                ${fuelTypes.map(fuel => `
                    <option value="${fuel}"${fuel === value ? " selected" : ""}>${fuel}</option>
                `).join("")}
            </select>
        `;
    }

    const fieldOptions = {
        Registration_Number: ["text", 20],
        Chassis_Number: ["text", 30],
        Engine_Number: ["text", 30],
        Brand: ["text", 50],
        Model: ["text", 50],
        Manufacture_Year: ["number", 4],
        Current_Mileage: ["number", 10],
        Color: ["text", 30]
    };
    const [type, maxLength] = fieldOptions[key];
    const numericAttributes = type === "number"
        ? ` min="${key === "Manufacture_Year" ? "1901" : "0"}" max="${key === "Manufacture_Year" ? "2155" : "2147483647"}" step="1"`
        : "";

    return `<input type="${type}" data-field="${key}" value="${escapedValue}" maxlength="${maxLength}"${numericAttributes} aria-label="${escapeHTML(key.replaceAll("_", " "))}"${key === "Color" ? "" : " required"}>`;
}

function renderRecordTable(rows, columns, canEditVehicles = false) {
    const headings = columns.map(([label]) => `<th scope="col">${escapeHTML(label)}</th>`);
    if (canEditVehicles) headings.push('<th scope="col">Actions</th>');

    const body = rows.map(row => {
        const isEditing = canEditVehicles && row.Vehicle_ID === editingVehicleId;
        const cells = columns.map(([, key, format]) => {
            if (isEditing && key !== "Vehicle_ID") {
                return `<td>${renderVehicleField(row, key)}</td>`;
            }
            return `<td>${escapeHTML(formatRecordValue(row[key], format, key))}</td>`;
        });

        if (canEditVehicles) {
            cells.push(`<td class="admin-record-actions">
                ${isEditing
                    ? `<button class="btn btn-primary" type="button" data-action="save" data-id="${row.Vehicle_ID}">Save</button>
                       <button class="btn btn-secondary" type="button" data-action="cancel">Cancel</button>`
                    : `<button class="btn btn-secondary" type="button" data-action="edit" data-id="${row.Vehicle_ID}">Edit</button>
                       <button class="btn btn-danger" type="button" data-action="delete" data-id="${row.Vehicle_ID}">Delete</button>`}
            </td>`);
        }

        return `<tr>${cells.join("")}</tr>`;
    }).join("");

    return `
        <div class="table-wrap admin-record-table-wrap">
            <table class="admin-record-table">
                <thead><tr>${headings.join("")}</tr></thead>
                <tbody>${body}</tbody>
            </table>
        </div>
    `;
}

async function handleVehicleAction(event) {
    const button = event.target.closest("button[data-action]");
    if (!button) return;

    const action = button.dataset.action;
    const vehicleId = Number(button.dataset.id);
    if (action === "edit") {
        editingVehicleId = vehicleId;
        renderCurrentVehicles();
        return;
    }
    if (action === "cancel") {
        editingVehicleId = null;
        renderCurrentVehicles();
        return;
    }

    if (action === "delete") {
        const vehicle = currentVehicleRows.find(row => row.Vehicle_ID === vehicleId);
        const identity = vehicle
            ? `${vehicle.Registration_Number} (${vehicle.Brand} ${vehicle.Model})`
            : `vehicle ${vehicleId}`;
        if (!window.confirm(`Delete ${identity}? This cannot be undone.`)) return;

        button.disabled = true;
        try {
            const result = await api(`/api/admin/records/vehicles/${vehicleId}`, {
                method: "DELETE"
            });
            showMessage("dashboardMessage", result.message || "Vehicle deleted.");
            await loadAdminRecords();
        } catch (error) {
            showMessage("dashboardMessage", error.message, true);
            button.disabled = false;
        }
        return;
    }

    if (action === "save") {
        const row = button.closest("tr");
        const details = {};
        row.querySelectorAll("[data-field]").forEach(field => {
            details[field.dataset.field] = field.value.trim();
        });

        button.disabled = true;
        try {
            const result = await api(`/api/admin/records/vehicles/${vehicleId}`, {
                method: "PUT",
                body: JSON.stringify(details)
            });
            editingVehicleId = null;
            showMessage("dashboardMessage", result.message || "Vehicle details saved.");
            await loadAdminRecords();
        } catch (error) {
            showMessage("dashboardMessage", error.message, true);
            button.disabled = false;
        }
    }
}

function renderCurrentVehicles() {
    const state = document.getElementById("recordState");
    if (!state) return;

    const definition = recordDefinitions.vehicles;
    state.className = "admin-record-table-region";
    state.innerHTML = renderRecordTable(currentVehicleRows, definition.columns, true);
}

async function loadAdminRecords() {
    const panel = document.querySelector("[data-record-type]");
    const state = document.getElementById("recordState");
    const count = document.getElementById("recordCount");
    if (!panel || !state) return;

    const definition = recordDefinitions[panel.dataset.recordType];
    if (!definition) {
        showMessage("dashboardMessage", "This admin record page is not configured.", true);
        state.textContent = "Unable to display this record type.";
        return;
    }

    try {
        const rows = await api(`/api/admin/records/${definition.endpoint}`);
        if (!Array.isArray(rows)) {
            throw new Error("The server returned an invalid records response.");
        }

        if (count) {
            count.textContent = `${rows.length.toLocaleString()} ${rows.length === 1 ? "record" : "records"}`;
        }

        if (rows.length === 0) {
            state.textContent = "No records are available in the database.";
            return;
        }

        if (panel.dataset.recordType === "vehicles") {
            currentVehicleRows = rows;
            if (!panel.dataset.actionsInitialized) {
                panel.addEventListener("click", handleVehicleAction);
                panel.dataset.actionsInitialized = "true";
            }
            renderCurrentVehicles();
        } else {
            state.outerHTML = renderRecordTable(rows, definition.columns);
        }
    } catch (error) {
        if (count) count.textContent = "Unavailable";
        state.textContent = error.message;
        state.classList.add("error");
    }
}

loadAdminRecords();

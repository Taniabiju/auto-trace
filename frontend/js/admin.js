"use strict";

function formatDashboardDate(value) {
    if (!value) return "Unknown date";

    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return "Unknown date";

    return date.toLocaleDateString(undefined, {
        year: "numeric",
        month: "short",
        day: "numeric"
    });
}

function renderAdminActivity(items) {
    const container = document.getElementById("recentActivity");
    if (!container) return;

    if (!Array.isArray(items) || items.length === 0) {
        container.innerHTML = '<div class="empty">No recent activity has been recorded yet.</div>';
        return;
    }

    container.innerHTML = items.map(item => `
        <article class="activity-item">
            <div>
                <span class="status-tag">${escapeHTML(item.type || "Record")}</span>
                <strong>${escapeHTML(item.vehicleName || "Vehicle activity")}</strong>
                <small>${escapeHTML(item.detail || "No detail available")}</small>
            </div>
            <time>${escapeHTML(formatDashboardDate(item.eventDate))}</time>
        </article>
    `).join("");
}

function renderAdminAlerts(alerts) {
    const container = document.getElementById("alertList");
    const badge = document.getElementById("alertCount");
    if (!container) return;

    const items = [];

    for (const vehicle of alerts.missingOwnership || []) {
        items.push({
            level: "warning",
            title: `${vehicle.Brand || "Vehicle"} ${vehicle.Model || "record"}`,
            detail: `Missing ownership history for ${vehicle.Registration_Number || "vehicle"}.`
        });
    }

    for (const document of alerts.expiringDocuments || []) {
        items.push({
            level: "danger",
            title: `${document.Document_Type || "Document"} expiring`,
            detail: `${document.Registration_Number || "Vehicle"} • renew by ${formatDashboardDate(document.Expiry_Date)}.`
        });
    }

    if (badge) badge.textContent = String(items.length);

    if (items.length === 0) {
        container.innerHTML = '<div class="empty">No current alerts. Your records look healthy.</div>';
        return;
    }

    container.innerHTML = items.map(item => `
        <article class="alert-item ${item.level}">
            <div class="alert-icon" aria-hidden="true">!</div>
            <div>
                <strong>${escapeHTML(item.title)}</strong>
                <p>${escapeHTML(item.detail)}</p>
            </div>
        </article>
    `).join("");
}

async function loadAdminDashboard() {
    const targets = {
        totalVehicles: document.getElementById("adminTotalVehicles"),
        totalOwners: document.getElementById("adminTotalOwners"),
        totalUsers: document.getElementById("adminTotalUsers"),
        totalOwnershipRecords: document.getElementById("adminTotalOwnershipRecords"),
        totalServices: document.getElementById("adminTotalServices"),
        totalAccidents: document.getElementById("adminTotalAccidents")
    };
    const message = document.getElementById("dashboardMessage");
    const summaryNote = document.getElementById("summaryNote");

    try {
        const data = await api("/api/admin/summary");

        for (const [key, element] of Object.entries(targets)) {
            if (element) {
                element.textContent = Number(data[key] || 0).toLocaleString();
            }
        }

        renderAdminActivity(data.recentActivity || []);
        renderAdminAlerts(data.alerts || {});

        if (summaryNote) {
            summaryNote.textContent = data.notes?.websiteUsers ||
                "Counts are loaded directly from the live MySQL database.";
        }
    } catch (error) {
        if (message) showMessage("dashboardMessage", error.message, true);
        if (summaryNote) summaryNote.textContent = "Unable to load live dashboard data.";

        for (const element of Object.values(targets)) {
            if (element) element.textContent = "—";
        }

        const activity = document.getElementById("recentActivity");
        if (activity) activity.innerHTML = '<div class="empty">Unable to load recent activity.</div>';

        const alerts = document.getElementById("alertList");
        if (alerts) alerts.innerHTML = '<div class="empty">Unable to load alerts.</div>';

        const badge = document.getElementById("alertCount");
        if (badge) badge.textContent = "—";
    }
}

loadAdminDashboard();

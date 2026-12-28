// Basic instructions are provided to guide students.
// Students are required to implement any additional code deem necessary
// for their app to work.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  const username = localStorage.getItem("username") || "Admin";
  document.getElementById("navUsername").textContent = username;

  // Set default date range: last 6 months to today
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("startDate").value = formatDate(sixMonthsAgo);

  // Sort options depend on the view (detail vs summary)
  document.getElementById("groupBy").addEventListener("change", updateSortOptions);
  updateSortOptions();
});

function formatDate(date) {
  return date.toISOString().split("T")[0];
}

// ===============================================================
// View settings
// ===============================================================

// Sort options offered for each view (values match get_sale_order_summary)
const SORT_OPTIONS = {
  detail: [
    ["order_date", "Order Date (Latest First)"],
    ["total_amount", "Total Amount (Highest First)"],
    ["customer_name", "Customer Name (A–Z)"],
    ["status", "Status"],
  ],
  summary: [
    ["total_amount", "Revenue (Highest First)"],
    ["total_orders", "Number of Orders (Most First)"],
    ["total_quantity", "Units Sold (Most First)"],
    ["order_date", "Latest Order (Most Recent First)"],
    ["group_name", "Name (A–Z)"],
  ],
};

// Column heading for the group in the summary view
const GROUP_LABELS = {
  product: "Product",
  category: "Category",
  member: "Customer",
  gender: "Gender",
  age_group: "Age Group",
  month: "Month",
};

// The view of the rows currently shown in the table ("none" = detail view)
let currentGroupBy = "none";

function updateSortOptions() {
  const view = document.getElementById("groupBy").value === "none" ? "detail" : "summary";
  const sortSelect = document.getElementById("sortBy");
  sortSelect.innerHTML = SORT_OPTIONS[view]
    .map(([value, label]) => `<option value="${value}">${label}</option>`)
    .join("");
}

// =============================================================
// Load the sales order summary
// 1. Read the filter values from the form
// 2. Send a GET request to the API endpoint with the filters
// 3. Display the results in the table 
// 4. Update the stat cards with the summary data
// =============================================================
async function loadSummary() {
  const token = localStorage.getItem("token");
  const messageEl = document.getElementById("message");
  messageEl.className = "message hidden";

  // 1. Read the filters
  const groupBy = document.getElementById("groupBy").value;
  const filters = {
    startDate: document.getElementById("startDate").value,
    endDate: document.getElementById("endDate").value,
    productType: document.getElementById("productCategory").value,
    gender: document.getElementById("genderFilter").value,
    status: document.getElementById("statusFilter").value,
    ageGroup: document.getElementById("ageGroupFilter").value,
  };

  const buildUrl = (extra) => {
    const params = new URLSearchParams();
    Object.entries({ ...filters, ...extra }).forEach(([key, value]) => {
      if (value) params.append(key, value);
    });
    return `/api/admin/dashboard/salesOrderSummary?${params.toString()}`;
  };

  const getJson = (url) =>
    fetch(url, { headers: { Authorization: `Bearer ${token}` } }).then((res) => res.json());

  document.getElementById("resultCount").textContent = "Loading...";

  try {
    // 2. Request the table rows. The stat cards always use the detail rows
    //    (same filters), so the summary view also requests those.
    const sortBy = document.getElementById("sortBy").value;
    const [tableData, detailData] = await Promise.all([
      getJson(buildUrl({ groupBy, sortBy })),
      groupBy === "none" ? null : getJson(buildUrl({ groupBy: "none" })),
    ]);

    if (!tableData.success) {
      clearTable();
      showMessage(messageEl, tableData.message, "error"); // validation message from get_sale_order_summary
      return;
    }

    // 3. and 4.
    currentGroupBy = groupBy;
    renderTable(tableData.rows);
    updateStatCards(groupBy === "none" ? tableData.rows : detailData.rows);
  } catch (err) {
    clearTable();
    showMessage(messageEl, "Failed to load the sales summary. Please try again.", "error");
  }
}

// =============================================================
//Render the table
// 1. Accept an array of rows as a parameter
// 2. Loop through the rows and generate HTML table rows
// 3. Dispaly the rows in the table body
// =============================================================
function renderTable(rows) {
  const thead = document.getElementById("summaryTableHead");
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  const isDetail = currentGroupBy === "none";

  const headings = isDetail
    ? ["Order ID", "Order Date", "Customer Name", "Gender", "Product Name",
       "Category", "Qty", "Unit Price", "Total Amount", "Status"]
    : [GROUP_LABELS[currentGroupBy], "Orders", "Customers", "Units Sold",
       "Revenue", "Avg Order Value", "Latest Order"];
  thead.innerHTML = `<tr>${headings.map((h) => `<th>${h}</th>`).join("")}</tr>`;

  if (rows.length === 0) {
    countEl.textContent = "0 records found";
    tbody.innerHTML = `
      <tr>
        <td colspan="${headings.length}" class="table-placeholder">
          <div class="placeholder-content">
            <div class="placeholder-icon">🔍</div>
            <p>No records match these filters. Try a wider date range.</p>
          </div>
        </td>
      </tr>`;
    return;
  }

  countEl.textContent = `${rows.length} ${isDetail ? "records" : "groups"} found`;
  tbody.innerHTML = rows.map((row) => (isDetail ? detailRow(row) : summaryRow(row))).join("");
}

function detailRow(row) {
  const statusClass = {
    COMPLETED: "status-completed",
    PACKING: "status-packing",
    CANCELLED: "status-cancelled",
  }[row.status] || "";

  return `
    <tr>
      <td><strong>#${row.orderId}</strong></td>
      <td>${formatDisplayDate(row.orderDate)}</td>
      <td>${escapeHtml(row.customerName)}</td>
      <td>${row.gender === "M" ? "Male" : "Female"}</td>
      <td>${escapeHtml(row.productName)}</td>
      <td><span class="status-badge" style="background:#e8f4fd;color:#1b6ca8;">${escapeHtml(row.category)}</span></td>
      <td>${Number(row.quantity)}</td>
      <td>${formatMoney(row.unitPrice)}</td>
      <td><strong>${formatMoney(row.totalAmount)}</strong></td>
      <td><span class="status-badge ${statusClass}">${row.status}</span></td>
    </tr>`;
}

function summaryRow(row) {
  return `
    <tr>
      <td><strong>${escapeHtml(row.groupName)}</strong></td>
      <td>${Number(row.totalOrders)}</td>
      <td>${Number(row.totalCustomers)}</td>
      <td>${Number(row.totalQuantity)}</td>
      <td><strong>${formatMoney(row.totalRevenue)}</strong></td>
      <td>${formatMoney(row.avgOrderValue)}</td>
      <td>${formatDisplayDate(row.latestOrderDate)}</td>
    </tr>`;
}

// =============================================================
// Update the stat cards
// 1. Accept an array of rows as a parameter
// 2. Calculate the total orders, total revenue, total customers
//    and average order value 
// 3. Display the values in the stat cards
// =============================================================
function updateStatCards(rows) {
  // Each row is one order item, so count distinct order IDs and customers
  const totalOrders = new Set(rows.map((r) => r.orderId)).size;
  const totalCustomers = new Set(rows.map((r) => r.customerName)).size;
  const totalRevenue = rows.reduce((sum, r) => sum + Number(r.totalAmount), 0);
  const avgOrder = totalOrders > 0 ? totalRevenue / totalOrders : 0;

  document.getElementById("statTotalOrders").textContent = totalOrders;
  document.getElementById("statTotalRevenue").textContent = formatMoney(totalRevenue);
  document.getElementById("statTotalCustomers").textContent = totalCustomers;
  document.getElementById("statAvgOrder").textContent = formatMoney(avgOrder);
}


function clearTable() {
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = "No data loaded";
  tbody.innerHTML = `
    <tr>
      <td colspan="10" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;

  // Reset stat cards
  ["statTotalOrders", "statTotalRevenue", "statTotalCustomers", "statAvgOrder"]
    .forEach((id) => {
      document.getElementById(id).textContent = "–";
    });
}

function resetFilters() {
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("productCategory").value = "";
  document.getElementById("sortBy").value = "order_date";
  document.getElementById("genderFilter").value = "";
  document.getElementById("statusFilter").value = "";
  document.getElementById("ageGroupFilter").value = "";
  document.getElementById("groupBy").value = "none";
  updateSortOptions(); // also resets Sort By to its first option


  currentGroupBy = "none";
  clearTable();
  document.getElementById("message").className = "message hidden";
}

// =============================================================
// Export the table as CSV
// 1. Read the table rows from the HTML table
// 2. Convert the rows to CSV format
// 3. Trigger a file download
// =============================================================
function exportCSV() {
  const messageEl = document.getElementById("message");
  const tableRows = document.querySelectorAll("#summaryTable tr");
  const hasData = !document.querySelector("#summaryTableBody .table-placeholder");

  if (!hasData) {
    showMessage(messageEl, "No data to export. Please search first.", "error");
    return;
  }

  // 1 & 2. Each cell becomes "text", with any " inside doubled (CSV rule)
  const csv = Array.from(tableRows)
    .map((tr) =>
      Array.from(tr.querySelectorAll("th, td"))
        .map((cell) => `"${cell.textContent.trim().replace(/"/g, '""')}"`)
        .join(",")
    )
    .join("\n");

  // 3. Download as a file
  const blob = new Blob([csv], { type: "text/csv;charset=utf-8;" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = `sales_order_summary_${formatDate(new Date())}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}




// ========================================
// Helpers
// ========================================
function formatMoney(value) {
  return `S$${Number(value).toFixed(2)}`;
}

function formatDisplayDate(value) {
  return new Date(value).toLocaleDateString("en-SG", {
    day: "2-digit", month: "short", year: "numeric",
  });
}


// xss (again) to be safe 
function escapeHtml(text) {
  const div = document.createElement("div");
  div.textContent = text;
  return div.innerHTML;
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
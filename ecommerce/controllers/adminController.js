const adminModel = require("../models/adminModel");
const { handleDbError } = require("./reviewController"); // same error handling as reviews

// GET /api/admin/dashboard/salesOrderSummary?startDate=...&endDate=...&groupBy=...
// Filters arrive as query-string values; missing ones are sent as NULL (= no filter).
const getSaleOrderSummary = async (req, res) => {
  const q = req.query;
  const filters = {
    startDate: q.startDate || null,
    endDate: q.endDate || null,
    productType: q.productType || null,
    gender: q.gender || null,
    status: q.status || null,
    ageGroup: q.ageGroup || null,
    groupBy: q.groupBy || null,
    sortBy: q.sortBy || null,
  };

  try {
    const rows = await adminModel.getSaleOrderSummary(filters);
    res.json({ success: true, rows });
  } catch (err) {
    // 22007 / 22008: a date the database could not read, e.g. 2025-13-45
    if (err.code === "22007" || err.code === "22008") {
      return res.status(400).json({ success: false, message: "Invalid date. Please check the date filters." });
    }
    handleDbError(err, res);
  }
};

module.exports = { getSaleOrderSummary };
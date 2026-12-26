const { query } = require("../config/database");

// Retrieve data with SELECT FUNCTION
// Filtering, grouping and sorting happens inside get_sale_order_summary.
const getSaleOrderSummary = async (filters) => {
  const result = await query(
    "SELECT * FROM get_sale_order_summary($1, $2, $3, $4, $5, $6, $7, $8)",
    [
      filters.startDate,
      filters.endDate,
      filters.productType,
      filters.gender,
      filters.status,
      filters.ageGroup,
      filters.groupBy,
      filters.sortBy,
    ]
  );
  return result.rows;
};

module.exports = { getSaleOrderSummary };
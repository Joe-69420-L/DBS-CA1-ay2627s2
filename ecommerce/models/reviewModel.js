const { query } = require("../config/database");

// Procedures (modify data) are invoked with CALL
const createReview = async (memberId, productId, rating, reviewText) => {
  const result = await query(
    "CALL create_review($1, $2, $3, $4, NULL)",
    [memberId, productId, rating, reviewText]
  );
  return result.rows[0].pReviewId; // OUT param p_review_id -> camelCase
};

const updateReview = async (memberId, reviewId, rating, reviewText) => {
  await query("CALL update_review($1, $2, $3, $4)", [memberId, reviewId, rating, reviewText]);
};

const deleteReview = async (memberId, reviewId) => {
  await query("CALL delete_review($1, $2)", [memberId, reviewId]);
};

// Function (retrieves data) is invoked with SELECT
const getReviews = async (memberId) => {
  const result = await query("SELECT * FROM get_reviews($1)", [memberId]);
  return result.rows;
};

// Products the member can still review (completed orders, not yet reviewed)
const getReviewableProducts = async (memberId) => {
  const result = await query("SELECT * FROM get_reviewable_products($1)", [memberId]);
  return result.rows;
};

module.exports = { createReview, updateReview, deleteReview, getReviews, getReviewableProducts };
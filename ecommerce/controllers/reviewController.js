const reviewModel = require("../models/reviewModel");

// Errors from RAISE EXCEPTION (code P0001) are shown as is.
// Bad input types (22P02:. "abc" for an id) get a error message.
const handleDbError = (err, res) => {
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  if (err.code === "22P02") {
    return res.status(400).json({ success: false, message: "Invalid input. Please check the values entered." });
  }
  console.error(err);
  return res.status(500).json({ success: false, message: "Server error." });
};

// The member id always comes from the JWT (req.user), never from the request body
const createReview = async (req, res) => {
  const { productId, rating, reviewText } = req.body;
  try {
    const reviewId = await reviewModel.createReview(req.user.id, productId, rating, reviewText);
    res.status(201).json({ success: true, message: "Review created.", reviewId });
  } catch (err) {
    handleDbError(err, res);
  }
};

const getReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.json({ success: true, reviews });
  } catch (err) {
    handleDbError(err, res);
  }
};

const updateReview = async (req, res) => {
  const { reviewId, rating, reviewText } = req.body;
  try {
    await reviewModel.updateReview(req.user.id, reviewId, rating, reviewText);
    res.json({ success: true, message: "Review updated." });
  } catch (err) {
    handleDbError(err, res);
  }
};

const deleteReview = async (req, res) => {
  const { reviewId } = req.body;
  try {
    await reviewModel.deleteReview(req.user.id, reviewId);
    res.json({ success: true, message: "Review deleted." });
  } catch (err) {
    handleDbError(err, res);
  }
};

const getReviewableProducts = async (req, res) => {
  try {
    const products = await reviewModel.getReviewableProducts(req.user.id);
    res.json({ success: true, products });
  } catch (err) {
    handleDbError(err, res);
  }
};

module.exports = { createReview, getReviews, updateReview, deleteReview, getReviewableProducts, handleDbError };
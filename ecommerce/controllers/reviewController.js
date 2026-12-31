const reviewModel = require("../models/reviewModel");

// Empty form fields become NULL so the database function reports the problem
const blankToNull = (value) =>
  value === undefined || value === null || String(value).trim() === ""
    ? null
    : value;

// Errors raised by our functions (RAISE EXCEPTION) have SQLSTATE P0001 and a
// user-friendly message, so they are passed straight through to the page.
const handleError = (err, res) => {
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  // e.g. text typed where a whole number is expected, or a number that is too large
  if (err.code === "22P02" || err.code === "22003") {
    return res.status(400).json({
      success: false,
      message: "Invalid input. IDs and rating must be whole numbers.",
    });
  }
  console.error(err);
  return res.status(500).json({ success: false, message: "Server error." });
};

const createReview = async (req, res) => {
  try {
    const memberId = req.user.id; // from the JWT, never from the request body
    const { productId, rating, reviewText } = req.body;
    const reviewId = await reviewModel.createReview(
      memberId,
      blankToNull(productId),
      blankToNull(rating),
      reviewText
    );
    res.status(201).json({ success: true, message: "Review created successfully.", reviewId });
  } catch (err) {
    handleError(err, res);
  }
};

const updateReview = async (req, res) => {
  try {
    const memberId = req.user.id;
    const { reviewId, rating, reviewText } = req.body;
    await reviewModel.updateReview(
      memberId,
      blankToNull(reviewId),
      blankToNull(rating),
      reviewText
    );
    res.json({ success: true, message: "Review updated successfully." });
  } catch (err) {
    handleError(err, res);
  }
};

const deleteReview = async (req, res) => {
  try {
    const memberId = req.user.id;
    const { reviewId } = req.body;
    await reviewModel.deleteReview(memberId, blankToNull(reviewId));
    res.json({ success: true, message: "Review and its comments deleted successfully." });
  } catch (err) {
    handleError(err, res);
  }
};

const getReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.json({ success: true, reviews });
  } catch (err) {
    handleError(err, res);
  }
};

module.exports = { createReview, updateReview, deleteReview, getReviews };

const commentModel = require("../models/commentModel");

// Empty form fields become NULL so the database function reports the problem
const blankToNull = (value) =>
  value === undefined || value === null || String(value).trim() === ""
    ? null
    : value;

// No validation here: the database functions decide, this only reports their errors.
const sendError = (res, error) => {
  // P0001 = RAISE EXCEPTION in our functions (message is already user-friendly)
  if (error.code === "P0001") {
    return res.status(400).json({ success: false, message: error.message });
  }
  // 22P02 = bad number format, 22003 = number out of range
  if (error.code === "22P02" || error.code === "22003") {
    return res.status(400).json({ success: false, message: "IDs must be valid whole numbers." });
  }
  console.error(error);
  return res.status(500).json({ success: false, message: "Something went wrong. Please try again." });
};

module.exports.create = async (req, res) => {
  try {
    const { reviewId, parentCommentId, commentText } = req.body;
    const commentId = await commentModel.create(
      req.user.id, // from the JWT, never from the form
      blankToNull(reviewId),
      blankToNull(parentCommentId), // NULL = top-level comment, otherwise a reply
      commentText
    );
    res.status(201).json({ success: true, message: "Comment posted.", commentId });
  } catch (error) {
    sendError(res, error);
  }
};

module.exports.retrieveByReview = async (req, res) => {
  try {
    const comments = await commentModel.retrieveByReview(req.params.reviewId, req.user.id);
    res.json({ success: true, comments });
  } catch (error) {
    sendError(res, error);
  }
};

module.exports.delete = async (req, res) => {
  try {
    const outcome = await commentModel.delete(req.user.id, blankToNull(req.body.commentId));
    const message =
      outcome === "MARKED_DELETED"
        ? "Comment deleted. It stays as [deleted] because it has replies."
        : "Comment removed.";
    res.json({ success: true, message, outcome });
  } catch (error) {
    sendError(res, error);
  }
};
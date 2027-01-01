const commentModel = require("../models/commentModel");

// No validation here: the database functions decide, this only reports their errors.
const sendError = (res, error) => {
  // P0001 = RAISE EXCEPTION in our functions
  if (error.code === "P0001") return res.status(400).json({ error: error.message });
  // 22P02 = bad number format, 22003 = number out of range
  if (error.code === "22P02" || error.code === "22003") {
    return res.status(400).json({ error: "IDs must be valid whole numbers." });
  }
  console.error(error);
  return res.status(500).json({ error: "Something went wrong. Please try again." });
};

module.exports.create = async (req, res) => {
  try {
    const { reviewId, parentCommentId, commentText } = req.body;
    const commentId = await commentModel.create(
      req.user.id, // from the JWT, never from the form
      reviewId,
      parentCommentId || null,
      commentText
    );
    res.status(201).json({ commentId });
  } catch (error) {
    sendError(res, error);
  }
};

module.exports.retrieveByReview = async (req, res) => {
  try {
    const comments = await commentModel.retrieveByReview(req.params.reviewId, req.user.id);
    res.json({ comments });
  } catch (error) {
    sendError(res, error);
  }
};

module.exports.delete = async (req, res) => {
  try {
    const outcome = await commentModel.delete(req.user.id, req.body.commentId);
    res.json({ outcome });
  } catch (error) {
    sendError(res, error);
  }
};

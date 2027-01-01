const { query } = require("../config/database");

// Each method only calls a database function; all rules live in PostgreSQL.
module.exports.create = async (memberId, reviewId, parentCommentId, commentText) => {
  const result = await query("SELECT public.create_comment($1, $2, $3, $4) AS comment_id", [
    memberId,
    reviewId,
    parentCommentId,
    commentText,
  ]);
  return result.rows[0].commentId;
};

module.exports.retrieveByReview = async (reviewId, viewerId) => {
  const result = await query("SELECT * FROM public.get_comments($1, $2)", [reviewId, viewerId]);
  return result.rows;
};

module.exports.delete = async (memberId, commentId) => {
  const result = await query("SELECT public.delete_comment($1, $2) AS outcome", [memberId, commentId]);
  return result.rows[0].outcome;
};

const { query } = require("../config/database");

// Procedures (modify data) are invoked with CALL
const createComment = async (memberId, reviewId, parentCommentId, commentText) => {
  const result = await query(
    "CALL create_comment($1, $2, $3, $4, NULL)",
    [memberId, reviewId, parentCommentId, commentText]
  );
  return result.rows[0].pCommentId; // OUT param p_comment_id -> camelCase
};

const deleteComment = async (memberId, commentId) => {
  await query("CALL delete_comment($1, $2)", [memberId, commentId]);
};

// Function (retrieves data) is invoked with SELECT
const getComments = async (reviewId) => {
  const result = await query("SELECT * FROM get_comments($1)", [reviewId]);
  return result.rows;
};

module.exports = { createComment, deleteComment, getComments };
const commentModel = require("../models/commentModel");
const { handleDbError } = require("./reviewController"); // same error handling as reviews

// The member id always comes from the JWT (req.user), never from the request body
const createComment = async (req, res) => {
  const { reviewId, parentCommentId, commentText } = req.body;
  try {
    // No parent = top-level comment; "" or undefined from the form becomes NULL
    const commentId = await commentModel.createComment(
      req.user.id, reviewId, parentCommentId || null, commentText
    );
    res.status(201).json({ success: true, message: "Comment posted.", commentId });
  } catch (err) {
    handleDbError(err, res);
  }
};

const deleteComment = async (req, res) => {
  const { commentId } = req.body;
  try {
    await commentModel.deleteComment(req.user.id, commentId);
    res.json({ success: true, message: "Comment deleted." });
  } catch (err) {
    handleDbError(err, res);
  }
};

const getComments = async (req, res) => {
  try {
    const comments = await commentModel.getComments(req.params.reviewId);
    res.json({ success: true, comments });
  } catch (err) {
    handleDbError(err, res);
  }
};

module.exports = { createComment, deleteComment, getComments };
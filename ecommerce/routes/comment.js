const express = require("express");
const commentController = require("../controllers/commentController");
const { verifyToken } = require("../middleware/auth");

const router = express.Router();

router.post("/create", verifyToken, commentController.create);
router.get("/retrieve/:reviewId", verifyToken, commentController.retrieveByReview);
router.delete("/delete", verifyToken, commentController.delete);

module.exports = router;

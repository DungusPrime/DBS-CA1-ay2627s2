// Retrieve single product: product details, its reviews, and each review's nested comments.
// All comment rules (who may comment, reply or delete) are enforced by the database functions;
// this page only sends requests and shows the messages that come back.

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function getToken() {
  return localStorage.getItem("token");
}

function authHeaders(extra = {}) {
  return { Authorization: `Bearer ${getToken()}`, ...extra };
}

// Everything shown comes from users or the database, so escape it before using innerHTML
function escapeHtml(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function renderStars(rating) {
  const n = Math.max(0, Math.min(5, Number(rating) || 0));
  return "★".repeat(n) + "☆".repeat(5 - n);
}

function formatDate(value) {
  return new Date(value).toLocaleString();
}

function showMessage(text, type) {
  const el = document.getElementById("message");
  el.textContent = text;
  el.className = `message ${type}`;
}

// Each review has its own message area for comment success/error messages
function showReviewMessage(reviewId, text, type) {
  const el = document.getElementById(`msg-${reviewId}`);
  if (!el) return;
  el.textContent = text;
  el.className = `message review-msg ${type}`;
}

// Reviews from the last product load: reviewId -> review (used for the author check)
const reviewsById = {};
let viewerId = null;

// ---------------------------------------------------------------- page load
document.addEventListener("DOMContentLoaded", () => {
  if (!getToken()) {
    window.location.href = "/auth/login";
    return;
  }
  document.getElementById("navUsername").textContent =
    localStorage.getItem("username") || "User";
  viewerId = Number(localStorage.getItem("memberId"));

  const productId = new URLSearchParams(window.location.search).get("id");
  if (!productId) {
    document.getElementById("productArea").innerHTML = "";
    showMessage("No product selected. Please choose a product from the products page.", "error");
    return;
  }
  loadProduct(productId);
});

async function loadProduct(productId) {
  try {
    const res = await fetch(`/api/product/retrieve/${encodeURIComponent(productId)}`, {
      headers: authHeaders(),
    });

    if (res.status === 401 || res.status === 403) {
      logout();
      return;
    }

    const data = await res.json();
    if (!data.success) {
      document.getElementById("productArea").innerHTML = "";
      showMessage(data.message, "error");
      return;
    }

    renderProduct(data.product);
    renderReviews(data.reviews);
    // Load every review's comment thread
    await Promise.all(data.reviews.map((r) => loadComments(r.reviewId)));
  } catch (err) {
    document.getElementById("productArea").innerHTML = "";
    showMessage("Failed to load the product. Please try again.", "error");
  }
}

// ---------------------------------------------------------------- product
function renderProduct(p) {
  document.title = `${p.name} – HydroMax Shop`;
  document.getElementById("productArea").innerHTML = `
    <div class="table-wrap">
      <table class="product-table">
        <thead>
          <tr>
            <th>Name</th><th>Description</th><th>Unit Price</th><th>Country</th>
            <th>Product Type</th><th>Image</th><th>Manufactured On</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>${escapeHtml(p.name)}</td>
            <td>${escapeHtml(p.description || "No description available.")}</td>
            <td>S$${Number(p.unitPrice).toFixed(2)}</td>
            <td>${escapeHtml(p.country || "N/A")}</td>
            <td>${escapeHtml(p.productType || "N/A")}</td>
            <td id="imageCell"></td>
            <td>${p.manufacturedOn ? escapeHtml(formatDate(p.manufacturedOn)) : "N/A"}</td>
          </tr>
        </tbody>
      </table>
    </div>`;

  // Image with an emoji fallback if the file is missing
  const cell = document.getElementById("imageCell");
  const img = document.createElement("img");
  img.className = "product-img";
  img.alt = p.name;
  img.src = p.imageUrl || "";
  img.onerror = () => {
    cell.innerHTML = '<span class="img-fallback">🍶</span>';
  };
  cell.appendChild(img);
}

// ---------------------------------------------------------------- reviews
function renderReviews(reviews) {
  const card = document.getElementById("reviewsCard");
  const list = document.getElementById("reviewList");
  card.classList.remove("hidden");

  if (reviews.length === 0) {
    list.innerHTML = `<p class="empty-state">No reviews yet for this product.</p>`;
    return;
  }

  list.innerHTML = reviews
    .map((r) => {
      reviewsById[r.reviewId] = r;
      const isAuthor = Number(r.memberId) === viewerId;
      const id = Number(r.reviewId);

      // The review author can't start a comment on their own review (the database enforces
      // this too); they can still reply to other members' comments below.
      const commentForm = isAuthor
        ? `<p class="note">This is your review. You can't comment on it, but you can reply to other members' comments.</p>`
        : `<div class="comment-form">
             <textarea id="newComment-${id}" rows="2" placeholder="Write a comment..."></textarea>
             <button class="btn-primary btn-small" onclick="createComment(${id}, null)">Post comment</button>
           </div>`;

      return `
        <div class="review-item">
          <div class="review-user">Member Username: ${escapeHtml(r.memberUsername)}
            ${isAuthor ? '<span class="you">(you)</span>' : ""}</div>
          <p>Rating: <span class="stars">${renderStars(r.rating)}</span></p>
          <p>Review Text: ${escapeHtml(r.reviewText)}</p>
          <p class="muted">Last Updated: ${escapeHtml(formatDate(r.updatedAt))}</p>

          <div class="comments">
            <div class="comments-title">Comments</div>
            <div id="msg-${id}" class="message review-msg hidden"></div>
            <div id="thread-${id}"><p class="no-comments">Loading comments...</p></div>
            ${commentForm}
          </div>
        </div>`;
    })
    .join("");
}

// ---------------------------------------------------------------- comments
async function loadComments(reviewId) {
  const thread = document.getElementById(`thread-${reviewId}`);
  try {
    const res = await fetch(`/api/comment/retrieve/${encodeURIComponent(reviewId)}`, {
      headers: authHeaders(),
    });

    if (res.status === 401 || res.status === 403) {
      logout();
      return;
    }

    const data = await res.json();
    if (!data.success) {
      thread.innerHTML = "";
      showReviewMessage(reviewId, data.message, "error");
      return;
    }
    renderThread(reviewId, data.comments);
  } catch (err) {
    thread.innerHTML = "";
    showReviewMessage(reviewId, "Could not load comments. Please try again.", "error");
  }
}

// comments arrive in display order with a depth value (1 = top-level, 2 = reply, ...)
function renderThread(reviewId, comments) {
  const thread = document.getElementById(`thread-${reviewId}`);
  if (comments.length === 0) {
    thread.innerHTML = `<p class="no-comments">No comments yet.</p>`;
    return;
  }
  const authorId = Number(reviewsById[reviewId].memberId);
  thread.innerHTML = comments.map((c) => renderComment(c, reviewId, authorId)).join("");
}

function renderComment(c, reviewId, authorId) {
  const indent = Math.min(Number(c.depth) - 1, 6) * 24; // cap so deep threads stay readable

  // A deleted comment with replies stays as a placeholder so the replies keep their place
  if (c.isDeleted) {
    return `
      <div class="comment deleted" style="margin-left:${indent}px">
        <div class="comment-text">[deleted]</div>
      </div>`;
  }

  const id = Number(c.commentId);
  const rid = Number(reviewId);

  // The review author may only reply to other members' comments (the database enforces it too)
  const canReply = !(viewerId === authorId && Number(c.memberId) === viewerId);

  const actions = [
    canReply ? `<button class="link-btn" onclick="toggleReply(${id})">Reply</button>` : "",
    c.isMine ? `<button class="link-btn danger" onclick="deleteComment(${id}, ${rid})">Delete</button>` : "",
  ].join("");

  const replyBox = canReply
    ? `<div class="reply-box hidden" id="replyBox-${id}">
         <textarea id="reply-${id}" rows="2" placeholder="Write a reply..."></textarea>
         <button class="btn-primary btn-small" onclick="createComment(${rid}, ${id})">Post reply</button>
       </div>`
    : "";

  return `
    <div class="comment" style="margin-left:${indent}px">
      <div class="comment-head">
        <strong>${escapeHtml(c.username)}</strong>
        ${c.isMine ? '<span class="you">(you)</span>' : ""}
        <span class="muted">· ${escapeHtml(formatDate(c.createdAt))}</span>
      </div>
      <div class="comment-text">${escapeHtml(c.commentText)}</div>
      <div class="comment-actions">${actions}</div>
      ${replyBox}
    </div>`;
}

function toggleReply(commentId) {
  document.getElementById(`replyBox-${commentId}`).classList.toggle("hidden");
}

// Create a comment (parentCommentId null) or a reply (parentCommentId = the comment replied to)
async function createComment(reviewId, parentCommentId) {
  const textarea = document.getElementById(
    parentCommentId ? `reply-${parentCommentId}` : `newComment-${reviewId}`
  );

  try {
    const res = await fetch("/api/comment/create", {
      method: "POST",
      headers: authHeaders({ "Content-Type": "application/json" }),
      body: JSON.stringify({
        reviewId,
        parentCommentId,
        commentText: textarea.value,
      }),
    });

    if (res.status === 401 || res.status === 403) {
      logout();
      return;
    }

    const data = await res.json();
    if (data.success) {
      await loadComments(reviewId); // redraw this review's thread only
      showReviewMessage(reviewId, data.message, "success");
      const fresh = document.getElementById(`newComment-${reviewId}`);
      if (fresh) fresh.value = "";
    } else {
      showReviewMessage(reviewId, data.message, "error");
    }
  } catch (err) {
    showReviewMessage(reviewId, "Could not reach the server. Please try again.", "error");
  }
}

// Delete one of the member's own comments
async function deleteComment(commentId, reviewId) {
  if (!confirm("Delete this comment?")) return;

  try {
    const res = await fetch("/api/comment/delete", {
      method: "DELETE",
      headers: authHeaders({ "Content-Type": "application/json" }),
      body: JSON.stringify({ commentId }),
    });

    if (res.status === 401 || res.status === 403) {
      logout();
      return;
    }

    const data = await res.json();
    if (data.success) {
      await loadComments(reviewId);
      showReviewMessage(reviewId, data.message, "success");
    } else {
      showReviewMessage(reviewId, data.message, "error");
    }
  } catch (err) {
    showReviewMessage(reviewId, "Could not reach the server. Please try again.", "error");
  }
}

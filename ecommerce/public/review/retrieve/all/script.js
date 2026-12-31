// Show all of the logged-in member's reviews, newest first.

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function showMessage(text, type) {
  const el = document.getElementById("message");
  el.textContent = text;
  el.className = `message ${type}`;
}

// Review text and product names are user/database content, so escape before using innerHTML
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

function goToUpdate(reviewId) {
  localStorage.setItem("selectedReviewId", reviewId);
  window.location.href = "/review/update";
}

function goToDelete(reviewId) {
  localStorage.setItem("selectedReviewId", reviewId);
  window.location.href = "/review/delete";
}

function renderReviews(reviews) {
  const list = document.getElementById("reviewList");

  if (reviews.length === 0) {
    list.innerHTML = `<p class="empty-state">You haven't written any reviews yet.</p>`;
    return;
  }

  list.innerHTML = reviews
    .map(
      (r) => `
      <div class="review-card">
        <h3 class="review-id">Review ID: ${Number(r.reviewId)}</h3>
        <p><span class="label">Product Name:</span> ${escapeHtml(r.productName)}</p>
        <p><span class="label">Rating:</span> <span class="stars">${renderStars(r.rating)}</span></p>
        <p><span class="label">Review Text:</span> ${escapeHtml(r.reviewText)}</p>
        <p class="muted">Last Updated: ${escapeHtml(formatDate(r.updatedAt))}</p>
        <div class="actions">
          <button class="btn-secondary" onclick="goToUpdate(${Number(r.reviewId)})">Update</button>
          <button class="btn-danger" onclick="goToDelete(${Number(r.reviewId)})">Delete</button>
        </div>
      </div>`
    )
    .join("");
}

async function loadReviews(token) {
  try {
    const res = await fetch("/api/review/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });

    if (res.status === 401 || res.status === 403) {
      logout();
      return;
    }

    const data = await res.json();
    if (data.success) {
      renderReviews(data.reviews);
    } else {
      document.getElementById("reviewList").innerHTML = "";
      showMessage(data.message, "error");
    }
  } catch (err) {
    document.getElementById("reviewList").innerHTML = "";
    showMessage("Could not load your reviews. Please try again.", "error");
  }
}

document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  document.getElementById("navUsername").textContent =
    localStorage.getItem("username") || "User";
  loadReviews(token);
});

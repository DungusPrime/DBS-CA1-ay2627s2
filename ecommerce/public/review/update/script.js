// Update the member's own review. Ownership and validation are enforced by update_review.

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function showMessage(text, type) {
  const el = document.getElementById("message");
  el.textContent = text;
  el.className = `message ${type}`;
}

document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  document.getElementById("navUsername").textContent =
    localStorage.getItem("username") || "User";

  // Pre-fill the review chosen on the "My Reviews" page
  const selectedId = localStorage.getItem("selectedReviewId");
  if (selectedId) document.getElementById("reviewId").value = selectedId;

  document.getElementById("updateForm").addEventListener("submit", async (e) => {
    e.preventDefault();
    const submitBtn = document.getElementById("submitBtn");
    submitBtn.disabled = true;

    try {
      const res = await fetch("/api/review/update", {
        method: "PUT",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          reviewId: document.getElementById("reviewId").value,
          rating: document.getElementById("rating").value,
          reviewText: document.getElementById("reviewText").value,
        }),
      });

      if (res.status === 401 || res.status === 403) {
        logout();
        return;
      }

      const data = await res.json();
      if (data.success) {
        showMessage(data.message, "success");
        localStorage.removeItem("selectedReviewId");
        setTimeout(() => (window.location.href = "/review/retrieve/all"), 1200);
      } else {
        showMessage(data.message, "error");
        submitBtn.disabled = false;
      }
    } catch (err) {
      showMessage("Could not reach the server. Please try again.", "error");
      submitBtn.disabled = false;
    }
  });
});

// Delete the member's own review. The delete_review function also removes the
// review's comments (ON DELETE CASCADE) and checks that the review belongs to the member.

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

  const selectedId = localStorage.getItem("selectedReviewId");
  if (selectedId) document.getElementById("reviewId").value = selectedId;

  document.getElementById("deleteForm").addEventListener("submit", async (e) => {
    e.preventDefault();

    if (!confirm("Delete this review and all of its comments? This cannot be undone.")) {
      return;
    }

    const submitBtn = document.getElementById("submitBtn");
    submitBtn.disabled = true;

    try {
      const res = await fetch("/api/review/delete", {
        method: "DELETE",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ reviewId: document.getElementById("reviewId").value }),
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

// Create a new review. All validation is done by the create_review database function;
// this page only sends the values and shows whatever message comes back.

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

  const productIdInput = document.getElementById("productId");
  const title = document.getElementById("pageTitle");

  // Pre-fill the product chosen on the products page
  const selectedId = localStorage.getItem("selectedProductId");
  const selectedName = localStorage.getItem("selectedProductName");
  if (selectedId) productIdInput.value = selectedId;
  if (selectedId && selectedName) title.textContent = `Create Review for ${selectedName}`;

  // If the member types a different product id, the heading no longer applies
  productIdInput.addEventListener("input", () => {
    title.textContent = "Create Review";
  });

  document.getElementById("createForm").addEventListener("submit", async (e) => {
    e.preventDefault();
    const submitBtn = document.getElementById("submitBtn");
    submitBtn.disabled = true;

    try {
      const res = await fetch("/api/review/create", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          productId: productIdInput.value,
          rating: document.getElementById("rating").value,
          reviewText: document.getElementById("reviewText").value,
        }),
      });

      if (res.status === 401 || res.status === 403) {
        logout(); // token missing, invalid or expired
        return;
      }

      const data = await res.json();
      if (data.success) {
        showMessage(data.message, "success");
        localStorage.removeItem("selectedProductId");
        localStorage.removeItem("selectedProductName");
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

document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    loadReviews();
});

async function loadReviews() {
    const token = localStorage.getItem("token");
    const list = document.getElementById("reviewList");

    try {
        const res = await fetch("/api/review/retrieve/all", {
            headers: { Authorization: `Bearer ${token}` },
        });
        const data = await res.json();

        if (!data.success) {
            list.textContent = "";
            showMessage(data.message, "error");
            return;
        }

        if (data.reviews.length === 0) {
            list.innerHTML = `<p>You have not written any reviews yet.</p>`;
            return;
        }

        list.innerHTML = data.reviews.map((r) => `
            <div class="review-card">
                <h3>Review ID: ${r.reviewId}</h3>
                <p><span class="label">Product Name:</span> ${escapeHtml(r.productName)}</p>
                <p><span class="label">Rating:</span> <span class="stars">${"★".repeat(r.rating)}</span></p>
                <p><span class="label">Review Text:</span> ${escapeHtml(r.reviewText)}</p>
                <p><span class="label">Last Updated:</span> ${new Date(r.updatedAt).toLocaleString()}</p>
                <div class="review-actions">
                    <button class="btn" onclick="goToUpdate(${r.reviewId})">Update</button>
                    <button class="btn btn-danger" onclick="goToDelete(${r.reviewId})">Delete</button>
                </div>
            </div>`).join("");

    } catch (err) {
        list.textContent = "";
        showMessage("Failed to load reviews. Please try again.", "error");
    }
}

function goToUpdate(reviewId) {
    localStorage.setItem("selectedReviewId", reviewId);
    window.location.href = "/review/update";
}

function goToDelete(reviewId) {
    localStorage.setItem("selectedReviewId", reviewId);
    window.location.href = "/review/delete";
}

// escape user review text (xss)
function escapeHtml(text) {
    const div = document.createElement("div");
    div.textContent = text;
    return div.innerHTML;
}

function showMessage(msg, type) {
    const el = document.getElementById("message");
    el.textContent = msg;
    el.className = `message ${type}`;
}

function logout() {
    localStorage.clear();
    window.location.href = "/auth/login";
}
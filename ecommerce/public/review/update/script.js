let myReviews = [];

document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    document.getElementById("reviewId").addEventListener("change", showSelectedReview);
    document.getElementById("updateForm").addEventListener("submit", updateReview);

    loadMyReviews();
});

// Fill the dropdown with the member's own reviews
async function loadMyReviews() {
    const token = localStorage.getItem("token");
    const select = document.getElementById("reviewId");

    try {
        const res = await fetch("/api/review/retrieve/all", {
            headers: { Authorization: `Bearer ${token}` },
        });
        const data = await res.json();

        if (!data.success) {
            showMessage(data.message, "error");
            return;
        }

        myReviews = data.reviews;
        if (myReviews.length === 0) {
            select.innerHTML = `<option value="">You have no reviews to update</option>`;
            return;
        }

        select.innerHTML =
            `<option value="">Select a review</option>` +
            myReviews.map((r) =>
                `<option value="${r.reviewId}">Review ${r.reviewId}: ${escapeHtml(r.productName)}</option>`
            ).join("");

        // Pre-select the review chosen on the My Reviews page
        const selectedId = localStorage.getItem("selectedReviewId");
        if (selectedId && myReviews.some((r) => String(r.reviewId) === selectedId)) {
            select.value = selectedId;
        }
        showSelectedReview();
    } catch (err) {
        showMessage("Failed to load your reviews. Please try again.", "error");
    }
}

// Show the selected review's current values and pre-fill the form with them
function showSelectedReview() {
    const id = document.getElementById("reviewId").value;
    const review = myReviews.find((r) => String(r.reviewId) === id);
    const preview = document.getElementById("reviewPreview");
    const title = document.getElementById("pageTitle");

    if (!review) {
        preview.className = "review-preview hidden";
        title.textContent = "Update Review";
        return;
    }

    title.textContent = `Update Review for ${review.productName}`;
    preview.innerHTML = `
        <p><strong>Current review</strong></p>
        <p><span class="label">Product:</span> ${escapeHtml(review.productName)}</p>
        <p><span class="label">Rating:</span> <span class="stars">${"★".repeat(review.rating)}</span></p>
        <p><span class="label">Review Text:</span> ${escapeHtml(review.reviewText)}</p>
        <p><span class="label">Last Updated:</span> ${new Date(review.updatedAt).toLocaleString()}</p>`;
    preview.className = "review-preview";

    document.getElementById("rating").value = review.rating;
    document.getElementById("reviewText").value = review.reviewText;
}

async function updateReview(event) {
    event.preventDefault();
    const token = localStorage.getItem("token");

    const body = {
        reviewId: document.getElementById("reviewId").value,
        rating: document.getElementById("rating").value,
        reviewText: document.getElementById("reviewText").value,
    };

    try {
        const res = await fetch("/api/review/update", {
            method: "PUT",
            headers: {
                "Content-Type": "application/json",
                Authorization: `Bearer ${token}`,
            },
            body: JSON.stringify(body),
        });
        const data = await res.json();

        if (data.success) {
            showMessage("Review updated. Returning to My Reviews...", "success");
            localStorage.removeItem("selectedReviewId");
            setTimeout(() => (window.location.href = "/review/retrieve/all"), 1500);
        } else {
            showMessage(data.message, "error"); // validation message from update_review
        }
    } catch (err) {
        showMessage("Failed to update review. Please try again.", "error");
    }
}

// Escape user input to prevent xss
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
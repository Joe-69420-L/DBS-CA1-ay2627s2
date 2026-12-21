document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    // get product id if redirected from "review this product"
    document.getElementById("productId").addEventListener("change", updateTitle);
    document.getElementById("reviewForm").addEventListener("submit", createReview);

    loadReviewableProducts();
});

// fill the dropdown with products from the member's completed orders not yet reviewed
async function loadReviewableProducts() {
    const token = localStorage.getItem("token");
    const select = document.getElementById("productId");

    try {
        const res = await fetch("/api/review/reviewable", {
            headers: { Authorization: `Bearer ${token}` },
        });
        const data = await res.json();

        if (!data.success) {
            showMessage(data.message, "error");
            return;
        }

        if (data.products.length === 0) {
            select.innerHTML = `<option value="">No products available to review</option>`;
            showMessage("You have no products left to review. Products become reviewable once their order is COMPLETED.", "error");
            return;
        }

        select.innerHTML =
            `<option value="">Select a product</option>` +
            data.products.map((p) =>
                `<option value="${p.productId}">${escapeHtml(p.productName)} (ID ${p.productId})</option>`
            ).join("");

        // Pre-select the product chosen on the products page ("Write a Review" button)
        const selectedId = localStorage.getItem("selectedProductId");
        const selectedName = localStorage.getItem("selectedProductName");
        if (selectedId) {
            if (data.products.some((p) => String(p.productId) === selectedId)) {
                select.value = selectedId;
            } else {
                showMessage(`${selectedName || "That product"} can't be reviewed: it is not in your completed orders, or you have already reviewed it.`, "error");
            }
            localStorage.removeItem("selectedProductId");
            localStorage.removeItem("selectedProductName");
        }
        updateTitle();
    } catch (err) {
        showMessage("Failed to load your products. Please try again.", "error");
    }
}

function updateTitle() {
    const select = document.getElementById("productId");
    const title = document.getElementById("pageTitle");
    if (select.value) {
        // Option text is "Name (ID x)", so strip the id part for the header
        const name = select.options[select.selectedIndex].text.replace(/ \(ID \d+\)$/, "");
        title.textContent = `Create Review for ${name}`;
    } else {
        title.textContent = "Create Review";
    }
}

async function createReview(event) {
    event.preventDefault();
    const token = localStorage.getItem("token");

    const body = {
        productId: document.getElementById("productId").value,
        rating: document.getElementById("rating").value,
        reviewText: document.getElementById("reviewText").value,
    };

    try {
        const res = await fetch("/api/review/create", {
            method: "POST",
            headers: {
                "Content-Type": "application/json",
                Authorization: `Bearer ${token}`,
            },
            body: JSON.stringify(body),
        });
        const data = await res.json();

        if (data.success) {
            showMessage(`Review created (Review ID: ${data.reviewId}).`, "success");
            document.getElementById("reviewForm").reset();
            loadReviewableProducts(); // the reviewed product drops off the list
        } else {
            showMessage(data.message, "error"); // validation message from create_review
        }
    } catch (err) {
        showMessage("Failed to create review. Please try again.", "error");
    }
}

// Product names come from the database, so escape them before putting them into HTML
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
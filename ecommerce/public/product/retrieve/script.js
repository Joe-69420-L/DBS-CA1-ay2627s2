let allProducts = [];

document.addEventListener("DOMContentLoaded", () => {
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;

  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  loadProducts();
});


// Reviews & comments (shown in a modal for one product)
let currentProductId = null;

// Open the modal for a product: load its reviews, then each review's comments
async function openReviews(productId) {
  currentProductId = productId;
  document.getElementById("reviewsModal").classList.remove("hidden");
  document.getElementById("reviewsContainer").textContent = "Loading reviews...";
  await loadReviews();
}

function closeReviews(event) {
  // Close on the X button, or a click on the dark background (not inside the box)
  if (event && event.target.id !== "reviewsModal") return;
  document.getElementById("reviewsModal").classList.add("hidden");
  document.getElementById("modalMessage").className = "message hidden";
  currentProductId = null;
}

async function loadReviews() {
  const token = localStorage.getItem("token");
  const container = document.getElementById("reviewsContainer");

  try {
    const res = await fetch(`/api/product/retrieve/${currentProductId}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    const data = await res.json();
    if (!data.success) {
      container.textContent = "";
      showModalMessage(data.message, "error");
      return;
    }

    document.getElementById("modalTitle").textContent = `Reviews for ${data.product.name}`;

    if (data.reviews.length === 0) {
      container.innerHTML = `<p class="no-reviews">No reviews yet for this product.</p>`;
      return;
    }

    // Fetch the comments of every review at the same time
    const commentLists = await Promise.all(
      data.reviews.map((r) =>
        fetch(`/api/comment/retrieve/${r.id}`, {
          headers: { Authorization: `Bearer ${token}` },
        }).then((res) => res.json())
      )
    );

    container.innerHTML = data.reviews
      .map((review, i) => renderReview(review, commentLists[i].comments || []))
      .join("");
  } catch (err) {
    container.textContent = "";
    showModalMessage("Failed to load reviews. Please try again.", "error");
  }
}

function renderReview(review, comments) {
  const me = localStorage.getItem("username");
  const isMyReview = review.memberUsername === me;

  // The review's author can only reply to comments, not post a top-level comment
  const commentBox = isMyReview
    ? `<p class="comment-note">This is your review. You can reply to comments below.</p>`
    : `<div class="comment-form">
         <textarea id="commentText-${review.id}" placeholder="Write a comment..."></textarea>
         <button class="btn-small" onclick="window.createComment(${review.id})">Post Comment</button>
       </div>`;

  const tree = buildCommentTree(comments);

  return `
    <div class="review-item">
      <div class="review-top">
        <strong>${escapeHtml(review.memberUsername)}</strong>
        <span class="review-stars">${"★".repeat(review.rating)}${"☆".repeat(5 - review.rating)}</span>
      </div>
      <p class="review-text">${escapeHtml(review.reviewText)}</p>
      <p class="review-date">Last updated: ${new Date(review.updatedAt).toLocaleString()}</p>

      <div class="comments">
        <h4>Comments (${comments.filter((c) => !c.isDeleted).length})</h4>
        ${tree.length ? tree.map((c) => renderComment(c, review.id)).join("") : `<p class="no-comments">No comments yet.</p>`}
        ${commentBox}
      </div>
    </div>`;
}

// get_comments returns a flat list, nest each comment under its parent
function buildCommentTree(comments) {
  const byId = {};
  comments.forEach((c) => (byId[c.commentId] = { ...c, replies: [] }));

  const roots = [];
  comments.forEach((c) => {
    if (c.parentCommentId && byId[c.parentCommentId]) {
      byId[c.parentCommentId].replies.push(byId[c.commentId]);
    } else {
      roots.push(byId[c.commentId]);
    }
  });
  return roots;
}

// buttons call window.createComment(...) because inside an onclick="" attribute,
// a plain createComment(...) would run the browser's built-in document.createComment instead.

// Renders one comment and, recursively, all of its replies
function renderComment(comment, reviewId) {
  const me = localStorage.getItem("username");

  const body = comment.isDeleted
    ? `<p class="comment-deleted">[This comment has been deleted]</p>`
    : `<div class="comment-meta">
         <strong>${escapeHtml(comment.memberUsername)}</strong>
         <span>${new Date(comment.createdAt).toLocaleString()}</span>
       </div>
       <p class="comment-text">${escapeHtml(comment.commentText)}</p>
       <div class="comment-actions">
         <button class="link-btn" onclick="toggleReply(${comment.commentId})">Reply</button>
         ${comment.memberUsername === me
           ? `<button class="link-btn danger" onclick="deleteComment(${comment.commentId})">Delete</button>`
           : ""}
       </div>
       <div id="replyForm-${comment.commentId}" class="comment-form hidden">
         <textarea id="replyText-${comment.commentId}" placeholder="Write a reply..."></textarea>
         <button class="btn-small" onclick="window.createComment(${reviewId}, ${comment.commentId})">Post Reply</button>
       </div>`;

  return `
    <div class="comment">
      ${body}
      ${comment.replies.length
        ? `<div class="comment-replies">${comment.replies.map((r) => renderComment(r, reviewId)).join("")}</div>`
        : ""}
    </div>`;
}

function toggleReply(commentId) {
  document.getElementById(`replyForm-${commentId}`).classList.toggle("hidden");
}

// =============================================================
// Create a comment, (parentCommentId given = a reply)
// 1. Read the review ID and comment text from the form
// 2. Send a POST request to /api/comment/create
// 3. Display a success or error message
// =============================================================
async function createComment(reviewId, parentCommentId = null) {
  const token = localStorage.getItem("token");
  const textId = parentCommentId ? `replyText-${parentCommentId}` : `commentText-${reviewId}`;
  const commentText = document.getElementById(textId).value;

  try {
    const res = await fetch("/api/comment/create", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({ reviewId, parentCommentId, commentText }),
    });
    const data = await res.json();

    if (data.success) {
      await loadReviews(); // re-draw so the new comment appears in place
      showModalMessage(parentCommentId ? "Reply posted." : "Comment posted.", "success");
    } else {
      showModalMessage(data.message, "error"); // validation message from create_comment
    }
  } catch (err) {
    showModalMessage("Failed to post comment. Please try again.", "error");
  }
}

// =============================================================
// Delete a comment
// 1. Read the comment ID from the form
// 2. Send a DELETE request to /api/comment/delete
// 3. Display a success or error message
// =============================================================
async function deleteComment(commentId) {
  const token = localStorage.getItem("token");

  try {
    const res = await fetch("/api/comment/delete", {
      method: "DELETE",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({ commentId }),
    });
    const data = await res.json();

    if (data.success) {
      await loadReviews();
      showModalMessage("Comment deleted.", "success");
    } else {
      showModalMessage(data.message, "error"); // validation message from delete_comment
    }
  } catch (err) {
    showModalMessage("Failed to delete comment. Please try again.", "error");
  }
}

function showModalMessage(msg, type) {
  const el = document.getElementById("modalMessage");
  el.textContent = msg;
  el.className = `message ${type}`;
}


// Reviews and comments are typed by users, so escape them before putting them into HTML (prevents XSS)
function escapeHtml(text) {
  const div = document.createElement("div");
  div.textContent = text;
  return div.innerHTML;
}

async function loadProducts() {
  const token = localStorage.getItem("token");
  try {
    const res = await fetch("/api/product/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });
    const data = await res.json();
    if (data.success) {
      allProducts = data.products;
      renderProducts(allProducts);
    } else {
      showError(data.message);
    }
  } catch (err) {
    showError("Failed to load products. Please try again.");
  }
}

function renderProducts(products) {
  const grid = document.getElementById("productGrid");
  const countEl = document.getElementById("productCount");

  countEl.textContent = `Showing ${products.length} product${products.length !== 1 ? "s" : ""}`;

  if (products.length === 0) {
    grid.innerHTML = `
      <div class="no-results">
        <div class="no-results-icon">🔍</div>
        <h3>No products found</h3>
        <p>Try adjusting your search or filter.</p>
      </div>`;
    return;
  }

  grid.innerHTML = products.map((p) => {
    const stockClass = p.stockQuantity === 0 ? "out" : p.stockQuantity < 20 ? "low" : "";
    const stockLabel = p.stockQuantity === 0 ? "Out of Stock" : `${p.stockQuantity} in stock`;
    return `
      <div class="product-card">
        <div class="product-image-wrapper">
          <div class="product-image-placeholder">🍶</div>
          <span class="product-type-badge">${p.productType || "Bottle"}</span>
        </div>
        <div class="product-body">
          <div class="product-name">${p.name}</div>
          <div class="product-description">${p.description || "No description available."}</div>
          <div class="product-country">🌏 Made in ${p.country || "N/A"}</div>
          <div class="product-meta">
            <span class="product-price">S$${parseFloat(p.unitPrice).toFixed(2)}</span>
            <span class="product-stock ${stockClass}">${stockLabel}</span>
          </div>
          <button class="btn-review" onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">
            ✍️ Write a Review
          </button>
          <button class="btn-view-reviews" onclick="openReviews(${p.id})">
            💬 View Reviews
          </button>
        </div>
      </div>`;
  }).join("");
}

function filterProducts() {
  const search = document.getElementById("searchInput").value.toLowerCase();
  const category = document.getElementById("categoryFilter").value;
  const sort = document.getElementById("sortFilter").value;

  let filtered = allProducts.filter((p) => {
    const matchSearch =
      p.name.toLowerCase().includes(search) ||
      (p.description && p.description.toLowerCase().includes(search));
    const matchCategory = !category || p.productType === category;
    return matchSearch && matchCategory;
  });

  if (sort === "price-asc") filtered.sort((a, b) => a.unitPrice - b.unitPrice);
  else if (sort === "price-desc") filtered.sort((a, b) => b.unitPrice - a.unitPrice);
  else if (sort === "name-asc") filtered.sort((a, b) => a.name.localeCompare(b.name));

  renderProducts(filtered);
}

function goToReview(productId, productName) {
  localStorage.setItem("selectedProductId", productId);
  localStorage.setItem("selectedProductName", decodeURIComponent(productName));
  window.location.href = "/review/create";
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}
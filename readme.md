# HydroMax Shop


An online shop (Node.js + Express + PostgreSQL) extended with product reviews, nested comments and an admin sales order dashboard. All business rules and validation live in PostgreSQL stored procedures and functions.

---

## Features added

### Reviews (member)
- Write a review for a product from one of your completed orders (rating 1–5 and text).
  The product dropdown only lists products you can still review.
- View all your reviews (product, star rating, text, last updated).
- Update or delete your own reviews. Deleting a review also deletes its comments.

### Comments (member)
- On the Products page, View Reviews shows each product's reviews with their comments as a nested thread.
- Comment on other members' reviews, and reply to any comment (replies can be nested to any depth).
- A review's author cannot post a top-level comment on their own review, but can reply to comments on it.
- Delete your own comments. Deletion is a soft delete: the comment shows as "[This comment has been deleted]" and replies under it are kept.

### Sales Order Summary dashboard (admin)
- Filter by date range, product category, gender, order status and age group.
- Group By product, category, customer, gender, age group or month to see totals
  (orders, customers, units sold, revenue, average order value, latest order).
- Sort by date, amount, customer, status, number of orders or units sold.
- Stat cards (total orders, revenue, customers, average order value) and Export CSV.

---

## Prerequisites
- **Node.js** 18 or later
- **PostgreSQL 14 or later** (stored procedures with `OUT` parameters need v14+)
- **pgAdmin 4** (or `psql`)

## Setup

1. **Clone the repository** and install dependencies:
   ```bash
   git clone <URL>
   cd <repository folder>
   npm install
   ```

2. **Create the database.** In pgAdmin, create a database named `ecommerce` and restore `ecommerce_restore.sql` into it.

3. **Add the new tables, procedures and functions.** Open a Query Tool on `ecommerce` and run
   these files **in this order**:
   1. `sql/create_review_comment_tables.sql` – `review` and `review_comment` tables
   2. `sql/review_procedures.sql` – review procedures and functions
   3. `sql/comment_procedures.sql` – comment procedures and function
   4. `sql/sale_order_summary.sql` – dashboard functions

   `functions_&_stored_procedures.sql` in the repository root is a pgAdmin export of the
   final schema, including all of the above.

4. **Configure the environment.** Copy `.env.example` to `.env` and fill in your PostgreSQL
   username and password:
   ```
   PORT=3000
   DB_HOST=localhost
   DB_PORT=5432
   DB_USER=your_pg_username
   DB_PASSWORD=your_pg_password
   DB_NAME=ecommerce
   JWT_SECRET=any-long-random-string
   JWT_EXPIRES_IN=1h
   ```

5. **Start the app:**
   ```bash
   npm run dev
   ```
   Then open <http://localhost:3000>.

## Demo accounts
| Role   | Username    | Password     |
|--------|-------------|--------------|
| Admin  | `admin`     | `Password1!` |
| Member | `johnsmith` | `Password1!` |
| Member | `janetaylor` | `Password1!` |

To try comments, log in as a second member (any other member account) in a private window.

> **Note:** the sample orders are dated **January to May 2025**. The dashboard defaults to the
> last 6 months, so set the date range to 2025 to see data
> (e.g. 01/01/2025 – 10/01/2025).

---

## Pages
| URL | Who | Purpose |
|-----|-----|---------|
| `/product/retrieve` | Member | Products, View Reviews |
| `/review/create` | Member | Write a review |
| `/review/retrieve/all` | Member | My reviews |
| `/review/update` | Member | Update a review |
| `/review/delete` | Member | Delete a review |
| `/admin/dashboard/salesOrderSummary` | Admin | Sales order summary dashboard |

## API endpoints
All require `Authorization: Bearer <token>` (from `POST /api/auth/login`).

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST   | `/api/review/create` | Create a review `{ productId, rating, reviewText }` |
| GET    | `/api/review/retrieve/all` | Logged-in member's reviews |
| GET    | `/api/review/reviewable` | Products the member can still review |
| PUT    | `/api/review/update` | Update a review `{ reviewId, rating, reviewText }` |
| DELETE | `/api/review/delete` | Delete a review `{ reviewId }` |
| POST   | `/api/comment/create` | Comment or reply `{ reviewId, parentCommentId?, commentText }` |
| GET    | `/api/comment/retrieve/:reviewId` | Comments on a review (flat list with `parentCommentId`) |
| DELETE | `/api/comment/delete` | Soft-delete a comment `{ commentId }` |
| GET    | `/api/admin/dashboard/salesOrderSummary` | **Admin only.** Query params: `startDate`, `endDate`, `productType`, `gender`, `status`, `ageGroup`, `groupBy`, `sortBy` |

## Database objects added
| Type | Name | Purpose |
|------|------|---------|
| Table | `review` | One review per member per product (rating 1–5) |
| Table | `review_comment` | Comments; self-referencing `parent_comment_id` for replies; `deleted_at` for soft delete |
| Procedure | `create_review`, `update_review`, `delete_review` | Modify reviews, with validation and ownership checks |
| Procedure | `create_comment`, `delete_comment` | Modify comments, with validation and ownership checks |
| Function | `get_reviews`, `get_reviewable_products` | Retrieve a member's reviews / reviewable products |
| Function | `get_comments` | Retrieve a review's comments |
| Function | `get_sale_order_summary`, `get_age_group` | Dashboard data: filtering, grouping, sorting |

Procedures (`CALL`) are used for operations that modify data, and functions (`SELECT`) for retrieving data. Validation errors are raised with `RAISE EXCEPTION` and shown in the app.

## Project structure
```
sql/            SQL scripts for the new tables, procedures and functions
models/         Database calls (CALL procedures / SELECT functions)
controllers/    Request handling and error responses
routes/         Express routes (verifyToken / verifyAdmin middleware)
public/         HTML, CSS and JavaScript for each page
functions_&_stored_procedures.sql   pgAdmin export of the final schema
```
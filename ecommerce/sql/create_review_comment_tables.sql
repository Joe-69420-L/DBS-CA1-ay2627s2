-- create_review_comment_tables.sql
-- Adds the Review and Comment tables to the ecommerce database.


-- makes the script re-runnable. Remove if  real test data that want to keep.
DROP TABLE IF EXISTS review_comment CASCADE;
DROP TABLE IF EXISTS review CASCADE;

-- REVIEW: one review per member per product
CREATE TABLE review (
    id           SERIAL PRIMARY KEY,
    member_id    INT       NOT NULL REFERENCES member(id)  ON DELETE CASCADE,
    product_id   INT       NOT NULL REFERENCES product(id) ON DELETE CASCADE,
    rating       SMALLINT  NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text  TEXT      NOT NULL CHECK (length(trim(review_text)) > 0),
    created_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    -- A member may order a product many times, but reviews it once
    CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id)
);

-- REVIEW_COMMENT: comments on a review, with nested replies
--   parent_comment_id IS NULL      -> top-level comment
--   parent_comment_id IS NOT NULL  -> reply to another comment
CREATE TABLE review_comment (
    id                 SERIAL PRIMARY KEY,
    review_id          INT       NOT NULL REFERENCES review(id) ON DELETE CASCADE,
    member_id          INT       NOT NULL REFERENCES member(id) ON DELETE CASCADE,
    parent_comment_id  INT       NULL,
    comment_text       TEXT      NOT NULL CHECK (length(trim(comment_text)) > 0),
    created_at         TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    deleted_at         TIMESTAMP NULL,   -- soft delete: keeps reply threads intact

    -- Needed so the composite FK below can reference (id, review_id)
    CONSTRAINT uq_comment_id_review UNIQUE (id, review_id),

    -- A reply's parent must belong to the SAME review
    CONSTRAINT fk_comment_parent_same_review
        FOREIGN KEY (parent_comment_id, review_id)
        REFERENCES review_comment(id, review_id)
        ON DELETE CASCADE,

    CONSTRAINT chk_comment_not_own_parent
        CHECK (parent_comment_id IS NULL OR parent_comment_id <> id)
);

-- Indexes for the common lookups
CREATE INDEX idx_review_product      ON review(product_id);
CREATE INDEX idx_review_member       ON review(member_id);
CREATE INDEX idx_comment_review      ON review_comment(review_id);
CREATE INDEX idx_comment_parent      ON review_comment(parent_comment_id);
CREATE INDEX idx_comment_member      ON review_comment(member_id);
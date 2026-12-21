-- Procedures (CALL), modify data: create_review, update_review, delete_review
-- Function (SELECT), retrieve data: get_reviews
-- RAISE EXCEPTION sends the validation message to the app.


-- create_review
CREATE OR REPLACE PROCEDURE create_review(
    IN  p_member_id   INT,
    IN  p_product_id  INT,
    IN  p_rating      INT,
    IN  p_review_text TEXT,
    OUT p_review_id   INT
)
AS $$
BEGIN
    -- Member doesn't exist
    IF NOT EXISTS (SELECT 1 FROM member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;
    
    -- Product doesn't exist
    IF NOT EXISTS (SELECT 1 FROM product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product not found.';
    END IF;
    
    -- Rating out of range (1-5)
    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5.';
    END IF;

    -- Review is empty
    IF p_review_text IS NULL OR trim(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    -- Only products from the member's COMPLETED orders
    IF p_product_id NOT IN (
        SELECT soi.product_id
        FROM sale_order so
        JOIN sale_order_item soi ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION 'You can only review products from your completed orders.';
    END IF;

    -- Blocks creating new review when already have an existing review
    IF EXISTS (SELECT 1 FROM review WHERE member_id = p_member_id AND product_id = p_product_id) THEN
        RAISE EXCEPTION 'You have already reviewed this product. Please update your existing review instead.';
    END IF;

    INSERT INTO review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, trim(p_review_text))
    RETURNING id INTO p_review_id;

    RAISE NOTICE 'Review % created.', p_review_id;
END;
$$
LANGUAGE plpgsql;


-- update_review: only the author can update; refreshes updated_at
CREATE OR REPLACE PROCEDURE update_review(
    IN p_member_id   INT,
    IN p_review_id   INT,
    IN p_rating      INT,
    IN p_review_text TEXT
)
AS $$
DECLARE
    v_owner_id INT;
BEGIN
    SELECT member_id INTO v_owner_id FROM review WHERE id = p_review_id;

    -- Review not there
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- Review belongs to another member
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews.';
    END IF;

    -- Rating out of range (1-5)
    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5.';
    END IF;

    -- Review is empty
    IF p_review_text IS NULL OR trim(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    UPDATE review
    SET rating      = p_rating,
        review_text = trim(p_review_text),
        updated_at  = CURRENT_TIMESTAMP
    WHERE id = p_review_id;

    RAISE NOTICE 'Review % updated.', p_review_id;
END;
$$
LANGUAGE plpgsql;


-- delete_review: only the author can delete;
-- its comments are removed by ON DELETE CASCADE
CREATE OR REPLACE PROCEDURE delete_review(
    IN p_member_id INT,
    IN p_review_id INT
)
AS $$
DECLARE
    v_owner_id INT;
BEGIN
    SELECT member_id INTO v_owner_id FROM review WHERE id = p_review_id;

    -- Can't find review
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- Review belongs to another member
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews.';
    END IF;

    DELETE FROM review WHERE id = p_review_id;

    RAISE NOTICE 'Review % and its comments deleted.', p_review_id;
END;
$$
LANGUAGE plpgsql;

-- get_reviews (FUNCTION): all reviews from one member, newest first
CREATE OR REPLACE FUNCTION get_reviews(p_member_id INT)
RETURNS TABLE (
    review_id    INT,
    product_id   INT,
    product_name VARCHAR,
    rating       SMALLINT,
    review_text  TEXT,
    created_at   TIMESTAMP,
    updated_at   TIMESTAMP
)
AS $$
BEGIN

    -- Can't find member
    IF NOT EXISTS (SELECT 1 FROM member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;

    RETURN QUERY
    SELECT r.id, r.product_id, p.name, r.rating, r.review_text, r.created_at, r.updated_at
    FROM review r
    JOIN product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC;
END;
$$
LANGUAGE plpgsql;


-- get_reviewable_products (FUNCTION): products the member can still review
-- gets products from their completed orders that they have not reviewed yet
CREATE OR REPLACE FUNCTION get_reviewable_products(p_member_id INT)
RETURNS TABLE (
    product_id   INT,
    product_name VARCHAR
)
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;

    RETURN QUERY
    SELECT DISTINCT p.id, p.name
    FROM sale_order so
    JOIN sale_order_item soi ON soi.sale_order_id = so.id
    JOIN product p ON p.id = soi.product_id
    WHERE so.member_id = p_member_id
      AND so.status = 'COMPLETED'
      AND p.id NOT IN (SELECT r.product_id FROM review r WHERE r.member_id = p_member_id)
    ORDER BY p.name;
END;
$$
LANGUAGE plpgsql;
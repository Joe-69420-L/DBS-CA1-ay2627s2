-- Procedures (CALL), modify data: create_comment, delete_comment
-- Function (SELECT), retrieve data: get_comments
-- RAISE EXCEPTION sends the validation message to the app.


-- create_comment: top-level comment (p_parent_comment_id NULL) or a reply
CREATE OR REPLACE PROCEDURE create_comment(
    IN  p_member_id         INT,
    IN  p_review_id         INT,
    IN  p_parent_comment_id INT,
    IN  p_comment_text      TEXT,
    OUT p_comment_id        INT
)
AS $$
DECLARE
    v_review_author_id  INT;
    v_parent_review_id  INT;
    v_parent_deleted_at TIMESTAMP;
BEGIN
    -- Member doesn't exist
    IF NOT EXISTS (SELECT 1 FROM member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;

    -- Review doesn't exist (FOUND is set by SELECT INTO)
    SELECT member_id INTO v_review_author_id FROM review WHERE id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- Comment is empty
    IF p_comment_text IS NULL OR trim(p_comment_text) = '' THEN
        RAISE EXCEPTION 'Comment cannot be empty.';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- Top-level comment: the review's author cannot comment on their own review
        IF v_review_author_id = p_member_id THEN
            RAISE EXCEPTION 'You cannot comment on your own review. You can reply to other members'' comments instead.';
        END IF;
    ELSE
        -- Reply: the comment being replied to must exist
        SELECT review_id, deleted_at INTO v_parent_review_id, v_parent_deleted_at
        FROM review_comment WHERE id = p_parent_comment_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'The comment you are replying to was not found.';
        END IF;

        -- Reply must be on the same review as the comment it replies to
        IF v_parent_review_id <> p_review_id THEN
            RAISE EXCEPTION 'A reply must be on the same review as the comment it replies to.';
        END IF;

        -- Cannot reply to a deleted comment
        IF v_parent_deleted_at IS NOT NULL THEN
            RAISE EXCEPTION 'You cannot reply to a deleted comment.';
        END IF;
    END IF;

    INSERT INTO review_comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, trim(p_comment_text))
    RETURNING id INTO p_comment_id;

    RAISE NOTICE 'Comment % created.', p_comment_id;
END;
$$
LANGUAGE plpgsql;


-- delete_comment: only the author can delete.
-- Soft delete: the row stays (marked by deleted_at) so replies under it are kept.
CREATE OR REPLACE PROCEDURE delete_comment(
    IN p_member_id  INT,
    IN p_comment_id INT
)
AS $$
DECLARE
    v_owner_id   INT;
    v_deleted_at TIMESTAMP;
BEGIN
    SELECT member_id, deleted_at INTO v_owner_id, v_deleted_at
    FROM review_comment WHERE id = p_comment_id;

    -- Comment doesn't exist
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found.';
    END IF;

    -- Comment belongs to another member
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    -- Already deleted
    IF v_deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'This comment has already been deleted.';
    END IF;

    UPDATE review_comment
    SET deleted_at = CURRENT_TIMESTAMP
    WHERE id = p_comment_id;

    RAISE NOTICE 'Comment % deleted.', p_comment_id;
END;
$$
LANGUAGE plpgsql;


-- get_comments (FUNCTION): all comments on one review, oldest first.
-- Returned as a flat list; parent_comment_id lets the page nest the replies.
-- Deleted comments are kept as placeholders with their text and author hidden.
CREATE OR REPLACE FUNCTION get_comments(p_review_id INT)
RETURNS TABLE (
    comment_id        INT,
    review_id         INT,
    parent_comment_id INT,
    member_id         INT,
    member_username   VARCHAR,
    comment_text      TEXT,
    created_at        TIMESTAMP,
    is_deleted        BOOLEAN
)
AS $$
BEGIN
    -- Review doesn't exist
    IF NOT EXISTS (SELECT 1 FROM review r WHERE r.id = p_review_id) THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    RETURN QUERY
    SELECT c.id,
           c.review_id,
           c.parent_comment_id,
           c.member_id,
           CASE WHEN c.deleted_at IS NULL THEN m.username ELSE NULL END,
           CASE WHEN c.deleted_at IS NULL THEN c.comment_text ELSE NULL END,
           c.created_at,
           (c.deleted_at IS NOT NULL)
    FROM review_comment c
    JOIN member m ON m.id = c.member_id
    WHERE c.review_id = p_review_id
    ORDER BY c.created_at, c.id;
END;
$$
LANGUAGE plpgsql;
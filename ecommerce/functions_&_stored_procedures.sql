--
-- PostgreSQL database dump
--

\restrict 58VMTMqAjXOT6zpwIeTl2WC6ZWz6hysfLcQMzaNvhRtTgAwx2yQs0obvcC5RJ97

-- Dumped from database version 18.4
-- Dumped by pg_dump version 18.4

-- Started on 2026-12-29 19:10:52

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 249 (class 1255 OID 123859)
-- Name: create_comment(integer, integer, integer, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.create_comment(IN p_member_id integer, IN p_review_id integer, IN p_parent_comment_id integer, IN p_comment_text text, OUT p_comment_id integer)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 244 (class 1255 OID 123854)
-- Name: create_review(integer, integer, integer, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.create_review(IN p_member_id integer, IN p_product_id integer, IN p_rating integer, IN p_review_text text, OUT p_review_id integer)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 250 (class 1255 OID 123860)
-- Name: delete_comment(integer, integer); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.delete_comment(IN p_member_id integer, IN p_comment_id integer)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 246 (class 1255 OID 123856)
-- Name: delete_review(integer, integer); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.delete_review(IN p_member_id integer, IN p_review_id integer)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 252 (class 1255 OID 123862)
-- Name: get_age_group(date); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_age_group(p_dob date) RETURNS text
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_age INT;
BEGIN
    v_age := EXTRACT(YEAR FROM AGE(CURRENT_DATE, p_dob));

    IF v_age < 18 THEN
        RETURN 'Under 18';
    ELSIF v_age < 25 THEN
        RETURN '18-24';
    ELSIF v_age < 35 THEN
        RETURN '25-34';
    ELSIF v_age < 45 THEN
        RETURN '35-44';
    ELSIF v_age < 55 THEN
        RETURN '45-54';
    ELSE
        RETURN '55+';
    END IF;
END;
$$;


--
-- TOC entry 251 (class 1255 OID 123861)
-- Name: get_comments(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_comments(p_review_id integer) RETURNS TABLE(comment_id integer, review_id integer, parent_comment_id integer, member_id integer, member_username character varying, comment_text text, created_at timestamp without time zone, is_deleted boolean)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 248 (class 1255 OID 123858)
-- Name: get_reviewable_products(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviewable_products(p_member_id integer) RETURNS TABLE(product_id integer, product_name character varying)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 247 (class 1255 OID 123857)
-- Name: get_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviews(p_member_id integer) RETURNS TABLE(review_id integer, product_id integer, product_name character varying, rating smallint, review_text text, created_at timestamp without time zone, updated_at timestamp without time zone)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 253 (class 1255 OID 123863)
-- Name: get_sale_order_summary(date, date, character varying, character varying, character varying, character varying, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_summary(p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_product_type character varying DEFAULT NULL::character varying, p_gender character varying DEFAULT NULL::character varying, p_status character varying DEFAULT NULL::character varying, p_age_group character varying DEFAULT NULL::character varying, p_group_by character varying DEFAULT 'none'::character varying, p_sort_by character varying DEFAULT 'order_date'::character varying) RETURNS TABLE(order_id integer, order_date timestamp without time zone, customer_name character varying, gender character, age_group text, product_name character varying, category character varying, quantity numeric, unit_price numeric, total_amount numeric, status character varying, group_name text, total_orders bigint, total_customers bigint, total_quantity numeric, total_revenue numeric, avg_order_value numeric, latest_order_date timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
    -- Treat empty strings from the app as "no filter"
    p_product_type := NULLIF(trim(p_product_type), '');
    p_gender       := NULLIF(trim(p_gender), '');
    p_status       := NULLIF(trim(p_status), '');
    p_age_group    := NULLIF(trim(p_age_group), '');
    p_group_by     := COALESCE(NULLIF(trim(p_group_by), ''), 'none');
    p_sort_by      := COALESCE(NULLIF(trim(p_sort_by), ''), 'order_date');

    -- Validate the inputs
    IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;

    IF p_gender IS NOT NULL AND p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Invalid gender filter.';
    END IF;

    IF p_status IS NOT NULL AND p_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Invalid order status filter.';
    END IF;

    IF p_age_group IS NOT NULL AND p_age_group NOT IN ('Under 18', '18-24', '25-34', '35-44', '45-54', '55+') THEN
        RAISE EXCEPTION 'Invalid age group filter.';
    END IF;

    IF p_group_by NOT IN ('none', 'product', 'category', 'member', 'gender', 'age_group', 'month') THEN
        RAISE EXCEPTION 'Invalid group by option.';
    END IF;

    -- Detail view: one row per order item
    IF p_group_by = 'none' THEN
        IF p_sort_by NOT IN ('order_date', 'total_amount', 'customer_name', 'status') THEN
            RAISE EXCEPTION 'Invalid sort option for the detail view.';
        END IF;

        RETURN QUERY
        SELECT so.id, so.order_datetime, m.username, m.gender, get_age_group(m.dob),
               p.name, p.product_type, soi.quantity, p.unit_price,
               soi.quantity * p.unit_price, so.status,
               NULL::TEXT, NULL::BIGINT, NULL::BIGINT,
               NULL::NUMERIC, NULL::NUMERIC, NULL::NUMERIC, NULL::TIMESTAMP
        FROM sale_order so
        JOIN member m           ON m.id = so.member_id
        JOIN sale_order_item soi ON soi.sale_order_id = so.id
        JOIN product p          ON p.id = soi.product_id
        WHERE (p_start_date   IS NULL OR so.order_datetime >= p_start_date)
          AND (p_end_date     IS NULL OR so.order_datetime < p_end_date + 1)   -- end date is inclusive
          AND (p_product_type IS NULL OR p.product_type = p_product_type)
          AND (p_gender       IS NULL OR m.gender = p_gender)
          AND (p_status       IS NULL OR so.status = p_status)
          AND (p_age_group    IS NULL OR get_age_group(m.dob) = p_age_group)
        ORDER BY
            CASE WHEN p_sort_by = 'order_date'    THEN so.order_datetime END DESC,
            CASE WHEN p_sort_by = 'total_amount'  THEN soi.quantity * p.unit_price END DESC,
            CASE WHEN p_sort_by = 'customer_name' THEN m.username END ASC,
            CASE WHEN p_sort_by = 'status'        THEN so.status END ASC,
            so.id DESC;

    -- Summary view: one row per group, with aggregated totals
    ELSE
        IF p_sort_by NOT IN ('order_date', 'total_amount', 'total_orders', 'total_quantity', 'group_name') THEN
            RAISE EXCEPTION 'Invalid sort option for the summary view.';
        END IF;

        RETURN QUERY
        SELECT NULL::INT, NULL::TIMESTAMP, NULL::VARCHAR, NULL::CHAR, NULL::TEXT,
               NULL::VARCHAR, NULL::VARCHAR, NULL::NUMERIC, NULL::NUMERIC, NULL::NUMERIC, NULL::VARCHAR,
               g.grp::TEXT, g.orders, g.customers, g.qty, g.revenue, g.avg_value, g.latest
        FROM (
            SELECT CASE p_group_by
                       WHEN 'product'   THEN p.name
                       WHEN 'category'  THEN p.product_type
                       WHEN 'member'    THEN m.username
                       WHEN 'gender'    THEN CASE m.gender WHEN 'M' THEN 'Male' ELSE 'Female' END
                       WHEN 'age_group' THEN get_age_group(m.dob)
                       WHEN 'month'     THEN to_char(so.order_datetime, 'YYYY-MM')
                   END                                   AS grp,
                   COUNT(DISTINCT so.id)                 AS orders,
                   COUNT(DISTINCT so.member_id)          AS customers,
                   SUM(soi.quantity)                     AS qty,
                   SUM(soi.quantity * p.unit_price)      AS revenue,
                   ROUND(SUM(soi.quantity * p.unit_price) / COUNT(DISTINCT so.id), 2) AS avg_value,
                   MAX(so.order_datetime)                AS latest
            FROM sale_order so
            JOIN member m           ON m.id = so.member_id
            JOIN sale_order_item soi ON soi.sale_order_id = so.id
            JOIN product p          ON p.id = soi.product_id
            WHERE (p_start_date   IS NULL OR so.order_datetime >= p_start_date)
              AND (p_end_date     IS NULL OR so.order_datetime < p_end_date + 1)
              AND (p_product_type IS NULL OR p.product_type = p_product_type)
              AND (p_gender       IS NULL OR m.gender = p_gender)
              AND (p_status       IS NULL OR so.status = p_status)
              AND (p_age_group    IS NULL OR get_age_group(m.dob) = p_age_group)
            GROUP BY 1
        ) g
        ORDER BY
            CASE WHEN p_sort_by = 'order_date'     THEN g.latest END DESC,
            CASE WHEN p_sort_by = 'total_amount'   THEN g.revenue END DESC,
            CASE WHEN p_sort_by = 'total_orders'   THEN g.orders END DESC,
            CASE WHEN p_sort_by = 'total_quantity' THEN g.qty END DESC,
            g.grp ASC;
    END IF;
END;
$$;


--
-- TOC entry 245 (class 1255 OID 123855)
-- Name: update_review(integer, integer, integer, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.update_review(IN p_member_id integer, IN p_review_id integer, IN p_rating integer, IN p_review_text text)
    LANGUAGE plpgsql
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
$$;


--
-- TOC entry 219 (class 1259 OID 123218)
-- Name: member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(50) NOT NULL,
    dob date NOT NULL,
    password character varying(255) NOT NULL,
    role integer NOT NULL,
    gender character(1) NOT NULL
);


--
-- TOC entry 220 (class 1259 OID 123228)
-- Name: member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5100 (class 0 OID 0)
-- Dependencies: 220
-- Name: member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_id_seq OWNED BY public.member.id;


--
-- TOC entry 221 (class 1259 OID 123229)
-- Name: member_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_role (
    id integer NOT NULL,
    name character varying(25)
);


--
-- TOC entry 222 (class 1259 OID 123233)
-- Name: member_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_role_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5101 (class 0 OID 0)
-- Dependencies: 222
-- Name: member_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_role_id_seq OWNED BY public.member_role.id;


--
-- TOC entry 223 (class 1259 OID 123234)
-- Name: product; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product (
    id integer NOT NULL,
    name character varying(255),
    description text,
    unit_price numeric NOT NULL,
    stock_quantity numeric DEFAULT 0 NOT NULL,
    country character varying(100),
    product_type character varying(50),
    image_url character varying(255) DEFAULT '/images/product.png'::character varying,
    manufactured_on timestamp without time zone
);


--
-- TOC entry 224 (class 1259 OID 123244)
-- Name: product_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5102 (class 0 OID 0)
-- Dependencies: 224
-- Name: product_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_id_seq OWNED BY public.product.id;


--
-- TOC entry 230 (class 1259 OID 123784)
-- Name: review; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review (
    id integer NOT NULL,
    member_id integer NOT NULL,
    product_id integer NOT NULL,
    rating smallint NOT NULL,
    review_text text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT review_rating_check CHECK (((rating >= 1) AND (rating <= 5))),
    CONSTRAINT review_review_text_check CHECK ((length(TRIM(BOTH FROM review_text)) > 0))
);


--
-- TOC entry 232 (class 1259 OID 123816)
-- Name: review_comment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review_comment (
    id integer NOT NULL,
    review_id integer NOT NULL,
    member_id integer NOT NULL,
    parent_comment_id integer,
    comment_text text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    deleted_at timestamp without time zone,
    CONSTRAINT chk_comment_not_own_parent CHECK (((parent_comment_id IS NULL) OR (parent_comment_id <> id))),
    CONSTRAINT review_comment_comment_text_check CHECK ((length(TRIM(BOTH FROM comment_text)) > 0))
);


--
-- TOC entry 231 (class 1259 OID 123815)
-- Name: review_comment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_comment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5103 (class 0 OID 0)
-- Dependencies: 231
-- Name: review_comment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_comment_id_seq OWNED BY public.review_comment.id;


--
-- TOC entry 229 (class 1259 OID 123783)
-- Name: review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5104 (class 0 OID 0)
-- Dependencies: 229
-- Name: review_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_id_seq OWNED BY public.review.id;


--
-- TOC entry 225 (class 1259 OID 123245)
-- Name: sale_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order (
    id integer NOT NULL,
    member_id integer,
    order_datetime timestamp without time zone NOT NULL,
    status character varying(10)
);


--
-- TOC entry 226 (class 1259 OID 123250)
-- Name: sale_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5105 (class 0 OID 0)
-- Dependencies: 226
-- Name: sale_order_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_id_seq OWNED BY public.sale_order.id;


--
-- TOC entry 227 (class 1259 OID 123251)
-- Name: sale_order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order_item (
    id integer NOT NULL,
    sale_order_id integer NOT NULL,
    product_id integer NOT NULL,
    quantity numeric NOT NULL
);


--
-- TOC entry 228 (class 1259 OID 123260)
-- Name: sale_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_item_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5106 (class 0 OID 0)
-- Dependencies: 228
-- Name: sale_order_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_item_id_seq OWNED BY public.sale_order_item.id;


--
-- TOC entry 4896 (class 2604 OID 123261)
-- Name: member id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member ALTER COLUMN id SET DEFAULT nextval('public.member_id_seq'::regclass);


--
-- TOC entry 4897 (class 2604 OID 123262)
-- Name: member_role id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role ALTER COLUMN id SET DEFAULT nextval('public.member_role_id_seq'::regclass);


--
-- TOC entry 4898 (class 2604 OID 123263)
-- Name: product id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product ALTER COLUMN id SET DEFAULT nextval('public.product_id_seq'::regclass);


--
-- TOC entry 4903 (class 2604 OID 123787)
-- Name: review id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review ALTER COLUMN id SET DEFAULT nextval('public.review_id_seq'::regclass);


--
-- TOC entry 4906 (class 2604 OID 123819)
-- Name: review_comment id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_comment ALTER COLUMN id SET DEFAULT nextval('public.review_comment_id_seq'::regclass);


--
-- TOC entry 4901 (class 2604 OID 123264)
-- Name: sale_order id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order ALTER COLUMN id SET DEFAULT nextval('public.sale_order_id_seq'::regclass);


--
-- TOC entry 4902 (class 2604 OID 123265)
-- Name: sale_order_item id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item ALTER COLUMN id SET DEFAULT nextval('public.sale_order_item_id_seq'::regclass);


--
-- TOC entry 4913 (class 2606 OID 123267)
-- Name: member member_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_email_key UNIQUE (email);


--
-- TOC entry 4915 (class 2606 OID 123269)
-- Name: member member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_pkey PRIMARY KEY (id);


--
-- TOC entry 4919 (class 2606 OID 123271)
-- Name: member_role member_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role
    ADD CONSTRAINT member_role_pkey PRIMARY KEY (id);


--
-- TOC entry 4917 (class 2606 OID 123273)
-- Name: member member_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_username_key UNIQUE (username);


--
-- TOC entry 4921 (class 2606 OID 123275)
-- Name: product product_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product
    ADD CONSTRAINT product_pkey PRIMARY KEY (id);


--
-- TOC entry 4936 (class 2606 OID 123831)
-- Name: review_comment review_comment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_comment
    ADD CONSTRAINT review_comment_pkey PRIMARY KEY (id);


--
-- TOC entry 4929 (class 2606 OID 123802)
-- Name: review review_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_pkey PRIMARY KEY (id);


--
-- TOC entry 4925 (class 2606 OID 123277)
-- Name: sale_order_item sale_order_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT sale_order_item_pkey PRIMARY KEY (id);


--
-- TOC entry 4923 (class 2606 OID 123279)
-- Name: sale_order sale_order_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT sale_order_pkey PRIMARY KEY (id);


--
-- TOC entry 4938 (class 2606 OID 123833)
-- Name: review_comment uq_comment_id_review; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_comment
    ADD CONSTRAINT uq_comment_id_review UNIQUE (id, review_id);


--
-- TOC entry 4931 (class 2606 OID 123804)
-- Name: review uq_review_member_product; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id);


--
-- TOC entry 4932 (class 1259 OID 123853)
-- Name: idx_comment_member; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_member ON public.review_comment USING btree (member_id);


--
-- TOC entry 4933 (class 1259 OID 123852)
-- Name: idx_comment_parent; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_parent ON public.review_comment USING btree (parent_comment_id);


--
-- TOC entry 4934 (class 1259 OID 123851)
-- Name: idx_comment_review; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_review ON public.review_comment USING btree (review_id);


--
-- TOC entry 4926 (class 1259 OID 123850)
-- Name: idx_review_member; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_member ON public.review USING btree (member_id);


--
-- TOC entry 4927 (class 1259 OID 123849)
-- Name: idx_review_product; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_product ON public.review USING btree (product_id);


--
-- TOC entry 4945 (class 2606 OID 123844)
-- Name: review_comment fk_comment_parent_same_review; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_comment
    ADD CONSTRAINT fk_comment_parent_same_review FOREIGN KEY (parent_comment_id, review_id) REFERENCES public.review_comment(id, review_id) ON DELETE CASCADE;


--
-- TOC entry 4939 (class 2606 OID 123280)
-- Name: member fk_member_role_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id);


--
-- TOC entry 4941 (class 2606 OID 123285)
-- Name: sale_order_item fk_sale_order_item_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- TOC entry 4942 (class 2606 OID 123290)
-- Name: sale_order_item fk_sale_order_item_sale_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id);


--
-- TOC entry 4940 (class 2606 OID 123295)
-- Name: sale_order fk_sale_order_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4946 (class 2606 OID 123839)
-- Name: review_comment review_comment_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_comment
    ADD CONSTRAINT review_comment_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id) ON DELETE CASCADE;


--
-- TOC entry 4947 (class 2606 OID 123834)
-- Name: review_comment review_comment_review_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_comment
    ADD CONSTRAINT review_comment_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE;


--
-- TOC entry 4943 (class 2606 OID 123805)
-- Name: review review_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id) ON DELETE CASCADE;


--
-- TOC entry 4944 (class 2606 OID 123810)
-- Name: review review_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.product(id) ON DELETE CASCADE;


-- Completed on 2026-12-29 19:10:52

--
-- PostgreSQL database dump complete
--

\unrestrict 58VMTMqAjXOT6zpwIeTl2WC6ZWz6hysfLcQMzaNvhRtTgAwx2yQs0obvcC5RJ97


-- admin dashboard: get_sale_order_summary (FUNCTION, retrieves data)
-- joins member, sale_order, sale_order_item and product.
-- supports filtering, sorting and grouping (aggregation)
-- all retrieval logic sld be here


-- get_age_group (FUNCTION): turns a date of birth into an age group label
CREATE OR REPLACE FUNCTION get_age_group(p_dob DATE)
RETURNS TEXT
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
$$
LANGUAGE plpgsql;


-- get_sale_order_summary
-- p_group_by = 'none'  -> one row per order item (detail view)
-- p_group_by = 'product' | 'category' | 'member' | 'gender' | 'age_group' | 'month' -> one row per group with totals (summary view)
-- Filters left NULL (or empty) are not applied.
CREATE OR REPLACE FUNCTION get_sale_order_summary(
    p_start_date   DATE    DEFAULT NULL,
    p_end_date     DATE    DEFAULT NULL,
    p_product_type VARCHAR DEFAULT NULL,
    p_gender       VARCHAR DEFAULT NULL,
    p_status       VARCHAR DEFAULT NULL,
    p_age_group    VARCHAR DEFAULT NULL,
    p_group_by     VARCHAR DEFAULT 'none',
    p_sort_by      VARCHAR DEFAULT 'order_date'
)
RETURNS TABLE (
    -- Detail view columns (NULL in summary view)
    order_id          INT,
    order_date        TIMESTAMP,
    customer_name     VARCHAR,
    gender            CHAR,
    age_group         TEXT,
    product_name      VARCHAR,
    category          VARCHAR,
    quantity          NUMERIC,
    unit_price        NUMERIC,
    total_amount      NUMERIC,
    status            VARCHAR,
    -- Summary view columns (NULL in detail view)
    group_name        TEXT,
    total_orders      BIGINT,
    total_customers   BIGINT,
    total_quantity    NUMERIC,
    total_revenue     NUMERIC,
    avg_order_value   NUMERIC,
    latest_order_date TIMESTAMP
)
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
$$
LANGUAGE plpgsql;
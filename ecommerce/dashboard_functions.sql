-- ============================================
-- DASHBOARD FUNCTIONS
-- ============================================

-- Re-runnable: remove any earlier version first (the signature changes between versions)
DROP FUNCTION IF EXISTS public.get_sale_order_summary;

-- get_sale_order_summary
--
-- Filters (NULL or empty string = no filter, all can be combined):
--   p_start_date / p_end_date : order date range (end date is inclusive)
--   p_product_type            : e.g. 'Classic Bottle'
--   p_gender                  : 'M' or 'F'
--   p_status                  : 'COMPLETED', 'PACKING' or 'CANCELLED'
--   p_age_group               : 'Under 25', '25-34', '35-44' or '45 and above'
--
-- p_group_by:
--   'none'  = one row per order line (order, customer, product, qty, amount)
--   otherwise one row per group: 'product', 'product_type', 'member',
--   'age_group', 'gender', 'status' or 'month', with units sold, revenue,
--   number of orders, number of customers and average order value.
--
-- p_sort_by  : 'order_date', 'total_amount', 'customer_name', 'status',
--              'quantity', 'order_count', 'avg_order_value'
-- p_sort_dir : 'ASC' or 'DESC' (NULL = a sensible default for the sort key)
--
-- In grouped mode, order_datetime holds the group's latest order date and
-- total_amount holds the group's revenue.
CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_start_date DATE DEFAULT NULL,
    p_end_date DATE DEFAULT NULL,
    p_product_type TEXT DEFAULT NULL,
    p_gender TEXT DEFAULT NULL,
    p_status TEXT DEFAULT NULL,
    p_age_group TEXT DEFAULT NULL,
    p_group_by TEXT DEFAULT 'none',
    p_sort_by TEXT DEFAULT 'order_date',
    p_sort_dir TEXT DEFAULT NULL
)
RETURNS TABLE (
    group_label TEXT,
    order_id INTEGER,
    order_datetime TIMESTAMP WITHOUT TIME ZONE,
    customer_name TEXT,
    gender TEXT,
    age_group TEXT,
    product_name TEXT,
    product_type TEXT,
    quantity NUMERIC,
    unit_price NUMERIC,
    total_amount NUMERIC,
    status TEXT,
    order_count BIGINT,
    customer_count BIGINT,
    avg_order_value NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_gender TEXT := UPPER(NULLIF(TRIM(p_gender), ''));
    v_status TEXT := UPPER(NULLIF(TRIM(p_status), ''));
    v_type TEXT := NULLIF(TRIM(p_product_type), '');
    v_age TEXT := NULLIF(TRIM(p_age_group), '');
    v_group TEXT := LOWER(COALESCE(NULLIF(TRIM(p_group_by), ''), 'none'));
    v_sort TEXT := LOWER(COALESCE(NULLIF(TRIM(p_sort_by), ''), 'order_date'));
    v_dir TEXT := UPPER(NULLIF(TRIM(p_sort_dir), ''));
    v_desc BOOLEAN;
BEGIN
    -- ---------- validation ----------
    IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;

    IF v_gender IS NOT NULL AND v_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Gender must be M or F.';
    END IF;

    IF v_status IS NOT NULL AND v_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Status must be COMPLETED, PACKING or CANCELLED.';
    END IF;

    IF v_age IS NOT NULL AND v_age NOT IN ('Under 25', '25-34', '35-44', '45 and above') THEN
        RAISE EXCEPTION 'Age group must be Under 25, 25-34, 35-44 or 45 and above.';
    END IF;

    IF v_group NOT IN ('none', 'product', 'product_type', 'member', 'age_group', 'gender', 'status', 'month') THEN
        RAISE EXCEPTION 'Group by must be none, product, product_type, member, age_group, gender, status or month.';
    END IF;

    IF v_sort NOT IN ('order_date', 'total_amount', 'customer_name', 'status', 'quantity', 'order_count', 'avg_order_value') THEN
        RAISE EXCEPTION 'Sort by must be order_date, total_amount, customer_name, status, quantity, order_count or avg_order_value.';
    END IF;

    IF v_group = 'none' AND v_sort IN ('order_count', 'avg_order_value') THEN
        RAISE EXCEPTION 'Sorting by order count or average order value requires a group by option.';
    END IF;

    IF v_dir IS NOT NULL AND v_dir NOT IN ('ASC', 'DESC') THEN
        RAISE EXCEPTION 'Sort direction must be ASC or DESC.';
    END IF;

    -- Default direction: newest / biggest first, names and status A-Z
    v_desc := CASE
                  WHEN v_dir IS NOT NULL THEN v_dir = 'DESC'
                  ELSE v_sort IN ('order_date', 'total_amount', 'quantity', 'order_count', 'avg_order_value')
              END;

    -- ---------- query ----------
    RETURN QUERY
    WITH base AS (
        -- joined, filtered order lines
        SELECT so.id AS b_order_id,
               so.order_datetime AS b_order_dt,
               m.id AS b_member_id,
               m.username::TEXT AS b_customer,
               m.gender::TEXT AS b_gender,
               CASE
                   WHEN EXTRACT(YEAR FROM AGE(CURRENT_DATE, m.dob)) < 25 THEN 'Under 25'
                   WHEN EXTRACT(YEAR FROM AGE(CURRENT_DATE, m.dob)) < 35 THEN '25-34'
                   WHEN EXTRACT(YEAR FROM AGE(CURRENT_DATE, m.dob)) < 45 THEN '35-44'
                   ELSE '45 and above'
               END AS b_age_group,
               p.name::TEXT AS b_product,
               p.product_type::TEXT AS b_type,
               soi.quantity AS b_qty,
               p.unit_price AS b_price,
               soi.quantity * p.unit_price AS b_total,
               so.status::TEXT AS b_status
        FROM public.sale_order so
        JOIN public.member m ON m.id = so.member_id
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        JOIN public.product p ON p.id = soi.product_id
        WHERE (p_start_date IS NULL OR so.order_datetime >= p_start_date)
          AND (p_end_date IS NULL OR so.order_datetime < p_end_date + 1)
          AND (v_type IS NULL OR p.product_type = v_type)
          AND (v_gender IS NULL OR m.gender = v_gender)
          AND (v_status IS NULL OR so.status = v_status)
    ),
    filtered AS (
        -- age group is calculated, so it is filtered after base
        SELECT b.*
        FROM base b
        WHERE v_age IS NULL OR b.b_age_group = v_age
    ),
    keyed AS (
        -- the grouping key chosen by p_group_by
        SELECT f.*,
               CASE v_group
                   WHEN 'product' THEN f.b_product
                   WHEN 'product_type' THEN f.b_type
                   WHEN 'member' THEN f.b_customer
                   WHEN 'age_group' THEN f.b_age_group
                   WHEN 'gender' THEN CASE f.b_gender WHEN 'M' THEN 'Male' WHEN 'F' THEN 'Female' ELSE f.b_gender END
                   WHEN 'status' THEN f.b_status
                   WHEN 'month' THEN TO_CHAR(f.b_order_dt, 'YYYY-MM')
               END AS g_key
        FROM filtered f
    ),
    detail AS (
        -- group by 'none': one row per order line
        SELECT NULL::TEXT AS r_label,
               k.b_order_id AS r_order_id,
               k.b_order_dt AS r_order_dt,
               k.b_customer AS r_customer,
               k.b_gender AS r_gender,
               k.b_age_group AS r_age_group,
               k.b_product AS r_product,
               k.b_type AS r_type,
               k.b_qty AS r_qty,
               k.b_price AS r_price,
               k.b_total AS r_total,
               k.b_status AS r_status,
               NULL::BIGINT AS r_orders,
               NULL::BIGINT AS r_customers,
               NULL::NUMERIC AS r_avg
        FROM keyed k
        WHERE v_group = 'none'
    ),
    grouped AS (
        -- any other group by: aggregate per group
        SELECT k.g_key,
               NULL::INTEGER,
               MAX(k.b_order_dt),
               NULL::TEXT,
               NULL::TEXT,
               NULL::TEXT,
               NULL::TEXT,
               NULL::TEXT,
               SUM(k.b_qty),
               NULL::NUMERIC,
               SUM(k.b_total),
               NULL::TEXT,
               COUNT(DISTINCT k.b_order_id),
               COUNT(DISTINCT k.b_member_id),
               ROUND(SUM(k.b_total) / NULLIF(COUNT(DISTINCT k.b_order_id), 0), 2)
        FROM keyed k
        WHERE v_group <> 'none'
        GROUP BY k.g_key
    ),
    combined AS (
        SELECT * FROM detail
        UNION ALL
        SELECT * FROM grouped
    ),
    sorted AS (
        -- one sort key per data type, only the chosen one is non-NULL
        SELECT c.*,
               CASE WHEN v_sort = 'order_date' THEN c.r_order_dt END AS k_ts,
               CASE v_sort
                   WHEN 'total_amount' THEN c.r_total
                   WHEN 'quantity' THEN c.r_qty
                   WHEN 'order_count' THEN c.r_orders::NUMERIC
                   WHEN 'avg_order_value' THEN c.r_avg
               END AS k_num,
               CASE v_sort
                   WHEN 'customer_name' THEN COALESCE(c.r_customer, c.r_label)
                   WHEN 'status' THEN COALESCE(c.r_status, c.r_label)
               END AS k_txt
        FROM combined c
    )
    SELECT s.r_label,
           s.r_order_id,
           s.r_order_dt,
           s.r_customer,
           s.r_gender,
           s.r_age_group,
           s.r_product,
           s.r_type,
           s.r_qty,
           s.r_price,
           s.r_total,
           s.r_status,
           s.r_orders,
           s.r_customers,
           s.r_avg
    FROM sorted s
    ORDER BY
        CASE WHEN v_desc THEN s.k_ts END DESC NULLS LAST,
        CASE WHEN NOT v_desc THEN s.k_ts END ASC NULLS LAST,
        CASE WHEN v_desc THEN s.k_num END DESC NULLS LAST,
        CASE WHEN NOT v_desc THEN s.k_num END ASC NULLS LAST,
        CASE WHEN v_desc THEN s.k_txt END DESC NULLS LAST,
        CASE WHEN NOT v_desc THEN s.k_txt END ASC NULLS LAST,
        s.r_order_id,
        s.r_product,
        s.r_label;
END;
$$;
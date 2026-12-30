-- TESTS: run each statement on its own (highlight it, then F5)

-- A: combined filters (F, Insulated Bottle, COMPLETED), sort total_amount default
SELECT order_id, customer_name, gender, product_name, quantity, total_amount, status FROM get_sale_order_summary(NULL,NULL,'Insulated Bottle','F','COMPLETED');
-- B: sort by customer_name, default asc, 2025-01
SELECT order_id, customer_name, product_name FROM get_sale_order_summary('2025-01-01','2025-01-31',NULL,NULL,NULL,NULL,'none','customer_name') LIMIT 5;
-- C: top products by units (group product, sort quantity)
SELECT group_label, quantity AS units, total_amount AS revenue, order_count, customer_count, avg_order_value FROM get_sale_order_summary(NULL,NULL,NULL,NULL,'COMPLETED',NULL,'product','quantity') LIMIT 5;
-- D: spending per age group, COMPLETED, by revenue
SELECT group_label, total_amount, order_count, customer_count, avg_order_value FROM get_sale_order_summary(NULL,NULL,NULL,NULL,'COMPLETED',NULL,'age_group','total_amount');
-- E: avg order value per member, males only, highest first
SELECT group_label, total_amount, order_count, avg_order_value FROM get_sale_order_summary(NULL,NULL,NULL,'M','COMPLETED',NULL,'member','avg_order_value') LIMIT 5;
-- F: monthly revenue (all statuses), sorted by latest month first via order_date
SELECT group_label, order_datetime::date latest, total_amount, order_count FROM get_sale_order_summary(NULL,NULL,NULL,NULL,NULL,NULL,'month','order_date');
-- G: age filter 25-34 detail count; gender group
SELECT count(*) FROM get_sale_order_summary(NULL,NULL,NULL,NULL,NULL,'25-34');
SELECT group_label, total_amount FROM get_sale_order_summary(NULL,NULL,NULL,NULL,NULL,NULL,'gender','total_amount');
-- H: empty strings = no filter (as the page sends)
SELECT count(*) FROM get_sale_order_summary(NULL,NULL,'','','','','none','order_date');
-- cross-check: total lines and revenue
SELECT count(*), sum(quantity*unit_price) FROM sale_order_item soi JOIN product p ON p.id=soi.product_id;
SELECT count(*), sum(total_amount) FROM get_sale_order_summary();
SELECT sum(total_amount) FROM get_sale_order_summary(NULL,NULL,NULL,NULL,NULL,NULL,'product_type');
-- sample stat card check for 2025-01-01..2025-01-10
SELECT count(DISTINCT order_id) orders, sum(total_amount) revenue, count(DISTINCT customer_name) customers, round(sum(total_amount)/count(DISTINCT order_id),2) avg FROM get_sale_order_summary('2025-01-01','2025-01-10');

-- ERROR CASES (run each ALONE)
SELECT * FROM public.get_sale_order_summary(p_group_by => 'color');
SELECT * FROM public.get_sale_order_summary(p_group_by => 'none', p_sort_by => 'order_count');
SELECT * FROM public.get_sale_order_summary(p_sort_by => 'price');
SELECT * FROM public.get_sale_order_summary(p_start_date => '2025-02-01', p_end_date => '2025-01-01');
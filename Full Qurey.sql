WITH
/* 1. Batch quantity aggregation */
batch_qty AS
(
    SELECT
        c.mst_id AS batch_id,
        SUM(NVL(c.batch_qnty, 0)) AS batch_qnty
    FROM pro_batch_create_dtls c
    WHERE c.status_active = 1
      AND c.is_deleted = 0
    GROUP BY c.mst_id
),

/* 2. Batch / Job / Print mapping */
batch_mapping AS
(
    SELECT DISTINCT
        c.mst_id AS batch_id,
        c.po_id,
        b.job_no_mst,
        b.print_type,
        a.within_group,
        a.aop_reference,
        a.subcon_job,
        a.job_no_prefix_num
    FROM pro_batch_create_dtls c
    INNER JOIN subcon_ord_dtls b
        ON b.id = c.po_id
    INNER JOIN subcon_ord_mst a
        ON a.subcon_job = b.job_no_mst
    WHERE c.status_active = 1
      AND c.is_deleted = 0
      AND b.status_active = 1
      AND b.is_deleted = 0
      AND a.status_active = 1
      AND a.is_deleted = 0
      AND a.company_id = 1
),

/* 3. Production aggregation (Shift removed) */
production_data AS
(
    SELECT
        e.batch_id,
        e.mst_id,
        e.machine_id,
        e.floor_id,
        f.company_id,
        f.product_date,

        SUM(NVL(e.product_qnty, 0)) AS production_qty,
        SUM(NVL(e.reject_qnty, 0)) AS reject_qty

    FROM subcon_production_dtls e
    INNER JOIN subcon_production_mst f
        ON f.id = e.mst_id

    WHERE f.product_date >= DATE '2025-01-01'
      AND f.product_date < TRUNC(SYSDATE) + 1
      AND f.entry_form = 291
      AND f.company_id = 1

    GROUP BY
        e.batch_id,
        e.mst_id,
        e.machine_id,
        e.floor_id,
        f.company_id,
        f.product_date
)

/* 4. Final report */
SELECT
    lc.company_short_name AS company,

    bm.within_group AS within_group_id,

    CASE
        WHEN bm.within_group = 1 THEN 'Inhouse'
        WHEN bm.within_group = 2 THEN 'SubCon'
        ELSE 'Unknown'
    END AS within_group,

    bm.aop_reference,
    bm.subcon_job,

    pb.batch_no,

    NVL(bq.batch_qnty, 0) AS batch_qty,

    NVL(pd.production_qty, 0) AS production_qty,
    NVL(pd.reject_qty, 0) AS reject_qty,

    pd.machine_id,
    m.machine_group,
    m.prod_capacity,
    pd.floor_id,

    bm.print_type AS print_type_id,

    CASE
        WHEN bm.print_type = 1  THEN 'Pigment'
        WHEN bm.print_type = 2  THEN 'Discharge'
        WHEN bm.print_type = 3  THEN 'Glitter'
        WHEN bm.print_type = 4  THEN 'Burnout'
        WHEN bm.print_type = 5  THEN 'Reactive'
        WHEN bm.print_type = 6  THEN 'Disperse'
        WHEN bm.print_type = 7  THEN 'Acid Print'
        WHEN bm.print_type = 8  THEN 'Digital Print'
        WHEN bm.print_type = 9  THEN 'Glow in the Dark'
        WHEN bm.print_type = 10 THEN 'Metallic'
        WHEN bm.print_type = 11 THEN 'Titanium'
        WHEN bm.print_type = 12 THEN 'Afsan'
        WHEN bm.print_type = 13 THEN 'Neon'
        WHEN bm.print_type = 14 THEN 'Pigment Puff'
        WHEN bm.print_type = 15 THEN 'Puff Print'
        WHEN bm.print_type = 16 THEN 'Rubber'
        WHEN bm.print_type = 17 THEN 'Fluorescent'
        WHEN bm.print_type = 18 THEN 'Water Repellent'
        WHEN bm.print_type = 19 THEN 'Sublimation'
        WHEN bm.print_type = 20 THEN 'White Paste'
        WHEN bm.print_type = 21 THEN 'Foil Print'
        ELSE 'Unknown'
    END AS print_type,

    pd.product_date

FROM production_data pd

INNER JOIN batch_qty bq
    ON bq.batch_id = pd.batch_id

INNER JOIN batch_mapping bm
    ON bm.batch_id = pd.batch_id

INNER JOIN metroerp3.pro_batch_create_mst pb
    ON pb.id = pd.batch_id

INNER JOIN metroerp3.lib_company lc
    ON lc.id = pd.company_id
INNER JOIN lib_machine_name M
    ON pd.machine_id = m.id

ORDER BY
    pd.product_date;

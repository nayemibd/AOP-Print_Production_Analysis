WITH
candidate_batches AS
(
    SELECT DISTINCT batch_id
    FROM   pro_fab_subprocess
    WHERE  status_active    = 1
      AND  is_deleted       = 0
      AND  load_unload_id  <> 2
      AND  process_end_date >= TRUNC(SYSDATE) - 60
),

/* 2. Read pro_fab_subprocess once for those batches (was 4 more scans) */
sp AS
(
    SELECT /*+ MATERIALIZE */
           p.batch_id,
           p.process_id,
           p.load_unload_id,
           p.process_end_date,
           p.end_hours,
           p.end_minutes,
           p.remarks,
           p.service_company,
           p.result,
           p.shade_matched
    FROM   pro_fab_subprocess p
    WHERE  p.status_active = 1
      AND  p.is_deleted    = 0
      AND  p.batch_id IN (SELECT batch_id FROM candidate_batches)
),

/* 3. Last production process (non-unload rows only, as in the original) */
last_process AS
(
    SELECT /*+ MATERIALIZE */
           batch_id,
           process_id       AS last_process_id,
           process_end_date AS last_production_date
    FROM
    (
        SELECT batch_id,
               process_id,
               process_end_date,
               ROW_NUMBER() OVER
               (
                   PARTITION BY batch_id
                   ORDER BY process_end_date DESC NULLS LAST,
                            end_hours        DESC NULLS LAST,
                            end_minutes      DESC NULLS LAST
               ) rn
        FROM   sp
        WHERE  load_unload_id <> 2
    )
    WHERE rn = 1
),

/* 4. Process flags (from the already-read rows) */
process_flags AS
(
    SELECT batch_id,
           MAX(CASE WHEN process_id = 65 THEN 1 ELSE 0 END) AS has_p65,
           MAX(CASE WHEN process_id = 63 THEN 1 ELSE 0 END) AS has_p63
    FROM   sp
    GROUP  BY batch_id
),

/* 5. Process remarks (from the already-read rows) */
process_remarks AS
(
    SELECT batch_id,
           LISTAGG(remarks, ' | ') WITHIN GROUP (ORDER BY remarks) AS remarks
    FROM
    (
        SELECT DISTINCT batch_id, TRIM(remarks) AS remarks
        FROM   sp
        WHERE  remarks IS NOT NULL
    )
    GROUP  BY batch_id
),

/* 6. Finish fabric + subcontract receive.
      Predicates on the big tables are plain column = value / IN,
      so indexes on batch_id can be used.                            */
receive_data AS
(
    SELECT batch_id,
           SUM(receive_qnty) AS receive_qnty,
           SUM(grey_qnty)    AS grey_qnty
    FROM
    (
        /* batch_id has different data types in the two tables, so the
           SELECT list is normalised with TO_CHAR (needed for UNION ALL).
           The WHERE side uses TO_CHAR on the small last_process set, so
           it works for either type and keeps the batch_id index usable. */
        SELECT TO_CHAR(e.batch_id) AS batch_id,
               SUM(CASE WHEN e.batch_status = 1 THEN NVL(e.receive_qnty,  0) ELSE 0 END) AS receive_qnty,
               SUM(CASE WHEN e.batch_status = 1 THEN NVL(e.grey_used_qty, 0) ELSE 0 END) AS grey_qnty
        FROM   pro_finish_fabric_rcv_dtls e
        WHERE  e.status_active = 1
          AND  e.batch_id IN (SELECT TO_CHAR(batch_id) FROM last_process)
        GROUP  BY e.batch_id

        UNION ALL

        SELECT TO_CHAR(s.batch_id) AS batch_id,
               SUM(NVL(s.product_qnty, 0)),
               SUM(NVL(s.product_qnty, 0))
        FROM   SUBCON_PRODUCTION_DTLS s
        WHERE  s.batch_id IN (SELECT TO_CHAR(batch_id) FROM last_process)
        GROUP  BY s.batch_id
    )
    GROUP  BY batch_id
),

/* 7. Batch details */
batch_details AS
(
    SELECT d.mst_id,
           SUM(NVL(d.batch_qnty, 0)) AS batch_qnty,
           MAX(TRIM(REGEXP_SUBSTR(d.item_description, '[^,]+', 1, 1))) AS fabric_type,
           MAX(TRIM(REGEXP_SUBSTR(d.item_description, '[^,]+', 1, 3))) AS gsm
    FROM   pro_batch_create_dtls d
    WHERE  d.status_active = 1
      AND  d.is_deleted    = 0
      AND  d.mst_id IN (SELECT batch_id FROM last_process)
    GROUP  BY d.mst_id
),

/* 8. Latest recipe per batch */
recipe_latest AS
(
    SELECT batch_id, buyer_id
    FROM
    (
        SELECT f.batch_id,
               f.buyer_id,
               ROW_NUMBER() OVER (PARTITION BY f.batch_id ORDER BY f.id DESC) rn
        FROM   pro_recipe_entry_mst f
        WHERE  f.batch_id IN (SELECT batch_id FROM last_process)
    )
    WHERE rn = 1
),

/* 9. Grey delivery */
grey_delivery_data AS
(
    SELECT gpd.batch_id,
           SUM(NVL(gpd.current_delivery, 0)) AS delivery_qnty,
           SUM(NVL(gpd.grey_used_qnty,   0)) AS grey_deli_qnty
    FROM   pro_grey_prod_delivery_dtls gpd
    WHERE  gpd.status_active = 1
      AND  gpd.batch_id IN (SELECT batch_id FROM last_process)
    GROUP  BY gpd.batch_id
),

/* 10. One row per (batch x unload row), all raw inputs NVL-ed once */
base AS
(
    SELECT
        CASE b.company_id
            WHEN 1 THEN 'METRO'
            WHEN 2 THEN 'BEA-CON'
            WHEN 4 THEN 'SCANDEX'
            ELSE ''
        END                                              AS prod_company,
        g.buyer_name                                     AS buyer_name,
        d.company_name                                   AS service_company,
        TRUNC(a.process_end_date)                        AS unload_date,
        TO_CHAR(a.end_hours) || ':' ||
            LPAD(TO_CHAR(a.end_minutes), 2, '0')         AS unload_time,
        b.booking_no,
        b.batch_no,
        b.id                                             AS batch_id,
        b.extention_no,
        b.batch_against,
        h.color_name                                     AS color,
        c.fabric_type,
        c.gsm,
        a.remarks                                        AS dyeing_remarks,
        s.last_process_id,
        TRUNC(s.last_production_date)                    AS last_production_date,
        c.batch_qnty,
        NVL(e.receive_qnty,    0)                        AS receive_qnty,
        NVL(e.grey_qnty,       0)                        AS grey_qnty,
        NVL(gd.delivery_qnty,  0)                        AS delivery_qnty,
        NVL(gd.grey_deli_qnty, 0)                        AS grey_deli_qnty,
        NVL(p.has_p65, 0)                                AS has_p65,
        NVL(p.has_p63, 0)                                AS has_p63,
        pr.remarks                                       AS remarks,
        CASE
            WHEN a.result = 1 AND a.shade_matched = 1 THEN 'SHADE MATCHED'
            WHEN a.result = 2                         THEN 'RE-DYEING NEEDED'
            WHEN a.result = 3                         THEN 'FABRIC DAMAGED'
            WHEN a.result = 4                         THEN 'INCOMPLETE'
            WHEN a.result = 6                         THEN 'RE-WASH NEEDED'
            ELSE 'PENDING'
        END                                              AS dyeing_result
    FROM   last_process s
    JOIN   sp a                  ON a.batch_id = s.batch_id
                                AND a.load_unload_id = 2
    JOIN   pro_batch_create_mst b ON b.id = s.batch_id
                                AND b.status_active = 1
                                AND b.is_deleted    = 0
    JOIN   batch_details c       ON c.mst_id = b.id
    JOIN   lib_company d         ON d.id = a.service_company
    JOIN   recipe_latest f       ON f.batch_id = b.id
    JOIN   lib_buyer g           ON g.id = f.buyer_id
    LEFT JOIN receive_data e         ON e.batch_id  = TO_CHAR(b.id)
    LEFT JOIN process_remarks pr     ON pr.batch_id = b.id
    LEFT JOIN lib_color h            ON h.id        = b.color_id
    LEFT JOIN process_flags p        ON p.batch_id  = b.id
    LEFT JOIN grey_delivery_data gd  ON gd.batch_id = b.id
),

/* 11. Pending (not yet finished / delivered) quantity - computed ONCE.
       Original repeated these two conditions in B, A and Dry columns. */
calc AS
(
    SELECT base.*,
           CASE
               WHEN delivery_qnty > 0 AND delivery_qnty >= receive_qnty THEN 0
               WHEN grey_qnty >= batch_qnty * 0.85                      THEN 0
               ELSE batch_qnty - grey_qnty
           END AS pending_qty
    FROM   base
)

/* 12. Final result */
SELECT
    prod_company                                              AS PROD_COMPANY,
    buyer_name                                                AS BUYER_NAME,
    service_company                                           AS SERVICE_COMPANY,
    unload_date                                               AS UNLOAD_DATE,
    unload_time                                               AS UNLOAD_TIME,
    booking_no                                                AS BOOKING_NO,
    batch_no                                                  AS BATCH_NO,
    batch_id                                                  AS BATCH_ID,
    extention_no                                              AS EXTENTION_NO,
    batch_against                                             AS BATCH_AGAINST,
    color                                                     AS COLOR,
    fabric_type                                               AS FABRIC_TYPE,
    gsm                                                       AS GSM,
    last_process_id                                           AS LAST_PROCESS_ID,
    last_production_date                                      AS LAST_PRODUCTION_DATE,
    batch_qnty                                                AS BATCH_QTY,
    CASE WHEN has_p65 = 0 AND has_p63 = 0 THEN pending_qty ELSE 0 END AS B_SLITTING_QTY,
    CASE WHEN has_p65 = 0 AND has_p63 = 1 THEN pending_qty ELSE 0 END AS A_SLITTING_QTY,
    CASE WHEN has_p65 = 1                 THEN pending_qty ELSE 0 END AS DRY_QTY,
    CASE
        WHEN delivery_qnty > 0 AND delivery_qnty >= receive_qnty
        THEN receive_qnty - delivery_qnty
        ELSE receive_qnty
    END                                                       AS FINISH_QNTY,
    grey_qnty                                                 AS GREY_QNTY,
    delivery_qnty                                             AS DELIVERY_QTY,
    grey_deli_qnty                                            AS GRAY_DELIVERY_QTY,
    remarks                                                   AS REMARKS,
    dyeing_remarks                                            AS DYEING_REMARKS,
    dyeing_result                                             AS DYEING_RESULT
FROM   calc
/* Exactly one of B / A / Dry receives pending_qty, so the original
   NOT (B = 0 AND A = 0 AND Dry = 0) is the same as pending_qty <> 0. */
WHERE  pending_qty <> 0
ORDER  BY unload_date, batch_id;

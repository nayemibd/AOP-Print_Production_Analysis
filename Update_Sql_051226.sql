WITH
/* 1. Recent candidate batches */
candidate_batches AS
(
    SELECT
        batch_id
    FROM pro_fab_subprocess
    WHERE status_active = 1
      AND is_deleted = 0
      AND load_unload_id <> 2
    GROUP BY batch_id
    HAVING MAX(process_end_date) >= TRUNC(SYSDATE) - 60
),

/* 2. Last production process */
last_process AS
(
    SELECT
        batch_id,
        process_id AS last_process_id,
        process_end_date AS last_production_date
    FROM
    (
        SELECT
            p.batch_id,
            p.process_id,
            p.process_end_date,
            ROW_NUMBER() OVER
            (
                PARTITION BY p.batch_id
                ORDER BY
                    p.process_end_date DESC NULLS LAST,
                    p.end_hours DESC NULLS LAST,
                    p.end_minutes DESC NULLS LAST
            ) rn
        FROM pro_fab_subprocess p
        INNER JOIN candidate_batches cb
            ON cb.batch_id = p.batch_id
        WHERE p.status_active = 1
          AND p.is_deleted = 0
          AND p.load_unload_id <> 2
    )
    WHERE rn = 1
),

/* 3. Finish fabric and subcontract receive data */
receive_data AS
(
    SELECT
        batch_id,
        SUM(receive_qnty) AS receive_qnty,
        SUM(grey_qnty) AS grey_qnty
    FROM
    (
        /* 1. Finish Fabric Receive */
        SELECT
            TO_CHAR(e.batch_id) AS batch_id,

            SUM(
                CASE
                    WHEN e.batch_status = 1
                     AND REGEXP_LIKE(
                         NVL(TO_CHAR(e.receive_qnty), '0'),
                         '^\d+(\.\d+)?$'
                     )
                    THEN NVL(e.receive_qnty, 0)
                    ELSE 0
                END
            ) AS receive_qnty,

            SUM(
                CASE
                    WHEN e.batch_status = 1
                     AND REGEXP_LIKE(
                         NVL(TO_CHAR(e.grey_used_qty), '0'),
                         '^\d+(\.\d+)?$'
                     )
                    THEN NVL(e.grey_used_qty, 0)
                    ELSE 0
                END
            ) AS grey_qnty

        FROM pro_finish_fabric_rcv_dtls e
        INNER JOIN last_process lp
            ON TO_CHAR(lp.batch_id) = TO_CHAR(e.batch_id)
        WHERE e.status_active = 1
        GROUP BY TO_CHAR(e.batch_id)

        UNION ALL

        /* 2. Subcontract Production Receive */
        SELECT
            TO_CHAR(s.batch_id) AS batch_id,

            SUM(NVL(s.product_qnty, 0)) AS receive_qnty,

            SUM(NVL(s.product_qnty, 0)) AS grey_qnty

        FROM SUBCON_PRODUCTION_DTLS s
        INNER JOIN last_process lp
            ON TO_CHAR(lp.batch_id) = TO_CHAR(s.batch_id)
        GROUP BY TO_CHAR(s.batch_id)
    )
    GROUP BY batch_id
),

/* 4. Process remarks */
process_remarks AS
(
    SELECT
        batch_id,
        LISTAGG(remarks, ' | ')
            WITHIN GROUP (ORDER BY remarks) AS remarks
    FROM
    (
        SELECT DISTINCT
            pf.batch_id,
            TRIM(pf.remarks) AS remarks
        FROM pro_fab_subprocess pf
        INNER JOIN last_process lp
            ON lp.batch_id = pf.batch_id
        WHERE pf.status_active = 1
          AND pf.is_deleted = 0
          AND pf.remarks IS NOT NULL
    )
    GROUP BY batch_id
),

/* 5. Batch details */
batch_details AS
(
    SELECT
        d.mst_id,

        SUM(
            CASE
                WHEN REGEXP_LIKE(
                    NVL(TO_CHAR(d.batch_qnty), '0'),
                    '^\d+(\.\d+)?$'
                )
                THEN d.batch_qnty
                ELSE 0
            END
        ) AS batch_qnty,

        MAX(
            TRIM(
                REGEXP_SUBSTR(
                    d.item_description,
                    '[^,]+',
                    1,
                    1
                )
            )
        ) AS fabric_type,

        MAX(
            TRIM(
                REGEXP_SUBSTR(
                    d.item_description,
                    '[^,]+',
                    1,
                    3
                )
            )
        ) AS gsm

    FROM pro_batch_create_dtls d
    INNER JOIN last_process lp
        ON lp.batch_id = d.mst_id
    WHERE d.status_active = 1
      AND d.is_deleted = 0
    GROUP BY d.mst_id
),

/* 6. Process flags */
process_flags AS
(
    SELECT
        pf.batch_id,

        MAX(
            CASE
                WHEN REGEXP_LIKE(
                    NVL(TO_CHAR(pf.process_id), ''),
                    '^\d+$'
                )
                AND TO_NUMBER(pf.process_id) = 65
                THEN 1
                ELSE 0
            END
        ) AS has_p65,

        MAX(
            CASE
                WHEN REGEXP_LIKE(
                    NVL(TO_CHAR(pf.process_id), ''),
                    '^\d+$'
                )
                AND TO_NUMBER(pf.process_id) = 63
                THEN 1
                ELSE 0
            END
        ) AS has_p63

    FROM pro_fab_subprocess pf
    INNER JOIN last_process lp
        ON lp.batch_id = pf.batch_id
    WHERE pf.status_active = 1
      AND pf.is_deleted = 0
    GROUP BY pf.batch_id
),

/* 7. Latest recipe */
recipe_latest AS
(
    SELECT
        batch_id,
        buyer_id
    FROM
    (
        SELECT
            f.batch_id,
            f.buyer_id,
            ROW_NUMBER() OVER
            (
                PARTITION BY f.batch_id
                ORDER BY f.id DESC
            ) rn
        FROM pro_recipe_entry_mst f
        INNER JOIN last_process lp
            ON lp.batch_id = f.batch_id
    )
    WHERE rn = 1
),

/* 8. Grey delivery data */
grey_delivery_data AS
(
    SELECT
        gpd.batch_id,
        SUM(NVL(gpd.current_delivery, 0)) AS delivery_qnty,
        SUM(NVL(gpd.grey_used_qnty, 0)) AS grey_deli_qnty

    FROM pro_grey_prod_delivery_dtls gpd
    INNER JOIN last_process lp
        ON lp.batch_id = gpd.batch_id
    WHERE gpd.status_active = 1
    GROUP BY gpd.batch_id
),

/* 9. Calculate production quantities */
final_data AS
(
    SELECT

        CASE
            WHEN REGEXP_LIKE(TO_CHAR(b.company_id), '^\d+$')
            THEN
                CASE TO_NUMBER(b.company_id)
                    WHEN 1 THEN 'METRO'
                    WHEN 2 THEN 'BEA-CON'
                    WHEN 4 THEN 'SCANDEX'
                    ELSE ''
                END
            ELSE ''
        END AS PROD_COMPANY,

        g.buyer_name AS BUYER_NAME,
        d.company_name AS SERVICE_COMPANY,

        TRUNC(a.process_end_date) AS UNLOAD_DATE,

        TO_CHAR(a.end_hours) || ':' ||
        LPAD(TO_CHAR(a.end_minutes), 2, '0') AS UNLOAD_TIME,

        b.booking_no,
        b.batch_no,
        b.id AS batch_id,
        b.extention_no,
        b.batch_against,

        h.color_name AS COLOR,
        c.fabric_type,
        c.gsm,
        a.remarks AS Dyeing_Remarks,
        s.last_process_id,
        TRUNC(s.last_production_date) AS LAST_PRODUCTION_DATE,

        c.batch_qnty AS BATCH_QTY,

        /* B Slitting Quantity */
        CASE
            WHEN NVL(gd.delivery_qnty, 0) > 0
             AND NVL(gd.delivery_qnty, 0) >= NVL(e.receive_qnty, 0)
            THEN 0

            WHEN NVL(e.grey_qnty, 0) >= c.batch_qnty * 0.8
            THEN 0

            WHEN NVL(p.has_p65, 0) = 0
             AND NVL(p.has_p63, 0) = 0
            THEN c.batch_qnty - NVL(e.grey_qnty, 0)

            ELSE 0
        END AS B_SLITTING_QTY,

        /* A Slitting Quantity */
        CASE
            WHEN NVL(gd.delivery_qnty, 0) > 0
             AND NVL(gd.delivery_qnty, 0) >= NVL(e.receive_qnty, 0)
            THEN 0

            WHEN NVL(e.grey_qnty, 0) >= c.batch_qnty * 0.8
            THEN 0

            WHEN NVL(p.has_p65, 0) = 0
             AND NVL(p.has_p63, 0) = 1
            THEN c.batch_qnty - NVL(e.grey_qnty, 0)

            ELSE 0
        END AS A_SLITTING_QTY,

        /* Dry Quantity */
        CASE
            WHEN NVL(gd.delivery_qnty, 0) > 0
             AND NVL(gd.delivery_qnty, 0) >= NVL(e.receive_qnty, 0)
            THEN 0

            WHEN NVL(e.grey_qnty, 0) >= c.batch_qnty * 0.8
            THEN 0

            WHEN NVL(p.has_p65, 0) = 1
            THEN c.batch_qnty - NVL(e.grey_qnty, 0)

            ELSE 0
        END AS DRY_QTY,

        /* Finish Quantity */
        CASE
            WHEN NVL(gd.delivery_qnty, 0) > 0
             AND NVL(gd.delivery_qnty, 0) >= NVL(e.receive_qnty, 0)
            THEN NVL(e.receive_qnty, 0) - NVL(gd.delivery_qnty, 0)

            ELSE NVL(e.receive_qnty, 0)
        END AS FINISH_QNTY,

        NVL(e.grey_qnty, 0) AS GREY_QNTY,

        NVL(gd.delivery_qnty, 0) AS DELIVERY_QTY,

        NVL(gd.grey_deli_qnty, 0) AS GRAY_DELIVERY_QTY,

        pr.remarks AS REMARKS,

        /* Dyeing Result */
        CASE
            WHEN REGEXP_LIKE(NVL(TO_CHAR(a.result), ''), '^\d+$')
             AND TO_NUMBER(a.result) = 1
             AND REGEXP_LIKE(NVL(TO_CHAR(a.shade_matched), ''), '^\d+$')
             AND TO_NUMBER(a.shade_matched) = 1
            THEN 'SHADE MATCHED'

            WHEN REGEXP_LIKE(NVL(TO_CHAR(a.result), ''), '^\d+$')
             AND TO_NUMBER(a.result) = 2
            THEN 'RE-DYEING NEEDED'

            WHEN REGEXP_LIKE(NVL(TO_CHAR(a.result), ''), '^\d+$')
             AND TO_NUMBER(a.result) = 3
            THEN 'FABRIC DAMAGED'

            WHEN REGEXP_LIKE(NVL(TO_CHAR(a.result), ''), '^\d+$')
             AND TO_NUMBER(a.result) = 4
            THEN 'INCOMPLETE'

            WHEN REGEXP_LIKE(NVL(TO_CHAR(a.result), ''), '^\d+$')
             AND TO_NUMBER(a.result) = 6
            THEN 'RE-WASH NEEDED'

            ELSE 'PENDING'
        END AS DYEING_RESULT

    FROM last_process s

    INNER JOIN pro_fab_subprocess a
        ON a.batch_id = s.batch_id
       AND a.load_unload_id = 2
       AND a.status_active = 1
       AND a.is_deleted = 0

    INNER JOIN pro_batch_create_mst b
        ON b.id = s.batch_id
       AND b.status_active = 1
       AND b.is_deleted = 0

    INNER JOIN batch_details c
        ON c.mst_id = b.id

    INNER JOIN lib_company d
        ON a.service_company = d.id

    INNER JOIN recipe_latest f
        ON f.batch_id = b.id

    INNER JOIN lib_buyer g
        ON f.buyer_id = g.id

    LEFT JOIN receive_data e
        ON e.batch_id = TO_CHAR(b.id)

    LEFT JOIN process_remarks pr
        ON pr.batch_id = b.id

    LEFT JOIN lib_color h
        ON b.color_id = h.id

    LEFT JOIN process_flags p
        ON p.batch_id = b.id

    LEFT JOIN grey_delivery_data gd
        ON gd.batch_id = b.id
)

/* 10. Final result */
SELECT
    PROD_COMPANY,
    BUYER_NAME,
    SERVICE_COMPANY,
    UNLOAD_DATE,
    UNLOAD_TIME,
    BOOKING_NO,
    BATCH_NO,
    BATCH_ID,
    EXTENTION_NO,
    BATCH_AGAINST,
    COLOR,
    FABRIC_TYPE,
    GSM,
    LAST_PROCESS_ID,
    LAST_PRODUCTION_DATE,
    BATCH_QTY,
    B_SLITTING_QTY,
    A_SLITTING_QTY,
    DRY_QTY,
    FINISH_QNTY,
    GREY_QNTY,
    DELIVERY_QTY,
    GRAY_DELIVERY_QTY,
    REMARKS,
    Dyeing_Remarks,
    DYEING_RESULT

FROM final_data

WHERE NOT
(
    NVL(B_SLITTING_QTY, 0) = 0
    AND NVL(A_SLITTING_QTY, 0) = 0
    AND NVL(DRY_QTY, 0) = 0
)
ORDER BY UNLOAD_DATE ;

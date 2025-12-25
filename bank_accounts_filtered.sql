WITH bank_base AS (
    SELECT DISTINCT 
        CASE 
            WHEN ai."Application Number" IS NOT NULL THEN ai."Application Number"
            WHEN cb."Application Number" IS NOT NULL THEN cb."Application Number"
            WHEN g."Application Number" IS NOT NULL THEN g."Application Number"
            ELSE NULL
        END AS "Application Number",
        CASE
            WHEN ai."Customer Number" IS NOT NULL THEN ai."Neo CIF ID"
            WHEN cb."Co-Borrower Customer Number" IS NOT NULL THEN cb."Neo CIF"
            WHEN g."Guarantor Customer Number" IS NOT NULL THEN g."Neo CIF"
        END AS "Neo CIF ID",
        bank."Customer Number",
        bank."Bank Name",
        bank."Bank Account No",
        bank."IFSC",
        bank."Account Type",
        bank."Salary Account" AS "Salary Account",
        bank."Repayment Account" AS "Repayment Account",
        bank."Default Account" AS "Default Account",
        'BANK_DETAILS' as source_type
    FROM sf_neo_cas_lms."Bank Details" bank
    LEFT JOIN sf_neo_cas_lms."Co-Borrowers" cb 
        ON cb."Co-Borrower Customer Number" = bank."Customer Number"
    LEFT JOIN sf_neo_cas_lms."Guarantor" g 
        ON g."Guarantor Customer Number" = bank."Customer Number"
    LEFT JOIN sf_neo_cas_lms."Application Information" ai 
        ON ai."Customer Number" = bank."Customer Number"
	where 1=1
		and bank."Bank Account No" IS NOT NULL 
        -- and bank."IFSC" IS NOT NULL 
),

penny_base AS (
    SELECT 
		COALESCE(COALESCE(ai."Application Number", cb."Application Number"), g."Application Number") as "Application Number",
        COALESCE(COALESCE(ai."Neo CIF ID", cb."Neo CIF"), g."Neo CIF") as "Neo CIF ID",
		pd.customer_number,
        pd.response_custName,
        pd.response_custAcctNo as "Bank Account No",
        pd.reponse_custIfsc as "IFSC",
        pd.response_acValidationStatus,
        CASE 
            WHEN pd.fuzzy_match_score IS NOT NULL AND TRIM(pd.fuzzy_match_score) != '' 
            THEN CAST(pd.fuzzy_match_score AS NUMERIC) 
            ELSE NULL 
        END as fuzzy_score,
        'PENNY_DROP' as source_type
    FROM (
        SELECT 
            a.customer_number,
            a.response_data::JSON ->> 'acValidationStatus' AS response_acValidationStatus,
            a.response_data::JSON ->> 'custName' as response_custName,
            a.response_data::JSON ->> 'custAcctNo' as response_custAcctNo,
            a.response_data::JSON ->> 'custIfsc' as reponse_custIfsc,
            a.score as fuzzy_match_score,
			ROW_NUMBER() OVER(
            PARTITION BY 
                a.customer_number, 
                a.response_data::JSON ->> 'custAcctNo', 
                a.response_data::JSON ->> 'custIfsc' 
            ORDER BY 
                a.score::numeric DESC  
        ) as rn
        FROM SF_NEO_CAS_LMS."Penny Drop Data View SAARATHI" a
        WHERE a.customer_number IS NOT NULL
          AND a.response_data::JSON ->> 'acValidationStatus' = 'ACCOUNT_VALID'
		  and a.response_data like '{%'
    ) pd
	LEFT JOIN sf_neo_cas_lms."Application Information" ai 
        ON ai."Customer Number" = pd.customer_number
	LEFT JOIN sf_neo_cas_lms."Co-Borrowers" cb 
        ON cb."Co-Borrower Customer Number" = pd.customer_number
    LEFT JOIN sf_neo_cas_lms."Guarantor" g 
        ON g."Guarantor Customer Number" = pd.customer_number
    WHERE 1=1 
		and CASE 
            WHEN pd.fuzzy_match_score IS NOT NULL AND TRIM(pd.fuzzy_match_score) != '' 
            THEN CAST(pd.fuzzy_match_score AS NUMERIC) >= 50
            ELSE FALSE 
          END
		and rn = 1
),

emandate_base AS (
    SELECT
        base."Application Number",
        m."Neo CIF ID" as "Neo CIF ID",
        base.mandate_id,
        base.account_number as "Bank Account No",
        base.ifsc_code as "IFSC",
        base.bank_name,
        base.verification_status,
        'EMANDATE' as source_type
    FROM (
        SELECT
            "Application Number",
            account_number,
            bank_name,
            mandate_id,
            ifsc_code,
            verification_status,
            ROW_NUMBER() OVER(
                PARTITION BY mandate_id
                ORDER BY 
                    CASE verification_status
                        WHEN 50038 THEN 1
                        WHEN 50037 THEN 2
                        ELSE 3
                    END,
                    creation_time_stamp DESC
            ) as mrn
        FROM sf_neo_cas_lms."Instrument Details Nach SAARATHI"
        WHERE creation_time_stamp > DATE('2025-07-30')
          AND verification_status = 50038
    ) base
    LEFT JOIN (
        SELECT
            CASE
                WHEN entity_type = '["api_mandate"]'
                    THEN m_data -> 'others' ->> 'scheme_ref_number'
                WHEN entity_type = '["mandate"]'
                    THEN m_data ->> 'scheme_ref_number'
            END AS "Application Number",
            CASE
                WHEN entity_type = '["api_mandate"]'
                    THEN m_data -> 'others' ->> 'customer_ref_number'
                WHEN entity_type = '["mandate"]'
                    THEN m_data ->> 'customer_ref_number'
            END AS "Neo CIF ID",
            m_data ->> 'id' AS "Mandate ID",
            m_data ->> 'current_status' AS "Current Status",
            ROW_NUMBER() OVER(
                PARTITION BY m_data ->> 'id'
                ORDER BY 
                    CASE m_data ->> 'current_status'
                        WHEN 'success' THEN 1
                        WHEN 'register_success' THEN 2
                        WHEN 'failed' THEN 3
                        ELSE 4
                    END,
                    "creation_time_stamp" DESC
            ) as rn
        FROM (
            SELECT
                mr.*,
                COALESCE(
                    request_data::jsonb -> 'payload' -> 'api_mandate',
                    request_data::jsonb -> 'payload' -> 'mandate'
                ) AS m_data,
                request_data::jsonb ->> 'entities' AS entity_type
            FROM SF_NEO_INT.INT_SERVER_AUDIT_DET_FIS_INFO mr
            WHERE service_id = 'getMandateId Service'
        ) p
    ) m ON m."Application Number" = base."Application Number" 
       AND m."Mandate ID" = base.mandate_id 
       AND m.rn = 1
    WHERE base.mrn = 1
),

payment_base AS (
    SELECT DISTINCT
        ai."Application Number",
		ai."Customer Number",
        pd."Customer #" as "Neo CIF ID",
        pd."Loan Account #" as "Loan Account Number",
        pd."Beneficiary Account No" as "Bank Account No",
        pd."IFSC Code" as "IFSC",
        pd."Bank" as "Bank Name",
        pd."Beneficiary Account Type" as "Account Type",
        'PAYMENT_DETAILS' as source_type
    FROM sf_neo_cas_lms."Payment Details" pd
    LEFT JOIN sf_neo_cas_lms."Application Information" ai
        ON pd."Loan Account #" = ai."Loan Account No" and pd."Customer #" = ai."Neo CIF ID"
    WHERE pd."Beneficiary Account No" IS NOT NULL
),

unified_accounts AS (
    -- All unique account combinations from all sources including Payment Details
    SELECT DISTINCT
        COALESCE(COALESCE(COALESCE(b."Application Number", p."Application Number"), e."Application Number"), pay."Application Number") as "Application Number",
        COALESCE(COALESCE(COALESCE(b."Neo CIF ID", p."Neo CIF ID"), e."Neo CIF ID"), pay."Neo CIF ID") as "Neo CIF ID",
        COALESCE(COALESCE(b."Customer Number", p.customer_number), pay."Customer Number") as "Customer Number",
        COALESCE(COALESCE(COALESCE(b."Bank Account No", e."Bank Account No"), p."Bank Account No"), pay."Bank Account No") as "Bank Account No",
        COALESCE(COALESCE(COALESCE(b."IFSC", e."IFSC"), p."IFSC"), pay."IFSC") as "IFSC"
    FROM bank_base b
    FULL OUTER JOIN penny_base p 
        ON b."Customer Number" = p.customer_number 
        AND b."Bank Account No" = p."Bank Account No" 
        AND ((b."IFSC" IS NULL) OR b."IFSC" = p."IFSC")
    FULL OUTER JOIN emandate_base e 
        ON b."Neo CIF ID" = e."Neo CIF ID"
        AND COALESCE(b."Bank Account No", p."Bank Account No") = e."Bank Account No"
        AND ((b."IFSC" IS NULL) OR COALESCE(b."IFSC", p."IFSC") = e."IFSC")
    FULL OUTER JOIN payment_base pay
        ON COALESCE(b."Neo CIF ID", p."Neo CIF ID", e."Neo CIF ID") = pay."Neo CIF ID"
        AND COALESCE(COALESCE(b."Bank Account No", p."Bank Account No"), e."Bank Account No") = pay."Bank Account No"
        AND ((b."IFSC" IS NULL) OR COALESCE(COALESCE(b."IFSC", p."IFSC"), e."IFSC") = pay."IFSC")
)

,final_base as(
	SELECT DISTINCT
	    ua."Application Number",
		    CASE 
	        WHEN ( ai."Customer Number" IS NOT NULL or ai."Neo CIF ID" IS NOT NULL ) THEN 'Main Applicant'
	        WHEN ( cb."Co-Borrower Customer Number" IS NOT NULL or cb."Neo CIF" IS NOT NULL ) THEN 'Co-Borrower'
	        WHEN ( g."Guarantor Customer Number" IS NOT NULL or g."Neo CIF" IS NOT NULL ) THEN 'Guarantor'
	        ELSE 'Unknown'
	    END AS "Customer Type",
	    ua."Neo CIF ID",
	    ua."Customer Number",
	    ua."Bank Account No",
	    ua."IFSC",
	    COALESCE(COALESCE(b."Bank Name", e.bank_name),pay."Bank Name") as "Bank Name",
	    b."Account Type",
		CASE WHEN b."Salary Account" = 'Yes' THEN 'TRUE' ELSE 'FALSE' END AS "Salary Account",
		CASE WHEN b."Repayment Account" = 'true' THEN 'TRUE' 
			WHEN e.mandate_id is not null then 'TRUE' ELSE 'FALSE' END AS "Repayment Account",
		CASE
			when pay."Bank Account No" IS NOT NULL then 'TRUE'
	        WHEN b."Default Account" = 'true' THEN 'TRUE' 
	        ELSE 'FALSE' 
	    END AS "Default Account",
	    CASE 
			when pay."Bank Account No" IS NOT NULL 
			THEN 'TRUE' ELSE 'FALSE' 
		END as "Disbursement Account",
	    e.mandate_id as "E-mandate ID",
	    p.response_custName as "Penny Drop Account Name",
	    p.fuzzy_score as "Name Match Score",
	    
	    -- Status flags
	    CASE WHEN p."Bank Account No" IS NOT NULL THEN 'TRUE' ELSE 'FALSE' END as "Penny Drop Verified",
	    CASE WHEN e."Bank Account No" IS NOT NULL THEN 'TRUE' ELSE 'FALSE' END as "E-mandate Active",
		
	    
	    CASE 
	        WHEN pay."Bank Account No" IS NOT NULL THEN 
	            CASE 
	                WHEN p."Bank Account No" IS NOT NULL AND e."Bank Account No" IS NOT NULL 
	                    THEN 'Disbursed - Complete verification (Penny drop verified and e-mandate active)'
	                WHEN p."Bank Account No" IS NOT NULL AND e."Bank Account No" IS NULL 
	                    THEN 'Disbursed - Penny drop verified, e-mandate setup pending'
	                WHEN p."Bank Account No" IS NULL AND e."Bank Account No" IS NOT NULL 
	                    THEN 'Disbursed - E-mandate active, penny drop verification pending'
	                ELSE 'Disbursed - Verification pending (Both penny drop and e-mandate pending)'
	            END
	        WHEN p."Bank Account No" IS NOT NULL AND e."Bank Account No" IS NOT NULL 
	            THEN 'Complete - Penny drop verified and e-mandate active'
	        WHEN p."Bank Account No" IS NOT NULL AND e."Bank Account No" IS NULL 
	            THEN 'Penny Drop Only - E-mandate setup pending'
	        WHEN p."Bank Account No" IS NULL AND e."Bank Account No" IS NOT NULL 
	            THEN 'E-mandate Only - Penny drop verification pending'
	        ELSE 'None - Both penny drop and e-mandate pending'
	    END as "Verification Status"
	
	FROM unified_accounts ua
	LEFT JOIN bank_base b ON ua."Customer Number" = b."Customer Number" 
	                      AND ua."Bank Account No" = b."Bank Account No" 
	                      AND ua."IFSC" = b."IFSC"
	LEFT JOIN penny_base p ON ua."Customer Number" = p.customer_number 
	                       AND ua."Bank Account No" = p."Bank Account No" 
	                       AND ua."IFSC" = p."IFSC"
	LEFT JOIN emandate_base e ON ua."Neo CIF ID" = e."Neo CIF ID" 
	                          AND ua."Bank Account No" = e."Bank Account No" 
	                          AND ua."IFSC" = e."IFSC"
	LEFT JOIN payment_base pay
						    ON ua."Neo CIF ID" = pay."Neo CIF ID"
						    AND ua."Bank Account No" = pay."Bank Account No"
						    AND ua."IFSC" = pay."IFSC"
	LEFT JOIN sf_neo_cas_lms."Co-Borrowers" cb 
	    ON ( cb."Co-Borrower Customer Number" = ua."Customer Number" or cb."Neo CIF" = ua."Neo CIF ID" )
	LEFT JOIN sf_neo_cas_lms."Guarantor" g 
	    ON ( g."Guarantor Customer Number" = ua."Customer Number" or g."Neo CIF" = ua."Neo CIF ID" )
	LEFT JOIN sf_neo_cas_lms."Application Information" ai 
	    ON ( ai."Customer Number" = ua."Customer Number" or ai."Neo CIF ID" = ua."Neo CIF ID" )
	
	ORDER BY 
		"E-mandate Active" desc, "Penny Drop Verified" desc
)

select distinct
"Application Number"
,"Customer Number"
,"Customer Type"
,"Bank Account No"
,"Bank Name"
,"Account Type"
,"Repayment Account"
,"Disbursement Account"
,"Default Account"
,a.cust_name as "System Name"
,"Penny Drop Account Name"
,"Penny Drop Verified"
,"E-mandate Active"
from final_base
left join
(
	select
	ai."Application Number" as app_no
	,ai."Customer Number" as cust_no
	,ai."Customer Name" as cust_name
	from sf_neo_cas_lms."Application Information" ai
		
	union all
	
	select
	cb."Application Number" as app_no
	,cb."Co-Borrower Customer Number" as cust_no
	,cb."Co-Borrower Name" as cust_name
	from sf_neo_cas_lms."Co-Borrowers" cb
	
	union all
	
	select
	ga."Application Number" as app_no
	,ga."Guarantor Customer Number" as cust_no
	,ga."Guarantor Name" as cust_name
	from sf_neo_cas_lms."Guarantor" ga
) a on a.app_no = final_base."Application Number"
		and a.cust_no = final_base."Customer Number"
-- where final_base."Application Number" = ''
order by "Penny Drop Verified" desc, "E-mandate Active" desc


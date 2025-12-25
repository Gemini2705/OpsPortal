WITH participants AS (
    SELECT
        a."Application Number" AS app_no,
        a."Application Received Date" AS app_date,
        a."Customer Number" AS cust_no,
        'Primary Applicant' AS applicant_type
    FROM sf_neo_cas_lms."Application Information" a
    WHERE "Scheme Code" NOT IN ('CONNECTOR') 
      AND "scheme" NOT IN ('Connector Onboarding') 
      AND "Product Code" NOT IN ('CONNECTOR')

    UNION

    SELECT
        a."Application Number" AS app_no,
        a."Application Received Date" AS app_date,
        cb."Co-Borrower Customer Number" AS cust_no,
        'Co-Applicant' AS applicant_type
    FROM sf_neo_cas_lms."Application Information" a
    LEFT JOIN sf_neo_cas_lms."Co-Borrowers" cb
        ON a."Application Number" = cb."Application Number"
    WHERE cb."Co-Borrower Customer Number" IS NOT NULL
      AND "Scheme Code" NOT IN ('CONNECTOR') 
      AND "scheme" NOT IN ('Connector Onboarding') 
      AND "Product Code" NOT IN ('CONNECTOR')

    UNION

    SELECT
        a."Application Number" AS app_no,
        a."Application Received Date" AS app_date,
        g."Guarantor Customer Number" AS cust_no,
        'Guarantor' AS applicant_type
    FROM sf_neo_cas_lms."Application Information" a
    LEFT JOIN sf_neo_cas_lms."Guarantor" g 
        ON a."Application Number" = g."Application Number"
    WHERE g."Guarantor Customer Number" IS NOT NULL
      AND "Scheme Code" NOT IN ('CONNECTOR') 
      AND "scheme" NOT IN ('Connector Onboarding') 
      AND "Product Code" NOT IN ('CONNECTOR')
),

mobile_numbers AS (
    SELECT
        cd."Customer Number" AS cust_no,
        reverse(substring(reverse(cd."Mobile No"), 1, 10)) AS phone_number,
		case "Primary Mobile"
			when 'Yes' then 'Primary'
			else 'Secondary'
		end as "phone_number_type"
    FROM sf_neo_cas_lms."Communication Details" cd
    WHERE cd."Mobile No" IS NOT NULL
),

verified_numbers AS (
    SELECT 
        reverse(substring(reverse("phone_number"), 1, 10)) AS phone_number,
        MAX(CASE WHEN "Mobile Verified" = 'Yes' THEN 1 ELSE 0 END) AS is_verified
    FROM sf_neo_cas_lms."Mobile Otp Auth View"
    GROUP BY reverse(substring(reverse("phone_number"), 1, 10))
),

combined_check AS (
    SELECT
        p.app_no,
        p.applicant_type,
        p.cust_no,
        ci."Customer Name" AS customer_name,
        m.phone_number,
		m.phone_number_type,
        COALESCE(v.is_verified, 0) AS is_verified
    FROM participants p
    LEFT JOIN sf_neo_cas_lms."Customer" ci
        ON p.cust_no = ci."Customer Number"
    LEFT JOIN mobile_numbers m
        ON p.cust_no = m.cust_no
    LEFT JOIN verified_numbers v
        ON m.phone_number = v.phone_number
	--where p.app_no in (select "Application Number" from sf_neo_cas_lms."Disbursal Details" where "Disbursal Status" = 'Disbursal Approved')
),

finale as (
	SELECT distinct
	    cc.app_no,
	    cc.applicant_type,
	    cc.cust_no AS customer_number,
	    cc.customer_name,
	    cc.phone_number,
		cc.phone_number_type,
	    CASE 
	        WHEN cc.phone_number IS NULL THEN 'No mobile number found'
	        WHEN cc.is_verified = 1 THEN 'Verified'
	        ELSE 'Not Verified'
	    END AS verification_status
	FROM combined_check cc
	ORDER BY app_no DESC, applicant_type
)

select 
*
from finale
-- where app_no = 'APPL00008181' -- Filter For Application Number
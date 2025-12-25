with all_cust as (
	select
	ai."Application Number" as app_no
	,'Main Applicant' as role
	,ai."Customer Number" as cust_no
	,ai."Neo CIF ID" as neo_cif_id
	,ai."Customer Name" as cust_name
	,'Main Applicant' as relation
	,cust."Identification Type" as id_type
	,cust."Identification Number" as id_num
	from sf_neo_cas_lms."Application Information" ai
	left join sf_neo_cas_lms."Customer" cust 
		on cust."Customer Number" = ai."Customer Number"
		
		
	union all
	
	select
	cb."Application Number" as app_no
	,'Co-Borrower' as role
	,cb."Co-Borrower Customer Number" as cust_no
	,cb."Neo CIF" as neo_cif_id
	,cb."Co-Borrower Name" as cust_name
	,cb."Relationship with Applicant" as relation
	,cust."Identification Type" as id_type
	,cust."Identification Number" as id_num
	from sf_neo_cas_lms."Co-Borrowers" cb
	left join sf_neo_cas_lms."Customer" cust
		on cust."Customer Number" = cb."Co-Borrower Customer Number"
	
	union all
	
	select
	ga."Application Number" as app_no
	,'Guarantor' as role
	,ga."Guarantor Customer Number" as cust_no
	,ga."Neo CIF" as neo_cif_id
	,ga."Guarantor Name" as cust_name
	,ga."Relationship with Applicant" as relation
	,cust."Identification Type" as id_type
	,cust."Identification Number" as id_num
	from sf_neo_cas_lms."Guarantor" ga
	left join sf_neo_cas_lms."Customer" cust
		on cust."Customer Number" = ga."Guarantor Customer Number"
),

disbursed_apps as (
	WITH base_data AS (
	    SELECT 
	        dd."Application Number" as application_number,
	        dd."Loan Account Number" as loan_account_number,
	        ai."Customer Name" as customer_name,
	        dd."Disbursal Date" as disbursal_date_ts,
	        dd."First Disbursal Date" as first_disbursal_date_ts,
	        dd."Initiation By User Name" as co_code,
	        round(dd."Disbursal Amount", 0) as disbursal_amount,
	        round((dd."Disbursal Amount" + dd."Adjustment Amount"), 0) as actual_disbursal_amount,
			TO_CHAR(DATE(dd."Disbursal Date"), 'YYYY_MM') AS disb_month,
	        to_char(date(dd."First Disbursal Date"), 'YYYY_MM') as first_disb_month,
	        row_number() over (partition by dd."Loan Account Number" order by "Disbursal Entry Id") as disbursal_no,
	        
	        case when ai."Product Type Code" = 'PF' then 'Unsecured' else 'Secured' end as product_type,
	        ai."Sourcing RM Name" as sourcing_rm_name,
	        ai."Sourcing RM Code" as sourcing_rm_code,
	        ai."Branch Code" as branch_code,
	        ai."Branch Name" as branch_name,
	        ai."Existing Customer" as existing_customer,
	        ai."Application Received Date" as application_received_date_ts,
	        ai."Disbursal Status" as current_disb_status,
	        case when ai."Loan Application Type" like 'Balance Transfer%' then 'BT' else 'Non-BT' end as loan_purpose,
	        ai.product,
	        substring(ai."Branch Code", 1, 2) as state_name,
	        ai."Sanction Tenure" as sanctioned_tenure,
	        ai."Sanctioned ROI" as sanctioned_roi,
	        round(ai."Sanction Loan Amount", 0) as sanction_loan_amount,
	        ai."Sanction Date" as sanctioned_date_ts,
	        ld."Loan Status" as loan_status
	    FROM sf_neo_cas_lms."Disbursal Details" dd
	    LEFT JOIN sf_neo_cas_lms."Application Information" ai 
	        ON ai."Application Number" = dd."Application Number" 
	        AND ai."Loan Account No" = dd."Loan Account Number"
	    LEFT JOIN sf_neo_cas_lms."Loan Details" ld 
	        ON ai."Loan Account No" = ld."Loan Account #"
	    WHERE dd."Disbursal Status" = 'Disbursal Approved'
	        AND dd."Disbursal Operation Id" IS NOT NULL
	
	    UNION ALL
	
	    SELECT 
	        ai."Application Number" as application_number,
	        ld."Loan Account #" as loan_account_number,
	        ai."Customer Name" as customer_name,
	        ai."Last Disbursal Date" as disbursal_date_ts,
	        ai."First Disbursal Date" as first_disbursal_date_ts,
	        ai."Credit Officer Name" as co_code,
	        ld."Disbursed Loan Amount" as disbursal_amount,
	        ld."Disbursed Loan Amount" as actual_disbursal_amount,
	        to_char(date(ai."First Disbursal Date"), 'YYYY_MM') as disb_month,
	        to_char(date(ai."First Disbursal Date"), 'YYYY_MM')  as first_disb_month,
	        0 as disbursal_no,
	        
	        case when ai."Product Type Code" = 'PF' then 'Unsecured' else 'Secured' end as product_type,
	        ai."Sourcing RM Name" as sourcing_rm_name,
	        ai."Sourcing RM Code" as sourcing_rm_code,
	        ai."Branch Code" as branch_code,
	        ai."Branch Name" as branch_name,
	        ai."Existing Customer" as existing_customer,
	        ai."Application Received Date" as application_received_date_ts,
	        ai."Disbursal Status" as current_disb_status,
	        case when ai."Loan Application Type" like 'Balance Transfer%' then 'BT' else 'Non-BT' end as loan_purpose,
	        ai.product,
	        substring(ai."Branch Code", 1, 2) as state_name,
	        ai."Sanction Tenure" as sanctioned_tenure,
	        ai."Sanctioned ROI" as sanctioned_roi,
	        round(ai."Sanction Loan Amount", 0) as sanction_loan_amount,
	        ai."Sanction Date" as sanctioned_date_ts,
	        ld."Loan Status" as loan_status
	    FROM sf_neo_cas_lms."Loan Details" ld
	    LEFT JOIN sf_neo_cas_lms."Application Information" ai 
	        ON ai."Application Number" = ld."File No"
	    WHERE ld."Loan Status" IN ('C', 'X')
	        AND NOT EXISTS (
	            SELECT 1 
	            FROM sf_neo_cas_lms."Disbursal Details" dd 
	            WHERE dd."Loan Account Number" = ld."Loan Account #"
	                AND dd."Disbursal Status" = 'Disbursal Approved'
	                AND dd."Disbursal Operation Id" IS NOT NULL
	        )
	),
	
	loan_aggregates AS (
	    SELECT 
	        base_data.application_number,
	        base_data.loan_account_number,
	        base_data.customer_name,
	        base_data.product_type,
	        base_data.loan_purpose,
	        base_data.product,
	        base_data.loan_status,
	        case when base_data.loan_status in ('C', 'X') then 'closed_cancelled' else 'disbursed' end as record_type,
	        base_data.disb_month,
	        date(base_data.sanctioned_date_ts) as sanctioned_date,
	        date(base_data.disbursal_date_ts) as disbursal_date,
	        date(base_data.application_received_date_ts) as application_received_date,
	        date(base_data.first_disbursal_date_ts) as first_disbursal_date,
	        case when base_data.disbursal_no = 1 then (greatest(0, round(extract(epoch from (base_data.disbursal_date_ts - base_data.application_received_date_ts))/86400.0, 2))) else null end as l2d_tat,
	        greatest(0, round(extract(epoch from (base_data.sanctioned_date_ts - base_data.application_received_date_ts))/86400.0, 2)) as l2s_tat,
	        base_data.co_code,
	        base_data.sourcing_rm_code,
	        base_data.sourcing_rm_name,
	        base_data.branch_name,
	        base_data.branch_code,
	        base_data.state_name,
	        base_data.existing_customer,
	        base_data.sanctioned_tenure,
	        base_data.sanctioned_roi,
	        base_data.current_disb_status,
	        base_data.disbursal_no,
	        
	        case when base_data.disbursal_no = 1 OR  base_data.loan_status in ('C', 'X') then base_data.sanction_loan_amount else 0 end as sanctioned_loan_amount, 
	        base_data.disbursal_amount as total_disbursed_amount,  
	        base_data.actual_disbursal_amount, 
	        
	        case 
	            when  base_data.loan_status in ('C', 'X') then null
	            when base_data.disbursal_no = max(base_data.disbursal_no) over (partition by base_data.loan_account_number)
	            then base_data.sanction_loan_amount - sum(base_data.disbursal_amount) over (partition by base_data.loan_account_number)
	            else 0 
	        end as disbursal_left,
	        
	        case when base_data.disbursal_no = 1 OR  base_data.loan_status in ('C', 'X') then 1 else 0 end as total_loans
	
	    FROM base_data
	)
	
	SELECT distinct
	*
	FROM loan_aggregates la
	where loan_status = 'A'
	ORDER BY application_number
),

relevant_apps as (
	select
	ai."Application Number"
	from sf_neo_cas_lms."Application Information" ai
	WHERE 1=1
        AND (ai."Scheme Code" NOT IN ('CONNECTOR') 
             OR ai."scheme" NOT IN ('Connector Onboarding') 
             OR ai."Product Code" NOT IN ('CONNECTOR'))
		AND ai."Application Number" NOT IN ('APPL00000787', 'APPL00000282', 'APPL00000309', 'APPL00003680')
		and ai."Neo CIF ID" is not null -- Have to update this check later. 
),

-- New Current Staging CTE

current_stage as (
	select
	"Application Number" as application_number
	,case	
		when "Application Number" in (select application_number from disbursed_apps) then 'Disbursed'
		else 'Not Disbursed'
	end as current_stage
	from relevant_apps
),

base_data as (
    select
        ai.*
        ,case 
            when ai.app_no in (select distinct application_number from disbursed_apps) then 1
            else 0
        end as disb_flag
		,coalesce(cs.current_stage,'NOT FOUND') as current_stage
    from all_cust ai
	left join current_stage cs on cs.application_number = ai.app_no
	where ai.app_no in (select * from relevant_apps)
    order by 1,3
),

id_matches as (
    select 
        a.app_no as "Application Number",
        a.cust_no as "Customer Number",
		a.neo_cif_id as "Neo CIF ID",
        a.cust_name as "Customer Name",
		a.id_type as "Identification Type",
        a.id_num as "Identification Number",
        a.role as "Role",
		a.relation as "Relation",
        a.disb_flag as "Disbursed Flag",
		a.current_stage as "Current Stage",
        b.app_no as "Matching Application Number",
        b.cust_no as "Matching Application's Customer Number",
		b.neo_cif_id as "Matching Application's Neo CIF ID",
        b.cust_name as "Matching Application's Customer Name",
		b.id_type as "Matching Application's Identification Type",
		b.id_num as "Matching Application's Identification Number",
        b.role as "Matching Application's Role",
		b.relation as "Matching Application's Relation",
        b.disb_flag as "Matching Application's Disbursed Flag",
		b.current_stage as "Matching Application's Current Stage",
		coalesce((a.disb_flag + b.disb_flag),0) as no_of_disbursed_apps
    from base_data a
    left join base_data b
        on a.id_num is not null
       and b.id_num = a.id_num
       and a.app_no <> b.app_no
)
, flags as (
    select 
        im.*,
        case 
            when im."Matching Application Number" is null then 1 else 0
        end as no_match_found,
        case 
            when im."Matching Application Number" is not null 
                 and im."Application Number" is not null
                 and no_of_disbursed_apps = 0
            then 1 else 0
        end as non_disbursed_match_found,
        case 
            when im."Matching Application Number" is not null 
                 and no_of_disbursed_apps > 0
            then 1 else 0
        end as disbursed_match_found
    from id_matches im
)

select distinct 
case
    when no_match_found = 1 then 'No Match Found'
    when non_disbursed_match_found = 1 then 'Non-Disbursed Match Found'
    when disbursed_match_found = 1 then 'Disbursed Match Found'
    else 'Unknown'
end as match_status,
"Identification Type",
-- "Identification Number",
LPAD(RIGHT("Identification Number", 4), LENGTH("Identification Number"), 'x') AS "Identification Number",
"Application Number",
"Customer Number",
-- "Neo CIF ID",
"Customer Name",
"Role",
-- "Relation",
-- "Disbursed Flag",
"Current Stage",
"Matching Application's Identification Type",
-- "Matching Application's Identification Number",
LPAD(RIGHT("Matching Application's Identification Number", 4), LENGTH("Matching Application's Identification Number"), 'x') AS "Matching Application's Identification Number",
"Matching Application Number",
"Matching Application's Customer Number",
-- "Matching Application's Neo CIF ID",
"Matching Application's Customer Name",
"Matching Application's Role",
-- "Matching Application's Relation",
-- "Matching Application's Disbursed Flag",
"Matching Application's Current Stage"
-- no_of_disbursed_apps
-- no_match_found,
-- non_disbursed_match_found,
-- disbursed_match_found,
from flags
WHERE "Current Stage" <> 'NOT FOUND'
AND ("Matching Application's Current Stage" <> 'NOT FOUND' OR "Matching Application's Current Stage" IS NULL)
--and "Application Number" = '' -- Filter for Application Number
ORDER BY 
	case
	    when no_match_found = 1 then 'No Match Found'
	    when non_disbursed_match_found = 1 then 'Non-Disbursed Match Found'
	    when disbursed_match_found = 1 then 'Disbursed Match Found'
	    else 'Unknown'
	end,
    "Application Number",
	"Customer Number",
    "Identification Number"

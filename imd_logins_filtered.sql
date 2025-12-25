with base as(
	select
	ai.*
	from sf_neo_cas_lms."Application Information" ai
	where 1=1
		AND (ai."Scheme Code" NOT IN ('CONNECTOR') 
			OR ai."scheme" NOT IN ('Connector Onboarding') 
			OR ai."Product Code" NOT IN ('CONNECTOR'))
		AND ai."Application Number" NOT IN ('APPL00000787', 'APPL00000282', 'APPL00000309', 'APPL00003680')
),

paid_in_mcas as(
	SELECT distinct
    application_number, 
    create_timestamp::date AS imd_paid_ts, 
    amount_to_pay	
    FROM sf_neo_cas_lms."Cashfree IMD Mcas View SAARATHI"
    WHERE submit_date IS NOT NULL
    AND payment_status = 'PAID'
    AND create_timestamp >= DATE '2025-08-01'
    and (
        amount_to_pay BETWEEN (0.95 * 1180) AND (1.05 * 1180)
        OR amount_to_pay = 999
    )
),

paid_in_cas as(
	SELECT distinct
    application_number,
    creation_time_stamp::date AS imd_paid_ts,
    amount_to_pay
    FROM sf_neo_cas_lms."Cashfree IMD CAS View SAARATHI"
    WHERE payment_status = 'Paid'
    AND creation_time_stamp >= DATE '2025-08-01'
    and (
        amount_to_pay BETWEEN (0.95 * 1180) AND (1.05 * 1180)
        OR amount_to_pay = 999
    )
),

disbursed_apps as(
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
	        end as disbursal_left, -- update as when get's right column
	        
	        case when base_data.disbursal_no = 1 OR  base_data.loan_status in ('C', 'X') then 1 else 0 end as total_loans
	
	    FROM base_data
	)
	
	SELECT distinct
	*
	FROM loan_aggregates la
	ORDER BY application_number
),

paid_in_pg as (
	with base as(
		select distinct
		*
		from (
			SELECT
			pg_process_id,
			elem->>'payment_status' AS payment_status,
			elem->>'payment_amount' AS payment_amount,
			customer_phone,
			creation_time_stamp::date
			FROM sf_neo_int.pay_gateway_rqst_log_fis_info
			CROSS JOIN LATERAL jsonb_array_elements(response_body::jsonb) AS elem
			WHERE response_body LIKE '[%'
			AND elem->>'payment_status' = 'SUCCESS'
			AND creation_time_stamp >= DATE '2025-08-01'
		) a
		WHERE (a.payment_amount::NUMERIC BETWEEN (0.95 * 1180) AND (1.05 * 1180)
				 OR a.payment_amount::NUMERIC = 999)
		order by 4
	),
	
	all_cust as (
		select
		ai."Application Number" as app_no
		,'Main Applicant' as role
		,ai."Customer Number" as cust_no
		,ai."Neo CIF ID" as neo_cif_id
		,ai."Customer Name" as cust_name
		,'Main Applicant' as relation
		,cust."Mobile No"
		,case
			when cust."Primary Mobile" = 'Yes' then 'Primary'
			else 'Secondary'
		end as phone_number_type
		from sf_neo_cas_lms."Application Information" ai
		left join sf_neo_cas_lms."Communication Details" cust 
			on cust."Customer Number" = ai."Customer Number"
			
			
		union all
		
		select
		cb."Application Number" as app_no
		,'Co-Borrower' as role
		,cb."Co-Borrower Customer Number" as cust_no
		,cb."Neo CIF" as neo_cif_id
		,cb."Co-Borrower Name" as cust_name
		,cb."Relationship with Applicant" as relation
		,cust."Mobile No"
		,case
			when cust."Primary Mobile" = 'Yes' then 'Primary'
			else 'Secondary'
		end as phone_number_type
		from sf_neo_cas_lms."Co-Borrowers" cb
		left join sf_neo_cas_lms."Communication Details" cust
			on cust."Customer Number" = cb."Co-Borrower Customer Number"
		
		union all
		
		select
		ga."Application Number" as app_no
		,'Guarantor' as role
		,ga."Guarantor Customer Number" as cust_no
		,ga."Neo CIF" as neo_cif_id
		,ga."Guarantor Name" as cust_name
		,ga."Relationship with Applicant" as relation
		,cust."Mobile No"
		,case
			when cust."Primary Mobile" = 'Yes' then 'Primary'
			else 'Secondary'
		end as phone_number_type
		from sf_neo_cas_lms."Guarantor" ga
		left join sf_neo_cas_lms."Communication Details" cust
			on cust."Customer Number" = ga."Guarantor Customer Number"
	),
	
	final_base as (
		select
		a.*
		,ai."Application Received Date"
		from (
			select
			b.pg_process_id
			,b.payment_status
			,b.payment_amount
			,b.creation_time_stamp
			,b.customer_phone
			,ac.phone_number_type
			,ac.app_no
			,ac.role
			,ac.cust_no
			,ac.neo_cif_id
			,ac.cust_name
			,ac.relation
			,row_number() over(
				partition by 
					app_no,
					pg_process_id
				order by
					case
						when role = 'Main Applicant' then 1
						when role = 'Co-Borrower' then 2
						when role = 'Guarantor' then 3
						else 4
					end
			) as rn
			from base b
			left join all_cust ac on ac."Mobile No" = b.customer_phone
			where ac.neo_cif_id is not null
		) a
		left join sf_neo_cas_lms."Application Information" ai
			on ai."Application Number" = a.app_no
		where a.rn = 1
		order by app_no, pg_process_id
	),
	
	data_dump as(
		select
		*
		,row_number() over(
			partition by 
				pg_process_id
			order by
				diff_in_days
		) as priority
		from (
			select distinct
			f.*
			,ABS(creation_time_stamp::date - "Application Received Date"::date) AS diff_in_days
			,count(customer_phone) over (
				partition by
					pg_process_id
			)
			from final_base f
			order by 16 desc,customer_phone
		)
	)
	
	select
	*
	from data_dump
	where priority = 1
),

logins as (
	select
	b.*
	,case
		when b."Application Number" in (select distinct application_number from paid_in_mcas) then 1
		when b."Application Number" in (select distinct application_number from paid_in_cas) then 1
		when b."Application Number" in (select distinct application_number from disbursed_apps) then 1
		when b."Application Number" in (select distinct app_no from paid_in_pg) then 1
		when b."Application Received Date" < date '2025-08-01' then 1
		else 0
	end as login_flag
	,case
		when b."Application Number" in (select distinct application_number from paid_in_mcas) then 'Paid in MCas View'
		when b."Application Number" in (select distinct application_number from paid_in_cas) then 'Paid in Cas View'
		when b."Application Number" in (select distinct application_number from disbursed_apps) then 'Disbursed Application'
		when b."Application Number" in (select distinct app_no from paid_in_pg) then 'Paid in Payment Gateway View'
		when b."Application Received Date" < date '2025-08-01' then 'Pre-August Application'
		else 'Not Paid'
	end as remarks
	from base b
)



select
"Application Number"
,"Customer Number"
,"Neo CIF ID"
,"Customer Name"
,"Application Received Date"
,login_flag
,remarks
from logins
where "Application Number" = 'APPL00001080'
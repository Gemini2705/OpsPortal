with participants as (
	select
	ai."Application Number" as app_no
	,'Main Applicant' as role
	,ai."Customer Number" as cust_no
	,ai."Neo CIF ID" as neo_cif_id
	,ai."Customer Name" as cust_name
	,'Main Applicant' as relation
	,cust."Identification Number" as pan_num
	from sf_neo_cas_lms."Application Information" ai
	left join sf_neo_cas_lms."Customer" cust
		on cust."Customer Number" = ai."Customer Number" and cust."Identification Type" = 'PAN'
		
	union all
	
	select
	cb."Application Number" as app_no
	,'Co-Borrower' as role
	,cb."Co-Borrower Customer Number" as cust_no
	,cb."Neo CIF" as neo_cif_id
	,cb."Co-Borrower Name" as cust_name
	,cb."Relationship with Applicant" as relation
	,cust."Identification Number" as pan_num
	from sf_neo_cas_lms."Co-Borrowers" cb
	left join sf_neo_cas_lms."Customer" cust
		on cust."Customer Number" = cb."Co-Borrower Customer Number" and cust."Identification Type" = 'PAN'
	
	union all
	
	select
	ga."Application Number" as app_no
	,'Guarantor' as role
	,ga."Guarantor Customer Number" as cust_no
	,ga."Neo CIF" as neo_cif_id
	,ga."Guarantor Name" as cust_name
	,ga."Relationship with Applicant" as relation
	,cust."Identification Number" as pan_num
	from sf_neo_cas_lms."Guarantor" ga
	left join sf_neo_cas_lms."Customer" cust
		on cust."Customer Number" = ga."Guarantor Customer Number" and cust."Identification Type" = 'PAN'
)

,disbursed_apps as (
	WITH base_data AS (
	    SELECT 
	        dd."Application Number" as application_number,
	        coalesce(dd."Loan Account Number",ai."Loan Account No") as loan_account_number,
	        ai."Customer Name" as customer_name,
	        dd."Disbursal Date" as disbursal_date_ts,
	        dd."First Disbursal Date" as first_disbursal_date_ts,
	        coalesce(dd."Initiation By User Name",ai."Credit Officer Name") as co_code,
	        round(dd."Disbursal Amount", 0) as disbursal_amount,
	        round((dd."Disbursal Amount" + dd."Adjustment Amount"), 0) as actual_disbursal_amount,
			TO_CHAR(DATE(dd."Disbursal Date"), 'YYYY_MM') AS disb_month,
	        to_char(date(dd."First Disbursal Date"), 'YYYY_MM') as first_disb_month,
			"Disbursal No." as disbursal_no,
	        row_number() over (partition by dd."Application Number" order by "Disbursal Entry Id") as disbursal_rank,
	        
	        case when ai."Product Type Code" = 'PF' then 'Unsecured' else 'Secured' end as product_type,
				case when ai."Application Number" = 'APPL00000041' then 'Mr Krishna H'
				     when ai."Application Number" = 'APPL00000892' then 'Mr Arun Kumar'
				     when ai."Application Number" = 'APPL00000791' then 'Mr Aravind AR'
				     when ai."Application Number" = 'APPL00000314' then 'Mr Sai Kumar'
				     when ai."Application Number" = 'APPL00000314' then 'Mr Sai Kumar'
				     when ai."Application Number" = 'APPL00000859' then 'Mr Bhaleti Madhu'
				     when ai."Application Number" = 'APPL00001487' then 'Mr Siva SankaraRao'
				     when ai."Application Number" = 'APPL00001487' then 'Mr Siva SankaraRao'
				     when ai."Application Number" = 'APPL00000032' then 'Mr Shivaraj Kumar'
				     when ai."Application Number" = 'APPL00000848' then 'Mr M Anil Kumar'
				     when ai."Application Number" = 'APPL00000930' then 'Mr Bhaleti Madhu'
				     when ai."Application Number" = 'APPL00001303' then 'Mr Sammeta Ratnakar'
				     when ai."Application Number" = 'APPL00003922' then 'Mr Thammanaveni Ramesh'
				     when ai."Application Number" = 'APPL00005094' then 'Mr Thammanaveni Ramesh'
				else ai."Sourcing RM Name" end as sourcing_rm_name,
				
				case when ai."Application Number" = 'APPL00000041' then 'sf0083'
				     when ai."Application Number" = 'APPL00000892' then 'sf0082'
				     when ai."Application Number" = 'APPL00000791' then 'sf0137'
				     when ai."Application Number" = 'APPL00000314' then 'sf0046'
				     when ai."Application Number" = 'APPL00000314' then 'sf0046'
				     when ai."Application Number" = 'APPL00000859' then 'sf0233'
				     when ai."Application Number" = 'APPL00001487' then 'sf0106'
				     when ai."Application Number" = 'APPL00001487' then 'sf0106'
				     when ai."Application Number" = 'APPL00000032' then 'sf0080'
				     when ai."Application Number" = 'APPL00000848' then 'sf0257'
				     when ai."Application Number" = 'APPL00000930' then 'sf0233'
				     when ai."Application Number" = 'APPL00001303' then 'sf0246'
				     when ai."Application Number" = 'APPL00003922' then 'sf0187'
				     when ai."Application Number" = 'APPL00005094' then 'sf0187'
				else ai."Sourcing RM Code" end as sourcing_rm_code,
	        CASE when ai."Application Number" in ('APPL00002567', 'APPL00003323', 'APPL00003972') then 'TS06' else ai."Branch Code" end as branch_code,
	        CASE when ai."Application Number" in ('APPL00002567', 'APPL00003323', 'APPL00003972') then 'Mahbubnagar' else ai."Branch Name" end as branch_name,
	        ai."Existing Customer" as existing_customer,
	        ai."Application Received Date" as application_received_date_ts,
	        case when ai."Loan Application Type" like 'Balance Transfer%' then 'BT' else 'Non-BT' end as loan_purpose,
	        ai.product,
	        substring(ai."Branch Code", 1, 2) as state_name,
	        ai."Sanction Tenure" as sanctioned_tenure,
	        ai."Sanctioned ROI" as sanctioned_roi,
	        round(ai."Sanction Loan Amount", 0) as sanction_loan_amount,
	        ai."Sanction Date" as sanctioned_date_ts,
			dd."Disbursal Status" as disbursal_status,
			ld."Loan Status" as loan_status
	    FROM sf_neo_cas_lms."Disbursal Details" dd
	    LEFT JOIN sf_neo_cas_lms."Application Information" ai 
	        ON ai."Application Number" = dd."Application Number" 
		LEFT JOIN sf_neo_cas_lms."Loan Details" ld 
	        ON ai."Application Number" = ld."File No"
	    WHERE dd."Disbursal Status" = 'Disbursal Approved'
	        AND dd."Disbursal Operation Id" IS NOT NULL
	),
	
	loan_aggregates AS (
	    SELECT 
	        base_data.application_number,
	        base_data.loan_account_number,
	        base_data.customer_name,
	        base_data.loan_purpose,
	        base_data.product_type,
	        base_data.product,
			case when base_data.loan_status in ('C') then 'Closed' else 'Active' end as record_type,
	        base_data.disb_month,
	        date(base_data.sanctioned_date_ts) as sanctioned_date,
	        date(base_data.disbursal_date_ts) as disbursal_date,
	        date(base_data.application_received_date_ts) as application_received_date,
	        date(base_data.first_disbursal_date_ts) as first_disbursal_date,
	        case when base_data.disbursal_rank = 1 then (greatest(0, round(extract(epoch from (base_data.disbursal_date_ts - base_data.application_received_date_ts))/86400.0, 2))) else null end as l2d_tat,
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
	        base_data.disbursal_no,
	
			case when base_data.disbursal_rank = 1 then base_data.sanction_loan_amount else 0 end as sanctioned_loan_amount, 
	        base_data.disbursal_amount as total_disbursed_amount,  
	        base_data.actual_disbursal_amount, 
	        
	        case 
	            when base_data.disbursal_rank = max(base_data.disbursal_rank) over (partition by base_data.application_number)
	            then base_data.sanction_loan_amount - sum(base_data.disbursal_amount) over (partition by base_data.application_number)
	            else 0 
	        end as disbursal_left, 
	        
	        case when base_data.disbursal_rank = 1 then 1 else 0 end as total_loans
	
	    FROM base_data
		where loan_status in ('A','C')
	)
	
	SELECT 
	    la.*
	FROM loan_aggregates la
	ORDER BY application_number, loan_account_number, disbursal_no
)

,base as(
	select
	p.*
	,case
		when da.application_number is null then 0
		else 1 
	end as disbursed_flag
	,da.application_received_date
	,da.first_disbursal_date
	,case 
		when p.pan_num is null then 0
		else 1
	end as pan_given
	from participants p
	left join disbursed_apps da
		on da.application_number = p.app_no and da.disbursal_no = 1
)--select*from base order by pan_given

,pan_val_api as(
	select
	a.id as unique_id
	,split_part(a.request_reference_number, '_', 1) AS application_number
	,split_part(a.request_reference_number, '_', 2) AS customer_number
	
	,a.creation_time_stamp
	,a.request_data::JSON ->> 'pan' as request_data_pan
	,a.request_timestamp
	,response_status
	
	,a.response_data::JSON ->> 'txn_id' as response_txn_id
	,a.response_data::JSON ->> 'message' as response_message
	,a.response_data::JSON ->> 'status' as response_status
	,a.response_data::JSON -> 'result' ->> 'user_full_name' as response_user_full_name
	,a.response_data::JSON -> 'result' ->> 'pan_status' as response_pan_status
	,a.response_data::JSON -> 'result' ->> 'pan_number' as response_pan_number
	,a.response_data::JSON -> 'result' ->> 'pan_type' as response_pan_type
	,a.response_timestamp
	,row_number() over(partition by a.response_data::JSON -> 'result' ->> 'pan_number' order by case when a.response_data::JSON -> 'result' ->> 'pan_status' = 'VALID' then 1 else 2 end,a.response_timestamp desc) as rn
	
	
	from
	sf_neo_cas_lms."PAN validation Data View Saarathi" a
)

,joined as (
	select distinct
	b.*
	,pva.*
	,case
		when pva.response_pan_number is null then 0
		else 1
	end as pan_check_initiated
	,case 
		when response_pan_status = 'VALID' then 1
		else 0
	end as pan_check_succesful
	from base b
	left join pan_val_api pva
		on b.pan_num = pva.response_pan_number and pva.rn = 1
) 
select
app_no as "Application Number"
,cust_no as "Customer Number"
,role as "Applicant Type"
,pan_num as "PAN Number"
,cust_name as "System Name"
,pan_given as "PAN Present Flag"
,pan_check_initiated
,response_pan_number as "Response PAN Number"
,response_user_full_name as "Response Name"
,pan_check_succesful
from joined
-- where app_no = ''

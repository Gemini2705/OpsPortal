WITH processed AS (
  SELECT
    "application_number",
    CASE
      WHEN "documents_name" = 'Sanction Letters, Key Fact Sheet'
        THEN 'Sanction Letters, Key Fact Sheet, Repayment Schedule'
      ELSE "documents_name"
    END AS "Documents Name",
    "request_type",
    "e_sign_status",
    CASE
      WHEN "e_sign_status" = 'ERROR' THEN 'NOT COMPLETED: An Unknown error occurred.'
      WHEN "e_sign_status" = 'INITIATED' THEN 'NOT COMPLETED: Request has been initiated with Legality.'
      WHEN "e_sign_status" = 'SENT' THEN 'NOT COMPLETED: E-sign request sent to customer via Legality, awaiting signature.'
      WHEN "e_sign_status" = 'NO ONE SIGNED' THEN 'NOT COMPLETED: E-sign request sent to customer via Legality, awaiting signature.'
      WHEN "e_sign_status" = 'CUSTOMER PARTIALLY SIGNED' THEN 'NOT COMPLETED: One or more required signatories (Borrower, Co-borrower, or Guarantor) have not signed.'
      WHEN "e_sign_status" = 'CUSTOMER FULLY SIGNED' THEN 'NOT COMPLETED: Customer has signed all documents; Saarathi’s signature is pending.'
      WHEN "e_sign_status" = 'COMPLETED' THEN 'COMPLETED'
      ELSE 'NOT COMPLETED'
    END AS "Status Remarks",
    "initiated_by",
    "stage"
  FROM sf_neo_cas_lms.ESIGN_GEN_EXCHANGE_REC_INFO
  WHERE "e_sign_status" IS NOT NULL AND "request_status" = 'SUCCESS'
)
SELECT
  "application_number" as "Application Number",
  STRING_AGG(DISTINCT "Documents Name", ', ' ORDER BY "Documents Name") AS "Documents Name",
  "request_type",
  CASE
    WHEN "e_sign_status" = 'SENT' THEN 'NO ONE SIGNED'
  ELSE "e_sign_status"
  END AS "e_sign_status",
  "Status Remarks",
  "initiated_by",
  "stage"
FROM processed
-- where "application_number" = '' -- Filter For Application Number
GROUP BY
  "application_number",
  "request_type",
  "e_sign_status",
  "Status Remarks",
  "initiated_by",
  "stage"
ORDER BY "application_number", "Documents Name" DESC;
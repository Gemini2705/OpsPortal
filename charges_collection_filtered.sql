SELECT 
    C."Application Number",
	API."Customer Name",
	C."Charge Name",
    C."Effective Charge Amount",
   	C."Disbursal ID",
    D."Disbursal Status"
FROM sf_neo_cas_lms."Charges" AS C
INNER JOIN sf_neo_cas_lms."Disbursal Details" AS D
    ON C."Application Number" = D."Application Number"
INNER JOIN sf_neo_cas_lms."Application Information" AS API
    ON C."Application Number" = API."Application Number"
WHERE 
    C."Charge Name" IN (
        'Loan Suraksha Insurance (Life Cover)', 
        'Loan Suraksha (Life Cover)', 
        'Processing Fee Received From Customer', 
        'Property Verification Charges',
        'Stamping Charges'
    )
    AND D."Disbursal Status" IN( 'Not Initiated')
	-- AND C."Application Number" = '' -- Filter For Application Number
ORDER BY 
    C."Application Number";
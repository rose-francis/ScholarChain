# ScholarChain smart contracts: handover

Deploy only `ScholarChain`. ABI: `handover/ScholarChain.abi.json`.

## Deploy to Besu (run inside `blockchain/`)
    npm install
    cp .env.example .env      # fill it in
    source .env
    npx hardhat build
    npx hardhat run scripts/deploy.ts --network besu

Besu genesis needs at least `londonBlock`. The admin account needs a balance
unless the network is configured for zero gas price. So does every account
that sends transactions, students included.

## Roles
| Role | Who calls with it |
|---|---|
| DEFAULT_ADMIN_ROLE | Deployer. Grants and revokes roles |
| GOVERNMENT_ROLE | Schemes, income check, approval, hold resolution, payment start |
| UNIVERSITY_ROLE | Marks verification |
| COLLEGE_ROLE | Enrolment and attendance verification |
| AUDITOR_ROLE | Places audit holds |
| PAYMENT_OPERATOR_ROLE | Backend mock bank: confirms or fails payments |
| (no role) | Student |

A wallet can hold only one role.

## Order of calls
| # | Caller | Function |
|---|---|---|
| 1 | Government | createScheme(name, maxIncome, minMarks, minAttendance, amount, totalBudget, deadline) |
| 2 | Student | submitApplication(schemeId, documentsCID) |
| 3 | College | submitCollegeVerification(applicationId, studentIdHash, attendance) |
| 4 | University | submitUniversityVerification(applicationId, marks) |
| 5 | Government | submitGovernmentVerification(applicationId, incomeBracketLimit) |
| 6 | Government | evaluateEligibility(applicationId) |
| 7 | Government | approveApplication(applicationId) |
| 8 | Government | initiatePayment(applicationId, paymentRef) |
| 9 | Payment operator | confirmPayment(applicationId, paymentRef) or failPayment(..., reason) |

Other calls: rejectApplication, requestCorrection (institutions, at their stage),
resubmitApplication (student), placeAuditHold (auditor), resolveAuditHold,
revokeApproval, setSchemeStatus (government).
Reads: getApplication, getScheme, applicationOf(address).

## Notes for the backend
- Percentages are x100: 82.5% is 8250.
- studentIdHash: HMAC of the admission number with a secret key.
- Send the income bracket's upper limit, not the exact income.
- Encrypt documents before uploading to IPFS. Chain data is readable by node users.
- paymentRef and reason are bytes32. A paymentRef cannot be reused.
- evaluateEligibility does not revert when a student fails: check the event or status.
- Status: 0 None, 1 Submitted, 2 CollegeVerified, 3 UniversityVerified,
  4 GovernmentVerified, 5 Eligible, 6 Approved, 7 FundReleased, 8 Rejected, 9 NeedsCorrection
- SchemeStatus: 0 Active, 1 Paused, 2 Closed. PaymentState: 0 None, 1 Initiated, 2 Confirmed, 3 Failed

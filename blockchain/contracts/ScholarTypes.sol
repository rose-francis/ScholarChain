// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// Order matters: the contracts compare these with >= and <=.
enum ApplicationStatus {
    None,
    Submitted,
    CollegeVerified,
    UniversityVerified,
    GovernmentVerified,
    Eligible,
    Approved,
    FundReleased,
    Rejected,
    NeedsCorrection
}

enum SchemeStatus { Active, Paused, Closed }

enum PaymentState { None, Initiated, Confirmed, Failed }

struct Scheme {
    string name;
    uint256 maxIncome;      // rupees per year
    uint16 minMarks;        // percent x 100 (6000 = 60.00%)
    uint16 minAttendance;   // percent x 100
    uint256 amount;         // rupees per student
    uint256 totalBudget;
    uint256 committed;      // reserved by approved applications
    uint64 deadline;        // unix seconds
    SchemeStatus status;
}

struct Application {
    uint256 schemeId;
    address student;
    string documentsCID;    // CID of the ENCRYPTED document bundle
    bytes32 studentIdHash;  // keyed hash of admission number, set by College
    uint256 familyIncome;   // upper limit of the income bracket, not exact income
    uint16 attendance;
    uint16 marks;
    uint256 amount;
    ApplicationStatus status;
    PaymentState payment;
    bytes32 paymentRef;
    bool auditHold;
}
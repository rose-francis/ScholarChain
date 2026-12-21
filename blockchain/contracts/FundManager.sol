// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./ScholarTypes.sol";
import {EligibilityManager} from "./EligibilityManager.sol";

/// Approval, audit hold, budget and off-chain (mock bank) payment tracking.
abstract contract FundManager is EligibilityManager {
    mapping(bytes32 => bool) public paymentRefUsed;

    event ApplicationApproved(uint256 indexed applicationId, uint256 amount, address by);
    event ApprovalRevoked(uint256 indexed applicationId, address by, bytes32 reason);
    event AuditHoldPlaced(uint256 indexed applicationId, address by, bytes32 reason);
    event AuditHoldResolved(uint256 indexed applicationId, address by, bytes32 reason);
    event PaymentInitiated(uint256 indexed applicationId, bytes32 paymentRef, uint256 amount);
    event PaymentFailed(uint256 indexed applicationId, bytes32 paymentRef, bytes32 reason);
    event FundsReleased(uint256 indexed applicationId, bytes32 paymentRef, uint256 amount);

    function approveApplication(uint256 applicationId) external onlyRole(GOVERNMENT_ROLE) {
        Application storage a = _applications[applicationId];
        require(a.status == ApplicationStatus.Eligible, "Not eligible");
        require(!a.auditHold, "On audit hold");
        Scheme storage s = _schemes[a.schemeId];
        require(s.status != SchemeStatus.Paused, "Scheme paused");
        require(s.committed + s.amount <= s.totalBudget, "Budget exhausted");

        s.committed += s.amount;
        a.amount = s.amount;
        a.status = ApplicationStatus.Approved;
        emit ApplicationApproved(applicationId, a.amount, msg.sender);
    }

    function revokeApproval(uint256 applicationId, bytes32 reason) external onlyRole(GOVERNMENT_ROLE) {
        Application storage a = _applications[applicationId];
        require(a.status == ApplicationStatus.Approved, "Not approved");
        require(a.payment != PaymentState.Initiated, "Payment in progress");

        _schemes[a.schemeId].committed -= a.amount;
        a.amount = 0;
        a.status = ApplicationStatus.Eligible;
        emit ApprovalRevoked(applicationId, msg.sender, reason);
    }

    function placeAuditHold(uint256 applicationId, bytes32 reason) external onlyRole(AUDITOR_ROLE) {
        Application storage a = _applications[applicationId];
        require(a.status != ApplicationStatus.None, "No such application");
        require(a.status != ApplicationStatus.FundReleased, "Already paid");
        require(!a.auditHold, "Already on hold");
        a.auditHold = true;
        emit AuditHoldPlaced(applicationId, msg.sender, reason);
    }

    function resolveAuditHold(uint256 applicationId, bytes32 reason) external onlyRole(GOVERNMENT_ROLE) {
        Application storage a = _applications[applicationId];
        require(a.auditHold, "Not on hold");
        require(reason != bytes32(0), "Reason required");
        a.auditHold = false;
        emit AuditHoldResolved(applicationId, msg.sender, reason);
    }

    /// The release gate: every mandatory condition is checked here.
    function initiatePayment(uint256 applicationId, bytes32 paymentRef) external onlyRole(GOVERNMENT_ROLE) {
        Application storage a = _applications[applicationId];
        require(a.status == ApplicationStatus.Approved, "Not approved");
        require(!a.auditHold, "On audit hold");
        require(_meetsRules(a), "Not eligible");
        require(_schemes[a.schemeId].status != SchemeStatus.Paused, "Scheme paused");
        require(a.payment == PaymentState.None || a.payment == PaymentState.Failed, "Already initiated");
        require(a.amount > 0 && a.student != address(0), "Bad payment");
        require(paymentRef != bytes32(0) && !paymentRefUsed[paymentRef], "Bad reference");

        paymentRefUsed[paymentRef] = true;
        a.paymentRef = paymentRef;
        a.payment = PaymentState.Initiated;
        emit PaymentInitiated(applicationId, paymentRef, a.amount);
    }

    // No hold check below: the bank's result must be recorded either way.
    function confirmPayment(uint256 applicationId, bytes32 paymentRef) external onlyRole(PAYMENT_OPERATOR_ROLE) {
        Application storage a = _pending(applicationId, paymentRef);
        a.payment = PaymentState.Confirmed;
        a.status = ApplicationStatus.FundReleased;
        emit FundsReleased(applicationId, paymentRef, a.amount);
    }

    function failPayment(uint256 applicationId, bytes32 paymentRef, bytes32 reason)
        external onlyRole(PAYMENT_OPERATOR_ROLE)
    {
        Application storage a = _pending(applicationId, paymentRef);
        a.payment = PaymentState.Failed; // stays Approved, budget stays reserved
        emit PaymentFailed(applicationId, paymentRef, reason);
    }

    function _pending(uint256 applicationId, bytes32 paymentRef) private view returns (Application storage a) {
        a = _applications[applicationId];
        require(a.payment == PaymentState.Initiated && a.paymentRef == paymentRef, "No such pending payment");
    }
}
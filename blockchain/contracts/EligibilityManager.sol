// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./ScholarTypes.sol";
import {ScholarshipManager} from "./ScholarshipManager.sol";

/// Institutional attestations, rejection/correction and rule evaluation.
/// Updating an earlier stage forces the later stages to be done again.
abstract contract EligibilityManager is ScholarshipManager {
    // schemeId => studentIdHash => applicationId (blocks a second wallet)
    mapping(uint256 => mapping(bytes32 => uint256)) public claimedBy;

    event ApplicationVerified(uint256 indexed applicationId, bytes32 indexed institutionRole, address by);
    event EligibilityEvaluated(uint256 indexed applicationId, bool eligible);
    event ApplicationRejected(uint256 indexed applicationId, bytes32 indexed institutionRole, address by, bytes32 reason);
    event CorrectionRequested(uint256 indexed applicationId, bytes32 indexed institutionRole, address by, bytes32 reason);

    /// Calling this attests: enrolled, currently pursuing, admission and documents checked.
    function submitCollegeVerification(uint256 applicationId, bytes32 studentIdHash, uint16 attendance)
        external onlyRole(COLLEGE_ROLE)
    {
        Application storage a = _applications[applicationId];
        _requireBetween(a, ApplicationStatus.Submitted, ApplicationStatus.Eligible);
        require(studentIdHash != bytes32(0), "No student hash");
        require(attendance <= 10000, "Bad percentage");

        uint256 owner = claimedBy[a.schemeId][studentIdHash];
        require(owner == 0 || owner == applicationId, "Duplicate claim");
        if (a.studentIdHash != bytes32(0)) delete claimedBy[a.schemeId][a.studentIdHash];
        claimedBy[a.schemeId][studentIdHash] = applicationId;

        a.studentIdHash = studentIdHash;
        a.attendance = attendance;
        a.status = ApplicationStatus.CollegeVerified;
        emit ApplicationVerified(applicationId, COLLEGE_ROLE, msg.sender);
    }

    /// Attests: recognised institution, academic progression, college recommendation validated.
    function submitUniversityVerification(uint256 applicationId, uint16 marks)
        external onlyRole(UNIVERSITY_ROLE)
    {
        Application storage a = _applications[applicationId];
        _requireBetween(a, ApplicationStatus.CollegeVerified, ApplicationStatus.Eligible);
        require(marks <= 10000, "Bad percentage");

        a.marks = marks;
        a.status = ApplicationStatus.UniversityVerified;
        emit ApplicationVerified(applicationId, UNIVERSITY_ROLE, msg.sender);
    }

    /// Attests: income certificate valid, scheme-specific conditions met.
    function submitGovernmentVerification(uint256 applicationId, uint256 incomeBracketLimit)
        external onlyRole(GOVERNMENT_ROLE)
    {
        Application storage a = _applications[applicationId];
        _requireBetween(a, ApplicationStatus.UniversityVerified, ApplicationStatus.Eligible);

        a.familyIncome = incomeBracketLimit;
        a.status = ApplicationStatus.GovernmentVerified;
        emit ApplicationVerified(applicationId, GOVERNMENT_ROLE, msg.sender);
    }

    function evaluateEligibility(uint256 applicationId) external onlyRole(GOVERNMENT_ROLE) returns (bool ok) {
        Application storage a = _applications[applicationId];
        require(a.status == ApplicationStatus.GovernmentVerified, "Not ready");
        ok = _meetsRules(a);
        if (ok) a.status = ApplicationStatus.Eligible;
        emit EligibilityEvaluated(applicationId, ok);
    }

    function rejectApplication(uint256 applicationId, bytes32 reason) external {
        bytes32 role = _decide(applicationId, ApplicationStatus.Rejected);
        emit ApplicationRejected(applicationId, role, msg.sender, reason);
    }

    function requestCorrection(uint256 applicationId, bytes32 reason) external {
        bytes32 role = _decide(applicationId, ApplicationStatus.NeedsCorrection);
        emit CorrectionRequested(applicationId, role, msg.sender, reason);
    }

    /// Each institution may act only at its own stage.
    function _decide(uint256 applicationId, ApplicationStatus next) private returns (bytes32 role) {
        Application storage a = _applications[applicationId];
        if (hasRole(COLLEGE_ROLE, msg.sender)) {
            role = COLLEGE_ROLE;
            _requireBetween(a, ApplicationStatus.Submitted, ApplicationStatus.CollegeVerified);
        } else if (hasRole(UNIVERSITY_ROLE, msg.sender)) {
            role = UNIVERSITY_ROLE;
            _requireBetween(a, ApplicationStatus.CollegeVerified, ApplicationStatus.UniversityVerified);
        } else if (hasRole(GOVERNMENT_ROLE, msg.sender)) {
            role = GOVERNMENT_ROLE;
            _requireBetween(a, ApplicationStatus.UniversityVerified, ApplicationStatus.Eligible);
        } else {
            revert("Not an institution");
        }
        a.status = next;
    }

    function _meetsRules(Application storage a) internal view returns (bool) {
        Scheme storage s = _schemes[a.schemeId];
        return a.familyIncome <= s.maxIncome && a.marks >= s.minMarks && a.attendance >= s.minAttendance;
    }

    function _requireBetween(Application storage a, ApplicationStatus min, ApplicationStatus max) internal view {
        require(a.status >= min && a.status <= max, "Wrong stage");
    }
}
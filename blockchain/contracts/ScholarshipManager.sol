// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./ScholarTypes.sol";
import {AccessManager} from "./AccessManager.sol";

/// Schemes and student submissions.
abstract contract ScholarshipManager is AccessManager {
    uint256 public schemeCount;
    uint256 public applicationCount;

    mapping(uint256 => Scheme) internal _schemes;
    mapping(uint256 => Application) internal _applications;
    mapping(address => uint256) public applicationOf; // one per student for now

    event SchemeCreated(uint256 indexed schemeId, string name);
    event SchemeStatusChanged(uint256 indexed schemeId, SchemeStatus status);
    event ApplicationSubmitted(uint256 indexed applicationId, address indexed student, uint256 indexed schemeId);
    event ApplicationResubmitted(uint256 indexed applicationId, string documentsCID);

    function createScheme(
        string calldata name,
        uint256 maxIncome,
        uint16 minMarks,
        uint16 minAttendance,
        uint256 amount,
        uint256 totalBudget,
        uint64 deadline
    ) external onlyRole(GOVERNMENT_ROLE) returns (uint256 id) {
        require(minMarks <= 10000 && minAttendance <= 10000, "Bad percentage");
        require(amount > 0 && totalBudget >= amount, "Bad funding");
        require(deadline > block.timestamp, "Deadline in past");

        id = ++schemeCount;
        _schemes[id] = Scheme(
            name, maxIncome, minMarks, minAttendance, amount, totalBudget, 0, deadline, SchemeStatus.Active
        );
        emit SchemeCreated(id, name);
    }

    /// Paused: no submissions, approvals or payments. Closed (final): no submissions only.
    function setSchemeStatus(uint256 schemeId, SchemeStatus status) external onlyRole(GOVERNMENT_ROLE) {
        require(schemeId > 0 && schemeId <= schemeCount, "No such scheme");
        require(_schemes[schemeId].status != SchemeStatus.Closed, "Scheme closed");
        _schemes[schemeId].status = status;
        emit SchemeStatusChanged(schemeId, status);
    }

    function submitApplication(uint256 schemeId, string calldata documentsCID) external returns (uint256 id) {
        require(!hasAnyRole(msg.sender), "Officials cannot apply");
        require(applicationOf[msg.sender] == 0, "Already applied");
        _requireOpen(schemeId);
        require(bytes(documentsCID).length > 0, "No documents");

        id = ++applicationCount;
        Application storage a = _applications[id];
        a.schemeId = schemeId;
        a.student = msg.sender;
        a.documentsCID = documentsCID;
        a.status = ApplicationStatus.Submitted;
        applicationOf[msg.sender] = id;
        emit ApplicationSubmitted(id, msg.sender, schemeId);
    }

    function resubmitApplication(uint256 applicationId, string calldata documentsCID) external {
        Application storage a = _applications[applicationId];
        require(a.student == msg.sender, "Not your application");
        require(
            a.status == ApplicationStatus.Rejected || a.status == ApplicationStatus.NeedsCorrection,
            "Cannot resubmit now"
        );
        _requireOpen(a.schemeId);
        require(bytes(documentsCID).length > 0, "No documents");

        a.documentsCID = documentsCID;
        a.status = ApplicationStatus.Submitted; // an audit hold, if any, stays
        emit ApplicationResubmitted(applicationId, documentsCID);
    }

    // Anyone on the network can read this. "view" is not privacy.
    function getApplication(uint256 applicationId) external view returns (Application memory) {
        return _applications[applicationId];
    }

    function getScheme(uint256 schemeId) external view returns (Scheme memory) {
        return _schemes[schemeId];
    }

    function _requireOpen(uint256 schemeId) internal view {
        require(schemeId > 0 && schemeId <= schemeCount, "No such scheme");
        Scheme storage s = _schemes[schemeId];
        require(s.status == SchemeStatus.Active, "Scheme not active");
        require(block.timestamp <= s.deadline, "Deadline passed");
    }
}
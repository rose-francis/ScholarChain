// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/// Roles. One wallet may hold only one of them (admin included).
abstract contract AccessManager is AccessControl {
    bytes32 public constant GOVERNMENT_ROLE = keccak256("GOVERNMENT_ROLE");
    bytes32 public constant UNIVERSITY_ROLE = keccak256("UNIVERSITY_ROLE");
    bytes32 public constant COLLEGE_ROLE = keccak256("COLLEGE_ROLE");
    bytes32 public constant AUDITOR_ROLE = keccak256("AUDITOR_ROLE");
    bytes32 public constant PAYMENT_OPERATOR_ROLE = keccak256("PAYMENT_OPERATOR_ROLE");

    mapping(address => uint256) private _roleCount;

    error RoleConflict(address account);

    constructor(address admin) {
        require(admin != address(0), "Zero admin");
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    function hasAnyRole(address account) public view returns (bool) {
        return _roleCount[account] > 0;
    }

    function _grantRole(bytes32 role, address account) internal override returns (bool) {
        if (!hasRole(role, account) && _roleCount[account] > 0) revert RoleConflict(account);
        bool granted = super._grantRole(role, account);
        if (granted) _roleCount[account]++;
        return granted;
    }

    function _revokeRole(bytes32 role, address account) internal override returns (bool) {
        bool revoked = super._revokeRole(role, account);
        if (revoked) _roleCount[account]--;
        return revoked;
    }
}
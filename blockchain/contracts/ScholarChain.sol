// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {AccessManager} from "./AccessManager.sol";
import {FundManager} from "./FundManager.sol";

/// The only contract you deploy. The other files are its parts.
contract ScholarChain is FundManager {
    constructor(address admin) AccessManager(admin) {}
}
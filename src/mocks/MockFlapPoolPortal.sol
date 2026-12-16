// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IStrategy} from "src/flap/IStrategy.sol";

contract MockFlapToken {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    uint256 public immutable totalSupply;
    mapping(address => uint256) public balanceOf;

    constructor(string memory _n, string memory _s, uint256 _sup, address _to) {
        name = _n;
        symbol = _s;
        totalSupply = _sup;
        balanceOf[_to] = _sup;
    }

    function transfer(address to, uint256 amt) external returns (bool) {
        require(balanceOf[msg.sender] >= amt, "BAL");
        balanceOf[msg.sender] -= amt;
        balanceOf[to] += amt;
        return true;
    }
}

/// @notice Simulates Flap Direct Pool Launch Portal (50% seeded directly into V2 pool + 50% distributed to StealthCrowdLauncher).
contract MockFlapPoolPortal {
    struct LaunchedPool {
        address token;
        address vault;
        uint256 poolBnb;
        uint256 poolTokens;
    }

    mapping(address => LaunchedPool) public pools;

    function launchDirectV2Pool(
        string calldata name,
        string calldata symbol,
        uint256 totalSupply,
        address distributionStrategy,
        address revenueVault
    ) external payable returns (address tokenAddr) {
        uint256 half = totalSupply / 2;
        MockFlapToken tok = new MockFlapToken(name, symbol, totalSupply, address(this));
        tokenAddr = address(tok);

        // 50% reserved supply sent to Launcher/Strategy; 50% + 100% raised BNB seeded straight into V2 pool
        tok.transfer(distributionStrategy, half);
        IStrategy(distributionStrategy).initializeDistribution(tokenAddr, half, "", bytes32(uint256(uint160(tokenAddr))));

        pools[tokenAddr] = LaunchedPool({
            token: tokenAddr,
            vault: revenueVault,
            poolBnb: msg.value,
            poolTokens: totalSupply - half
        });
    }

    /// @notice Simulates ongoing V2 pool swap tax revenue dispatched to the Flap IDirectLaunchVault.
    function simulateSwapTaxRevenue(address revenueVault) external payable {
        (bool ok,) = revenueVault.call{value: msg.value}("");
        require(ok, "TAX_DISPATCH_FAILED");
    }
}

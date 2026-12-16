// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Test} from "forge-std/Test.sol";
import {StealthCrowdLauncher} from "src/StealthCrowdLauncher.sol";
import {StealthRewardVault} from "src/StealthRewardVault.sol";
import {MockFlapPoolPortal, MockFlapToken} from "src/mocks/MockFlapPoolPortal.sol";
import {VaultUISchema} from "src/flap/IVaultSchemas.sol";

contract VeilFlapTest is Test {
    MockFlapPoolPortal portal;
    StealthRewardVault vault;
    StealthCrowdLauncher launcher;

    address creator = makeAddr("creator");
    address funderAlice = makeAddr("funderAlice");
    address funderBob = makeAddr("funderBob");
    address stealthAlice = makeAddr("stealthAlice");
    address stealthBob = makeAddr("stealthBob");
    address relayer = makeAddr("relayer");
    address attacker = makeAddr("attacker");

    uint256 constant TOTAL_SUPPLY = 1_000_000_000e18;
    uint256 constant TARGET_RAISE = 1.5 ether; // 1.0 BNB + 0.5 BNB standardized tickets
    uint16 constant CONTRIBUTOR_BPS = 7000; // 70% tax revenue to stealth contributors, 30% to creator

    function setUp() public {
        portal = new MockFlapPoolPortal();
        vm.prank(creator);
        vault = new StealthRewardVault(creator, CONTRIBUTOR_BPS);
        launcher = new StealthCrowdLauncher(
            creator, address(portal), address(vault), "VeilFlap", "VFLAP", TOTAL_SUPPLY, TARGET_RAISE, 3600
        );
        vm.prank(creator);
        vault.bindLauncher(launcher);

        vm.deal(funderAlice, 10 ether);
        vm.deal(funderBob, 10 ether);
        vm.deal(relayer, 1 ether);
    }

    function test_endToEnd_stealthRaise_flapPoolLaunch_andUnlinkableTokenPlusTaxClaims() public {
        bytes32 sA = keccak256("alice-secret-1");
        bytes32 sB = keccak256("bob-secret-1");
        bytes32 cA = launcher.computeCommitment(stealthAlice, sA, 1.0 ether);
        bytes32 cB = launcher.computeCommitment(stealthBob, sB, 0.5 ether);

        // Public funders fund standardized tickets bound ONLY to fresh stealth wallets
        vm.prank(funderAlice);
        launcher.fundStealthTicket{value: 1.0 ether}(cA);
        vm.prank(funderBob);
        launcher.fundStealthTicket{value: 0.5 ether}(cB);

        // Launch straight into Flap V2 Pool
        address tokAddr = launcher.launchOnFlap();
        MockFlapToken tok = MockFlapToken(tokAddr);

        // Relayer submits gasless stealth claims — tokens land at fresh zero-history stealth addresses!
        vm.prank(relayer);
        launcher.claimTokensToStealth(stealthAlice, sA, 1.0 ether);
        vm.prank(relayer);
        launcher.claimTokensToStealth(stealthBob, sB, 0.5 ether);

        // Exact 50% contributor supply split 2:1 (1.0 BNB vs 0.5 BNB) — original funders hold 0 tokens!
        assertEq(tok.balanceOf(funderAlice), 0);
        assertEq(tok.balanceOf(funderBob), 0);
        assertEq(tok.balanceOf(stealthAlice), (TOTAL_SUPPLY / 2) * 2 / 3);
        assertEq(tok.balanceOf(stealthBob), (TOTAL_SUPPLY / 2) * 1 / 3);

        // Flap V2 pool dispatches 3.0 BNB of swap-tax revenue to StealthRewardVault
        portal.simulateSwapTaxRevenue{value: 3.0 ether}(address(vault));

        // 70% = 2.1 BNB to stealth contributors (1.4 BNB to stealthAlice, 0.7 BNB to stealthBob); 0.9 BNB to creator
        vm.prank(relayer);
        vault.claimRevenueToStealth(stealthAlice, sA, 1.0 ether);
        vm.prank(relayer);
        vault.claimRevenueToStealth(stealthBob, sB, 0.5 ether);
        vm.prank(creator);
        vault.claimCreatorRevenue();

        assertEq(stealthAlice.balance, 1.4 ether);
        assertEq(stealthBob.balance, 0.7 ether);
        assertEq(creator.balance, 0.9 ether);
        assertEq(address(vault).balance, 0);
    }

    function test_flapIDirectLaunchVaultMetadataAndUISchema() public view {
        assertGt(bytes(vault.description()).length, 40);
        VaultUISchema memory schema = vault.vaultUISchema();
        assertEq(schema.methods.length, 2);
        assertEq(schema.methods[0].inputs.length, 3);
        assertTrue(schema.methods[0].isWriteMethod);
    }

    function test_rejectsNonStandardTicketDenominationAndWrongSecret() public {
        vm.prank(funderAlice);
        vm.expectRevert(StealthCrowdLauncher.InvalidTicketTier.selector);
        launcher.fundStealthTicket{value: 0.333 ether}(keccak256("odd"));

        bytes32 sA = keccak256("real-secret");
        bytes32 cA = launcher.computeCommitment(stealthAlice, sA, 1.0 ether);
        vm.prank(funderAlice);
        launcher.fundStealthTicket{value: 1.0 ether}(cA);
        vm.prank(funderBob);
        launcher.fundStealthTicket{value: 0.5 ether}(launcher.computeCommitment(stealthBob, keccak256("b"), 0.5 ether));
        launcher.launchOnFlap();

        // Attacker trying to redirect claim to attacker address or wrong secret reverts!
        vm.prank(attacker);
        vm.expectRevert(StealthCrowdLauncher.InvalidClaimProof.selector);
        launcher.claimTokensToStealth(attacker, sA, 1.0 ether);

        vm.prank(attacker);
        vm.expectRevert(StealthRewardVault.InvalidStealthProof.selector);
        vault.claimRevenueToStealth(attacker, sA, 1.0 ether);
    }

    function test_failedRaiseRefundsOriginalFunderCleanly() public {
        bytes32 cA = launcher.computeCommitment(stealthAlice, keccak256("s"), 0.5 ether);
        vm.prank(funderAlice);
        launcher.fundStealthTicket{value: 0.5 ether}(cA);

        vm.warp(block.timestamp + 3601);
        uint256 beforeBal = funderAlice.balance;
        vm.prank(funderAlice);
        launcher.refundFailedRaise(cA);
        assertEq(funderAlice.balance - beforeBal, 0.5 ether);
    }

    function test_multipleTaxRevenueWavesIncrementalAccounting() public {
        bytes32 sA = keccak256("w-a");
        bytes32 sB = keccak256("w-b");
        bytes32 cA = launcher.computeCommitment(stealthAlice, sA, 1.0 ether);
        bytes32 cB = launcher.computeCommitment(stealthBob, sB, 0.5 ether);
        vm.prank(funderAlice);
        launcher.fundStealthTicket{value: 1.0 ether}(cA);
        vm.prank(funderBob);
        launcher.fundStealthTicket{value: 0.5 ether}(cB);
        launcher.launchOnFlap();

        // Wave 1: 1.5 BNB tax
        portal.simulateSwapTaxRevenue{value: 1.5 ether}(address(vault));
        vault.claimRevenueToStealth(stealthAlice, sA, 1.0 ether);
        assertEq(stealthAlice.balance, 0.7 ether);

        // Wave 2: 3.0 BNB tax -> Alice claims only delta (1.4 BNB), Bob claims combined (1.05 BNB)
        portal.simulateSwapTaxRevenue{value: 3.0 ether}(address(vault));
        vault.claimRevenueToStealth(stealthAlice, sA, 1.0 ether);
        vault.claimRevenueToStealth(stealthBob, sB, 0.5 ether);
        vm.prank(creator);
        vault.claimCreatorRevenue();

        assertEq(stealthAlice.balance, 2.1 ether);
        assertEq(stealthBob.balance, 1.05 ether);
        assertEq(creator.balance, 1.35 ether);
        assertEq(address(vault).balance, 0);
    }

    function testFuzz_vaultRevenueConservation(uint96 wave1Raw, uint96 wave2Raw) public {
        uint256 w1 = bound(wave1Raw, 1e12, 100 ether);
        uint256 w2 = bound(wave2Raw, 1e12, 100 ether);
        vm.deal(address(this), w1 + w2);

        bytes32 sA = keccak256("fa");
        bytes32 sB = keccak256("fb");
        bytes32 cA = launcher.computeCommitment(stealthAlice, sA, 1.0 ether);
        bytes32 cB = launcher.computeCommitment(stealthBob, sB, 0.5 ether);
        vm.prank(funderAlice);
        launcher.fundStealthTicket{value: 1.0 ether}(cA);
        vm.prank(funderBob);
        launcher.fundStealthTicket{value: 0.5 ether}(cB);
        launcher.launchOnFlap();

        portal.simulateSwapTaxRevenue{value: w1}(address(vault));
        vault.claimRevenueToStealth(stealthAlice, sA, 1.0 ether);
        portal.simulateSwapTaxRevenue{value: w2}(address(vault));
        vault.claimRevenueToStealth(stealthAlice, sA, 1.0 ether);
        vault.claimRevenueToStealth(stealthBob, sB, 0.5 ether);
        vm.prank(creator);
        vault.claimCreatorRevenue();

        // Total paid across stealthAlice + stealthBob + creator + vault dust (<=2 wei) == w1 + w2
        uint256 paid = stealthAlice.balance + stealthBob.balance + creator.balance;
        assertLe(paid, w1 + w2);
        assertGe(paid + 2, w1 + w2);
    }
}

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IDirectLaunchVault} from "src/flap/ILaunchVaultSpec.sol";
import {VaultUISchema, VaultMethodSchema, FieldDescriptor, ApproveAction} from "src/flap/IVaultSchemas.sol";
import {StealthCrowdLauncher} from "src/StealthCrowdLauncher.sol";

/// @title StealthRewardVault — Flap IDirectLaunchVault with Unlinkable Stealth Tax Revenue Claims
/// @author newgodev
contract StealthRewardVault is IDirectLaunchVault {
    uint16 public constant TOTAL_BPS = 10_000;
    uint16 public constant MIN_CONTRIBUTOR_BPS = 1000;
    uint16 public constant MAX_CONTRIBUTOR_BPS = 9000;

    address public immutable creator;
    uint16 public immutable contributorBps;
    StealthCrowdLauncher public launcher;
    bool public launcherBound;

    uint256 public totalRevenueReceived;
    uint256 public creatorClaimed;
    mapping(bytes32 => uint256) public commitmentClaimed;
    uint256 private _locked = 1;

    error InvalidBps();
    error AlreadyBound();
    error NotCreator();
    error InvalidStealthProof();
    error NothingToClaim();
    error TransferFailed();
    error Reentrancy();

    event TaxRevenueReceived(uint256 amountWei, uint256 cumulativeRevenueWei);
    event StealthRevenueClaimed(bytes32 indexed commitment, address indexed stealthRecipient, uint256 bnbPaid);
    event CreatorRevenueClaimed(address indexed creator, uint256 bnbPaid);

    modifier nonReentrant() {
        if (_locked != 1) revert Reentrancy();
        _locked = 2;
        _;
        _locked = 1;
    }

    constructor(address _creator, uint16 _contributorBps) {
        if (_creator == address(0) || _contributorBps < MIN_CONTRIBUTOR_BPS || _contributorBps > MAX_CONTRIBUTOR_BPS) {
            revert InvalidBps();
        }
        creator = _creator;
        contributorBps = _contributorBps;
    }

    function bindLauncher(StealthCrowdLauncher _launcher) external {
        if (msg.sender != creator) revert NotCreator();
        if (launcherBound || address(_launcher) == address(0)) revert AlreadyBound();
        launcherBound = true;
        launcher = _launcher;
    }

    receive() external payable {
        totalRevenueReceived += msg.value;
        emit TaxRevenueReceived(msg.value, totalRevenueReceived);
    }

    function claimRevenueToStealth(address stealthRecipient, bytes32 claimSecret, uint256 ticketWei)
        external
        nonReentrant
    {
        bytes32 commitment = launcher.computeCommitment(stealthRecipient, claimSecret, ticketWei);
        uint256 deposited = launcher.ticketAmountByCommitment(commitment);
        if (deposited == 0 || deposited != ticketWei) revert InvalidStealthProof();

        uint256 contributorsPool = (totalRevenueReceived * contributorBps) / TOTAL_BPS;
        uint256 entitled = (contributorsPool * deposited) / launcher.targetRaise();
        uint256 owed = entitled - commitmentClaimed[commitment];
        if (owed == 0) revert NothingToClaim();

        commitmentClaimed[commitment] = entitled;
        (bool ok,) = stealthRecipient.call{value: owed}("");
        if (!ok) revert TransferFailed();

        emit StealthRevenueClaimed(commitment, stealthRecipient, owed);
    }

    function claimCreatorRevenue() external nonReentrant {
        if (msg.sender != creator) revert NotCreator();
        uint256 contributorsPool = (totalRevenueReceived * contributorBps) / TOTAL_BPS;
        uint256 creatorEntitled = totalRevenueReceived - contributorsPool;
        uint256 owed = creatorEntitled - creatorClaimed;
        if (owed == 0) revert NothingToClaim();

        creatorClaimed = creatorEntitled;
        (bool ok,) = creator.call{value: owed}("");
        if (!ok) revert TransferFailed();

        emit CreatorRevenueClaimed(creator, owed);
    }

    /// @inheritdoc IDirectLaunchVault
    function description() external pure override returns (string memory) {
        return "VeilFlap StealthRewardVault (Flap Pool Launch IDirectLaunchVault): splits native BNB swap-tax revenue between anonymous stealth crowd ticket holders (contributorBps, 10%-90%) and the creator (remainder) with zero funding-to-claim wallet linkage.";
    }

    /// @inheritdoc IDirectLaunchVault
    function vaultUISchema() external pure override returns (VaultUISchema memory) {
        VaultMethodSchema[] memory methods = new VaultMethodSchema[](2);

        FieldDescriptor[] memory stealthInputs = new FieldDescriptor[](3);
        stealthInputs[0] = FieldDescriptor({
            name: "stealthRecipient",
            fieldType: "address",
            description: "Fresh stealth wallet receiving swap-tax BNB",
            decimals: 0
        });
        stealthInputs[1] = FieldDescriptor({
            name: "claimSecret",
            fieldType: "bytes32",
            description: "Private 32-byte secret bound to your funding commitment",
            decimals: 0
        });
        stealthInputs[2] = FieldDescriptor({
            name: "ticketWei",
            fieldType: "uint256",
            description: "Standardized ticket tier in wei (0.1 / 0.5 / 1.0 BNB)",
            decimals: 18
        });

        methods[0] = VaultMethodSchema({
            name: "claimRevenueToStealth",
            description: "Claim accumulated Flap pool tax revenue directly to your unlinkable stealth wallet",
            inputs: stealthInputs,
            outputs: new FieldDescriptor[](0),
            approvals: new ApproveAction[](0),
            isInputArray: false,
            isOutputArray: false,
            isWriteMethod: true
        });
        methods[1] = VaultMethodSchema({
            name: "claimCreatorRevenue",
            description: "Creator claims their remainder share of Flap pool tax revenue",
            inputs: new FieldDescriptor[](0),
            outputs: new FieldDescriptor[](0),
            approvals: new ApproveAction[](0),
            isInputArray: false,
            isOutputArray: false,
            isWriteMethod: true
        });

        return VaultUISchema({
            vaultType: "StealthRewardVault",
            description: "Privacy-preserving Flap Pool Launch revenue vault with unlinkable stealth claims",
            methods: methods
        });
    }
}

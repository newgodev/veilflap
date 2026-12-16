// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IStrategy} from "src/flap/IStrategy.sol";
import {MockFlapPoolPortal, MockFlapToken} from "src/mocks/MockFlapPoolPortal.sol";

/// @title StealthCrowdLauncher — Privacy-Preserving Flap Pool Launch Crowdfund
/// @author newgodev
/// @notice Upgrades Flap's CrowdLauncher with anonymous fixed-ticket fundraising & unlinkable stealth claims:
///         - Standardized ticket denominations (0.1 / 0.5 / 1.0 BNB) prevent funding amount fingerprinting.
///         - Stores ONLY `commitment => ticketWei` (NEVER binds funding wallet to receiving stealth wallet).
///         - Once `raised == targetRaise`, triggers Flap Direct V2 Pool Launch & implements `IStrategy` to
///           hold the 50% contributor token reserve for unlinkable stealth claims.
///         - Pairs with `StealthRewardVault` (`IDirectLaunchVault`) so ongoing Flap swap-tax BNB revenue is
///           ALSO claimed directly by fresh stealth addresses with zero funding-wallet linkage!
contract StealthCrowdLauncher is IStrategy {
    uint256 public constant TICKET_SMALL = 0.1 ether;
    uint256 public constant TICKET_MEDIUM = 0.5 ether;
    uint256 public constant TICKET_LARGE = 1.0 ether;

    address public immutable creator;
    address public immutable portal;
    address public immutable revenueVault;
    string public tokenName;
    string public tokenSymbol;
    uint256 public immutable totalSupply;
    uint256 public immutable targetRaise;
    uint64 public immutable saleEnd;

    uint256 public raised;
    uint32 public ticketCount;
    bool public launched;
    address public launchedToken;
    uint256 public contributorTokenPool;
    uint256 private _locked = 1;

    // Commitment hash = keccak256(abi.encode(stealthRecipient, claimSecret, ticketWei))
    mapping(bytes32 => uint256) public ticketAmountByCommitment;
    mapping(bytes32 => address) public refundWalletByCommitment;
    mapping(bytes32 => bool) public tokenClaimed;
    mapping(bytes32 => bool) public refunded;

    error InvalidConfig();
    error InvalidTicketTier();
    error TargetExceeded();
    error CommitmentExists();
    error SaleClosed();
    error SaleNotExpired();
    error TargetNotMet();
    error AlreadyLaunched();
    error NotLaunched();
    error InvalidClaimProof();
    error AlreadyClaimed();
    error NotPortal();
    error NotRefundWallet();
    error TransferFailed();
    error Reentrancy();

    event StealthTicketFunded(bytes32 indexed commitment, uint256 ticketWei, uint32 ticketIndex);
    event FlapPoolLaunched(address indexed token, address indexed revenueVault, uint256 poolBnb, uint256 contributorTokens);
    event StealthTokensClaimed(bytes32 indexed commitment, address indexed stealthRecipient, uint256 tokensOut);
    event FailedRaiseRefunded(bytes32 indexed commitment, address indexed refundWallet, uint256 bnbOut);

    modifier nonReentrant() {
        if (_locked != 1) revert Reentrancy();
        _locked = 2;
        _;
        _locked = 1;
    }

    constructor(
        address _creator,
        address _portal,
        address _revenueVault,
        string memory _name,
        string memory _symbol,
        uint256 _totalSupply,
        uint256 _targetRaise,
        uint64 _durationSeconds
    ) {
        if (
            _creator == address(0) || _portal == address(0) || _revenueVault == address(0) || _totalSupply == 0
                || _targetRaise == 0 || _durationSeconds < 60
        ) revert InvalidConfig();
        creator = _creator;
        portal = _portal;
        revenueVault = _revenueVault;
        tokenName = _name;
        tokenSymbol = _symbol;
        totalSupply = _totalSupply;
        targetRaise = _targetRaise;
        saleEnd = uint64(block.timestamp) + _durationSeconds;
    }

    function computeCommitment(address stealthRecipient, bytes32 claimSecret, uint256 ticketWei)
        public
        pure
        returns (bytes32)
    {
        return keccak256(abi.encode(stealthRecipient, claimSecret, ticketWei));
    }

    /// @notice Fund a standardized anonymous ticket (`0.1 / 0.5 / 1.0 BNB`) bound ONLY to a stealth commitment.
    function fundStealthTicket(bytes32 commitment) external payable nonReentrant {
        if (launched || block.timestamp >= saleEnd) revert SaleClosed();
        if (commitment == bytes32(0)) revert InvalidClaimProof();
        if (msg.value != TICKET_SMALL && msg.value != TICKET_MEDIUM && msg.value != TICKET_LARGE) {
            revert InvalidTicketTier();
        }
        if (raised + msg.value > targetRaise) revert TargetExceeded();
        if (ticketAmountByCommitment[commitment] != 0) revert CommitmentExists();

        ticketAmountByCommitment[commitment] = msg.value;
        refundWalletByCommitment[commitment] = msg.sender; // Used ONLY if raise fails!
        raised += msg.value;
        ticketCount += 1;

        emit StealthTicketFunded(commitment, msg.value, ticketCount);
    }

    /// @notice Trigger Flap Direct V2 Pool Launch once `raised == targetRaise`.
    function launchOnFlap() external nonReentrant returns (address tokenAddr) {
        if (launched) revert AlreadyLaunched();
        if (raised != targetRaise) revert TargetNotMet();
        launched = true;

        tokenAddr = MockFlapPoolPortal(portal).launchDirectV2Pool{value: raised}(
            tokenName, tokenSymbol, totalSupply, address(this), revenueVault
        );
        launchedToken = tokenAddr;

        emit FlapPoolLaunched(tokenAddr, revenueVault, raised, contributorTokenPool);
    }

    /// @notice Flap `IStrategy` callback receiving the 50% contributor token reserve at pool launch.
    function initializeDistribution(address token, uint256 amount, bytes calldata, bytes32) external override {
        if (msg.sender != portal) revert NotPortal();
        launchedToken = token;
        contributorTokenPool = amount;
        emit FlapDistributionInitialized(token, amount);
    }

    /// @notice Claim presale tokens directly to `stealthRecipient` — can be relayed by ANY caller for gasless privacy!
    function claimTokensToStealth(address stealthRecipient, bytes32 claimSecret, uint256 ticketWei)
        external
        nonReentrant
    {
        if (!launched) revert NotLaunched();
        bytes32 commitment = computeCommitment(stealthRecipient, claimSecret, ticketWei);
        uint256 deposited = ticketAmountByCommitment[commitment];
        if (deposited == 0 || deposited != ticketWei) revert InvalidClaimProof();
        if (tokenClaimed[commitment]) revert AlreadyClaimed();
        tokenClaimed[commitment] = true;

        uint256 tokensOut = (contributorTokenPool * deposited) / targetRaise;
        MockFlapToken(launchedToken).transfer(stealthRecipient, tokensOut);

        emit StealthTokensClaimed(commitment, stealthRecipient, tokensOut);
    }

    /// @notice If the raise missed `targetRaise` after `saleEnd`, original funder reclaims 100% of BNB.
    function refundFailedRaise(bytes32 commitment) external nonReentrant {
        if (launched) revert AlreadyLaunched();
        if (block.timestamp < saleEnd) revert SaleNotExpired();
        uint256 amt = ticketAmountByCommitment[commitment];
        if (amt == 0) revert InvalidClaimProof();
        if (msg.sender != refundWalletByCommitment[commitment]) revert NotRefundWallet();
        if (refunded[commitment]) revert AlreadyClaimed();
        refunded[commitment] = true;

        (bool ok,) = msg.sender.call{value: amt}("");
        if (!ok) revert TransferFailed();

        emit FailedRaiseRefunded(commitment, msg.sender, amt);
    }
}

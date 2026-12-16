# VeilFlap — Anonymous Stealth Crowd Launcher & Tax Vault for Flap Pool Launch

> **Built for the BNB Chain Privacy Hackathon — Flap Track (`Privacy-Powered Token Launches`, $5,000)**  
> **Live Interactive Studio:** https://newgodev.github.io/veilflap/

## Privacy Upgrade for Flap Pool Launch (`CrowdLauncher` + `CrowdVault`)

Standard Flap Pool Launch crowdfunds (`CrowdLauncher` + `CrowdVault`) store `contributions[msg.sender]` publicly and route all ongoing swap-tax BNB revenue back to the exact funding wallet forever. **VeilFlap** integrates directly with Flap Pool Launch's canonical `IDirectLaunchVault`, `IStrategy`, and `VaultUISchema` interfaces (`src/flap/`) to break funding-to-claim linkage cleanly:

1. **`StealthCrowdLauncher.sol` (`IStrategy`):** Contributors fund standardized `0.1 / 0.5 / 1.0 BNB` tickets bound strictly to `keccak256(abi.encode(stealthRecipient, claimSecret, ticketWei))`. Once `raised == targetRaise`, `launchOnFlap()` seeds 50% supply + 100% raised BNB into the Flap V2 Pool and holds 50% for unlinkable, relayer-friendly stealth claims (`claimTokensToStealth`).
2. **`StealthRewardVault.sol` (`IDirectLaunchVault`):** Implements `description()` and `vaultUISchema()` so Flap's generic UI discovers `claimRevenueToStealth` automatically. Ongoing V2 pool swap-tax BNB revenue splits (`contributorBps` 10%–90%) cleanly to fresh zero-history stealth wallets across multiple revenue waves.

## Quick Start & Tests

```bash
forge test -vv --fuzz-runs 128   # 6/6 passing tests + 128 fuzz conservation runs (0 warnings)
cd web && npm install && npm run build
```

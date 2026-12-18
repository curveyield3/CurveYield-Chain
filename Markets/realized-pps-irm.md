# Fraxtal realized-PPS interest rate model

Optional alternative to the deployed CollateralYieldIRMV3 APR model. No edits to the existing Fraxtal Morpho, legacy factory, vaults, markets, or front end are required to compile or test this standalone model. New markets must use the new enabled IRM address; a market that names a direct IRM cannot change that address. An existing TriggerMaster market can only use a compatible instance deployed with the master as its caller, after approval and separate qualification of that path (including the master's own cap).

## Configuration

Constructor arguments, in order: authorized Morpho (or master), collateral vault, share sample, minimum yield share, yield share at kink, maximum yield share, kink utilization, minimum APR, maximum APR. All fractions/APRs use WAD, not basis points. A share sample of zero uses the legacy `getPricePerFullShare()` selector; a positive share sample uses the exact ERC-4626 `convertToAssets(sample)` selector. Set the sample explicitly in the correct number of raw share units.

Use minimum / kink / maximum yield shares of 0%, 50%, 100%, and a kink at 50% to get the straight-line formula. Equivalent linear settings work at any kink when the kink's share equals its utilization. Yield shares may exceed 100%. Example: 10% minimum, 70% at a 50% utilization kink, 200% maximum. Alternatively: 20% minimum, 35% at a 60% utilization kink, 50% maximum. Shares must be nondecreasing, with only a fixed arithmetic representability limit (approximately 340×); the independent 365% APR ceiling still governs the rate. Minimum and maximum APR are simple, annualized clamp settings; the ceiling cannot exceed 365%. At a zero floor, flat or falling PPS generates zero interest, and a loss is not charged again on recovery. A nonzero floor deliberately applies even when PPS is flat, falling, or temporarily unreadable. Morpho still compounds the bounded per-second rate over the elapsed interval.

## Accounting

One high-water PPS per market. Snapshot valid PPS on empty debt, then charge the positive gain over that snapshot times the utilization-curve share. PPS is read in underlying units, not a market/USD price. Debt interest is denominated in loan units. A conservative closed-form conversion feeds Morpho's existing compounding; for a 1% PPS increase at 50% utilization over seven days, 600 loan units of debt pay about 2.999994 (before any stricter APR bounds). No user ledger, external keeper, or history ring.

At the accrual ceiling excess growth is discarded. Do not treat sharper harvest jumps as accruing at their full economic amount: the size of the cap at a given settlement depends on time since Morpho last accrued. Morpho skips same-timestamp accrual, and its debt shares do not distinguish borrowers who enter before a delayed harvest from those who were already in. Use a supported, stable PPS read and understand the source's timing. `borrowRateView` projects the pending interval settlement, not future borrow yield.

## Evidence and activation

Fraxtal chain 252 verified Morpho reference: 0xcce2862aed7f2248063c3dcf6906582166c2b6ca. The live legacy collateral getter is also exercised separately from the controlled PPS fixture. See the branch's workflow artifact for exact source hashes, fork block/hash, compilation, pre/post state traces and errors. These tests do not enable any IRM, create any market or modify any contract on the live chain. The existing Fraxtal factory's templates are fixed: add this option by separately deploying/enabling the new IRM, or by releasing a new factory version, not by silently changing the legacy template.

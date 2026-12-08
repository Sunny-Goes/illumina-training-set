// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {HousePool} from "@plether/perps/HousePool.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {ICfdEngineRiskParamsView} from "@plether/perps/interfaces/ICfdEngineRiskParamsView.sol";
import {IHousePool} from "@plether/perps/interfaces/IHousePool.sol";
import {Vm} from "forge-std/Vm.sol";
import {console2} from "forge-std/console2.sol";

/// @notice Drives the whole sequence on a real `HousePool`, both real `TrancheVault` instances, a real
///         `CfdEngine` and a real `OrderRouter`, at the release senior limits. Every step runs through a
///         production entry point; there is no `vm.store`, no `stdstore` and no `checked_write` anywhere in
///         this file, so no state the finding rests on is handed to the contracts. Every figure is read back
///         out of `HousePool` storage after the call returns, never from a library return value.
///
///         The owner's two steps are both documented immediate owner actions. Every other step, including both
///         harmful settlement passes, is performed by an account the test asserts holds no role.
contract PocTest is BasePerpTest {

    /// @dev The account that takes the settlement passes. It holds Senior tranche shares bought with an
    ///      ordinary deposit request while the pool was healthy, and no role of any kind.
    address internal constant CALLER = address(0xCA11E7);
    /// @dev The Junior tranche holder: an ordinary Junior LP, and the account the owner's assignment credits.
    address internal constant JUNIOR_HOLDER = address(0x1D7E51);
    address internal constant TRADER = address(0x7EADE7);
    address internal constant EXECUTOR = address(0xE7EC07);

    // Release parameters, from DEPLOYMENT.md "Initial release parameters".
    uint256 internal constant RELEASE_MAX_SENIOR_SHARE_BPS = 8_000;
    uint256 internal constant RELEASE_MAX_SENIOR_EXPOSURE_ASSETS = 40_000_000e6;
    uint256 internal constant RELEASE_TRANCHE_SEED = 1e6;

    uint256 internal constant SENIOR_DEPOSIT = 99_999e6;
    uint256 internal constant RECAPITALIZATION = 30_000e6;

    uint256 internal constant TRADER_FUNDING = 30_000e6;
    uint256 internal constant TRADER_MARGIN = 15_000e6;

    /// @dev The basket level that puts the pool in the impaired state. The short is in profit here and stays
    ///      in profit throughout, so no liquidation is involved anywhere in this file.
    uint256 internal constant REST_PRICE = 1.9e8;
    /// @dev Enough extra swing that the reversal exceeds junior principal, so the tranche is emptied rather
    ///      than left holding a remainder. The part above the tranche is absorbed by senior.
    uint256 internal constant SWING_HEADROOM = 100e6;
    /// @dev Revenue above the remaining senior deficit in the recovery leg, and the rounding the price grid allows.
    ///      It is above the 25,000 USDG the release senior share limit reserves against a 100,000 USDG entitlement,
    ///      so the pass can fund the holder's queued redemption; otherwise it advances nothing and reverts.
    uint256 internal constant RECOVERY_EXCESS = 26_000e6;
    uint256 internal constant RECOVERY_TOLERANCE = 1e6;
    /// @dev The two branches take different numbers of passes, so coupon and carry timing differ slightly.
    uint256 internal constant CONVERGENCE_TOLERANCE = 100e6;
    /// @dev Below full size so the exit funds in full in both branches.
    uint256 internal constant SENIOR_EXIT_BPS = 8_000;

    struct Split {
        uint256 senior;
        uint256 junior;
        uint256 mark;
        uint256 unassigned;
        uint256 distributable;
    }

    uint256 internal armedSenior;
    uint256 internal armedJunior;
    uint256 internal armedMark;

    // ------------------------------------------------------------------
    // Fixture
    // ------------------------------------------------------------------

    function _juniorDeposit() internal pure virtual returns (uint256) {
        return 39_999e6;
    }

    /// @dev One short position, left open so the basket keeps moving the pool's distributable value.
    function _shortSize() internal pure virtual returns (uint256) {
        return 100_000e18;
    }

    function _openPrice() internal pure virtual returns (uint256) {
        return 1e8;
    }

    function _initialJuniorSeedDeposit() internal pure override returns (uint256) {
        return RELEASE_TRANCHE_SEED;
    }

    function _initialSeniorSeedDeposit() internal pure override returns (uint256) {
        return RELEASE_TRANCHE_SEED;
    }

    function _initialJuniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    function _initialSeniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    /// @dev Two risk parameters diverge from this harness's own defaults: carry is switched off, which removes
    ///      the elapsed-time junior-to-senior channel, and the skew limit is opened so that a position of this
    ///      size can be opened. The senior coupon is a further junior-to-senior channel and stays at the release
    ///      rate here; the zero-rate contract at the end of this file is where it is taken out. Against release
    ///      configuration the fixture diverges in five parameters; all five, and what each governs, are in RUN.md.
    function _riskParams() internal pure virtual override returns (CfdTypes.RiskParams memory params) {
        params = CfdTypes.RiskParams({
            vpiFactor: 0,
            maxSkewRatio: 1e18,
            maintMarginBps: 100,
            initMarginBps: ((100) * 15) / 10,
            fadMarginBps: 300,
            baseCarryBps: 0,
            minBountyAssets: 1 * 1e6,
            bountyBps: 10,
            keeperShareBps: 5000,
            protocolShareBps: 0
        });
    }

    function setUp() public virtual override {
        super.setUp();
        _installReleaseSeniorLimits();
    }

    /// @dev The harness bootstraps with wide senior limits. Move them to the committed release values through
    ///      the owner's own timelocked configuration path, then land back on a weekday morning.
    function _installReleaseSeniorLimits() internal {
        IHousePool.PoolConfig memory config = _currentPoolConfig();
        config.maxSeniorExposureAssets = RELEASE_MAX_SENIOR_EXPOSURE_ASSETS;
        config.maxSeniorShareBps = RELEASE_MAX_SENIOR_SHARE_BPS;
        pool.proposePoolConfig(config);
        vm.warp(pool.poolConfigActivationTime());
        pool.finalizePoolConfig();
        vm.warp(SETUP_TIMESTAMP + 7 days);
        _refreshMark(_openPrice());

        assertEq(pool.maxSeniorShareBps(), RELEASE_MAX_SENIOR_SHARE_BPS, "release senior share limit");
        assertEq(pool.maxSeniorExposureAssets(), RELEASE_MAX_SENIOR_EXPOSURE_ASSETS, "release senior exposure limit");
        assertEq(pool.seniorPrincipal(), RELEASE_TRANCHE_SEED, "release senior seed");
        assertEq(pool.juniorPrincipal(), RELEASE_TRANCHE_SEED, "release junior seed");
        assertFalse(engine.isOracleFrozen(), "the fixture must start on an active market");
    }

    // ------------------------------------------------------------------
    // Production entry points
    // ------------------------------------------------------------------

    /// @dev Installs a basket level through the permissionless mark-refresh entry point. This does not settle
    ///      anything and does not reconcile; it only moves the price the next pass will read.
    function _refreshMark(
        uint256 price
    ) internal {
        bytes[] memory data = _mockPythUpdateData(price);
        vm.prank(CALLER);
        router.updateMarkPrice(data);
    }

    /// @dev One settlement pass through the permissionless router entry point, taken by the roleless account.
    ///      Returns the senior assets the pass funded, decoded from the pool's own settlement event, because
    ///      the router path does not hand the settlement result back to its caller.
    function _settlementPass(
        uint256 price
    ) internal returns (uint256 seniorFundedAssets, uint256 juniorFundedAssets) {
        bytes[] memory data = _mockPythUpdateData(price);
        vm.recordLogs();
        vm.prank(CALLER);
        router.settleLpEpoch(data);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bytes32 topic = HousePool.LpEpochSettled.selector;
        uint256 matches;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == address(pool) && logs[i].topics.length == 2 && logs[i].topics[0] == topic) {
                (seniorFundedAssets, juniorFundedAssets,,,,,) =
                    abi.decode(logs[i].data, (uint256, uint256, uint256, uint256, bool, bool, bool));
                ++matches;
            }
        }
        assertEq(matches, 1, "exactly one settlement result for the pass");
    }

    function _warpToEpoch(
        uint256 epochId
    ) internal {
        uint256 start = pool.lpEpochStart(epochId);
        if (vm.getBlockTimestamp() < start) {
            vm.warp(start);
        }
    }

    /// @dev An ordinary permissionless tranche deposit: request, let any settlement pass activate it, claim.
    function _depositTranche(
        TrancheVault vault,
        address lp,
        uint256 amount
    ) internal returns (uint256 shares) {
        settlementToken.mint(lp, amount);
        vm.startPrank(lp);
        settlementToken.approve(address(vault), amount);
        uint256 requestId = vault.requestDeposit(amount, lp, lp);
        vm.stopPrank();

        _warpToEpoch(requestId);
        _settlementPass(_openPrice());

        uint256 claimable = vault.claimableDepositRequest(requestId, lp);
        assertEq(claimable, amount, "the whole deposit request activates at its requested basis");
        vm.prank(lp);
        shares = vault.claimDeposit(requestId, claimable, lp, lp);
        assertGt(shares, 0, "an activated deposit mints shares");
    }

    /// @dev Queues the junior holder's smallest admissible redeem request, or its whole remaining balance once
    ///      junior principal has been emptied and nothing smaller can be priced. Returns the epoch it lands in.
    ///      This is the real queue work every settlement pass has to advance.
    function _queueJuniorWork(
        uint256 assetsWanted
    ) internal returns (uint256 requestId) {
        _reclaimRefundedShares();
        uint256 balance = juniorVault.maxRequestRedeem(JUNIOR_HOLDER);
        assertGt(balance, 0, "the holder must have redeemable shares to queue work with");
        uint256 shares = balance;
        if (juniorVault.estimateRedeemAssets(balance) > assetsWanted) {
            // Both conversions round down, so one percent of margin keeps the request above the minimum size.
            shares = juniorVault.convertToShares(assetsWanted + assetsWanted / 100);
            if (
                shares == 0 || shares > balance
                    || juniorVault.estimateRedeemAssets(shares) < pool.minTrancheDepositAssets()
            ) {
                shares = balance;
            }
        }
        vm.prank(JUNIOR_HOLDER);
        requestId = juniorVault.requestRedeem(shares, JUNIOR_HOLDER, JUNIOR_HOLDER);
    }

    /// @dev A pass that cannot price a queued item leaves it refundable rather than funding it, and the holder's
    ///      queue is claimed from its head. Claim funded items and take refunded shares back, in queue order, so
    ///      the holder can queue the next pass's work.
    function _reclaimRefundedShares() internal {
        for (uint256 i; i < 32; ++i) {
            uint256 head = juniorVault.controllerRedeemHead(JUNIOR_HOLDER);
            if (head == 0) {
                break;
            }
            uint256 claimable = juniorVault.claimableRedeemRequest(head, JUNIOR_HOLDER);
            if (claimable > 0) {
                vm.prank(JUNIOR_HOLDER);
                juniorVault.claimRedeem(head, claimable, JUNIOR_HOLDER, JUNIOR_HOLDER);
            } else if (juniorVault.redeemRefundPending(head, JUNIOR_HOLDER)) {
                vm.prank(JUNIOR_HOLDER);
                juniorVault.claimRedeemRefund(head, JUNIOR_HOLDER, JUNIOR_HOLDER);
            } else {
                break;
            }
        }
        // Taking refunded shares back restarts the holder's one-hour redeem cooldown.
        uint256 cooldownEnd = juniorVault.lastDepositTime(JUNIOR_HOLDER) + juniorVault.DEPOSIT_COOLDOWN();
        if (vm.getBlockTimestamp() < cooldownEnd) {
            vm.warp(cooldownEnd);
        }
    }

    function _split() internal view returns (Split memory state) {
        state = Split({
            senior: pool.seniorPrincipal(),
            junior: pool.juniorPrincipal(),
            mark: pool.seniorHighWaterMark(),
            unassigned: pool.unassignedAssets(),
            distributable: pool.totalAssets()
        });
    }

    function _log(
        string memory tag
    ) internal view {
        Split memory state = _split();
        console2.log(tag);
        console2.log("  senior principal      ", state.senior);
        console2.log("  junior principal      ", state.junior);
        console2.log("  senior high-water mark", state.mark);
        console2.log("  unassigned assets     ", state.unassigned);
        console2.log("  pool assets           ", state.distributable);
    }

    /// @dev The price that moves the pool's distributable value by `assets` against the open short.
    function _priceForSwing(
        uint256 assets
    ) internal pure returns (uint256) {
        return REST_PRICE - ((assets * CfdTypes.SIZE_QUANTUM) / _shortSize());
    }

    // ------------------------------------------------------------------
    // Arming, every step through its own production entry point
    // ------------------------------------------------------------------

    function _assertCallerHoldsNoRole() internal view {
        assertTrue(CALLER != pool.owner(), "the caller is not the pool owner");
        assertTrue(CALLER != address(router), "the caller is not the router");
        assertTrue(CALLER != router.admin(), "the caller is not the router admin");
        assertTrue(CALLER != engine.admin(), "the caller is not the engine admin module");
        assertTrue(CALLER != address(seniorVault) && CALLER != address(juniorVault), "the caller is not a vault");
    }

    function _arm() internal {
        _assertCallerHoldsNoRole();

        // 1. The junior holder deposits the ordinary way. Junior capital has to exist before senior capacity
        //    does: the release share limit caps senior exposure at four times junior principal.
        _depositTranche(juniorVault, JUNIOR_HOLDER, _juniorDeposit());
        // The pass that activates this deposit also accrues the senior coupon out of junior principal
        // (`HousePoolWaterfallAccountingLib.sol:77`), so the credited balance is bounded by the seed plus the
        // deposit rather than equal to it.
        assertGt(pool.juniorPrincipal(), _juniorDeposit(), "the junior deposit is credited to junior principal");
        assertLe(
            pool.juniorPrincipal(),
            RELEASE_TRANCHE_SEED + _juniorDeposit(),
            "junior principal is bounded by the seed plus the deposit"
        );
        assertGt(seniorVault.maxRequestDeposit(CALLER), SENIOR_DEPOSIT, "senior capacity opens behind junior");

        // 2. The caller becomes an ordinary senior LP while the pool is healthy. Its own act, no role, no
        //    counterparty, and no transfer of anybody else's shares.
        uint256 callerSeniorShares = _depositTranche(seniorVault, CALLER, SENIOR_DEPOSIT);
        assertGt(callerSeniorShares, 0, "the caller holds senior tranche shares");
        assertEq(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "senior is unimpaired before the drawdown");
        // The same coupon is added to senior principal, and with senior unimpaired it is added to the high-water
        // mark alongside it (`HousePoolWaterfallAccountingLib.sol:87-90`), so the credited balance sits at or
        // above the seed plus the deposit.
        assertGe(
            pool.seniorPrincipal(),
            RELEASE_TRANCHE_SEED + SENIOR_DEPOSIT,
            "senior principal is credited at or above the seed plus the deposit"
        );

        // 3. A trader opens a position on the basket through the public order surface and leaves it open.
        _openShort();

        // 4. The owner performs the documented immediate action "recapitalize the pool", with an amount above
        //    the then-current senior deficit, which is zero. The next pass quarantines the whole amount.
        settlementToken.mint(address(this), RECAPITALIZATION);
        settlementToken.approve(address(engine), RECAPITALIZATION);
        engine.recapitalizePool(RECAPITALIZATION);
        uint256 quarantineWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(quarantineWork);
        _settlementPass(_openPrice());
        assertEq(pool.unassignedAssets(), RECAPITALIZATION, "a recapitalization with no deficit quarantines in full");
        assertEq(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "the quarantine did not restore senior");
        _log("recapitalized while healthy");

        // 5. Ordinary basket movement against the open short draws the pool down. Junior is wiped first and
        //    senior is impaired, which is the documented first-loss ordering working as designed.
        uint256 drawdownWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(drawdownWork);
        _settlementPass(REST_PRICE);
        assertEq(pool.juniorPrincipal(), 0, "the loss wipes junior first");
        assertLt(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "senior is impaired");
        assertEq(pool.unassignedAssets(), RECAPITALIZATION, "the ownerless balance survives the loss");
        _log("drawn down");

        // 6. In that state every tranche deposit is refused, which is why the owner's next step is not
        //    discretionary. Asserted, not argued.
        // Junior principal is zero with shares outstanding, so the junior vault refuses on its terminal-wipe check
        // before it reaches the deposit gate that refuses the senior vault.
        _assertTrancheDepositRefused(juniorVault, TrancheVault.TrancheVault__TerminallyWiped.selector);
        _assertTrancheDepositRefused(seniorVault, TrancheVault.TrancheVault__DepositsUnavailable.selector);

        // 7. The owner performs the documented immediate action "assign ownerless pool assets". The junior
        //    branch of that call carries no impairment check at all, while its senior sibling is capacity
        //    checked. This is the only writer that can credit junior principal in this state.
        // The senior branch is refused here: junior principal is zero, so the release share limit leaves no senior
        // capacity. Junior is the only branch this state accepts.
        vm.expectRevert(IHousePool.HousePool__ExceedsSeniorDepositCapacity.selector);
        pool.assignUnassignedAssets(true, JUNIOR_HOLDER);
        pool.assignUnassignedAssets(false, JUNIOR_HOLDER);

        armedSenior = pool.seniorPrincipal();
        armedJunior = pool.juniorPrincipal();
        armedMark = pool.seniorHighWaterMark();
        assertEq(armedJunior, RECAPITALIZATION, "the assignment credits junior with the whole ownerless balance");
        assertEq(pool.unassignedAssets(), 0, "the assignment consumes the ownerless balance");
        assertLt(armedSenior, armedMark, "armed: senior is still impaired");
        assertGt(armedMark - armedSenior, armedJunior, "armed: the senior deficit exceeds the junior tranche");
        assertGt(
            armedMark - armedSenior,
            armedJunior + SWING_HEADROOM,
            "armed: the senior deficit contains the whole swing"
        );
        assertGt(juniorVault.totalSupply(), 0, "armed: junior share supply is nonzero");
        _log("ARMED");

        // The assignment mints to the holder and restarts its one-hour redeem cooldown (`TrancheVault.sol:1554`).
        vm.warp(vm.getBlockTimestamp() + juniorVault.DEPOSIT_COOLDOWN());
    }

    function _openShort() internal {
        _fundTrader(TRADER, TRADER_FUNDING);
        vm.prank(TRADER);
        uint64 orderId = router.commitOrder(CfdTypes.Side.SHORT, _shortSize(), TRADER_MARGIN, 0, false);
        bytes[] memory data = _mockPythUpdateData(_openPrice());
        vm.prank(EXECUTOR);
        OrderV3Types.ExecutionResult memory result = router.executeOrder(orderId, data);
        assertEq(uint8(result.status), uint8(OrderV3Types.LifecycleStatus.Executed), "the order executes");
        (uint256 size,,,,,,) = engine.positions(TRADER);
        assertEq(size, _shortSize(), "the position is open");
        assertTrue(engine.terminalNavSnapshot().hasOpenPositions, "the pool has open positions");
    }

    function _assertTrancheDepositRefused(
        TrancheVault vault,
        bytes4 expectedError
    ) internal {
        uint256 amount = pool.minTrancheDepositAssets();
        settlementToken.mint(CALLER, amount);
        vm.startPrank(CALLER);
        settlementToken.approve(address(vault), amount);
        assertEq(vault.maxRequestDeposit(CALLER), 0, "an impaired tranche admits no deposit");
        vm.expectRevert(expectedError);
        vault.requestDeposit(amount, CALLER, CALLER);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------
    // The result
    // ------------------------------------------------------------------

    /// @notice The split the books record is a function of how many times a settlement pass observed a closed
    ///         round trip in the pool's distributable value, not of the value itself. Both branches start from
    ///         one snapshot, replay the identical basket levels, end at the identical basket level, and are
    ///         taken by the same roleless account through the same permissionless entry point.
    function test_extra_settlement_pass_shifts_junior_principal_to_senior_anExtraObservationMovesJuniorPrincipalIntoSenior() public {
        _arm();
        uint256 swingPrice = _priceForSwing(armedJunior + SWING_HEADROOM);
        uint256 snapshot = vm.snapshotState();

        // CONTROL: the basket goes down and comes back, and one pass observes the end of it.
        _refreshMark(swingPrice);
        uint256 controlWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(controlWork);
        (uint256 controlSeniorFunded, uint256 controlJuniorFunded) = _settlementPass(REST_PRICE);
        Split memory control = _split();
        _log("CONTROL, one pass over the round trip");

        // ATTACK: identical start, identical basket levels, identical end, one extra pass at the bottom.
        assertTrue(vm.revertToState(snapshot), "both branches run from one snapshot");
        uint256 firstWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(firstWork);
        (uint256 firstSeniorFunded, uint256 firstJuniorFunded) = _settlementPass(swingPrice);
        _log("attack, after the first pass");
        // Two debits and no credit reach junior principal on this pass: the junior redeem request that pays
        // for the pass, funded out of junior principal after the reconcile has already run, and the senior
        // coupon the reconcile accrues at the release rate (HousePoolWaterfallAccountingLib.sol:77). The
        // revenue leg credits junior only with revenue above the standing senior deficit (:158), and the
        // arming above asserts that this pass's swing is sized inside that deficit, so no revenue reaches
        // junior here and senior rises.
        assertLe(
            pool.juniorPrincipal(),
            armedJunior - firstJuniorFunded,
            "junior principal does not rise above the armed value net of this pass's funding"
        );
        assertGt(pool.seniorPrincipal(), armedSenior, "the revenue leg restores senior principal");

        uint256 secondWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(secondWork);
        (uint256 secondSeniorFunded, uint256 secondJuniorFunded) = _settlementPass(REST_PRICE);
        Split memory attack = _split();
        _log("ATTACK, two passes over the round trip");

        uint256 attackJuniorFunded = firstJuniorFunded + secondJuniorFunded;
        console2.log("senior principal, control then attack", control.senior, attack.senior);
        console2.log("junior principal, control then attack", control.junior, attack.junior);
        console2.log("USDG moved out of junior principal   ", attack.senior - control.senior);
        console2.log("pool assets, control then attack     ", control.distributable, attack.distributable);
        console2.log("junior redemption funded, control then attack", controlJuniorFunded, attackJuniorFunded);

        // The finding.
        assertGt(attack.senior, control.senior, "the extra observation raises senior principal");
        assertLt(attack.junior, control.junior, "the extra observation lowers junior principal");
        assertEq(attack.junior, 0, "the whole junior tranche is consumed");
        // Nothing left the pool. Each branch paid out whatever junior redemption its own passes funded, so the
        // claimed equity each branch still holds is compared with those payouts added back.
        assertEq(
            control.senior + control.junior + controlJuniorFunded,
            attack.senior + attack.junior + attackJuniorFunded,
            "claimed equity is identical once each branch's funded redemptions are added back"
        );
        assertEq(
            attack.senior - control.senior,
            (control.junior + controlJuniorFunded) - (attack.junior + attackJuniorFunded),
            "the amount is exact, with no residual"
        );
        assertEq(attack.mark, control.mark, "the entitlement that funds the next restoration is untouched");
        assertEq(attack.mark, armedMark, "no pass lowers the senior high-water mark");

        // No senior redemption is funded on any pass under test, so the only call site of the senior withdrawal
        // scaling is never reached and the amount above is not a rounding residual.
        assertEq(firstSeniorFunded, 0, "the first harmful pass funds no senior redemption");
        assertEq(secondSeniorFunded, 0, "the second harmful pass funds no senior redemption");
        assertEq(controlSeniorFunded, 0, "the control pass funds no senior redemption");

        // Permanence. Two further passes over a swing inside the remaining senior deficit, so a revenue leg
        // cannot reach junior at all: junior principal does not come back and the mark does not move.
        uint256 postSenior = attack.senior;
        uint256 smallSwingPrice = _priceForSwing((armedMark - postSenior) / 2);
        for (uint256 i; i < 2; ++i) {
            uint256 work = _queueJuniorWork(pool.minTrancheDepositAssets());
            _warpToEpoch(work);
            _settlementPass(i == 0 ? smallSwingPrice : REST_PRICE);
            assertEq(pool.juniorPrincipal(), 0, "no later pass returns principal to junior");
            assertEq(pool.seniorHighWaterMark(), armedMark, "no later pass lowers the senior high-water mark");
            assertGe(pool.seniorPrincipal(), postSenior, "no later pass gives any of it back");
        }
        _log("after two further passes");

        // Permanence again, at an input where it could fail: a revenue leg larger than the whole remaining senior
        // deficit. Revenue reaches junior here, so junior staying short is a result rather than the input's shape.
        uint256 remainingDeficit = armedMark - pool.seniorPrincipal();
        assertGt(remainingDeficit, 0, "a senior deficit is still outstanding before the recovery leg");
        uint256 recoveryWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(recoveryWork);
        (, uint256 recoveryJuniorFunded) = _settlementPass(_priceForSwing(remainingDeficit + RECOVERY_EXCESS));
        _log("after a recovery leg above the remaining deficit");
        uint256 recoveredByJunior = pool.juniorPrincipal() + recoveryJuniorFunded;
        console2.log("recovery leg: remaining senior deficit   ", remainingDeficit);
        console2.log("recovery leg: revenue above that deficit ", RECOVERY_EXCESS);
        console2.log("recovery leg: junior principal plus funded", recoveredByJunior);
        console2.log("recovery leg: principal that moved earlier", attack.senior - control.senior);
        assertEq(pool.seniorPrincipal(), armedMark, "the recovery leg fills the senior deficit first");
        assertEq(pool.seniorHighWaterMark(), armedMark, "the recovery leg does not move the senior high-water mark");
        assertGt(recoveredByJunior, 0, "the recovery leg reaches junior");
        assertApproxEqAbs(
            recoveredByJunior,
            RECOVERY_EXCESS,
            RECOVERY_TOLERANCE,
            "junior receives only the revenue above the remaining senior deficit"
        );
    }

    /// @notice What each side actually receives, measured as settlement token in hand rather than as a ledger
    ///         entry. One matured junior redemption of the holder's whole position and one matured senior
    ///         redemption of a fixed slice of the caller's position are settled in each branch, from the same
    ///         snapshot and the same basket history.
    function test_extra_settlement_pass_shifts_junior_principal_to_senior_theHolderReceivesLessAndTheCallerReceivesMore() public {
        _arm();
        uint256 swingPrice = _priceForSwing(armedJunior + SWING_HEADROOM);
        // A slice small enough that the senior phase budget never binds, so the two branches are compared on
        // the share price rather than on a funding ceiling.
        uint256 callerSeniorSlice = seniorVault.convertToShares(1_000e6);
        assertGt(callerSeniorSlice, 0, "the caller redeems a priceable slice of its senior position");

        uint256 snapshot = vm.snapshotState();

        _refreshMark(swingPrice);
        uint256 controlWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(controlWork);
        _settlementPass(REST_PRICE);
        (uint256 holderControl, uint256 callerControl, uint256 juniorPriceControl, uint256 holderSharesControl) =
            _settleBothRedemptions(callerSeniorSlice);

        assertTrue(vm.revertToState(snapshot), "both branches run from one snapshot");
        uint256 firstWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(firstWork);
        _settlementPass(swingPrice);
        uint256 secondWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(secondWork);
        _settlementPass(REST_PRICE);
        assertEq(pool.juniorPrincipal(), 0, "canary: the measurement runs after the transfer");
        (uint256 holderAttack, uint256 callerAttack, uint256 juniorPriceAttack, uint256 holderSharesAttack) =
            _settleBothRedemptions(callerSeniorSlice);

        console2.log("junior holder USDG received, control then attack", holderControl, holderAttack);
        console2.log("caller USDG received, control then attack       ", callerControl, callerAttack);
        console2.log("junior share price, control then attack         ", juniorPriceControl, juniorPriceAttack);
        // Each branch exits whatever junior position it still holds, so the two share counts are reported
        // rather than assumed equal: what the comparison turns on is that one of them prices to nothing.
        console2.log("junior shares exited, control then attack       ", holderSharesControl, holderSharesAttack);

        assertGt(holderSharesAttack, 0, "the holder still holds junior shares to exit in the attack branch");
        assertGt(holderControl, 0, "the holder's whole remaining position funds in the control branch");
        assertLt(holderAttack, holderControl, "the holder receives less after the extra observation");
        assertEq(holderAttack, 0, "the holder's shares price to nothing after the extra observation");
        assertEq(juniorPriceAttack, 0, "the junior share price is zero after the extra observation");
        assertGt(callerAttack, callerControl, "the caller's own senior redemption pays out more");
    }

    /// @dev Settles one whole-position junior redemption for the holder and one fixed senior slice for the
    ///      caller, measuring each account's settlement token balance before and after. The junior redemption
    ///      is the pass's own queue work in the first pass and the senior redemption is the second pass's. The
    ///      share count the branch exited is returned so the capture reports it rather than the report
    ///      assuming the two branches reached this point holding the same number of shares.
    function _settleBothRedemptions(
        uint256 callerSeniorShares
    )
        internal
        returns (uint256 holderReceived, uint256 callerReceived, uint256 juniorSharePrice, uint256 holderShares)
    {
        _reclaimRefundedShares();
        holderShares = juniorVault.maxRequestRedeem(JUNIOR_HOLDER);
        assertGt(holderShares, 0, "the holder has a position to exit");
        juniorSharePrice = juniorVault.estimateRedeemAssets(holderShares);

        vm.prank(JUNIOR_HOLDER);
        uint256 holderRequest = juniorVault.requestRedeem(holderShares, JUNIOR_HOLDER, JUNIOR_HOLDER);
        _warpToEpoch(holderRequest);
        _settlementPass(REST_PRICE);

        uint256 holderClaimable = juniorVault.claimableRedeemRequest(holderRequest, JUNIOR_HOLDER);
        uint256 holderCashBefore = settlementToken.balanceOf(JUNIOR_HOLDER);
        if (holderClaimable > 0) {
            vm.prank(JUNIOR_HOLDER);
            juniorVault.claimRedeem(holderRequest, holderClaimable, JUNIOR_HOLDER, JUNIOR_HOLDER);
        }
        holderReceived = settlementToken.balanceOf(JUNIOR_HOLDER) - holderCashBefore;

        vm.prank(CALLER);
        uint256 callerRequest = seniorVault.requestRedeem(callerSeniorShares, CALLER, CALLER);
        _warpToEpoch(callerRequest);
        _settlementPass(REST_PRICE);

        uint256 callerClaimable = seniorVault.claimableRedeemRequest(callerRequest, CALLER);
        assertEq(callerClaimable, callerSeniorShares, "the caller's senior slice funds in full in both branches");
        uint256 callerCashBefore = settlementToken.balanceOf(CALLER);
        vm.prank(CALLER);
        seniorVault.claimRedeem(callerRequest, callerClaimable, CALLER, CALLER);
        callerReceived = settlementToken.balanceOf(CALLER) - callerCashBefore;
    }

    /// @dev Runs one branch from the armed state: the round trip seen by one pass or two, an optional senior exit of
    ///      `exitBps` of the caller's position at the rest level, then one pass at the opening basket level, where the
    ///      open short's profit is gone and the pool has recovered. Junior value is principal plus everything the
    ///      branch's passes funded to the holder.
    function _runBranch(
        bool attack,
        uint256 swingPrice,
        uint256 exitBps
    ) internal returns (uint256 juniorValue, uint256 callerCash, uint256 callerRemaining) {
        uint256 funded;
        uint256 passFunded;
        uint256 work;
        if (attack) {
            work = _queueJuniorWork(pool.minTrancheDepositAssets());
            _warpToEpoch(work);
            (, passFunded) = _settlementPass(swingPrice);
            funded += passFunded;
            work = _queueJuniorWork(pool.minTrancheDepositAssets());
            _warpToEpoch(work);
            (, passFunded) = _settlementPass(REST_PRICE);
            funded += passFunded;
        } else {
            _refreshMark(swingPrice);
            work = _queueJuniorWork(pool.minTrancheDepositAssets());
            _warpToEpoch(work);
            (, passFunded) = _settlementPass(REST_PRICE);
            funded += passFunded;
        }

        if (exitBps > 0) {
            uint256 exitShares = (seniorVault.maxRequestRedeem(CALLER) * exitBps) / 10_000;
            vm.prank(CALLER);
            uint256 exitRequest = seniorVault.requestRedeem(exitShares, CALLER, CALLER);
            _warpToEpoch(exitRequest);
            (, passFunded) = _settlementPass(REST_PRICE);
            funded += passFunded;
            assertEq(
                seniorVault.claimableRedeemRequest(exitRequest, CALLER), exitShares, "the caller's senior exit funds in full"
            );
            uint256 cashBefore = settlementToken.balanceOf(CALLER);
            vm.prank(CALLER);
            seniorVault.claimRedeem(exitRequest, exitShares, CALLER, CALLER);
            callerCash = settlementToken.balanceOf(CALLER) - cashBefore;
        }

        work = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(work);
        (, passFunded) = _settlementPass(_openPrice());
        funded += passFunded;

        assertEq(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "the recovery restores senior to its mark");
        juniorValue = pool.juniorPrincipal() + funded;
        callerRemaining = seniorVault.estimateRedeemAssets(seniorVault.maxRequestRedeem(CALLER));
    }

    /// @notice With no exit, a recovery that fills the whole deficit brings the two branches back together.
    function test_extra_settlement_pass_shifts_junior_principal_to_senior_aFullRecoveryWithNoSeniorExitBringsTheBranchesBackTogether() public {
        _arm();
        uint256 swingPrice = _priceForSwing(armedJunior + SWING_HEADROOM);
        uint256 recoveryRevenue = (_shortSize() * (REST_PRICE - _openPrice())) / 1e20;
        assertGt(recoveryRevenue, armedMark - armedSenior, "the recovery covers the control branch's whole deficit");
        uint256 snapshot = vm.snapshotState();

        (uint256 juniorControl,,) = _runBranch(false, swingPrice, 0);
        uint256 seniorControl = pool.seniorPrincipal();
        assertTrue(vm.revertToState(snapshot), "both branches run from one snapshot");
        (uint256 juniorAttack,,) = _runBranch(true, swingPrice, 0);

        console2.log("no exit: junior value, control then attack", juniorControl, juniorAttack);
        console2.log("no exit: senior principal, control then attack", seniorControl, pool.seniorPrincipal());
        assertApproxEqAbs(juniorAttack, juniorControl, CONVERGENCE_TOLERANCE, "junior is made whole by a full recovery");
    }

    /// @notice A senior exit between the transfer and the recovery takes the moved value out of the pool at the
    ///         inflated price, and the same full recovery no longer makes junior whole.
    function test_extra_settlement_pass_shifts_junior_principal_to_senior_aSeniorExitBeforeTheRecoveryLeavesJuniorShort() public {
        _arm();
        uint256 swingPrice = _priceForSwing(armedJunior + SWING_HEADROOM);
        uint256 snapshot = vm.snapshotState();

        (uint256 juniorControl, uint256 cashControl, uint256 remainingControl) =
            _runBranch(false, swingPrice, SENIOR_EXIT_BPS);
        assertTrue(vm.revertToState(snapshot), "both branches run from one snapshot");
        (uint256 juniorAttack, uint256 cashAttack, uint256 remainingAttack) =
            _runBranch(true, swingPrice, SENIOR_EXIT_BPS);

        uint256 callerControl = cashControl + remainingControl;
        uint256 callerAttack = cashAttack + remainingAttack;
        console2.log("exit: caller cash, control then attack     ", cashControl, cashAttack);
        console2.log("exit: caller remaining value, control then attack", remainingControl, remainingAttack);
        console2.log("exit: caller total, control then attack    ", callerControl, callerAttack);
        console2.log("exit: caller senior deposit                ", SENIOR_DEPOSIT);
        console2.log("exit: junior value, control then attack    ", juniorControl, juniorAttack);

        assertGt(cashAttack, cashControl, "the caller's exit pays more after the extra observation");
        assertGt(callerAttack, callerControl, "the caller ends with more after the same recovery");
        assertLt(juniorAttack, juniorControl, "junior ends with less after the same recovery");
        assertEq(callerAttack - callerControl, juniorControl - juniorAttack, "the caller's gain is junior's shortfall");
    }

    /// @notice The magnitude at the release coupon rate: the armed junior tranche net of the redemption the
    ///         holder realized, up to the coupon the release rate itself accrues over the window under test. The
    ///         companion case with the coupon rate at zero in protocol storage is the one that separates this
    ///         from the declared coupon channel, and it is exact.
    function test_extra_settlement_pass_shifts_junior_principal_to_senior_theTransferIsTheWholeJuniorTrancheAtTheReleaseCouponRate() public virtual {
        assertGt(pool.seniorRateBps(), 0, "this measurement runs at a nonzero coupon rate");
        (uint256 moved, uint256 juniorFunded) = _measureTransfer();
        console2.log("senior coupon rate, basis points     ", pool.seniorRateBps());
        console2.log("USDG moved out of junior principal   ", moved);
        console2.log("junior redemption funded to the holder", juniorFunded);
        console2.log("junior tranche at the armed state    ", armedJunior);

        assertGt(moved, 0, "the transfer happens");
        // The release rate can add only the coupon it accrues over the window under test, bounded above by the
        // coupon on the whole senior entitlement for a whole day.
        uint256 couponBound = (armedMark * 800 * 1 days) / (10_000 * 31_536_000) + 1;
        assertApproxEqAbs(
            moved + juniorFunded,
            armedJunior,
            couponBound,
            "the transfer plus the holder's realized redemption is the armed junior tranche"
        );
    }

    /// @dev Arms, then measures the junior-to-senior transfer over one closed round trip. Returns the transfer
    ///      and, separately, the junior redemption the attack branch's own passes funded, because that is junior
    ///      principal paid into the tranche vault as escrow the holder can then claim (`HousePool.sol:1007-1008`,
    ///      `TrancheVault.sol:1211`) rather than principal that crossed into senior.
    function _measureTransfer() internal returns (uint256 moved, uint256 juniorFunded) {
        _arm();
        uint256 swingPrice = _priceForSwing(armedJunior + SWING_HEADROOM);
        uint256 snapshot = vm.snapshotState();

        _refreshMark(swingPrice);
        uint256 controlWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(controlWork);
        (, uint256 controlJuniorFunded) = _settlementPass(REST_PRICE);
        uint256 controlSenior = pool.seniorPrincipal();
        uint256 controlJunior = pool.juniorPrincipal();

        assertTrue(vm.revertToState(snapshot), "both branches run from one snapshot");
        uint256 firstWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(firstWork);
        (, uint256 firstJuniorFunded) = _settlementPass(swingPrice);
        uint256 secondWork = _queueJuniorWork(pool.minTrancheDepositAssets());
        _warpToEpoch(secondWork);
        (, uint256 secondJuniorFunded) = _settlementPass(REST_PRICE);
        juniorFunded = firstJuniorFunded + secondJuniorFunded;

        assertEq(
            controlSenior + controlJunior + controlJuniorFunded,
            pool.seniorPrincipal() + pool.juniorPrincipal() + juniorFunded,
            "claimed equity is identical once each branch's funded redemptions are added back"
        );
        assertEq(pool.juniorPrincipal(), 0, "the whole junior tranche is consumed");
        moved = pool.seniorPrincipal() - controlSenior;
    }

}

/// @notice The same sequence with the senior coupon rate finalized to zero in protocol storage. The declared
///         coupon channel is `floor(seniorPrincipal * seniorRateBps * elapsed / (10_000 * 365 days))`, which is
///         identically zero at a zero rate for every elapsed interval and every partitioning of it, so that
///         channel cannot move a single atom here. The transfer accounts for the armed junior tranche exactly,
///         with no coupon term to absorb a remainder.
contract WaterfallObservationCountMovesJuniorPrincipalAtZeroCouponTest is
    PocTest
{

    function setUp() public override {
        super.setUp();
        IHousePool.PoolConfig memory config = _currentPoolConfig();
        config.seniorRateBps = 0;
        pool.proposePoolConfig(config);
        vm.warp(pool.poolConfigActivationTime());
        _refreshMark(_openPrice());
        pool.finalizePoolConfig();
        assertEq(pool.seniorRateBps(), 0, "the coupon rate is zero in protocol storage");
        assertFalse(engine.isOracleFrozen(), "the fixture must still be on an active market");
    }

    function test_extra_settlement_pass_shifts_junior_principal_to_senior_theTransferIsTheWholeJuniorTrancheAtTheReleaseCouponRate() public override {
        assertEq(pool.seniorRateBps(), 0, "this measurement runs with the coupon channel disabled");
        (uint256 moved, uint256 juniorFunded) = _measureTransfer();
        console2.log("senior coupon rate, basis points     ", pool.seniorRateBps());
        console2.log("USDG moved out of junior principal   ", moved);
        console2.log("junior redemption funded to the holder", juniorFunded);
        console2.log("junior tranche at the armed state    ", armedJunior);

        assertEq(pool.seniorRateBps(), 0, "the coupon rate is still zero at the end of the measurement");
        assertEq(
            moved + juniorFunded,
            armedJunior,
            "with the coupon channel at zero the armed junior tranche is accounted for exactly"
        );
    }

}

/// @notice The same sequence at all five committed release risk parameters, including the release skew ratio. The
///         position is opened inside `maxSkewRatio` of pool depth and the release senior share limit is still met.
contract WaterfallObservationCountMovesJuniorPrincipalAtReleaseRiskParametersTest is
    PocTest
{

    function _riskParams() internal pure override returns (CfdTypes.RiskParams memory params) {
        params = CfdTypes.RiskParams({
            vpiFactor: 0.01e18,
            maxSkewRatio: 0.4e18,
            maintMarginBps: 10,
            initMarginBps: 20,
            fadMarginBps: 300,
            baseCarryBps: 500,
            minBountyAssets: 1 * 1e6,
            bountyBps: 10,
            keeperShareBps: 5000,
            protocolShareBps: 0
        });
    }

    function _juniorDeposit() internal pure override returns (uint256) {
        return 26_000e6;
    }

    function _shortSize() internal pure override returns (uint256) {
        return 59_200e18;
    }

    function _openPrice() internal pure override returns (uint256) {
        return 0.85e8;
    }

    /// @notice The inherited tests run on what the engine holds, read back from the engine, and the opened position's
    ///         notional is inside the release skew limit of the depth present when it opens.
    function test_extra_settlement_pass_shifts_junior_principal_to_senior_theReleaseRiskParametersAreLiveAndTheOpenIsInsideTheSkewLimit() public {
        CfdTypes.RiskParams memory live = ICfdEngineRiskParamsView(address(engine)).riskParams();
        assertEq(live.vpiFactor, 0.01e18, "release price impact");
        assertEq(live.maxSkewRatio, 0.4e18, "release skew ratio");
        assertEq(live.maintMarginBps, 10, "release maintenance margin");
        assertEq(live.initMarginBps, 20, "release initial margin");
        assertEq(live.baseCarryBps, 500, "release carry");

        _arm();
        assertLe(
            (_shortSize() * _openPrice()) / 1e20,
            ((_juniorDeposit() + SENIOR_DEPOSIT + 2 * RELEASE_TRANCHE_SEED) * 4) / 10,
            "the position's notional is inside the release skew limit"
        );
    }

}
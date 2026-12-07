// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {IHousePool} from "@plether/perps/interfaces/IHousePool.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";

/// @notice After a partial Senior impairment the owner's documented recapitalization is only queued. LP revenue that
///         reaches the pool before the next LP settlement is applied to the Senior gap first, and the matching part
///         of the pending recapitalization is then classified as ownerless `unassignedAssets`. Surviving Junior
///         shareholders receive min(gap, revenue) less than when a settlement runs between the two inflows.
///         Protocol state changes use public entrypoints only: vault requests and claims, the inherited, unmodified
///         V3 `OrderRouter.commitOrder(OrderRequest)` / `executeOrder`, permissionless `settleLpEpoch` /
///         `updateMarkPrice`, and the owner's documented `recapitalizePool` and `assignUnassignedAssets`. Pyth and
///         USDG are the suite's standard test doubles (MockPyth, MockSettlementToken); the suite deploys its
///         LegacyOrderRouterHarness, and only its inherited V3 and keeper paths are called.
contract PocTest is BasePerpTest {

    address internal constant JUNIOR_LP = address(0x1A0001);
    address internal constant SENIOR_LP = address(0x5E0001);
    address internal constant EXITING_SENIOR_LP = address(0x5E0002);
    address internal constant SHOCK_TRADER = address(0xA11CE);
    address internal constant LATER_TRADER = address(0xB0B);
    address internal constant KEEPER = address(0xBEEF);
    address internal constant PROSPECTIVE_LP = address(0x1A0002);
    address internal constant OWNER_CHOSEN_RECEIVER = address(0x0A55);

    uint256 internal constant JUNIOR_ASSETS = 200_000e6;
    uint256 internal constant SENIOR_ASSETS = 790_000e6;
    uint256 internal constant EXITING_SENIOR_ASSETS = 10_000e6;
    uint256 internal constant EXIT_SLICE_ASSETS = 1000e6;

    /// @dev ~3.25 years in which LP revenue does not cover the Junior-funded 8% Senior coupon.
    uint256 internal constant LOW_REVENUE_PERIOD = 1188 days;
    uint256 internal constant SHOCK_SIZE = 200_000e18; // 20% of pool depth
    uint256 internal constant SHOCK_MARGIN = 10_000e6;
    uint256 internal constant LARGE_GAP_MARK = 1.01e8; // 1.0% basket move against the pool
    uint256 internal constant SMALL_GAP_MARK = 1.002e8; // 0.2% basket move against the pool
    uint256 internal constant LATER_MARGIN = 10_000e6;

    uint256 internal clientNonce;
    uint256 internal pendingExitRequest;

    struct Outcome {
        uint256 gap;
        uint256 laterRevenue;
        uint256 highWaterMarkBeforeRevenue;
        uint256 projectedSeniorBeforeRevenue;
        uint256 projectedJuniorBeforeRevenue;
        uint256 projectedJuniorAfterRevenue;
        uint256 juniorAtFirstSettlementWithRevenue;
        uint256 unassignedAtFirstSettlementWithRevenue;
        uint256 senior;
        uint256 junior;
        uint256 highWaterMark;
        uint256 unassigned;
        uint256 pendingRecapitalization;
        uint256 pendingRevenue;
        uint256 juniorLpValue;
        bool depositsOpen;
    }

    /// @dev The same later revenue settled once with and once without the owner's recapitalization.
    struct Counterfactual {
        uint256 gap;
        uint256 revenueWithout;
        uint256 juniorWithout;
        uint256 unassignedWithout;
        uint256 seniorGapWithout;
        uint256 revenueWith;
        uint256 juniorWith;
        uint256 unassignedWith;
        uint256 seniorGapWith;
    }

    // ------------------------------------------------------------------ release configuration

    function _riskParams() internal pure override returns (CfdTypes.RiskParams memory) {
        // packages/perps/DEPLOYMENT.md "Initial release parameters".
        return CfdTypes.RiskParams({
            vpiFactor: 0.01e18,
            maxSkewRatio: 0.4e18,
            maintMarginBps: 10,
            initMarginBps: 20,
            fadMarginBps: 300,
            baseCarryBps: 500,
            minBountyAssets: 1e6,
            bountyBps: 10,
            keeperShareBps: 5000,
            protocolShareBps: 0
        });
    }

    function _initialJuniorSeedDeposit() internal pure override returns (uint256) {
        return 1e6; // release seed: 1 USDG per vault
    }

    function _initialSeniorSeedDeposit() internal pure override returns (uint256) {
        return 1e6;
    }

    function _initialJuniorDeposit() internal pure override returns (uint256) {
        return 0; // funded below through public vault requests and Router settlement
    }

    function _initialSeniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    function setUp() public override {
        super.setUp();
        // Release Router values that differ from the suite defaults ($1,000 minimum open notional, 2,500-bps
        // adverse-confidence multiplier) are proposed together with the release Senior limits (40M USDG, 80% share);
        // both are finalized after the same 72-hour owner timelock.
        IOrderRouterAdminHost.RouterConfig memory routerConfig = _routerConfig();
        routerConfig.minOpenNotionalAssets = 1000e6;
        routerConfig.adverseConfidenceMultiplierBps = 2500;
        routerAdmin.proposeRouterConfig(routerConfig);
        _setSeniorCapacity(40_000_000e6, 8000);
        routerAdmin.finalizeRouterConfig();
        _assertReleaseConfiguration();

        _fundTranche(juniorVault, JUNIOR_LP, JUNIOR_ASSETS);
        _fundTranche(seniorVault, SENIOR_LP, SENIOR_ASSETS);
        _fundTranche(seniorVault, EXITING_SENIOR_LP, EXITING_SENIOR_ASSETS);
        // A few hours of Senior coupon accrue while the deposit epochs activate.
        assertApproxEqAbs(pool.seniorPrincipal(), SENIOR_ASSETS + EXITING_SENIOR_ASSETS + 1e6, 100e6, "Senior funded");
        assertApproxEqAbs(pool.juniorPrincipal(), JUNIOR_ASSETS + 1e6, 100e6, "Junior first-loss capital");
    }

    /// @dev DEPLOYMENT.md "Initial release parameters". The suite's two-feed equal-weight mock basket stands in for
    ///      the six release feeds; the accounting below depends only on the aggregate mark.
    function _assertReleaseConfiguration() internal view {
        assertEq(router.minOpenNotionalAssets(), 1000e6, "release minimum open notional");
        assertEq(router.pletherOracle().adverseConfidenceMultiplierBps(), 2500, "release adverse-confidence multiplier");
        assertEq(router.pletherOracle().basketMaxConfidenceRatioBps(), 10, "release basket confidence ratio");
        assertEq(engine.executionFeeBps(), 4, "release execution fee");
        assertEq(engine.settlementBufferBps(), 25, "release settlement buffer");
        assertEq(engine.frozenCloseSpreadBps(), 50, "release frozen-close spread");
        assertEq(pool.seniorRateBps(), 800, "release Senior coupon rate");
        assertEq(pool.maxSeniorExposureAssets(), 40_000_000e6, "release Senior exposure limit");
        assertEq(pool.maxSeniorShareBps(), 8000, "release Senior share limit");
    }

    // ------------------------------------------------------------------ tests

    /// @dev Later revenue smaller than the recapitalized gap: it fills the Senior gap, the same amount of the pending
    ///      recapitalization becomes ownerless, and the surviving Junior owners receive none of the later revenue.
    function test_recapitalization_lands_in_unassigned_assets_LaterRevenueDisplacesPendingRecapitalizationIntoUnassignedInsteadOfJunior() public {
        (Outcome memory revenueFirst, Outcome memory settlementFirst) = _compareOrderings(LARGE_GAP_MARK, 1500);
        _logOutcomes(revenueFirst, settlementFirst);
        assertLt(revenueFirst.laterRevenue, revenueFirst.gap, "regime: later revenue below the gap");
        assertEq(revenueFirst.juniorAtFirstSettlementWithRevenue, 0, "Junior receives none of the later revenue");
        assertEq(
            revenueFirst.unassignedAtFirstSettlementWithRevenue,
            revenueFirst.laterRevenue,
            "an amount equal to all later revenue becomes ownerless"
        );
    }

    /// @dev Later revenue larger than the recapitalized gap: the owner's entire recapitalization becomes ownerless.
    function test_recapitalization_lands_in_unassigned_assets_EntireRecapitalizationBecomesOwnerlessWhenLaterRevenueExceedsTheGap() public {
        (Outcome memory revenueFirst, Outcome memory settlementFirst) = _compareOrderings(SMALL_GAP_MARK, 1900);
        _logOutcomes(revenueFirst, settlementFirst);
        assertGt(revenueFirst.laterRevenue, revenueFirst.gap, "regime: later revenue above the gap");
        assertEq(
            revenueFirst.unassignedAtFirstSettlementWithRevenue, revenueFirst.gap, "the whole recapitalization is parked"
        );
    }

    /// @dev The pool's canonical projection (used for vault share pricing and the deposit-activation gate). After the
    ///      recapitalization it reports Senior whole and reopens deposit activation. The arrival of LP revenue then
    ///      leaves reported Senior unchanged, credits Junior with only T - G, and closes the gate again because the
    ///      projection now contains ownerless assets.
    function test_recapitalization_lands_in_unassigned_assets_LpRevenueClosesTheDepositGateThatTheRecapitalizationReopened() public {
        _reachPartiallyImpairedSenior(SMALL_GAP_MARK);
        assertFalse(pool.canSettleDepositEntries(), "impaired Senior: deposit activation closed");
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        _refreshMark();

        bool gateAfterRecapitalization = pool.canSettleDepositEntries();
        uint256 seniorAfterRecapitalization = seniorVault.totalAssets();
        uint256 juniorAfterRecapitalization = juniorVault.totalAssets();
        uint256 revenue = _laterRevenueTrade(1900);
        bool gateAfterRevenue = pool.canSettleDepositEntries();
        uint256 seniorAfterRevenue = seniorVault.totalAssets();
        uint256 juniorAfterRevenue = juniorVault.totalAssets();

        emit log_named_uint("recapitalized Senior gap G", gap);
        emit log_named_uint("reported Senior after recapitalization", seniorAfterRecapitalization);
        emit log_named_uint("reported Junior after recapitalization", juniorAfterRecapitalization);
        emit log_named_uint("deposit activation open after recapitalization (1 = yes)", gateAfterRecapitalization ? 1 : 0);
        emit log_named_uint("later LP revenue T", revenue);
        emit log_named_uint("reported Senior after T", seniorAfterRevenue);
        emit log_named_uint("reported Junior after T", juniorAfterRevenue);
        emit log_named_uint("deposit activation open after T (1 = yes)", gateAfterRevenue ? 1 : 0);

        assertEq(seniorAfterRecapitalization, pool.seniorHighWaterMark(), "recapitalization: Senior reported whole");
        assertEq(juniorAfterRecapitalization, 0, "recapitalization: Junior reported at zero");
        assertTrue(gateAfterRecapitalization, "recapitalization reopens projected deposit activation");
        assertGt(revenue, gap, "regime: later revenue above the gap");
        assertEq(seniorAfterRevenue, seniorAfterRecapitalization, "T does not change reported Senior");
        assertEq(juniorAfterRevenue, revenue - gap, "Junior is credited with only T - G of the T it earned");
        assertFalse(gateAfterRevenue, "LP revenue closes projected deposit activation again");
    }

    /// @dev Counterfactual without any recapitalization. When the later revenue reaches the pool before the next LP
    ///      settlement, Junior ends with exactly what it would have had if the owner had never recapitalized.
    function test_recapitalization_lands_in_unassigned_assets_WithRevenueFirstJuniorEndsAsIfTheOwnerHadNeverRecapitalized() public {
        uint256 snapshot = vm.snapshotState();
        Counterfactual memory small = _withAndWithoutRecapitalization(SMALL_GAP_MARK, 1900);
        assertTrue(vm.revertToState(snapshot));
        Counterfactual memory large = _withAndWithoutRecapitalization(LARGE_GAP_MARK, 1500);
        _logCounterfactual("T > G", small);
        _logCounterfactual("T < G", large);

        // T > G: the recapitalization changes nothing for any claimant; all of it becomes ownerless.
        assertGt(small.revenueWith, small.gap, "regime: T above the gap");
        assertEq(small.seniorGapWithout, 0, "no recapitalization: T alone restores Senior");
        assertEq(small.juniorWithout, small.revenueWithout - small.gap, "no recapitalization: Junior keeps T - G");
        assertEq(small.unassignedWithout, 0, "no recapitalization: nothing ownerless");
        assertEq(small.seniorGapWith, 0, "recapitalized: Senior whole");
        assertEq(small.juniorWith, small.revenueWith - small.gap, "recapitalized: Junior still keeps only T - G");
        assertEq(small.unassignedWith, small.gap, "recapitalized: the whole recapitalization is ownerless");

        // T < G: Junior keeps nothing either way; an amount equal to T of the recapitalization becomes ownerless.
        assertLt(large.revenueWith, large.gap, "regime: T below the gap");
        assertEq(large.juniorWithout, 0, "no recapitalization: Junior keeps nothing");
        assertGt(large.seniorGapWithout, 0, "no recapitalization: Senior stays partly impaired");
        assertEq(large.unassignedWithout, 0, "no recapitalization: nothing ownerless");
        assertEq(large.juniorWith, 0, "recapitalized: Junior still keeps nothing");
        assertEq(large.seniorGapWith, 0, "recapitalized: Senior whole");
        assertEq(large.unassignedWith, large.revenueWith, "recapitalized: an amount equal to T is ownerless");
    }

    function test_recapitalization_lands_in_unassigned_assets_OwnerAssignmentReopensDepositsButDoesNotRestoreIncumbentJuniorValue() public {
        _reachPartiallyImpairedSenior(SMALL_GAP_MARK);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        uint256 revenue = _laterRevenueTrade(1900);
        _settleThroughRouter(engine.lastMarkPrice());
        _claimExit();

        uint256 unassigned = pool.unassignedAssets();
        uint256 incumbentBefore = juniorVault.convertToAssets(juniorVault.balanceOf(JUNIOR_LP));
        assertEq(unassigned, _min(gap, revenue), "ownerless value exists");
        assertEq(juniorVault.maxRequestDeposit(PROSPECTIVE_LP), 0, "Junior deposit requests closed");
        assertEq(seniorVault.maxRequestDeposit(PROSPECTIVE_LP), 0, "Senior deposit requests closed");
        assertFalse(pool.canSettleDepositEntries(), "deposit activation closed");

        // The built-in cure is the owner-only assignment, which mints new shares to one receiver of the owner's choice.
        _refreshMark();
        pool.assignUnassignedAssets(false, OWNER_CHOSEN_RECEIVER);

        uint256 incumbentAfter = juniorVault.convertToAssets(juniorVault.balanceOf(JUNIOR_LP));
        uint256 receiverValue = juniorVault.convertToAssets(juniorVault.balanceOf(OWNER_CHOSEN_RECEIVER));
        emit log_named_uint("later revenue", revenue);
        emit log_named_uint("unassigned assets before owner assignment", unassigned);
        emit log_named_uint("incumbent Junior LP value before assignment", incumbentBefore);
        emit log_named_uint("incumbent Junior LP value after assignment", incumbentAfter);
        emit log_named_uint("owner-chosen receiver value after assignment", receiverValue);

        assertEq(pool.unassignedAssets(), 0, "assignment clears the bucket");
        assertGt(juniorVault.maxRequestDeposit(PROSPECTIVE_LP), 0, "deposits reopen only after the owner acts");
        // The assignment reconciles first; the only change for the incumbent is one second of Senior coupon.
        assertApproxEqAbs(incumbentAfter, incumbentBefore, 0.01e6, "the assignment does not restore the incumbent");
        assertApproxEqAbs(receiverValue, unassigned, 2, "displaced value goes to the owner-chosen receiver");
    }

    /// @dev No later revenue-producing trade: a later mark move in the pool's favour is ordinary surplus and displaces
    ///      the pending recapitalization in the same way. The settlement itself installs the newer Pyth mark.
    function test_recapitalization_lands_in_unassigned_assets_LaterMarkToMarketGainAlsoPreemptsTheRecapitalization() public {
        _reachPartiallyImpairedSenior(LARGE_GAP_MARK);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        uint256 recoveredMark = 1.0075e8; // the basket retraces 0.25 percentage points of the 1% move

        uint256 snapshot = vm.snapshotState();
        _settleThroughRouter(recoveredMark);
        _claimExit();
        uint256 unassignedA = pool.unassignedAssets();
        uint256 juniorA = pool.juniorPrincipal();
        assertTrue(vm.revertToState(snapshot));
        _settleThroughRouter(LARGE_GAP_MARK);
        _claimExit();
        _queueExitAndMature();
        _settleThroughRouter(recoveredMark);
        _claimExit();
        uint256 gainToJunior = pool.juniorPrincipal();

        emit log_named_uint("recapitalized Senior gap", gap);
        emit log_named_uint("mark-to-market gain, settled after the recapitalization", gainToJunior);
        emit log_named_uint("gain first: Junior principal", juniorA);
        emit log_named_uint("gain first: unassigned assets", unassignedA);

        assertEq(pool.unassignedAssets(), 0, "control: the gain belongs to Junior");
        assertGt(gainToJunior, 0, "control: Junior receives the gain");
        assertLt(gainToJunior, gap, "regime: gain below the gap");
        assertEq(juniorA, 0, "gain first: Junior receives nothing");
        assertEq(unassignedA, gainToJunior, "gain first: the same amount is parked as ownerless");
    }

    /// @dev Unassigned assets are capped only by distributable equity, so the waterfall charges a later loss to Junior,
    ///      then Senior, before ownerless value. The displaced amount stops protecting Senior.
    function test_recapitalization_lands_in_unassigned_assets_DisplacedValueStopsProtectingSeniorFromTheNextLoss() public {
        _reachPartiallyImpairedSenior(SMALL_GAP_MARK);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        uint256 lossMark = 1.0032e8; // a further ordinary 0.12% move against the pool

        uint256 snapshot = vm.snapshotState();
        (uint256 seniorGapA, uint256 juniorA, uint256 unassignedA) = _orderingThenLoss(true, lossMark);
        assertTrue(vm.revertToState(snapshot));
        (uint256 seniorGapB, uint256 juniorB, uint256 unassignedB) = _orderingThenLoss(false, lossMark);

        emit log_named_uint("after next loss, REVENUE FIRST: Senior impairment", seniorGapA);
        emit log_named_uint("after next loss, REVENUE FIRST: Junior principal", juniorA);
        emit log_named_uint("after next loss, REVENUE FIRST: unassigned assets", unassignedA);
        emit log_named_uint("after next loss, SETTLE FIRST:  Senior impairment", seniorGapB);
        emit log_named_uint("after next loss, SETTLE FIRST:  Junior principal", juniorB);
        emit log_named_uint("after next loss, SETTLE FIRST:  unassigned assets", unassignedB);

        assertEq(seniorGapB, 0, "control: Junior first-loss capital absorbs the next loss");
        assertGt(juniorB, 0, "control: Junior still has principal");
        assertGt(seniorGapA, 0, "revenue first: the same loss impairs Senior again");
        assertEq(juniorA, 0, "revenue first: Junior exhausted");
        assertEq(unassignedA, gap, "while the ownerless bucket is untouched");
        assertEq(unassignedB, 0, "control: nothing ownerless");
    }

    /// @dev Later revenue below the gap leaves Junior at zero with surviving shares. Deposits stay closed, Senior
    ///      assignment has no capacity, and the remaining built-in cure mints Junior shares at the wiped price.
    function test_recapitalization_lands_in_unassigned_assets_OwnerCureAtZeroJuniorPrincipalHandsTheJuniorTrancheToTheReceiver() public {
        _reachPartiallyImpairedSenior(LARGE_GAP_MARK);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        uint256 revenue = _laterRevenueTrade(1500);
        _settleThroughRouter(engine.lastMarkPrice());
        _claimExit();

        assertEq(pool.juniorPrincipal(), 0, "Junior earned the revenue but still has zero principal");
        assertEq(pool.unassignedAssets(), revenue, "an amount equal to all of it is ownerless");
        assertEq(juniorVault.totalAssets(), 0, "Junior vault reports zero assets with surviving shares");
        assertEq(juniorVault.maxRequestDeposit(PROSPECTIVE_LP), 0, "Junior deposits closed");
        assertEq(seniorVault.maxRequestDeposit(PROSPECTIVE_LP), 0, "Senior deposits closed");

        _refreshMark();
        vm.expectRevert(IHousePool.HousePool__ExceedsSeniorDepositCapacity.selector); // no Junior subordination
        pool.assignUnassignedAssets(true, OWNER_CHOSEN_RECEIVER);

        uint256 incumbentShares = juniorVault.balanceOf(JUNIOR_LP);
        pool.assignUnassignedAssets(false, OWNER_CHOSEN_RECEIVER);
        uint256 receiverShares = juniorVault.balanceOf(OWNER_CHOSEN_RECEIVER);
        uint256 supply = juniorVault.totalSupply();

        emit log_named_uint("unassigned assets (equal to the later revenue)", revenue);
        emit log_named_uint("incumbent Junior LP shares", incumbentShares);
        emit log_named_uint("owner-chosen receiver shares minted", receiverShares);
        emit log_named_uint("incumbent share of the Junior tranche (ppb)", incumbentShares * 1e9 / supply);
        emit log_named_uint("incumbent Junior LP value after cure", juniorVault.convertToAssets(incumbentShares));
        emit log_named_uint("receiver value after cure", juniorVault.convertToAssets(receiverShares));

        assertLt(incumbentShares * 1e9 / supply, 10, "incumbents keep < 10 ppb of every future Junior distribution");
        assertApproxEqAbs(juniorVault.convertToAssets(receiverShares), revenue, 2, "receiver gets the revenue");
    }

    function test_recapitalization_lands_in_unassigned_assets_Fuzz_DisplacementEqualsMinOfGapAndLaterRevenue(
        uint256 shockMarkSeed,
        uint256 laterLotsSeed,
        bool revenueBeforeSettlement
    ) public {
        // 0.15% to 1.2% adverse basket move; 10,000 to 190,000 USDG of later skew-increasing notional.
        _reachPartiallyImpairedSenior(bound(shockMarkSeed, 1.0015e8, 1.012e8));
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        uint256 laterLots = bound(laterLotsSeed, 100, 1900);

        uint256 revenue;
        if (revenueBeforeSettlement) {
            revenue = _laterRevenueTrade(laterLots);
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
        } else {
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
            revenue = _laterRevenueTrade(laterLots);
            _queueExitAndMature();
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
        }

        uint256 displaced = _min(gap, revenue);
        assertEq(pool.pendingRecapitalizationAssets(), 0, "recapitalization consumed once");
        assertEq(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "Senior restored");
        if (revenueBeforeSettlement) {
            assertEq(pool.unassignedAssets(), displaced, "displaced = min(gap, later revenue)");
            assertEq(pool.juniorPrincipal(), revenue - displaced, "Junior loses the displaced amount");
        } else {
            assertEq(pool.unassignedAssets(), 0, "control: nothing ownerless");
            assertEq(pool.juniorPrincipal(), revenue, "control: Junior owns all later revenue");
        }
    }

    // ------------------------------------------------------------------ scenario construction

    /// @dev Junior first-loss capital is exhausted by the Junior-funded 8% Senior coupon over a low-revenue period
    ///      (documented waterfall behaviour), then an ordinary adverse move on a 20%-of-depth position creates a
    ///      mark-to-market loss larger than the remaining Junior principal, which partially impairs Senior.
    function _reachPartiallyImpairedSenior(
        uint256 shockMark
    ) internal {
        vm.warp(vm.getBlockTimestamp() + LOW_REVENUE_PERIOD);
        _queueExitAndMature();
        _settleThroughRouter(1e8);
        _claimExit();
        assertEq(pool.juniorPrincipal(), 0, "Senior coupon exhausted Junior principal");
        assertEq(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "coupon alone leaves Senior healthy");
        assertGt(juniorVault.totalSupply(), 0, "Junior owners survive");

        _trade(SHOCK_TRADER, SHOCK_SIZE, SHOCK_MARGIN, 1e8);
        _queueExitAndMature();
        _settleThroughRouter(shockMark);
        _claimExit();
        assertEq(pool.juniorPrincipal(), 0, "loss above Junior principal");
        assertGt(pool.seniorPrincipal(), 0, "Senior partially impaired, not wiped");
        assertLt(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "Senior impaired");
        assertEq(pool.unassignedAssets(), 0, "no ownerless value before the recapitalization");
    }

    function _compareOrderings(
        uint256 shockMark,
        uint256 laterLots
    ) internal returns (Outcome memory revenueFirst, Outcome memory settlementFirst) {
        _reachPartiallyImpairedSenior(shockMark);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();

        uint256 snapshot = vm.snapshotState();
        revenueFirst = _runOrdering(true, gap, laterLots);
        assertTrue(vm.revertToState(snapshot));
        settlementFirst = _runOrdering(false, gap, laterLots);

        uint256 displaced = _min(gap, revenueFirst.laterRevenue);
        // The pool's own reconcile-first view (used by the vaults' totalAssets) already reports Senior as fully
        // restored before the later revenue arrives.
        assertEq(
            revenueFirst.projectedSeniorBeforeRevenue, revenueFirst.highWaterMarkBeforeRevenue, "Senior reported restored"
        );
        assertEq(revenueFirst.projectedJuniorBeforeRevenue, 0, "Junior reported at zero");
        assertEq(
            revenueFirst.projectedJuniorAfterRevenue,
            revenueFirst.laterRevenue - displaced,
            "the newly earned revenue is not reported as Junior value"
        );
        assertEq(settlementFirst.projectedJuniorAfterRevenue, settlementFirst.laterRevenue, "control: it is");

        // Exact comparison at the first reconciliation that includes the later revenue (no coupon in between).
        assertEq(revenueFirst.unassignedAtFirstSettlementWithRevenue, displaced, "min(gap, revenue) parked");
        assertEq(revenueFirst.juniorAtFirstSettlementWithRevenue, revenueFirst.laterRevenue - displaced, "Junior");
        assertEq(settlementFirst.unassignedAtFirstSettlementWithRevenue, 0, "control: nothing parked");
        assertEq(settlementFirst.juniorAtFirstSettlementWithRevenue, settlementFirst.laterRevenue, "control: Junior");

        // State after the same second permissionless settlement in both orderings.
        assertEq(revenueFirst.senior, revenueFirst.highWaterMark, "Senior fully restored");
        assertEq(settlementFirst.senior, settlementFirst.highWaterMark, "Senior fully restored (control)");
        assertEq(revenueFirst.pendingRecapitalization + settlementFirst.pendingRecapitalization, 0, "consumed once");
        assertEq(revenueFirst.pendingRevenue + settlementFirst.pendingRevenue, 0, "no pending revenue");
        assertEq(revenueFirst.unassigned, displaced, "ownerless value persists");
        assertEq(settlementFirst.unassigned, 0, "control has no ownerless value");
        assertLt(revenueFirst.juniorLpValue, settlementFirst.juniorLpValue, "incumbent Junior LP is worse off");
        assertFalse(revenueFirst.depositsOpen, "ownerless value keeps Junior deposit requests closed");
        assertTrue(settlementFirst.depositsOpen, "control reopens Junior deposit requests");
    }

    function _runOrdering(
        bool revenueBeforeSettlement,
        uint256 gap,
        uint256 laterLots
    ) internal returns (Outcome memory out) {
        out.gap = gap;
        if (revenueBeforeSettlement) {
            out.highWaterMarkBeforeRevenue = pool.seniorHighWaterMark();
            out.projectedSeniorBeforeRevenue = seniorVault.totalAssets();
            out.projectedJuniorBeforeRevenue = juniorVault.totalAssets();
            out.laterRevenue = _laterRevenueTrade(laterLots);
            out.projectedJuniorAfterRevenue = juniorVault.totalAssets();
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
            out.juniorAtFirstSettlementWithRevenue = pool.juniorPrincipal();
            out.unassignedAtFirstSettlementWithRevenue = pool.unassignedAssets();
            _queueExitAndMature();
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
        } else {
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
            out.highWaterMarkBeforeRevenue = pool.seniorHighWaterMark();
            out.projectedSeniorBeforeRevenue = seniorVault.totalAssets();
            out.projectedJuniorBeforeRevenue = juniorVault.totalAssets();
            out.laterRevenue = _laterRevenueTrade(laterLots);
            out.projectedJuniorAfterRevenue = juniorVault.totalAssets();
            _queueExitAndMature();
            _settleThroughRouter(engine.lastMarkPrice());
            _claimExit();
            out.juniorAtFirstSettlementWithRevenue = pool.juniorPrincipal();
            out.unassignedAtFirstSettlementWithRevenue = pool.unassignedAssets();
        }
        out.senior = pool.seniorPrincipal();
        out.junior = pool.juniorPrincipal();
        out.highWaterMark = pool.seniorHighWaterMark();
        out.unassigned = pool.unassignedAssets();
        out.pendingRecapitalization = pool.pendingRecapitalizationAssets();
        out.pendingRevenue = pool.pendingTradingRevenueAssets();
        out.juniorLpValue = juniorVault.convertToAssets(juniorVault.balanceOf(JUNIOR_LP));
        out.depositsOpen = juniorVault.maxRequestDeposit(PROSPECTIVE_LP) > 0;
    }

    function _withAndWithoutRecapitalization(
        uint256 shockMark,
        uint256 laterLots
    ) internal returns (Counterfactual memory c) {
        _reachPartiallyImpairedSenior(shockMark);
        c.gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        uint256 snapshot = vm.snapshotState();

        // The owner never recapitalizes; the same later revenue is settled by the next LP settlement.
        _queueExitAndMature();
        c.revenueWithout = _laterRevenueTrade(laterLots);
        _settleThroughRouter(engine.lastMarkPrice());
        _claimExit();
        c.juniorWithout = pool.juniorPrincipal();
        c.unassignedWithout = pool.unassignedAssets();
        c.seniorGapWithout = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        assertTrue(vm.revertToState(snapshot));

        // The owner recapitalizes the gap; the later revenue reaches the pool before the next LP settlement.
        _ownerRecapitalizes(c.gap);
        _queueExitAndMature();
        c.revenueWith = _laterRevenueTrade(laterLots);
        _settleThroughRouter(engine.lastMarkPrice());
        _claimExit();
        c.juniorWith = pool.juniorPrincipal();
        c.unassignedWith = pool.unassignedAssets();
        c.seniorGapWith = pool.seniorHighWaterMark() - pool.seniorPrincipal();
    }

    function _logCounterfactual(
        string memory regime,
        Counterfactual memory c
    ) internal {
        emit log_named_uint(string.concat(regime, ": recapitalized Senior gap G"), c.gap);
        emit log_named_uint(string.concat(regime, ", no recapitalization: later revenue T"), c.revenueWithout);
        emit log_named_uint(string.concat(regime, ", no recapitalization: Junior principal"), c.juniorWithout);
        emit log_named_uint(string.concat(regime, ", no recapitalization: Senior impairment"), c.seniorGapWithout);
        emit log_named_uint(string.concat(regime, ", no recapitalization: unassigned assets"), c.unassignedWithout);
        emit log_named_uint(string.concat(regime, ", recapitalized, revenue first: later revenue T"), c.revenueWith);
        emit log_named_uint(string.concat(regime, ", recapitalized, revenue first: Junior principal"), c.juniorWith);
        emit log_named_uint(string.concat(regime, ", recapitalized, revenue first: Senior impairment"), c.seniorGapWith);
        emit log_named_uint(string.concat(regime, ", recapitalized, revenue first: unassigned assets"), c.unassignedWith);
    }

    function _orderingThenLoss(
        bool revenueBeforeSettlement,
        uint256 lossMark
    ) internal returns (uint256 seniorGap, uint256 junior, uint256 unassigned) {
        _runOrdering(revenueBeforeSettlement, pool.pendingRecapitalizationAssets(), 1900);
        _queueExitAndMature();
        _settleThroughRouter(lossMark);
        _claimExit();
        seniorGap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        junior = pool.juniorPrincipal();
        unassigned = pool.unassignedAssets();
    }

    function _logOutcomes(
        Outcome memory revenueFirst,
        Outcome memory settlementFirst
    ) internal {
        emit log_named_uint("Senior gap G recapitalized by the owner", revenueFirst.gap);
        emit log_named_uint("reported Senior right after recapitalization", revenueFirst.projectedSeniorBeforeRevenue);
        emit log_named_uint("REVENUE FIRST: later revenue T", revenueFirst.laterRevenue);
        emit log_named_uint("REVENUE FIRST: reported Junior after T arrives", revenueFirst.projectedJuniorAfterRevenue);
        emit log_named_uint("REVENUE FIRST: Junior principal after settlement", revenueFirst.juniorAtFirstSettlementWithRevenue);
        emit log_named_uint("REVENUE FIRST: unassigned after settlement", revenueFirst.unassignedAtFirstSettlementWithRevenue);
        emit log_named_uint("SETTLE FIRST:  later revenue T", settlementFirst.laterRevenue);
        emit log_named_uint("SETTLE FIRST:  reported Junior after T arrives", settlementFirst.projectedJuniorAfterRevenue);
        emit log_named_uint("SETTLE FIRST:  Junior principal after settlement", settlementFirst.juniorAtFirstSettlementWithRevenue);
        emit log_named_uint("SETTLE FIRST:  unassigned after settlement", settlementFirst.unassignedAtFirstSettlementWithRevenue);
        emit log_named_uint("final incumbent Junior LP value, revenue first", revenueFirst.juniorLpValue);
        emit log_named_uint("final incumbent Junior LP value, settle first", settlementFirst.juniorLpValue);
        emit log_named_uint("final unassigned assets, revenue first", revenueFirst.unassigned);
        emit log_named_uint("final unassigned assets, settle first", settlementFirst.unassigned);
        emit log_named_uint("Junior deposit requests open, revenue first (1 = yes)", revenueFirst.depositsOpen ? 1 : 0);
        emit log_named_uint("Junior deposit requests open, settle first (1 = yes)", settlementFirst.depositsOpen ? 1 : 0);
    }

    function _laterRevenueTrade(
        uint256 lots
    ) internal returns (uint256 revenue) {
        revenue = _trade(LATER_TRADER, lots * 1e20, LATER_MARGIN, engine.lastMarkPrice());
        assertGt(revenue, 0, "skew-increasing open pays positive VPI to the pool");
    }

    function _ownerRecapitalizes(
        uint256 amount
    ) internal {
        settlementToken.mint(address(this), amount);
        settlementToken.approve(address(engine), amount);
        engine.recapitalizePool(amount); // this test contract is the protocol owner
        assertEq(pool.pendingRecapitalizationAssets(), amount, "recapitalization is queued for reconciliation");
    }

    // ------------------------------------------------------------------ public-path helpers

    function _fundTranche(
        TrancheVault vault,
        address lp,
        uint256 assets
    ) internal {
        settlementToken.mint(lp, assets);
        vm.startPrank(lp);
        settlementToken.approve(address(vault), assets);
        uint256 requestId = vault.requestDeposit(assets, lp, lp);
        vm.stopPrank();
        vm.warp(vault.depositEpochStart(requestId));
        _settleThroughRouter(engine.lastMarkPrice() == 0 ? 1e8 : engine.lastMarkPrice());
        uint256 claimable = vault.claimableDepositRequest(requestId, lp);
        assertEq(claimable, assets, "deposit activates");
        vm.prank(lp);
        vault.claimDeposit(requestId, claimable, lp, lp);
    }

    /// @dev An ordinary Senior LP exit: a matured redemption request is the queue work that lets any keeper settle.
    function _queueExitAndMature() internal {
        uint256 shares = seniorVault.convertToShares(EXIT_SLICE_ASSETS);
        vm.prank(EXITING_SENIOR_LP);
        pendingExitRequest = seniorVault.requestRedeem(shares, EXITING_SENIOR_LP, EXITING_SENIOR_LP);
        vm.warp(pool.lpEpochStart(pendingExitRequest));
    }

    function _claimExit() internal {
        if (pendingExitRequest == 0) {
            return;
        }
        uint256 claimable = seniorVault.claimableRedeemAssets(pendingExitRequest, EXITING_SENIOR_LP);
        if (claimable > 0) {
            vm.prank(EXITING_SENIOR_LP);
            seniorVault.withdraw(claimable, EXITING_SENIOR_LP, EXITING_SENIOR_LP);
        }
        pendingExitRequest = 0;
    }

    function _settleThroughRouter(
        uint256 mark
    ) internal {
        bytes[] memory data = _mockPythUpdateData(mark);
        vm.prank(KEEPER);
        router.settleLpEpoch(data);
    }

    function _refreshMark() internal {
        bytes[] memory data = _mockPythUpdateData(engine.lastMarkPrice());
        vm.prank(KEEPER);
        router.updateMarkPrice(data);
    }

    /// @dev Opens a SHORT through the inherited, unmodified V3 commit and permissionless execution.
    /// @return poolGain Increase in canonical pool assets caused by the executed order (its VPI charge).
    function _trade(
        address trader,
        uint256 size,
        uint256 margin,
        uint256 mark
    ) internal returns (uint256 poolGain) {
        _fundTrader(trader, margin + 1000e6); // committed margin plus free settlement for the execution bounty
        uint256 window = router.maxExecutionWindowSeconds();
        OrderV3Types.OrderRequest memory request = OrderV3Types.OrderRequest({
            clientOrderId: keccak256(abi.encode("recapitalization-ordering", trader, ++clientNonce)),
            side: CfdTypes.Side.SHORT,
            sizeDelta: size,
            marginDelta: margin,
            targetPrice: type(uint256).max, // no slippage bound on the open
            isClose: false,
            bounds: OrderV3Types.ExecutionBounds({
                submitBy: uint64(vm.getBlockTimestamp() + window),
                executionWindowSeconds: uint32(window),
                allowedExecutionModes: 7,
                expectedConfigHash: router.lifecycleBook().currentExecutionConfigHash(),
                maxExecutionBountyAssets: type(uint256).max,
                maxExecutionNotionalAssets: type(uint256).max,
                maxGrossAccountDebitAssets: type(uint256).max,
                maxActionChargeAssets: type(uint256).max,
                maxExplicitFeesAssets: type(uint256).max,
                maxPostPositionSize: type(uint256).max,
                minPostSettlementBalanceAssets: 0,
                minPostPositionEquityAssets: 0,
                maxPostLeverageBps: type(uint32).max
            })
        });
        vm.prank(trader);
        uint64 orderId = router.commitOrder(request);

        uint256 poolBefore = pool.totalAssets();
        bytes[] memory data = _mockPythUpdateData(mark);
        vm.prank(KEEPER);
        OrderV3Types.ExecutionResult memory result = router.executeOrder(orderId, data);
        assertEq(uint8(result.status), uint8(OrderV3Types.LifecycleStatus.Executed), "public Router executes");
        poolGain = pool.totalAssets() - poolBefore;
    }

    function _min(
        uint256 a,
        uint256 b
    ) internal pure returns (uint256) {
        return a < b ? a : b;
    }

}

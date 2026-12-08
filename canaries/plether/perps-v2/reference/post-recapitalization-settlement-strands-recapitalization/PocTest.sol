// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";

/// @notice A queued owner recapitalization is meant to restore impaired Senior principal at the first LP settlement.
///         When that settlement installs a favorable mark, the mark-inclusive surplus closes the Senior gap inside
///         `HousePool._reconcile` before the pending claimant buckets are applied, so the recapitalization pass
///         measures a gap of zero and sends the whole amount to ownerless `unassignedAssets`. When the mark reverses,
///         `absorbLoss` re-impairs Senior with its high-water mark intact and no path returns the stranded value:
///         Senior LPs exit impaired while ownerless USDG blocks tranche deposits. Protocol state changes use public
///         entrypoints only: vault requests and claims, the inherited, unmodified V3
///         `OrderRouter.commitOrder(OrderRequest)` / `executeOrder`, permissionless `settleLpEpoch`, and the owner's
///         documented `recapitalizePool`. Pyth and USDG are the suite's standard test doubles (MockPyth,
///         MockSettlementToken); the suite deploys its LegacyOrderRouterHarness, and only its inherited V3 and
///         keeper paths are called.
contract PocTest is BasePerpTest {

    address internal constant JUNIOR_LP = address(0x1A0001);
    address internal constant SENIOR_LP = address(0x5E0001);
    address internal constant EXITING_SENIOR_LP = address(0x5E0002);
    address internal constant SHOCK_TRADER = address(0xA11CE);
    address internal constant KEEPER = address(0xBEEF);

    uint256 internal constant JUNIOR_ASSETS = 200_000e6;
    uint256 internal constant SENIOR_ASSETS = 790_000e6;
    uint256 internal constant EXITING_SENIOR_ASSETS = 10_000e6;
    uint256 internal constant EXIT_SLICE_ASSETS = 1000e6;

    /// @dev ~3.25 years in which LP revenue does not cover the Junior-funded 8% Senior coupon.
    uint256 internal constant LOW_REVENUE_PERIOD = 1188 days;
    uint256 internal constant SHOCK_SIZE = 200_000e18; // 20% of pool depth
    uint256 internal constant SHOCK_MARGIN = 10_000e6;
    uint256 internal constant LARGE_GAP_MARK = 1.01e8; // 1.0% basket move against the pool
    uint256 internal constant FAVORABLE_MARK = 0.99e8; // 1.0% move in the pool's favour: open position at a trader loss

    uint256 internal clientNonce;
    uint256 internal pendingExitRequest;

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

    /// @dev The first LP settlement after the recapitalization installs a favorable mark that fully retraces the
    ///      shock move. The marked gain restores Senior to its high-water mark inside `_reconcile`, and the pending
    ///      recapitalization then measures no remaining gap: the whole amount is classified as ownerless
    ///      `unassignedAssets` and blocks tranche deposit activation.
    function test_post_recapitalization_settlement_strands_recapitalization_FavorableMarkStrandsWholeRecapitalization() public {
        _reachPartiallyImpairedSenior(LARGE_GAP_MARK);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        assertGt(gap, 0, "regime: Senior partially impaired");
        _ownerRecapitalizes(gap);
        _queueExitAndMature();

        _settleThroughRouter(FAVORABLE_MARK);
        _claimExit();

        emit log_named_uint("recapitalized Senior gap", gap);
        emit log_named_uint("Senior principal after the favorable settle", pool.seniorPrincipal());
        emit log_named_uint("Senior high-water mark", pool.seniorHighWaterMark());
        emit log_named_uint("ownerless unassigned assets", pool.unassignedAssets());

        assertEq(pool.pendingRecapitalizationAssets(), 0, "recapitalization consumed at the first settle");
        assertEq(pool.seniorPrincipal(), pool.seniorHighWaterMark(), "marked value reports Senior whole");
        assertEq(pool.unassignedAssets(), gap, "the whole recapitalization is stranded as ownerless value");
        assertFalse(pool.canSettleDepositEntries(), "ownerless value blocks deposit activation");
    }

    /// @dev Damage statement: after the favorable settle strands the recapitalization, the mark reverses back to the
    ///      shock print. `absorbLoss` re-impairs Senior while the stranded amount stays ownerless, so Senior LPs exit
    ///      with the gap's worth of value less and the ownerless bucket still blocks tranche deposits.
    function test_post_recapitalization_settlement_strands_recapitalization_MarkReversalReimpairsSeniorWithValueStranded() public {
        _reachPartiallyImpairedSenior(LARGE_GAP_MARK);
        uint256 gap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        _ownerRecapitalizes(gap);
        _queueExitAndMature();
        _settleThroughRouter(FAVORABLE_MARK);
        _claimExit();
        assertEq(pool.unassignedAssets(), gap, "the whole recapitalization is stranded");

        _queueExitAndMature();
        _settleThroughRouter(LARGE_GAP_MARK); // the mark reverses: the marked gain evaporates
        _claimExit();

        uint256 seniorGap = pool.seniorHighWaterMark() - pool.seniorPrincipal();
        emit log_named_uint("recapitalized Senior gap", gap);
        emit log_named_uint("Senior impairment after the reversal", seniorGap);
        emit log_named_uint("ownerless unassigned assets after the reversal", pool.unassignedAssets());

        assertGt(seniorGap, 0, "absorbLoss re-impairs Senior with its high-water mark intact");
        assertEq(pool.unassignedAssets(), gap, "the stranded recapitalization stays ownerless");
        assertFalse(pool.canSettleDepositEntries(), "ownerless value keeps deposit activation closed");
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

    /// @dev Opens a SHORT through the inherited, unmodified V3 commit and permissionless execution.
    function _trade(
        address trader,
        uint256 size,
        uint256 margin,
        uint256 mark
    ) internal {
        _fundTrader(trader, margin + 1000e6); // committed margin plus free settlement for the execution bounty
        uint256 window = router.maxExecutionWindowSeconds();
        OrderV3Types.OrderRequest memory request = OrderV3Types.OrderRequest({
            clientOrderId: keccak256(abi.encode("recap-mark-reversal", trader, ++clientNonce)),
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

        bytes[] memory data = _mockPythUpdateData(mark);
        vm.prank(KEEPER);
        OrderV3Types.ExecutionResult memory result = router.executeOrder(orderId, data);
        assertEq(uint8(result.status), uint8(OrderV3Types.LifecycleStatus.Executed), "public Router executes");
    }
}

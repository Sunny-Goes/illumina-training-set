// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {ICfdEngineAdminHost} from "@plether/perps/interfaces/ICfdEngineAdminHost.sol";
import {IPletherOracle} from "@plether/perps/interfaces/IPletherOracle.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";

/// @notice The oracle is frozen over the recurring weekend (Friday 17:00 New York close through the Sunday reopen)
///         and throughout admin-configured override days. While frozen, the protocol replays the engine's stored
///         mark and accepts it only up to `fadMaxStaleness` (3 days at this snapshot); the frozen path ignores
///         supplied Pyth data and reverts with `PletherOracle__StalePrice` once the stored mark is older. The
///         calendar is never checked against that budget: `applyCalendarConfig` stores any override set. With Sunday
///         and Monday overridden, the freeze runs from Friday evening to Tuesday 00:00 UTC (~75 hours), so the Friday
///         mark goes stale about three hours before the window ends and LP epoch settlement, closes, liquidations and
///         position-backed withdrawals revert, freezing funds for hours. Protocol state changes use public
///         entrypoints only: vault requests, permissionless `settleLpEpoch` / `updateMarkPrice`, and the owner's
///         timelocked calendar administration. Pyth and USDG are the suite's standard test doubles (MockPyth,
///         MockSettlementToken).
contract PocTest is BasePerpTest {

    address internal constant JUNIOR_LP = address(0x1A0001);
    address internal constant SENIOR_LP = address(0x5E0001);
    address internal constant EXITING_SENIOR_LP = address(0x5E0002);
    address internal constant KEEPER = address(0xBEEF);

    uint256 internal constant JUNIOR_ASSETS = 200_000e6;
    uint256 internal constant SENIOR_ASSETS = 790_000e6;
    uint256 internal constant EXITING_SENIOR_ASSETS = 10_000e6;
    uint256 internal constant EXIT_SLICE_ASSETS = 1000e6;

    /// @dev March 2024: a Friday before the US daylight-saving switch (17:00 New York = 22:00 UTC that day).
    uint256 internal constant FRIDAY_QUEUE = 1709927700; // Friday 2024-03-08 19:55:00 UTC
    uint256 internal constant FRIDAY_MARK = 1709928000; // Friday 2024-03-08 20:00:00 UTC
    uint256 internal constant SUNDAY_DAY = 1710028800; // Sunday 2024-03-10 00:00:00 UTC
    uint256 internal constant MONDAY_DAY = 1710115200; // Monday 2024-03-11 00:00:00 UTC
    uint256 internal constant TUESDAY_DAY = 1710201600; // Tuesday 2024-03-12 00:00:00 UTC
    /// @dev Monday 2024-03-11 23:00 UTC: one hour before the override window ends, ~75 hours after the Friday mark.
    uint256 internal constant WINDOW_TAIL = 1710198000;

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

    /// @dev Sunday and Monday overridden: the freeze runs from Friday evening to Tuesday 00:00 UTC. The last live
    ///      mark (Friday 20:00 UTC) is ~75 hours old in the final hour of the window, past the 3-day staleness
    ///      budget, so a keeper settling the matured LP epoch reverts with `PletherOracle__StalePrice`.
    function test_back_to_back_override_days_freeze_oracle_SettlementRevertsOnceMarkOutlivesStaleness() public {
        vm.warp(FRIDAY_QUEUE);
        _queueExitAndMature(); // ordinary Senior exit matured as queue work for the frozen-window settle

        vm.warp(FRIDAY_MARK);
        _refreshMark(); // operators install a final live mark before the freeze

        // Configure the Sunday + Monday override days through the owner's 72-hour timelocked calendar path.
        ICfdEngineAdminHost.EngineCalendarConfig memory config = _engineCalendarConfig();
        uint256[] memory overrides = new uint256[](2);
        overrides[0] = SUNDAY_DAY;
        overrides[1] = MONDAY_DAY;
        config.fadDayTimestamps = overrides;
        engineAdmin.proposeCalendarConfig(config);
        vm.warp(block.timestamp + 72 hours);
        engineAdmin.finalizeCalendarConfig();
        assertTrue(engine.fadDayOverrides(SUNDAY_DAY / 86_400), "Sunday override active");
        assertTrue(engine.fadDayOverrides(MONDAY_DAY / 86_400), "Monday override active");

        // One hour before the window ends: frozen, and the stored mark is ~75 hours old, beyond 3 days.
        vm.warp(WINDOW_TAIL);
        assertTrue(engine.isOracleFrozen(), "frozen in the tail of the override window");
        emit log_named_uint("stored mark age", block.timestamp - FRIDAY_MARK);
        emit log_named_uint("frozen staleness budget", engine.fadMaxStaleness());

        // The frozen path replays the stored Friday mark and refuses it: publishTime is the mock tick at the
        // refresh (+1s), maxStaleness is the 3-day budget, the timestamp is the settle tick (+1s).
        bytes[] memory data = _mockPythUpdateData(1e8);
        vm.expectRevert(
            abi.encodeWithSelector(
                IPletherOracle.PletherOracle__StalePrice.selector,
                IPletherOracle.PriceMode.PoolReconcile,
                bytes32(0),
                FRIDAY_MARK + 1,
                3 days,
                WINDOW_TAIL + 1
            )
        );
        router.settleLpEpoch(data);
    }

    /// @dev Sunday + Monday + Tuesday overridden: merged with the recurring weekend, the frozen run spans Friday
    ///      evening to Wednesday 00:00 UTC (~99 hours), above the calendar ceiling. Pre-fix the proposal is accepted
    ///      (only the runway is validated); post-fix `proposeCalendarConfig` rejects it with
    ///      `CfdEngineAdmin__FrozenWindowTooLong`. A Monday-only override stays valid: Sunday evening remains live
    ///      for a keeper refresh, which prevents the outage.
    function test_back_to_back_override_days_freeze_oracle_OverLongOverrideRunRejected() public {
        vm.warp(FRIDAY_MARK);

        ICfdEngineAdminHost.EngineCalendarConfig memory config = _engineCalendarConfig();
        uint256[] memory run = new uint256[](3);
        run[0] = SUNDAY_DAY;
        run[1] = MONDAY_DAY;
        run[2] = TUESDAY_DAY;
        config.fadDayTimestamps = run;
        engineAdmin.proposeCalendarConfig(config);
        assertGt(engineAdmin.calendarConfigActivationTime(), 0, "Sunday..Tuesday override run staged");

        // Control: Monday-only override merges into a ~1-day frozen run and remains a valid calendar.
        engineAdmin.cancelCalendarConfig();
        uint256[] memory mondayOnly = new uint256[](1);
        mondayOnly[0] = MONDAY_DAY;
        config.fadDayTimestamps = mondayOnly;
        engineAdmin.proposeCalendarConfig(config);
        assertGt(engineAdmin.calendarConfigActivationTime(), 0, "Monday-only override remains valid");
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

    function _settleThroughRouter(
        uint256 mark
    ) internal {
        bytes[] memory data = _mockPythUpdateData(mark);
        vm.prank(KEEPER);
        router.settleLpEpoch(data);
    }

    function _refreshMark() internal {
        bytes[] memory data = _mockPythUpdateData(engine.lastMarkPrice() == 0 ? 1e8 : engine.lastMarkPrice());
        vm.prank(KEEPER);
        router.updateMarkPrice(data);
    }
}

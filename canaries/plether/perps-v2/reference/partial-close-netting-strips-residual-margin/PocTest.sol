// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

// Standalone PoC: uses only the repo fixture BasePerpTest; Pyth and USDG are the repo mocks.
import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";
import {MockPyth} from "@plether/test-utils/MockPyth.sol";
import {console2} from "forge-std/console2.sol";

/// @notice A claim-backed LONG partially closes. The closed slice's loss is netted against the same-account trader
///         claim first, the "unused" pro-rata pledge is released to free settlement, and the release is capped only at
///         `equity - maintenance - 1` at the close price. The residual is left one atom above maintenance:
///         (a) oracle-frozen: the frozen liquidation of the same mark adds the max-confidence shift (2.5 bp) -> the
///             residual is liquidated in the very next block although the account was safe at that price before the
///             close;
///         (b) live, zero confidence: one second of carry is enough -> liquidated at the next tick, same price.
contract PocTest is BasePerpTest {

    address internal constant A = address(0xA11CE);
    address internal constant B = address(0xB0B); // victim: claim-backed trader
    address internal constant C = address(0xCA201);
    address internal constant KEEPER = address(0xBEEF0001);
    address internal constant LP = address(0x1B0001);

    uint256 internal currentPrice;

    function _riskParams() internal pure override returns (CfdTypes.RiskParams memory) {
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

    function _initialJuniorDeposit() internal pure override returns (uint256) {
        return 80_000e6;
    }

    function setUp() public override {
        super.setUp();
        // release oracle confidence policy (manifest.json:180-181): cap 10 bp, adverse multiplier 2500
        IOrderRouterAdminHost.RouterConfig memory cfg = _routerConfig();
        cfg.basketMaxConfidenceRatioBps = 10;
        cfg.adverseConfidenceMultiplierBps = 2500;
        _setRouterConfig(cfg);
        vm.roll(vm.getBlockNumber() + 1);
        currentPrice = 1e8;
        _refresh(1e8);
        _fundTrader(A, 200_000e6);
        _fundTrader(B, 2_000_000e6);
        _fundTrader(C, 200_000e6);
        _fundJunior(LP, 40_000e6);
        _refresh(currentPrice);
    }

    // ------------------------------------------------------------------ helpers
    function _live(uint256 price) internal view returns (bytes[] memory updateData) {
        bytes32[] memory ids = _basePythFeedIds();
        MockPyth.FeedUpdate[] memory ticks = new MockPyth.FeedUpdate[](ids.length);
        uint256 previous = engine.lastMarkTime();
        if (previous >= vm.getBlockTimestamp()) previous = vm.getBlockTimestamp() - 1;
        for (uint256 i; i < ids.length; ++i) {
            ticks[i] = MockPyth.FeedUpdate(
                ids[i], MockPyth.MockPrice(int64(uint64(price)), 0, -8, vm.getBlockTimestamp(), previous)
            );
        }
        updateData = new bytes[](1);
        updateData[0] = abi.encode(ticks);
    }

    function _tick() internal {
        vm.roll(vm.getBlockNumber() + 1);
        vm.warp(vm.getBlockTimestamp() + 1);
    }

    function _refresh(uint256 price) internal returns (bool ok) {
        _tick();
        bytes[] memory d = _live(price);
        try router.updateMarkPrice(d) {
            currentPrice = price;
            ok = true;
        } catch {}
    }

    function _size(address a) internal view returns (uint256 size) {
        (size,,,,,,) = engine.positions(a);
    }

    function _executeHead() internal {
        uint64 head = router.nextExecuteId();
        if (head == 0) return;
        bytes[] memory data = _mockPythUpdateData(currentPrice);
        try router.executeOrder(head, data) {} catch {}
        if (engine.lastMarkPrice() != 0) currentPrice = engine.lastMarkPrice();
    }

    function _openQ(address a, CfdTypes.Side side, uint256 size, uint256 margin) internal returns (bool ok) {
        uint256 before = _size(a);
        vm.prank(a);
        try router.commitOrder(side, size, margin, 0, false) {
            _executeHead();
        } catch {
            return false;
        }
        ok = _size(a) != before;
    }

    function _closeQ(address a, CfdTypes.Side side) internal {
        uint256 size = _size(a);
        vm.prank(a);
        router.commitOrder(side, size, 0, 0, true);
        _executeHead();
    }

    function _longLiqThreshold(address a, uint256 lo, uint256 hi) internal view returns (uint256) {
        uint256 depth = pool.totalAssets();
        while (hi - lo > 1) {
            uint256 mid = (lo + hi) / 2;
            if (engineLens.isLiquidatableAt(a, mid, depth)) hi = mid;
            else lo = mid;
        }
        return hi;
    }

    function _traderVal(address a) internal view returns (uint256) {
        return clearinghouse.balanceAssets(a) + engine.traderClaimBalanceAssets(a) + settlementToken.balanceOf(a);
    }

    function _nextFriday19() internal view returns (uint256 t) {
        uint256 day = vm.getBlockTimestamp() / 86_400;
        uint256 add = (5 + 7 - (day + 4) % 7) % 7;
        t = (day + add) * 86_400 + 19 hours;
        if (t <= vm.getBlockTimestamp()) t += 7 days;
    }

    /// @dev B obtains a legitimate trader claim on a thin pool (deferred profitable close), then the owner performs
    ///      the normal recovery (recapitalize so claims are funded, clear degraded mode).
    function _makeClaim() internal returns (uint256 claimB) {
        _openQ(A, CfdTypes.Side.LONG, 45_000e18, 9000e6);
        _openQ(B, CfdTypes.Side.SHORT, 45_000e18, 9000e6);
        _openQ(C, CfdTypes.Side.SHORT, 20_000e18, 4000e6);
        _openQ(A, CfdTypes.Side.LONG, 45_000e18, 9000e6);
        _openQ(B, CfdTypes.Side.SHORT, 45_000e18, 9000e6);
        _openQ(A, CfdTypes.Side.LONG, 20_000e18, 4000e6);
        _refresh(0.6e8);
        _closeQ(A, CfdTypes.Side.LONG);
        _refresh(1.4e8);
        _refresh(1.95e8);
        _closeQ(B, CfdTypes.Side.SHORT);
        _closeQ(C, CfdTypes.Side.SHORT);
        claimB = engine.traderClaimBalanceAssets(B);
        uint256 T = engine.totalTraderClaimBalanceAssets();
        uint256 ta = pool.totalAssets();
        uint256 recap = (T > ta ? T - ta : 0) + 3_000_000e6;
        settlementToken.mint(address(this), recap);
        settlementToken.approve(address(engine), recap);
        engine.recapitalizePool(recap);
        engine.clearDegradedMode();
    }

    // ------------------------------------------------------------------ (a) frozen window
    function test_partial_close_netting_strips_residual_margin_frozen() public {
        uint256 claimB = _makeClaim();
        assertGt(claimB, 50_000e6, "B holds a trader claim");

        uint256 fri = _nextFriday19();
        vm.warp(fri);
        vm.roll(vm.getBlockNumber() + 1);
        assertTrue(_refresh(1.1e8), "refresh");
        // B: 900k LONG (990k USDG notional) with 60k margin, backed also by its claim; price drifts against it
        assertTrue(_openQ(B, CfdTypes.Side.LONG, 900_000e18, 60_000e6), "open");
        _refresh(1.15e8);
        _refresh(1.2e8);

        // Saturday frozen-margin (3%) liquidation threshold for B, then place the last live mark 50 bp below it:
        // B has 47.5 bp of buffer beyond the 2.5 bp frozen liquidation shift.
        uint256 sat = fri + 17 hours;
        uint256 snap = vm.snapshotState();
        vm.warp(sat);
        vm.roll(vm.getBlockNumber() + 1);
        uint256 pStar = _longLiqThreshold(B, 1.1e8, 1.6e8);
        vm.revertToState(snap);
        uint256 p1 = pStar - pStar * 500 / 100_000;
        vm.warp(fri + 80 minutes);
        vm.roll(vm.getBlockNumber() + 1);
        assertTrue(_refresh(p1), "last live mark");

        vm.warp(sat);
        vm.roll(vm.getBlockNumber() + 1);
        assertTrue(engine.isOracleFrozen() && engine.isFadWindow(), "frozen + FAD");
        uint256 shift = p1 * 10 / 10_000 * 2500 / 10_000; // _frozenBasket: conf = price * 10 bp; x 25 %
        assertFalse(engineLens.isLiquidatableAt(B, p1 + shift, pool.totalAssets()), "safe at frozen liq price");

        // keeper cannot liquidate before the close
        snap = vm.snapshotState();
        _tick();
        vm.prank(KEEPER);
        bool preOk;
        try router.executeLiquidation(B, new bytes[](0)) {
            preOk = true;
        } catch {}
        vm.revertToState(snap);
        assertFalse(preOk, "pre-close liquidation reverts");

        // B voluntarily closes half while frozen (executes at the unshifted cached mark)
        uint256 closeSize = _size(B) / 2 / 1e20 * 1e20;
        uint256 marginBefore = clearinghouse.pnlPledgeAssets(B);
        vm.prank(B);
        uint64 oid = router.commitOrder(CfdTypes.Side.LONG, closeSize, 0, 0, true);
        _tick();
        vm.prank(KEEPER);
        OrderV3Types.ExecutionResult memory er = router.executeOrder(oid, new bytes[](0));
        assertEq(uint8(er.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "close executed");
        console2.log("pledge before / after close", marginBefore, clearinghouse.pnlPledgeAssets(B));
        console2.log("claim before / after close", claimB, engine.traderClaimBalanceAssets(B));
        uint256 remNotional = _size(B) / 1e18 * p1 / 1e2;

        // next block: any keeper liquidates the residual at the same frozen mark
        uint256 v0 = _traderVal(B);
        uint256 k0 = clearinghouse.balanceAssets(KEEPER) + settlementToken.balanceOf(KEEPER);
        int256 pnlAtNeutral = -int256(_size(B) / 1e18 * (p1 - 1.1e8) / 1e2); // LONG entry 1.10
        _tick();
        vm.prank(KEEPER);
        router.executeLiquidation(B, new bytes[](0));
        assertEq(_size(B), 0, "BUG: residual liquidated right after a voluntary partial close");
        uint256 lost = v0 - _traderVal(B);
        uint256 harm = lost - uint256(-pnlAtNeutral); // loss beyond the neutral mark-to-market
        uint256 keeperGain = clearinghouse.balanceAssets(KEEPER) + settlementToken.balanceOf(KEEPER) - k0;
        console2.log("residual notional (USDG atoms)", remNotional);
        console2.log("victim harm beyond neutral MTM (atoms)", harm);
        console2.log("keeper gain (atoms)", keeperGain);
        console2.log("harm per $1M residual notional (USDG atoms)", harm * 1e12 / remNotional);
    }

    // ------------------------------------------------------------------ (b) live, zero confidence
    function test_partial_close_netting_strips_residual_margin_live() public {
        uint256 claimB = _makeClaim();
        assertGt(claimB, 50_000e6, "B holds a trader claim");
        uint256 wd = (vm.getBlockTimestamp() / 1 days + 1) * 1 days + 14 hours;
        while (true) {
            vm.warp(wd);
            if (!engine.isFadWindow() && !engine.isOracleFrozen()) break;
            wd += 1 days;
        }
        vm.roll(vm.getBlockNumber() + 1);
        assertTrue(_refresh(1.1e8), "refresh");
        assertTrue(_openQ(B, CfdTypes.Side.LONG, 900_000e18, 60_000e6), "open");
        _refresh(1.15e8);
        uint256 pStar = _longLiqThreshold(B, 1.1e8, 1.6e8);
        uint256 p1 = pStar - pStar * 500 / 100_000; // 50 bp of price buffer (5x the 10 bp maintenance margin)
        assertTrue(_refresh(p1), "mark");
        assertFalse(engineLens.isLiquidatableAt(B, p1, pool.totalAssets()), "pre-close healthy");

        uint256 closeSize = _size(B) / 2 / 1e20 * 1e20;
        vm.prank(B);
        uint64 oid = router.commitOrder(CfdTypes.Side.LONG, closeSize, 0, 0, true);
        currentPrice = p1;
        bytes[] memory d = _mockPythUpdateData(p1); // conf 0: no adverse shift at all
        vm.prank(KEEPER);
        OrderV3Types.ExecutionResult memory er = router.executeOrder(oid, d);
        assertEq(uint8(er.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "close executed");

        uint256 v0 = _traderVal(B);
        int256 pnlAtNeutral = -int256(_size(B) / 1e18 * (p1 - 1.1e8) / 1e2);
        uint256 remNotional = _size(B) / 1e18 * p1 / 1e2;
        console2.log("live pre-close buffer: liquidation threshold vs mark (8dp)", pStar, p1);
        _tick(); // one second later, same price, zero confidence
        bytes[] memory l = _live(p1);
        vm.prank(KEEPER);
        router.executeLiquidation(B, l);
        assertEq(_size(B), 0, "BUG: residual liquidated one second after the partial close at an unchanged price");
        uint256 harm = v0 - _traderVal(B) - uint256(-pnlAtNeutral);
        console2.log("live residual notional / harm (atoms)", remNotional, harm);
        console2.log("live harm per $1M residual notional (atoms)", harm * 1e12 / remNotional);
    }

}

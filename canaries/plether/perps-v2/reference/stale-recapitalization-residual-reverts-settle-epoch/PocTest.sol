// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {IOrderRouterAccounting} from "@plether/perps/interfaces/IOrderRouterAccounting.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";
import {console2} from "forge-std/console2.sol";

contract PocTest is BasePerpTest {

    address internal constant LONG_TRADER = address(0xA11CE);
    address internal constant SHORT_TRADER = address(0xB0B);
    address internal constant SENIOR_LP = address(0x1B0001);
    address internal constant KEEPER = address(0xE0EC);

    function _initialJuniorDeposit() internal pure override returns (uint256) {
        return 100_000e6;
    }

    function setUp() public override {
        super.setUp();
        IOrderRouterAdminHost.RouterConfig memory config = _routerConfig();
        config.orderSettlementWindow = config.maxExecutionWindowSeconds;
        _setRouterConfig(config);
        router.updateMarkPrice(_px(1e8, 0));
        _fundSenior(SENIOR_LP, 50_000e6);
    }

    function _px(uint256 price, uint64 prev) internal returns (bytes[] memory data) {
        vm.warp(vm.getBlockTimestamp() + 1);
        vm.roll(vm.getBlockNumber() + 1);
        baseMockPyth.setAllUniquePrices(_basePythFeedIds(), int64(uint64(price)), 0, -8, vm.getBlockTimestamp(), prev);
        baseMockPyth.setAllPrices(_basePythFeedIds(), int64(uint64(price)), int32(-8), vm.getBlockTimestamp());
        data = new bytes[](1);
        data[0] = abi.encode(price);
    }

    function _trade(address acct, CfdTypes.Side side, uint256 size, uint256 margin, bool isClose, uint256 price) internal {
        vm.prank(acct);
        uint64 oid = router.commitOrder(side, size, margin, 0, isClose);
        (IOrderRouterAccounting.PendingOrderView memory pv,) = router.getPendingOrderView(oid);
        bytes[] memory d = _px(price, pv.commitTime);
        vm.prank(KEEPER);
        OrderV3Types.ExecutionResult memory r = router.executeOrder(oid, d);
        require(r.terminalReason == OrderV3Types.TerminalReason.Executed, "trade not executed");
    }

    function test_stale_recapitalization_residual_reverts_settle_epoch_PoC_recapResidualFreezesLpRedemptions() public {
        // 1. Two-sided book near pool capacity (healthy, well-collateralized traders).
        _fundTrader(LONG_TRADER, 30_000e6);
        _fundTrader(SHORT_TRADER, 100_000e6);
        for (uint256 i; i < 3; ++i) {
            _trade(LONG_TRADER, CfdTypes.Side.LONG, 45_000e18, 6_000e6, false, 1e8);
            _trade(SHORT_TRADER, CfdTypes.Side.SHORT, 45_000e18, 27_000e6, false, 1e8);
        }
        console2.log("pool assets / L after book", pool.totalAssets(), _maxLiability());

        // 2. Market falls 55%: LONG closes and is paid from pool cash (pool drawdown, degraded latches).
        router.updateMarkPrice(_px(0.45e8, 0));
        (uint256 lsz,,,,,,) = engine.positions(LONG_TRADER);
        _trade(LONG_TRADER, CfdTypes.Side.LONG, lsz, 0, true, 0.45e8);
        // 3. Market reverses to 1.9: SHORT is deep in profit (LP equity negative at the mark).
        router.updateMarkPrice(_px(1.9e8, 0));
        console2.log("degraded / pool assets", engine.degradedMode(), pool.totalAssets());

        // 4. Owner follows the insolvency runbook: recapitalize until raw solvency E >= L, then clear degraded mode.
        uint256 recap = _maxLiability() - pool.totalAssets() + 1e6;
        settlementToken.mint(address(this), recap);
        settlementToken.approve(address(engine), recap);
        engine.recapitalizePool(recap);
        engine.clearDegradedMode();
        console2.log("recap", recap);

        // 5. Senior LP asks to exit (after the 1h LP transfer cooldown); then the SHORT realizes its profit (cash).
        vm.warp(vm.getBlockTimestamp() + 2 hours);
        router.updateMarkPrice(_px(1.9e8, 0));
        uint256 shares = seniorVault.maxRequestRedeem(SENIOR_LP);
        assertGt(shares, 0, "LP cannot request");
        vm.prank(SENIOR_LP);
        uint256 rid = seniorVault.requestRedeem(shares, SENIOR_LP, SENIOR_LP);
        (uint256 ssz,,,,,,) = engine.positions(SHORT_TRADER);
        _trade(SHORT_TRADER, CfdTypes.Side.SHORT, ssz, 0, true, 1.9e8);

        // State: book flat, no claims, not degraded, pool holds real cash -- but the recap bucket outlived its purpose.
        assertEq(engine.terminalNavSnapshot().hasOpenPositions, false, "book not flat");
        assertEq(engine.totalTraderClaimBalanceAssets(), 0, "claims");
        assertFalse(engine.degradedMode(), "degraded");
        uint256 cash = pool.totalAssets();
        uint256 residual = pool.pendingRecapitalizationAssets();
        console2.log("pool cash (all remaining LP equity)", cash);
        console2.log("pendingRecapitalizationAssets", residual);
        assertGt(cash, 0, "no LP equity left");
        assertGe(residual, 2 * cash, "residual not >= 2x equity");
        assertEq(pool.getFreeAssets(), 0, "free cash should be fully reserved by the stale bucket");

        // 6. Keepers try every hour for 7 days: every settlement reverts and rolls back its own reconcile.
        uint256 reverts;
        for (uint256 h; h < 168; ++h) {
            vm.warp((vm.getBlockTimestamp() / 1 hours + 1) * 1 hours + 1);
            vm.prank(KEEPER);
            try pool.settleLpEpoch(0, 0) {}
            catch (bytes memory err) {
                assertEq(bytes4(err), bytes4(0x86cca6b8), "unexpected revert (expected HousePool__NoLpEpochProgress)");
                reverts++;
            }
        }
        console2.log("settlement attempts reverted (of 168)", reverts);
        assertEq(reverts, 168, "some settlement made progress");
        assertEq(seniorVault.claimableRedeemRequest(rid, SENIOR_LP), 0, "LP redemption was funded");
        assertEq(pool.pendingRecapitalizationAssets(), residual, "bucket changed");

        // 7. Only an extra owner cash gift (donation + accountExcess) of ~(residual - 2*cash)/2 unlocks settlement.
        uint256 gift = (residual - 2 * cash) / 2 + 1e6;
        settlementToken.mint(address(pool), gift);
        pool.accountExcess();
        vm.warp((vm.getBlockTimestamp() / 1 hours + 1) * 1 hours + 1);
        vm.prank(KEEPER);
        pool.settleLpEpoch(0, 0);
        console2.log("owner gift needed to unlock", gift);
        console2.log("LP claimable after gift", seniorVault.claimableRedeemRequest(rid, SENIOR_LP));
        assertGt(seniorVault.claimableRedeemRequest(rid, SENIOR_LP), 0, "still frozen");
    }

}

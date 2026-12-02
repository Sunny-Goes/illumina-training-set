// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {ICfdEngineTypes} from "@plether/perps/interfaces/ICfdEngineTypes.sol";
import {IHousePool} from "@plether/perps/interfaces/IHousePool.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";
import {MockPyth} from "@plether/test-utils/MockPyth.sol";
import {IOrderRouterAccounting} from "@plether/perps/interfaces/IOrderRouterAccounting.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console2} from "forge-std/console2.sol";

abstract contract FindingBase is BasePerpTest {
    uint256 internal constant PX = 1e8;

    address internal constant ATTACKER = address(0xA11CE);
    address internal constant ATTACKER_B = address(0xA11CF);
    address internal constant VICTIM = address(0xB0B);
    address internal constant KEEPER = address(0x4B33);
    address internal constant HONEST = address(0x4011);
    address internal constant LP_J = address(0x1117);
    address internal constant LP_S = address(0x5E);

    // Monday 2024-10-14 10:00 UTC; Friday 20:30 UTC FAD start; 21:00 UTC oracle freeze; Sunday 21:00 UTC reopen.
    uint256 internal constant WEEK_MON_10UTC = 1_728_900_000;
    uint256 internal constant FRI_LAST_LIVE = 1_729_283_399;
    uint256 internal constant FRI_FAD_START = 1_729_283_400;
    uint256 internal constant FRI_FROZEN_START = 1_729_285_200;
    uint256 internal constant SUN_REOPEN = 1_729_458_000;

    // DEPLOYMENT.md release parameters.
    function _riskParams() internal pure virtual override returns (CfdTypes.RiskParams memory) {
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

    function _initialJuniorDeposit() internal pure virtual override returns (uint256) {
        return 0;
    }

    function _initialSeniorDeposit() internal pure virtual override returns (uint256) {
        return 0;
    }

    function _initialJuniorSeedDeposit() internal pure virtual override returns (uint256) {
        return 1e6;
    }

    function _initialSeniorSeedDeposit() internal pure virtual override returns (uint256) {
        return 1e6;
    }

    function setUp() public virtual override {
        super.setUp();
        uint256 start = vm.getBlockTimestamp();
        IHousePool.PoolConfig memory poolConfig = _currentPoolConfig();
        poolConfig.maxSeniorExposureAssets = 40_000_000e6;
        poolConfig.maxSeniorShareBps = 8000;
        pool.proposePoolConfig(poolConfig);
        vm.warp(pool.poolConfigActivationTime());
        pool.finalizePoolConfig();
        IOrderRouterAdminHost.RouterConfig memory routerConfig = _routerConfig();
        routerConfig.adverseConfidenceMultiplierBps = 2500;
        routerConfig.minOpenNotionalAssets = 1000e6;
        _setRouterConfig(routerConfig);
        vm.warp(start);
        vm.roll(vm.getBlockNumber() + 1);
    }

    // Via-IR caches block.timestamp inside one frame, so time is read from the cheatcode.
    function _now() internal view returns (uint256) {
        return vm.getBlockTimestamp();
    }

    function _advance(uint256 seconds_) internal {
        vm.warp(vm.getBlockTimestamp() + seconds_);
        vm.roll(vm.getBlockNumber() + 1);
    }

    function _warpTo(uint256 timestamp) internal {
        vm.warp(timestamp);
        vm.roll(vm.getBlockNumber() + 1);
    }

    function _warpIntoNextEpoch(uint256 seconds_) internal {
        _warpTo(((_now() / 1 hours) + 1) * 1 hours + seconds_);
    }

    function _seedPool(uint256 junior, uint256 senior) internal {
        if (junior > 0) _fundJunior(LP_J, junior);
        if (senior > 0) _fundSenior(LP_S, senior);
    }

    function _requestRedeemAll(TrancheVault vault, address lp) internal returns (uint256 requestId, uint256 shares) {
        shares = vault.maxRequestRedeem(lp);
        vm.prank(lp);
        requestId = vault.requestRedeem(shares, lp, lp);
    }

    function _claimRedeemAll(TrancheVault vault, address lp, uint256 requestId) internal returns (uint256 assets) {
        uint256 shares = vault.claimableRedeemRequest(requestId, lp);
        vm.prank(lp);
        assets = vault.claimRedeem(requestId, shares, lp, lp);
    }

    function _px(uint256 price) internal returns (bytes[] memory) {
        return _mockPythUpdateData(price);
    }

    function _refreshMark(uint256 price) internal {
        bytes[] memory data = _px(price);
        vm.prank(KEEPER);
        router.updateMarkPrice(data);
    }

    function _settleEpoch(uint256 price) internal {
        bytes[] memory data = _px(price);
        vm.prank(KEEPER);
        router.settleLpEpoch(data);
    }

    function _sizeFor(uint256 notionalAssets, uint256 price) internal pure returns (uint256) {
        return ((notionalAssets * 1e20 / price) / CfdTypes.SIZE_QUANTUM) * CfdTypes.SIZE_QUANTUM;
    }

    function _commitOpen(address account, CfdTypes.Side side, uint256 size, uint256 margin) internal returns (uint64 orderId) {
        vm.prank(account);
        orderId = router.commitOrder(side, size, margin, 0, false);
    }

    function _commitClose(address account, CfdTypes.Side side, uint256 size) internal returns (uint64 orderId) {
        vm.prank(account);
        orderId = router.commitOrder(side, size, 0, 0, true);
    }

    function _exec(uint64 orderId, uint256 price) internal returns (OrderV3Types.ExecutionResult memory result) {
        bytes[] memory data = _px(price);
        vm.prank(KEEPER);
        result = router.executeOrder(orderId, data);
    }

    function _executed(OrderV3Types.ExecutionResult memory result) internal pure returns (bool) {
        return result.terminalReason == OrderV3Types.TerminalReason.Executed;
    }

    function _openNow(address account, CfdTypes.Side side, uint256 size, uint256 margin, uint256 price)
        internal
        returns (uint64 orderId)
    {
        orderId = _commitOpen(account, side, size, margin);
        require(_executed(_exec(orderId, price)), "open did not fill");
    }

    function _closeNow(address account, CfdTypes.Side side, uint256 size, uint256 price) internal returns (uint64 orderId) {
        orderId = _commitClose(account, side, size);
        require(_executed(_exec(orderId, price)), "close did not fill");
    }

    function _liquidate(address keeper, address account, uint256 price) internal {
        bytes[] memory data = _px(price);
        vm.prank(keeper);
        router.executeLiquidation(account, data);
    }

    function _tryOpenNow(address account, CfdTypes.Side side, uint256 size, uint256 margin, uint256 price)
        internal
        returns (bool filled)
    {
        vm.prank(account);
        (bool ok, bytes memory ret) = address(router).call(
            abi.encodeWithSignature(
                "commitOrder(uint8,uint256,uint256,uint256,bool)", uint8(side), size, margin, uint256(0), false
            )
        );
        if (!ok) return false;
        return _executed(_exec(abi.decode(ret, (uint64)), price));
    }

    // Long on one account, short on the other, laddered through the Router until the open solvency buffer stops it.
    function _buildHedgedPair(address longAccount, address shortAccount, uint256 marginBps, uint256 price)
        internal
        returns (uint256 notionalPerSide)
    {
        uint256 step = (pool.totalAssets() * 39) / 100;
        uint256 quantumAssets = (CfdTypes.SIZE_QUANTUM * price) / 1e20;
        while (step >= router.minOpenNotionalAssets()) {
            uint256 size = _sizeFor(step, price);
            uint256 lots = size * price / 1e20;
            if (lots < quantumAssets || !_tryOpenNow(longAccount, CfdTypes.Side.LONG, size, lots * marginBps / 10_000, price)) {
                step /= 2;
                continue;
            }
            if (!_tryOpenNow(shortAccount, CfdTypes.Side.SHORT, size, lots * marginBps / 10_000, price)) {
                _closeNow(longAccount, CfdTypes.Side.LONG, size, price);
                step /= 2;
                continue;
            }
            notionalPerSide += lots;
        }
    }

    function _sizeOf(address account) internal view returns (uint256 size) {
        (size,,,,,,) = engine.positions(account);
    }

    function _marginOf(address account) internal view returns (uint256 margin) {
        (, margin,,,,,) = engine.positions(account);
    }

    // E of the degraded-mode test: pool assets net of trader claims.
    function _effectiveAssets() internal view returns (uint256) {
        uint256 poolAssets = pool.totalAssets();
        uint256 claims = engine.totalTraderClaimBalanceAssets();
        return poolAssets > claims ? poolAssets - claims : 0;
    }

    function _logState(string memory tag) internal view {
        console2.log("---", tag);
        console2.log("  time                 ", _now());
        console2.log("  mark / markTime      ", engine.lastMarkPrice(), engine.lastMarkTime());
        console2.log("  pool P               ", pool.totalAssets());
        console2.log("  claims C             ", engine.totalTraderClaimBalanceAssets());
        console2.log("  max liability L      ", _maxLiability());
        console2.log("  free cash            ", pool.getFreeAssets());
        console2.log("  degradedMode         ", engine.degradedMode());
    }

    // USDG atoms (6 decimals) as "1234567.890123".
    function _usd(uint256 atoms) internal pure returns (string memory) {
        bytes memory f = bytes(vm.toString(atoms % 1e6 + 1e6));
        bytes memory frac = new bytes(6);
        for (uint256 i; i < 6; ++i) frac[i] = f[i + 1];
        return string.concat(vm.toString(atoms / 1e6), ".", string(frac));
    }

    function _usdSigned(int256 atoms) internal pure returns (string memory) {
        return atoms < 0 ? string.concat("-", _usd(uint256(-atoms))) : string.concat("+", _usd(uint256(atoms)));
    }

    function _row(string memory a, string memory b, string memory c, string memory d) internal pure {
        console2.log(string.concat("    ", _pad(a, 30), _pad(b, 22), _pad(c, 22), d));
    }

    function _pad(string memory s, uint256 width) internal pure returns (string memory) {
        bytes memory b = bytes(s);
        if (b.length >= width) return string.concat(s, " ");
        bytes memory out = new bytes(width);
        for (uint256 i; i < width; ++i) out[i] = i < b.length ? b[i] : bytes1(" ");
        return string(out);
    }

    function _assertReleaseConfig() internal view {
        (
            uint256 vpiFactor,
            uint256 maxSkewRatio,
            uint256 maintMarginBps,
            uint256 initMarginBps,
            uint256 fadMarginBps,
            uint256 baseCarryBps,
            uint256 minBountyAssets,
            uint256 bountyBps,
            ,
        ) = engine.riskParams();
        assertEq(vpiFactor, 0.01e18, "vpiFactor");
        assertEq(maxSkewRatio, 0.4e18, "maxSkewRatio");
        assertEq(maintMarginBps, 10, "maintMarginBps");
        assertEq(initMarginBps, 20, "initMarginBps");
        assertEq(fadMarginBps, 300, "fadMarginBps");
        assertEq(baseCarryBps, 500, "baseCarryBps");
        assertEq(minBountyAssets, 1e6, "minBountyAssets");
        assertEq(bountyBps, 10, "bountyBps");
        assertEq(engine.executionFeeBps(), 4, "executionFeeBps");
        assertEq(engine.settlementBufferBps(), 25, "settlementBufferBps");
        assertEq(router.minOpenNotionalAssets(), 1000e6, "minOpenNotionalAssets");
        assertEq(router.maxExecutionWindowSeconds(), 60, "maxExecutionWindowSeconds");
        assertFalse(engine.isFadWindow(), "live market, not FAD");
        assertFalse(engine.isOracleFrozen(), "live market, not frozen");
    }
}

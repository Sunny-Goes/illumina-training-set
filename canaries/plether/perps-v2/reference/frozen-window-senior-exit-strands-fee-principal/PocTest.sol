// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {ICfdEngineTypes} from "@plether/perps/interfaces/ICfdEngineTypes.sol";
import {IHousePool} from "@plether/perps/interfaces/IHousePool.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";
import {console2} from "forge-std/console2.sol";

abstract contract PocBase is BasePerpTest {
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
}

contract PocTest is PocBase {
    uint256 internal constant JUNIOR = 10_000_000e6;
    uint256 internal constant SENIOR = 20_000_000e6;

    struct Pin {
        uint256 t;
        uint256 stuck;
        uint256 free;
        uint256 maxJuniorWithdraw;
        uint256 seedSenior;
        uint256 got;
    }

    function _hm(uint256 s) internal pure returns (string memory) {
        return string.concat(vm.toString(s / 1 hours), " h ", vm.toString((s % 1 hours) / 1 minutes), " min");
    }

    function _settleAny() internal {
        if (engine.isOracleFrozen()) {
            vm.prank(KEEPER);
            try pool.settleLpEpoch(0, 0) {} catch {}
        } else {
            bytes[] memory d = _px(PX);
            vm.prank(KEEPER);
            try router.settleLpEpoch(d) {} catch {}
        }
    }

    // Same time of day, moved off the weekend freeze (Friday 19:00 UTC to Monday) to the next live weekday.
    function _toLiveDay(uint256 t) internal {
        uint256 dow = ((t / 86_400) + 4) % 7;
        uint256 tod = t % 86_400;
        if (dow == 5 && tod >= 19 hours) t += 3 days;
        else if (dow == 6) t += 2 days;
        else if (dow == 0) t += 1 days;
        _warpTo(t);
    }

    function _toWeekdayNoon(uint256 t) internal {
        uint256 day = t / 86_400;
        uint256 dow = (day + 4) % 7;
        if (dow == 0) day += 2;
        else if (dow == 5) day += 4;
        else if (dow == 6) day += 3;
        _warpTo(day * 86_400 + 12 hours);
    }

    uint256[] internal requestIds;

    // The victim claims every funded or refunded request it ever opened.
    function _claimAll() internal {
        for (uint256 i; i < requestIds.length; ++i) {
            uint256 rid = requestIds[i];
            uint256 c = juniorVault.claimableRedeemRequest(rid, LP_J);
            if (c != 0) {
                vm.prank(LP_J);
                juniorVault.claimRedeem(rid, c, LP_J, LP_J);
            }
            if (juniorVault.refundableRedeemRequest(rid, LP_J) != 0) {
                vm.prank(LP_J);
                juniorVault.claimRedeemRefund(rid, LP_J, LP_J);
            }
        }
    }

    // The victim asks for everything it can redeem, a keeper settles the next epoch, the victim claims; `epochs` times.
    function _exitJunior(uint256 epochs) internal returns (uint256 received) {
        uint256 bal0 = settlementToken.balanceOf(LP_J);
        for (uint256 e; e < epochs; e++) {
            uint256 m = juniorVault.maxRequestRedeem(LP_J);
            if (m != 0) {
                vm.prank(LP_J);
                requestIds.push(juniorVault.requestRedeem(m, LP_J, LP_J));
            }
            _warpIntoNextEpoch(60);
            _settleAny();
            _claimAll();
        }
        received = settlementToken.balanceOf(LP_J) - bal0;
    }

    function _stuck() internal view returns (uint256) {
        return juniorVault.convertToAssets(juniorVault.totalSupply() - juniorVault.seedShareFloor());
    }

    function _pin(string memory tag, uint256 since, uint256 epochs) internal returns (Pin memory p) {
        p.got = _exitJunior(epochs);
        p.t = _now();
        p.stuck = _stuck();
        p.free = pool.getFreeAssets();
        p.maxJuniorWithdraw = pool.getMaxJuniorWithdraw();
        p.seedSenior = pool.seniorPrincipal();
        console2.log(string.concat("-- ", tag, " +", _hm(p.t - since), ", unix ", vm.toString(p.t)));
        console2.log(
            string.concat(
                "   victim LP_J got this time: ", _usd(p.got), "  still stuck: ", _usd(p.stuck), "  getMaxJuniorWithdraw: ", _usd(p.maxJuniorWithdraw)
            )
        );
        console2.log(string.concat("   pool free cash: ", _usd(p.free), "  Senior principal (seed only): ", _usd(p.seedSenior)));
    }

    function _seniorExit(bool frozen) internal returns (uint256 got) {
        if (frozen) {
            _warpTo(FRI_FAD_START + 600);
        } else {
            _warpTo(WEEK_MON_10UTC + 1 days);
        }
        (uint256 sid,) = _requestRedeemAll(seniorVault, LP_S);
        if (frozen) {
            _warpTo(FRI_FROZEN_START + 120);
            assertTrue(engine.isOracleFrozen(), "the Senior exit settles in the frozen window");
        } else {
            _warpIntoNextEpoch(60);
            assertFalse(engine.isOracleFrozen(), "control: live settlement");
        }
        _settleAny();
        got = _claimRedeemAll(seniorVault, LP_S, sid);
    }

    function test_frozen_window_senior_exit_strands_fee_principal_frozenSeniorExit_seedCapturesFee_pinsJuniorLp_noSelfClear() public {
        _warpTo(WEEK_MON_10UTC);
        _seedPool(JUNIOR, SENIOR);
        console2.log(
            string.concat("setup: victim LP_J Junior ", _usd(JUNIOR), ", LP_S Senior ", _usd(SENIOR), ", release seeds 1 USDG each")
        );
        uint256 snap = vm.snapshotState();

        uint256 sGotControl = _seniorExit(false);
        _warpTo(_now() + 2 hours);
        uint256 jGotControl = _exitJunior(30);
        console2.log(
            string.concat(
                "CONTROL (Senior exit settled live, Tuesday): LP_S got ", _usd(sGotControl), ", victim LP_J got ", _usd(jGotControl), ", stuck ", _usd(_stuck())
            )
        );
        assertLt(_stuck(), 1e6, "control: the victim exits completely");
        uint256 seedControl = pool.seniorPrincipal();
        vm.revertToState(snap);

        uint256 sGot = _seniorExit(true);
        address seedRcv = seniorVault.seedReceiver();
        console2.log(
            string.concat(
                "Senior LP files a full redemption Friday 20:40 UTC; it settles at 21:02 UTC (oracle frozen): LP_S got ", _usd(sGot)
            )
        );
        console2.log(
            string.concat(
                "   Senior supply ", vm.toString(seniorVault.totalSupply()), " = seed floor ", vm.toString(seniorVault.seedShareFloor()),
                "; Senior principal now ", _usd(pool.seniorPrincipal()), "; seed receiver maxRequestRedeem ", vm.toString(seniorVault.maxRequestRedeem(seedRcv))
            )
        );
        assertEq(seniorVault.totalSupply(), seniorVault.seedShareFloor(), "only the seed floor is left in Senior");
        assertEq(seniorVault.maxRequestRedeem(seedRcv), 0, "the seed floor can never be redeemed");

        _warpTo(SUN_REOPEN + 1 days + 12 hours);
        _refreshMark(PX);
        Pin memory p0 = _pin("victim LP_J tries to exit completely over 30 live epochs (Monday), time since the first request:", _now(), 30);
        uint256 tPin0 = p0.t;
        assertGt(p0.stuck, 10_000e6, "Junior value pinned");
        assertEq(p0.maxJuniorWithdraw, 0, "no Junior withdrawal capacity");
        assertGt(p0.free, p0.stuck, "the pool holds the cash");
        console2.log(string.concat("   covenant floor = Senior principal / 4 = ", _usd(pool.seniorPrincipal() / 4)));
        uint256 snapPin = vm.snapshotState();

        // Fastest owner remedy: raise maxSeniorShareBps through the pool-config timelock.
        IHousePool.PoolConfig memory cfg = _currentPoolConfig();
        cfg.maxSeniorShareBps = 9999;
        pool.proposePoolConfig(cfg);
        uint256 tPropose = _now();
        uint256 activation = pool.poolConfigActivationTime();
        _warpTo(activation - 1);
        (bool earlyOk,) = address(pool).call(abi.encodeCall(pool.finalizePoolConfig, ()));
        assertFalse(earlyOk, "the remedy cannot be finalized before the timelock");
        _warpTo(activation);
        pool.finalizePoolConfig();
        uint256 remedyGot = _exitJunior(4);
        uint256 tRemedy = _now();
        console2.log(
            string.concat(
                "OWNER REMEDY proposed at once: timelock ", _hm(activation - tPropose), "; finalize 1 s early reverts; after it the victim got ",
                _usd(remedyGot), " at +", _hm(tRemedy - tPin0), " after the exit stalled, stuck left ", _usd(_stuck())
            )
        );
        assertGt(remedyGot, (p0.stuck * 98) / 100, "the remedy releases the pinned Junior");
        uint256 seedAfterRemedy = pool.seniorPrincipal();
        console2.log(string.concat("   Senior principal still held by the unredeemable seed after the remedy: ", _usd(seedAfterRemedy)));
        vm.revertToState(snapPin);

        uint256[3] memory waits = [uint256(24 hours), 7 days, 30 days];
        string memory tag = "NO OWNER ACTION, one more exit epoch, time since the exit stalled:";
        Pin memory p;
        for (uint256 i; i < 3; ++i) {
            _toLiveDay(tPin0 + waits[i]);
            p = _pin(tag, tPin0, 1);
            assertEq(p.got, 0, "nothing comes out");
            assertGt(p.stuck, 10_000e6, "still pinned");
            assertGt(p.free, p.stuck, "with the cash in the pool");
        }
        uint256 stuck30d = p.stuck;
        uint256 t30d = p.t;
        for (uint256 y = 1; y <= 4; y++) {
            _toWeekdayNoon(tPin0 + y * 365 days);
            _settleAny();
            p = _pin(string.concat("NO OWNER ACTION, year ", vm.toString(y), ", three exit epochs, time since the exit stalled:"), tPin0, 3);
        }
        assertLt(p.stuck, 1e6, "after four years the pinned Junior has been paid away as coupon");
        assertGt(p.seedSenior, seedAfterRemedy, "into the seed's Senior principal");

        console2.log("");
        _row("account", "control (live exit)", "attack (frozen exit)", "delta");
        _row("VICTIM LP_J unredeemable", "0.000000", _usd(p0.stuck), _usdSigned(int256(p0.stuck)));
        _row("seed Senior principal", _usd(seedControl), _usd(p0.seedSenior), _usdSigned(int256(p0.seedSenior) - int256(seedControl)));
        console2.log("");
        console2.log("IMPACT row: Temporary freezing of funds for at least 24 hours (High)");
        console2.log(
            string.concat(
                "IMPACT frozen: ", _usd(p0.stuck), " USDG of victim LP_J's Junior; getMaxJuniorWithdraw() = 0 while the pool holds ", _usd(p0.free), " USDG of free cash"
            )
        );
        console2.log(
            string.concat(
                "IMPACT frozen for: still ", _usd(stuck30d), " USDG stuck at +", _hm(t30d - tPin0), " (", vm.toString((t30d - tPin0) / 1 days), " days) with no owner action; 0 left after 4 years, all paid as Senior coupon into the seed"
            )
        );
        console2.log("IMPACT self-clears: no. Every exit epoch returns 0 USDG");
        console2.log(
            string.concat(
                "IMPACT fastest owner remedy (maxSeniorShareBps, pool-config timelock ", _hm(activation - tPropose), "): funds back only at +", _hm(tRemedy - tPin0), " after the exit stalled"
            )
        );
        console2.log(
            string.concat("IMPACT control, the same Senior exit settled live: the victim exits completely, ", _usd(jGotControl), " USDG")
        );
        console2.log(
            string.concat(
                "IMPACT seed: ", _usd(seedAfterRemedy), " USDG of Senior principal stays in the seed floor, which no address can redeem, even after the remedy"
            )
        );
    }
}

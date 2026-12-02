// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

// PoC: a queued close is admitted against the account's own pending increase, so the owner decides after the
// pinned price prints whether its 25.3M close fills. Real 6 Nov 2026 payrolls ticks, production config.

import {BasePerpTest} from "target/perps/test/perps/BasePerpTest.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {CfdTypes} from "@plether/perps/CfdTypes.sol";
import {OrderV3Types} from "@plether/perps/OrderV3Types.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {ICfdEngineAdminHost} from "@plether/perps/interfaces/ICfdEngineAdminHost.sol";
import {IHousePool} from "@plether/perps/interfaces/IHousePool.sol";
import {IOrderLifecycleBook} from "@plether/perps/interfaces/IOrderLifecycleBook.sol";
import {IOrderRouterAccounting} from "@plether/perps/interfaces/IOrderRouterAccounting.sol";
import {IOrderRouterAdminHost} from "@plether/perps/interfaces/IOrderRouterAdminHost.sol";
import {IOrderRouterErrors} from "@plether/perps/interfaces/IOrderRouterErrors.sol";
import {MockPyth} from "@plether/test-utils/MockPyth.sol";
import {Vm} from "forge-std/Vm.sol";
import {console2} from "forge-std/console2.sol";

abstract contract CloseAdmissionNfpData {
    struct RealTick {
        bytes32 txHash;
        uint256 blockNumber;
        uint256 blockTimestamp;
        uint256 publishTime;
        uint256 prevPublishTime;
        uint256 realMark;
        uint256 basketConf;
        uint256 feedA;
        uint256 feedB;
        uint64 confA;
        uint64 confB;
    }

    struct Trade {
        uint64 aggTradeId;
        uint32 priceE4;
        uint64 qtyE1;
        uint64 timeUs;
        bool isBuyerMaker;
    }

    uint256 internal constant REAL_TICKS = 5;
    uint256 internal constant BINANCE_ROWS = 57;

    function _realTicks() internal pure returns (RealTick[] memory t) {
        t = new RealTick[](5);
        t[0] = RealTick(0x944aec2129d14e41236b2ec425194c3179189469af6c109aba71435b92c73693, 326633568, 1793971705, 1793971702, 1793971701, 96313700, 3193, 96313700, 96313700, 3193, 3194);
        t[1] = RealTick(0xd71a9f0e3f2514581c47b4c27e55250b6c96302ce68eebb01db2a844202c3ac3, 326633692, 1793971739, 1793971735, 1793971734, 96308923, 2883, 96308924, 96308922, 2883, 2884);
        t[2] = RealTick(0xfdc294390dd2a6a8e6c476b60a294a3b44056807a6f498e9e6baeb5214be3d32, 326633813, 1793971773, 1793971768, 1793971767, 96313393, 4020, 96313394, 96313392, 4020, 4020);
        t[3] = RealTick(0x989b88cdaf4ccdccd8203c6a7f2f7b6739c1484ea3e64a81ecdccb5c2136938e, 326633933, 1793971805, 1793971800, 1793971799, 96318319, 8058, 96318320, 96318318, 8058, 8058);
        t[4] = RealTick(0xfc1dc075d626b164b44ce4024e2d4a35faeecfbc8f549955115eb721f06f361f, 326634054, 1793971838, 1793971835, 1793971834, 96192674, 7818, 96192674, 96192674, 7818, 7818);
    }

    function _binanceEurUsdt() internal pure returns (Trade[] memory t) {
        t = new Trade[](57);
        t[0] = Trade(140905652, 11177, 2915, 1793971799039409, false);
        t[1] = Trade(140905653, 11177, 211, 1793971799943376, false);
        t[2] = Trade(140905654, 11176, 1099, 1793971800776620, false);
        t[3] = Trade(140905655, 11176, 6652, 1793971801089782, false);
        t[4] = Trade(140905656, 11175, 27239, 1793971801135067, true);
        t[5] = Trade(140905657, 11175, 213, 1793971801141387, true);
        t[6] = Trade(140905658, 11176, 1099, 1793971801142542, false);
        t[7] = Trade(140905659, 11177, 2527, 1793971801142542, false);
        t[8] = Trade(140905660, 11177, 4518, 1793971801143709, false);
        t[9] = Trade(140905661, 11178, 1443, 1793971801143709, false);
        t[10] = Trade(140905662, 11175, 105000, 1793971801147528, true);
        t[11] = Trade(140905663, 11178, 5523, 1793971801149219, false);
        t[12] = Trade(140905664, 11176, 435, 1793971801169867, false);
        t[13] = Trade(140905665, 11176, 1951, 1793971801171859, false);
        t[14] = Trade(140905666, 11178, 3905, 1793971801171859, false);
        t[15] = Trade(140905667, 11175, 6811, 1793971801184227, true);
        t[16] = Trade(140905668, 11174, 63838, 1793971801184227, true);
        t[17] = Trade(140905669, 11173, 6595, 1793971801184227, true);
        t[18] = Trade(140905670, 11178, 5991, 1793971801200978, false);
        t[19] = Trade(140905671, 11178, 3325, 1793971801255789, false);
        t[20] = Trade(140905672, 11174, 44747, 1793971801283667, true);
        t[21] = Trade(140905673, 11173, 89502, 1793971801283667, true);
        t[22] = Trade(140905674, 11172, 24779, 1793971801283667, true);
        t[23] = Trade(140905675, 11171, 15550, 1793971801283667, true);
        t[24] = Trade(140905676, 11174, 2744, 1793971801473946, true);
        t[25] = Trade(140905677, 11174, 894, 1793971801541179, true);
        t[26] = Trade(140905678, 11174, 5166, 1793971801576039, true);
        t[27] = Trade(140905679, 11174, 108, 1793971801582623, true);
        t[28] = Trade(140905680, 11174, 12330, 1793971801594414, true);
        t[29] = Trade(140905681, 11174, 74, 1793971801674612, true);
        t[30] = Trade(140905682, 11174, 280, 1793971801685539, true);
        t[31] = Trade(140905683, 11174, 27116, 1793971801726301, true);
        t[32] = Trade(140905684, 11178, 5900, 1793971801747272, false);
        t[33] = Trade(140905685, 11179, 6200, 1793971801747272, false);
        t[34] = Trade(140905686, 11180, 5059, 1793971801747272, false);
        t[35] = Trade(140905687, 11180, 4025, 1793971801753336, false);
        t[36] = Trade(140905688, 11181, 56, 1793971801782702, false);
        t[37] = Trade(140905689, 11174, 27119, 1793971801788065, true);
        t[38] = Trade(140905690, 11174, 883, 1793971801821523, true);
        t[39] = Trade(140905691, 11174, 421, 1793971801873819, true);
        t[40] = Trade(140905692, 11174, 57106, 1793971802003822, true);
        t[41] = Trade(140905693, 11173, 15737, 1793971802003822, true);
        t[42] = Trade(140905694, 11172, 2292, 1793971802003822, true);
        t[43] = Trade(140905695, 11171, 116226, 1793971802003822, true);
        t[44] = Trade(140905696, 11170, 61052, 1793971802003822, true);
        t[45] = Trade(140905697, 11169, 9271, 1793971802003822, true);
        t[46] = Trade(140905698, 11178, 10840, 1793971802062709, false);
        t[47] = Trade(140905699, 11172, 1342, 1793971802075138, true);
        t[48] = Trade(140905700, 11174, 8940, 1793971802085748, true);
        t[49] = Trade(140905701, 11172, 7511, 1793971802098225, true);
        t[50] = Trade(140905702, 11172, 1342, 1793971802104317, true);
        t[51] = Trade(140905703, 11170, 44763, 1793971802106342, true);
        t[52] = Trade(140905704, 11169, 10671, 1793971802106342, true);
        t[53] = Trade(140905705, 11172, 1342, 1793971802135472, true);
        t[54] = Trade(140905706, 11172, 269, 1793971802173413, true);
        t[55] = Trade(140905707, 11170, 6200, 1793971802212093, true);
        t[56] = Trade(140905708, 11168, 1051, 1793971802279323, true);
    }
}

interface IAcctRouter {
    function commitOrder(
        OrderV3Types.OrderRequest calldata request
    ) external returns (uint64 orderId);

    function executeOrder(
        uint64 orderId,
        bytes[] calldata pythUpdateData
    ) external payable returns (OrderV3Types.ExecutionResult memory result);
}

interface IAcctClearinghouse {
    function depositMargin(
        uint256 amount
    ) external;

    function withdrawMargin(
        uint256 amount
    ) external;

    function balanceAssets(
        address account
    ) external view returns (uint256);

    function getFreeBuyingPowerAssets(
        address account
    ) external view returns (uint256);
}

contract TraderAccount {
    address internal immutable owner;
    IAcctRouter internal immutable router;
    IAcctClearinghouse internal immutable clearinghouse;
    IERC20 internal immutable usdg;

    constructor(
        address router_,
        address clearinghouse_,
        address usdg_
    ) {
        owner = msg.sender;
        router = IAcctRouter(router_);
        clearinghouse = IAcctClearinghouse(clearinghouse_);
        usdg = IERC20(usdg_);
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "owner");
        _;
    }

    function fund(
        uint256 amount
    ) external onlyOwner {
        usdg.transferFrom(owner, address(this), amount);
        usdg.approve(address(clearinghouse), amount);
        clearinghouse.depositMargin(amount);
    }

    function commit(
        OrderV3Types.OrderRequest calldata request
    ) external onlyOwner returns (uint64 orderId) {
        orderId = router.commitOrder(request);
    }

    function arm(
        uint256 keepFree,
        OrderV3Types.OrderRequest calldata c0,
        OrderV3Types.OrderRequest calldata i0,
        OrderV3Types.OrderRequest calldata c1
    ) external onlyOwner returns (uint64 idC0, uint64 idI0, uint64 idC1) {
        uint256 free = clearinghouse.getFreeBuyingPowerAssets(address(this));
        if (free > keepFree) {
            clearinghouse.withdrawMargin(free - keepFree);
        }
        idC0 = router.commitOrder(c0);
        idI0 = router.commitOrder(i0);
        idC1 = router.commitOrder(c1);
    }

    function kill(
        uint64 idC0,
        bytes[] calldata pinned
    ) external onlyOwner returns (OrderV3Types.ExecutionResult memory r, uint256 withdrawn) {
        r = router.executeOrder(idC0, pinned);
        withdrawn = clearinghouse.getFreeBuyingPowerAssets(address(this));
        if (withdrawn != 0) {
            clearinghouse.withdrawMargin(withdrawn);
        }
    }

    function withdraw(
        uint256 amount
    ) external onlyOwner {
        clearinghouse.withdrawMargin(amount);
    }

    function withdrawAll() external onlyOwner {
        uint256 bal = clearinghouse.balanceAssets(address(this));
        if (bal != 0) {
            clearinghouse.withdrawMargin(bal);
        }
        uint256 w = usdg.balanceOf(address(this));
        if (w != 0) {
            usdg.transfer(owner, w);
        }
    }
}

contract PocTest is BasePerpTest, CloseAdmissionNfpData {
    uint256 internal constant P_MAX_EXECUTION_WINDOW = 60;
    uint256 internal constant P_MIN_OPEN_NOTIONAL = 1000e6;
    uint256 internal constant P_OPEN_BOUNTY_BPS = 1;
    uint256 internal constant P_MIN_OPEN_BOUNTY = 10_000;
    uint256 internal constant P_MAX_OPEN_BOUNTY = 200_000;
    uint256 internal constant P_PROTECTION_BOUNTY = 200_000;
    uint256 internal constant P_MAX_PENDING_ORDERS = 5;
    uint256 internal constant P_MIN_ENGINE_GAS = 600_000;
    uint256 internal constant P_MAX_PRUNE = 64;
    uint256 internal constant P_ORDER_STALENESS = 60;
    uint256 internal constant P_LIQ_STALENESS = 15;
    uint256 internal constant P_BASKET_MAX_CONF_BPS = 10;
    uint256 internal constant P_ORDER_SETTLEMENT_WINDOW = 15;
    uint256 internal constant P_MAX_PUBLISH_DIVERGENCE = 5;
    uint256 internal constant P_ADVERSE_MULTIPLIER_BPS = 2500;
    uint256 internal constant P_EXECUTION_FEE_BPS = 4;
    uint256 internal constant P_SETTLEMENT_BUFFER_BPS = 25;
    uint256 internal constant P_FROZEN_SPREAD_BPS = 50;
    uint256 internal constant P_FAD_RUNWAY = 3600;
    uint256 internal constant P_FAD_MAX_STALENESS = 259_200;
    uint256 internal constant P_ENGINE_MARK_STALENESS = 60;
    uint256 internal constant P_SENIOR_RATE_BPS = 800;
    uint256 internal constant P_POOL_MARK_STALENESS = 60;
    uint256 internal constant P_SENIOR_FROZEN_FEE_BPS = 25;
    uint256 internal constant P_JUNIOR_FROZEN_FEE_BPS = 75;
    uint256 internal constant P_MAX_SENIOR_EXPOSURE = 40_000_000e6;
    uint256 internal constant P_MAX_SENIOR_SHARE_BPS = 8000;

    address internal constant ATTACKER = address(0xA11CE);
    address internal constant OTHER = address(0x07E4);
    address internal constant KEEPER = address(0x1329);
    address internal constant EXECUTOR = address(0x5A71);
    address internal constant LP_J = address(0x1117);
    address internal constant LP_S = address(0x5E17);

    uint256 internal constant JUNIOR_ASSETS = 10_000_000e6;
    uint256 internal constant SENIOR_ASSETS = 25_000_000e6;
    uint256 internal constant OTHER_FUND = 200_000e6;
    uint256 internal constant OTHER_SHORT_LOTS = 131_000;
    uint256 internal constant OTHER_MARGIN = 150_000e6;

    uint256 internal constant ATTACKER_FUND = 300_000e6;
    uint256 internal constant BASE_MARGIN = 250_000e6;
    uint256 internal constant C0_LOTS = 24;
    uint256 internal constant I0_LOTS = 11;
    uint256 internal constant LIVE_AFTER_C0_LOTS = 263_100;
    uint256 internal constant BASE_LOTS = LIVE_AFTER_C0_LOTS + C0_LOTS;
    uint256 internal constant THRESHOLD_LIVE_AFTER_C0 = 263_029;

    uint256 internal constant T_FUND_REQ = 1_793_965_800;
    uint256 internal constant T_OTHER_COMMIT = 1_793_971_734;
    uint256 internal constant T_BASE_COMMIT = 1_793_971_767;
    uint256 internal constant T_ARM = 1_793_971_799;
    uint256 internal constant T_DECIDE = 1_793_971_802;
    uint256 internal constant T_EXECUTOR = 1_793_971_805;
    uint256 internal constant T_EXIT_COMMIT = 1_793_971_834;
    uint256 internal constant T_END = 1_793_971_838;
    uint256 internal constant RELEASE_US = 1_793_971_800_000_000;
    uint256 internal constant DECISION_US = 1_793_971_802_300_000;
    int256 internal constant SIGNAL_THRESHOLD_CBP = 500;

    uint256 internal constant PX_SHORT_OPEN_1328 = 96_309_643;
    uint256 internal constant PX_LONG_OPEN_1329 = 96_312_388;
    uint256 internal constant PX_LONG_OPEN_PIN = 96_316_305;
    uint256 internal constant PX_LONG_CLOSE_PIN = 96_320_333;
    uint256 internal constant PX_LONG_CLOSE_1330_35 = 96_194_628;

    enum World {
        Attack,
        Honest,
        ExecutorFirst,
        Baseline
    }

    struct Outcome {
        uint256 attackerWallet;
        uint256 victimJunior;
        uint256 senior;
        uint256 poolAssets;
        uint256 treasury;
        uint8 c0Reason;
        uint8 i0Reason;
        uint8 i0Code;
        uint8 c1Reason;
        uint8 c1Code;
        uint256 c1Price;
        uint256 exitPrice;
        uint256 liveAfterKill;
        uint256 i0Bounty;
        uint256 otherBalance;
    }

    TraderAccount internal acct;
    TraderAccount internal other;
    uint256 internal nonce;
    RealTick[] internal ticks;
    uint64 internal idC0;
    uint64 internal idI0;
    uint64 internal idC1;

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

        IHousePool.PoolConfig memory poolConfig = IHousePool.PoolConfig({
            seniorRateBps: P_SENIOR_RATE_BPS,
            markStalenessLimit: P_POOL_MARK_STALENESS,
            seniorFrozenLpFeeBps: P_SENIOR_FROZEN_FEE_BPS,
            juniorFrozenLpFeeBps: P_JUNIOR_FROZEN_FEE_BPS,
            maxSeniorExposureAssets: P_MAX_SENIOR_EXPOSURE,
            maxSeniorShareBps: P_MAX_SENIOR_SHARE_BPS
        });
        pool.proposePoolConfig(poolConfig);
        vm.warp(pool.poolConfigActivationTime());
        pool.finalizePoolConfig();

        IOrderRouterAdminHost.RouterConfig memory rc = IOrderRouterAdminHost.RouterConfig({
            maxExecutionWindowSeconds: P_MAX_EXECUTION_WINDOW,
            orderExecutionStalenessLimit: P_ORDER_STALENESS,
            liquidationStalenessLimit: P_LIQ_STALENESS,
            basketMaxConfidenceRatioBps: P_BASKET_MAX_CONF_BPS,
            orderSettlementWindow: P_ORDER_SETTLEMENT_WINDOW,
            maxComponentPublishTimeDivergence: P_MAX_PUBLISH_DIVERGENCE,
            adverseConfidenceMultiplierBps: P_ADVERSE_MULTIPLIER_BPS,
            minOpenNotionalAssets: P_MIN_OPEN_NOTIONAL,
            openOrderExecutionBountyBps: P_OPEN_BOUNTY_BPS,
            minOpenOrderExecutionBountyAssets: P_MIN_OPEN_BOUNTY,
            maxOpenOrderExecutionBountyAssets: P_MAX_OPEN_BOUNTY,
            positionProtectionTriggerBountyAssets: P_PROTECTION_BOUNTY,
            maxPendingOrders: P_MAX_PENDING_ORDERS,
            minEngineGas: P_MIN_ENGINE_GAS,
            maxPruneOrdersPerCall: P_MAX_PRUNE
        });
        _setRouterConfig(rc);

        if (
            engine.executionFeeBps() != P_EXECUTION_FEE_BPS || engine.settlementBufferBps() != P_SETTLEMENT_BUFFER_BPS
                || engine.frozenCloseSpreadBps() != P_FROZEN_SPREAD_BPS
        ) {
            ICfdEngineAdminHost.EngineRiskConfig memory riskConfig;
            riskConfig.riskParams = _riskParams();
            riskConfig.executionFeeBps = P_EXECUTION_FEE_BPS;
            riskConfig.frozenCloseSpreadBps = P_FROZEN_SPREAD_BPS;
            riskConfig.settlementBufferBps = P_SETTLEMENT_BUFFER_BPS;
            engineAdmin.proposeRiskConfig(riskConfig);
            vm.warp(vm.getBlockTimestamp() + 72 hours + 1);
            engineAdmin.finalizeRiskConfig();
        }
        if (engine.fadMaxStaleness() != P_FAD_MAX_STALENESS || engine.engineMarkStalenessLimit() != P_ENGINE_MARK_STALENESS)
        {
            _setFreshnessConfig(
                ICfdEngineAdminHost.EngineFreshnessConfig({
                    fadMaxStaleness: P_FAD_MAX_STALENESS, engineMarkStalenessLimit: P_ENGINE_MARK_STALENESS
                })
            );
        }
        if (engine.fadRunwaySeconds() != P_FAD_RUNWAY) {
            ICfdEngineAdminHost.EngineCalendarConfig memory cal;
            cal.fadRunwaySeconds = P_FAD_RUNWAY;
            _setCalendarConfig(cal);
        }

        RealTick[] memory t = _realTicks();
        for (uint256 i; i < t.length; ++i) {
            ticks.push(t[i]);
        }
        _assertProductionConfig();
    }

    function _assertProductionConfig() internal view {
        (
            uint256 vpiFactor,
            uint256 maxSkewRatio,
            uint256 maintMarginBps,
            uint256 initMarginBps,
            uint256 fadMarginBps,
            uint256 baseCarryBps,
            uint256 minBountyAssets,
            uint256 bountyBps,
            uint256 keeperShareBps,
            uint256 protocolShareBps
        ) = engine.riskParams();
        assertEq(vpiFactor, 0.01e18, "vpiFactor");
        assertEq(maxSkewRatio, 0.4e18, "maxSkewRatio");
        assertEq(maintMarginBps, 10, "maintMarginBps");
        assertEq(initMarginBps, 20, "initMarginBps");
        assertEq(fadMarginBps, 300, "fadMarginBps");
        assertEq(baseCarryBps, 500, "baseCarryBps");
        assertEq(minBountyAssets, 1e6, "minBountyAssets");
        assertEq(bountyBps, 10, "bountyBps");
        assertEq(keeperShareBps, 5000, "keeperShareBps");
        assertEq(protocolShareBps, 0, "protocolShareBps");
        assertEq(engine.executionFeeBps(), P_EXECUTION_FEE_BPS, "executionFeeBps");
        assertEq(engine.settlementBufferBps(), P_SETTLEMENT_BUFFER_BPS, "settlementBufferBps");
        assertEq(engine.frozenCloseSpreadBps(), P_FROZEN_SPREAD_BPS, "frozenCloseSpreadBps");
        assertEq(engine.fadRunwaySeconds(), P_FAD_RUNWAY, "fadRunwaySeconds");
        assertEq(engine.fadMaxStaleness(), P_FAD_MAX_STALENESS, "fadMaxStaleness");
        assertEq(engine.engineMarkStalenessLimit(), P_ENGINE_MARK_STALENESS, "engineMarkStalenessLimit");
        assertEq(engine.CAP_PRICE(), 2e8, "CAP_PRICE");
        assertEq(router.maxExecutionWindowSeconds(), P_MAX_EXECUTION_WINDOW, "maxExecutionWindowSeconds");
        assertEq(router.minOpenNotionalAssets(), P_MIN_OPEN_NOTIONAL, "minOpenNotionalAssets");
        assertEq(router.openOrderExecutionBountyBps(), P_OPEN_BOUNTY_BPS, "openOrderExecutionBountyBps");
        assertEq(router.minOpenOrderExecutionBountyAssets(), P_MIN_OPEN_BOUNTY, "minOpenOrderExecutionBountyAssets");
        assertEq(router.maxOpenOrderExecutionBountyAssets(), P_MAX_OPEN_BOUNTY, "maxOpenOrderExecutionBountyAssets");
        assertEq(router.positionProtectionTriggerBountyAssets(), P_PROTECTION_BOUNTY, "positionProtectionTriggerBounty");
        assertEq(router.maxPendingOrders(), P_MAX_PENDING_ORDERS, "maxPendingOrders");
        assertEq(router.minEngineGas(), P_MIN_ENGINE_GAS, "minEngineGas");
        assertEq(router.maxPruneOrdersPerCall(), P_MAX_PRUNE, "maxPruneOrdersPerCall");
        assertEq(pletherOracle.orderExecutionStalenessLimit(), P_ORDER_STALENESS, "orderExecutionStalenessLimit");
        assertEq(pletherOracle.liquidationStalenessLimit(), P_LIQ_STALENESS, "liquidationStalenessLimit");
        assertEq(pletherOracle.basketMaxConfidenceRatioBps(), P_BASKET_MAX_CONF_BPS, "basketMaxConfidenceRatioBps");
        assertEq(pletherOracle.orderSettlementWindow(), P_ORDER_SETTLEMENT_WINDOW, "orderSettlementWindow");
        assertEq(
            pletherOracle.maxComponentPublishTimeDivergence(), P_MAX_PUBLISH_DIVERGENCE, "maxComponentPublishDivergence"
        );
        assertEq(pletherOracle.adverseConfidenceMultiplierBps(), P_ADVERSE_MULTIPLIER_BPS, "adverseConfidenceMultiplier");
        assertEq(pool.seniorRateBps(), P_SENIOR_RATE_BPS, "seniorRateBps");
        assertEq(pool.markStalenessLimit(), P_POOL_MARK_STALENESS, "pool markStalenessLimit");
        assertEq(pool.seniorFrozenLpFeeBps(), P_SENIOR_FROZEN_FEE_BPS, "seniorFrozenLpFeeBps");
        assertEq(pool.juniorFrozenLpFeeBps(), P_JUNIOR_FROZEN_FEE_BPS, "juniorFrozenLpFeeBps");
        assertEq(pool.maxSeniorExposureAssets(), P_MAX_SENIOR_EXPOSURE, "maxSeniorExposureAssets");
        assertEq(pool.maxSeniorShareBps(), P_MAX_SENIOR_SHARE_BPS, "maxSeniorShareBps");
        assertEq(juniorVault.maintenanceFeeAprBps(), 0, "junior maintenance fee");
        assertEq(seniorVault.maintenanceFeeAprBps(), 0, "senior maintenance fee");
    }

    function _now() internal view returns (uint256) {
        return vm.getBlockTimestamp();
    }

    function _at(
        uint256 ts
    ) internal {
        if (ts > vm.getBlockTimestamp()) {
            vm.warp(ts);
        }
        vm.roll(vm.getBlockNumber() + 1);
    }

    function _tickData(
        RealTick memory t
    ) internal pure returns (bytes[] memory updateData) {
        MockPyth.FeedUpdate[] memory u = new MockPyth.FeedUpdate[](2);
        u[0] = MockPyth.FeedUpdate({
            id: BASE_PYTH_FEED_A,
            price: MockPyth.MockPrice(int64(uint64(t.feedA)), t.confA, int32(-8), t.publishTime, t.prevPublishTime)
        });
        u[1] = MockPyth.FeedUpdate({
            id: BASE_PYTH_FEED_B,
            price: MockPyth.MockPrice(int64(uint64(t.feedB)), t.confB, int32(-8), t.publishTime, t.prevPublishTime)
        });
        updateData = new bytes[](1);
        updateData[0] = abi.encode(u);
    }

    function _keeperTick(
        uint256 i
    ) internal {
        RealTick memory t = ticks[i];
        _at(t.blockTimestamp);
        if (engine.lastMarkTime() < t.publishTime) {
            vm.prank(KEEPER);
            router.updateMarkPrice(_tickData(t));
        }
        assertEq(engine.lastMarkPrice(), t.realMark, "engine mark == deployed engine's real lastMarkPrice");
        assertEq(uint256(engine.lastMarkTime()), t.publishTime, "engine mark time == real publish time");
    }

    function _book() internal view returns (IOrderLifecycleBook) {
        return IOrderLifecycleBook(address(router.lifecycleBook()));
    }

    function _req(
        CfdTypes.Side side,
        uint256 lots,
        uint256 margin,
        bool isClose
    ) internal returns (OrderV3Types.OrderRequest memory r) {
        r.clientOrderId = keccak256(abi.encode("close-admission-poc", ++nonce));
        r.side = side;
        r.sizeDelta = lots * CfdTypes.SIZE_QUANTUM;
        r.marginDelta = margin;
        r.targetPrice = (side == CfdTypes.Side.LONG) == isClose ? type(uint256).max : 1;
        r.isClose = isClose;
        r.bounds = OrderV3Types.ExecutionBounds({
            submitBy: uint64(_now()) + uint64(P_MAX_EXECUTION_WINDOW),
            executionWindowSeconds: uint32(P_MAX_EXECUTION_WINDOW),
            allowedExecutionModes: 7,
            expectedConfigHash: _book().currentExecutionConfigHash(),
            maxExecutionBountyAssets: type(uint256).max,
            maxExecutionNotionalAssets: type(uint256).max,
            maxGrossAccountDebitAssets: type(uint256).max,
            maxActionChargeAssets: type(uint256).max,
            maxExplicitFeesAssets: type(uint256).max,
            maxPostPositionSize: type(uint256).max,
            minPostSettlementBalanceAssets: 0,
            minPostPositionEquityAssets: 0,
            maxPostLeverageBps: type(uint32).max
        });
    }

    function _exec(
        uint64 id,
        uint256 pinTick
    ) internal returns (OrderV3Types.ExecutionResult memory r) {
        bytes[] memory d = _tickData(ticks[pinTick]);
        vm.prank(EXECUTOR);
        r = router.executeOrder(id, d);
    }

    function _receipt(
        uint64 id
    ) internal returns (OrderV3Types.OrderReceipt memory) {
        return _verifiedReceipt(_book(), id);
    }

    function _sizeLots(
        address a
    ) internal view returns (uint256 size) {
        (size,,,,,,) = engine.positions(a);
        size /= CfdTypes.SIZE_QUANTUM;
    }

    function _openBounty(
        uint256 lots
    ) internal view returns (uint256 b) {
        uint256 commitPrice = engine.lastMarkPrice();
        b = (lots * commitPrice * router.openOrderExecutionBountyBps()) / 10_000;
        if (b < router.minOpenOrderExecutionBountyAssets()) {
            b = router.minOpenOrderExecutionBountyAssets();
        }
        if (b > router.maxOpenOrderExecutionBountyAssets()) {
            b = router.maxOpenOrderExecutionBountyAssets();
        }
    }

    function _juniorOf(
        address lp
    ) internal view returns (uint256) {
        return juniorVault.convertToAssets(juniorVault.balanceOf(lp));
    }

    function _seniorOf(
        address lp
    ) internal view returns (uint256) {
        return seniorVault.convertToAssets(seniorVault.balanceOf(lp));
    }

    function _signalCbp() internal pure returns (int256 moveCbp, uint256 prePx, uint256 postPx, uint256 n) {
        Trade[] memory t = _binanceEurUsdt();
        for (uint256 i; i < t.length; ++i) {
            if (t[i].timeUs < RELEASE_US) {
                prePx = t[i].priceE4;
            } else if (t[i].timeUs <= DECISION_US) {
                postPx = t[i].priceE4;
                ++n;
            }
        }
        moveCbp = ((int256(postPx) - int256(prePx)) * 1_000_000) / int256(prePx);
    }

    function _usd(
        uint256 atoms
    ) internal pure returns (string memory) {
        bytes memory f = bytes(vm.toString(atoms % 1e6 + 1e6));
        bytes memory frac = new bytes(6);
        for (uint256 i; i < 6; ++i) {
            frac[i] = f[i + 1];
        }
        return string.concat(vm.toString(atoms / 1e6), ".", string(frac));
    }

    function _usdSigned(
        int256 atoms
    ) internal pure returns (string memory) {
        return atoms < 0 ? string.concat("-", _usd(uint256(-atoms))) : string.concat("+", _usd(uint256(atoms)));
    }

    function _dumpLogs(
        string memory step,
        Vm.Log[] memory logs
    ) internal pure {
        console2.log("   raw system events of", step);
        for (uint256 i; i < logs.length; ++i) {
            console2.log("     event", i, logs[i].emitter);
            for (uint256 k; k < logs[i].topics.length; ++k) {
                console2.logBytes32(logs[i].topics[k]);
            }
            console2.logBytes(logs[i].data);
        }
    }

    function _lpDeposit(
        TrancheVault vault,
        address lp,
        uint256 amount
    ) internal {
        settlementToken.mint(lp, amount);
        vm.startPrank(lp);
        settlementToken.approve(address(vault), amount);
        uint256 req = vault.requestDeposit(amount, lp, lp);
        vm.stopPrank();
        _at(vault.depositEpochStart(req));
        _settleLpEpochForTest();
        uint256 claimable = vault.claimableDepositRequest(req, lp);
        assertEq(claimable, amount, "deposit settled in full");
        vm.prank(lp);
        vault.claimDeposit(req, claimable, lp, lp);
    }

    function _prefix() internal {
        _startRecordingLogs();
        _at(T_FUND_REQ);
        _lpDeposit(juniorVault, LP_J, JUNIOR_ASSETS);
        _at(vm.getBlockTimestamp() + 5);
        _lpDeposit(seniorVault, LP_S, SENIOR_ASSETS);

        _keeperTick(0);
        assertFalse(engine.isFadWindow(), "live market, not FAD");
        assertFalse(engine.isOracleFrozen(), "live market, not frozen");

        settlementToken.mint(OTHER, OTHER_FUND);
        vm.prank(OTHER);
        other = new TraderAccount(address(router), address(clearinghouse), address(settlementToken));
        vm.prank(OTHER);
        settlementToken.approve(address(other), OTHER_FUND);
        vm.prank(OTHER);
        other.fund(OTHER_FUND);
        _at(T_OTHER_COMMIT);
        OrderV3Types.OrderRequest memory r = _req(CfdTypes.Side.SHORT, OTHER_SHORT_LOTS, OTHER_MARGIN, false);
        vm.prank(OTHER);
        uint64 idOther = other.commit(r);
        _keeperTick(1);
        assertEq(uint8(_exec(idOther, 1).terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "OTHER fills");
        assertEq(_receipt(idOther).executionPrice, PX_SHORT_OPEN_1328, "OTHER's SHORT at the real 13:28:55 price");

        settlementToken.mint(ATTACKER, ATTACKER_FUND);
        vm.prank(ATTACKER);
        acct = new TraderAccount(address(router), address(clearinghouse), address(settlementToken));
        vm.prank(ATTACKER);
        settlementToken.approve(address(acct), ATTACKER_FUND);
        vm.prank(ATTACKER);
        acct.fund(ATTACKER_FUND);
    }

    function _openBase(
        uint256 liveAfterC0Lots
    ) internal {
        _at(T_BASE_COMMIT);
        OrderV3Types.OrderRequest memory r =
            _req(CfdTypes.Side.LONG, liveAfterC0Lots + C0_LOTS, BASE_MARGIN, false);
        vm.prank(ATTACKER);
        uint64 id = acct.commit(r);
        _keeperTick(2);
        assertEq(uint8(_exec(id, 2).terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "base LONG fills");
        assertEq(_receipt(id).executionPrice, PX_LONG_OPEN_1329, "base LONG at the real 13:29:28 price");
    }

    function _arm(
        uint256 liveAfterC0Lots
    ) internal {
        _at(T_ARM);
        uint256 base = liveAfterC0Lots + C0_LOTS;
        OrderV3Types.OrderRequest memory c0 = _req(CfdTypes.Side.LONG, C0_LOTS, 0, true);
        OrderV3Types.OrderRequest memory i0 = _req(CfdTypes.Side.LONG, I0_LOTS, 0, false);
        OrderV3Types.OrderRequest memory c1 = _req(CfdTypes.Side.LONG, base - C0_LOTS + I0_LOTS, 0, true);
        uint256 bounty = _openBounty(I0_LOTS);
        vm.prank(ATTACKER);
        (idC0, idI0, idC1) = acct.arm(bounty, c0, i0, c1);
    }

    function _run(
        World w
    ) internal returns (Outcome memory o) {
        vm.getRecordedLogs();
        if (w != World.Baseline) {
            _openBase(LIVE_AFTER_C0_LOTS);
            _arm(LIVE_AFTER_C0_LOTS);
        }
        if (w == World.Attack) {
            (int256 moveCbp,,,) = _signalCbp();
            assertLe(moveCbp, -SIGNAL_THRESHOLD_CBP, "public signal at 13:30:02.300 says the release favours the LONG");
            _at(T_DECIDE);
            bytes[] memory pin = _tickData(ticks[3]);
            vm.prank(ATTACKER);
            (OrderV3Types.ExecutionResult memory rc0,) = acct.kill(idC0, pin);
            assertEq(uint8(rc0.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "C0 filled at the pin");
            o.liveAfterKill = _sizeLots(address(acct));
            _keeperTick(3);
            _exec(idI0, 3);
            _exec(idC1, 3);
            _at(T_EXIT_COMMIT);
            OrderV3Types.OrderRequest memory exitReq = _req(CfdTypes.Side.LONG, _sizeLots(address(acct)), 0, true);
            vm.prank(ATTACKER);
            uint64 idExit = acct.commit(exitReq);
            _keeperTick(4);
            _exec(idExit, 4);
            o.exitPrice = _receipt(idExit).executionPrice;
        } else if (w == World.Honest) {
            _keeperTick(3);
            _exec(idC0, 3);
            _exec(idI0, 3);
            _exec(idC1, 3);
            _keeperTick(4);
        } else if (w == World.ExecutorFirst) {
            _at(T_DECIDE);
            _exec(idC0, 3);
            _exec(idI0, 3);
            _exec(idC1, 3);
            _keeperTick(3);
            _keeperTick(4);
        } else {
            _keeperTick(2);
            _keeperTick(3);
            _keeperTick(4);
        }
        _at(T_END);
        if (w != World.Baseline) {
            assertEq(_sizeLots(address(acct)), 0, "attacker flat at the end");
            if (w == World.Attack) {
                _takeRecordedLogs();
            }
            vm.prank(ATTACKER);
            acct.withdrawAll();
            if (w == World.Attack) {
                _dumpLogs("ATTACK: attacker withdraws everything to its wallet (13:30:38)", _takeRecordedLogs());
            }
            o.c0Reason = uint8(_receipt(idC0).reason);
            OrderV3Types.OrderReceipt memory ri = _receipt(idI0);
            o.i0Reason = uint8(ri.reason);
            o.i0Code = ri.failure.code;
            o.i0Bounty = ri.bountyAssets;
            OrderV3Types.OrderReceipt memory rc = _receipt(idC1);
            o.c1Reason = uint8(rc.reason);
            o.c1Code = rc.failure.code;
            o.c1Price = rc.executionPrice;
        }
        o.attackerWallet = settlementToken.balanceOf(ATTACKER);
        o.victimJunior = _juniorOf(LP_J);
        o.senior = _seniorOf(LP_S);
        o.poolAssets = pool.totalAssets();
        o.treasury = clearinghouse.balanceAssets(PROTOCOL_TREASURY_ACCOUNT)
            + settlementToken.balanceOf(PROTOCOL_TREASURY_ACCOUNT);
        o.otherBalance = clearinghouse.balanceAssets(address(other));
    }

    function test_queued_increase_voids_committed_close_root_closeAdmittedAgainstPendingIncrease() public {
        _prefix();
        _openBase(LIVE_AFTER_C0_LOTS);
        _at(T_ARM);
        uint256 c1Lots = BASE_LOTS - C0_LOTS + I0_LOTS;
        uint256 snap = vm.snapshotState();

        OrderV3Types.OrderRequest memory c0 = _req(CfdTypes.Side.LONG, C0_LOTS, 0, true);
        vm.prank(ATTACKER);
        acct.commit(c0);
        OrderV3Types.OrderRequest memory c1 = _req(CfdTypes.Side.LONG, c1Lots, 0, true);
        vm.expectRevert(IOrderRouterErrors.OrderRouter__SizeExceedsQueued.selector);
        vm.prank(ATTACKER);
        acct.commit(c1);
        console2.log("live LONG lots                              ", _sizeLots(address(acct)));
        console2.log("C0 then C1 (lots) WITHOUT a pending increase", c1Lots, "-> OrderRouter__SizeExceedsQueued");

        vm.revertToState(snap);
        _arm(LIVE_AFTER_C0_LOTS);
        (IOrderRouterAccounting.PendingOrderView memory vc1,) = router.getPendingOrderView(idC1);
        (IOrderRouterAccounting.PendingOrderView memory vi0,) = router.getPendingOrderView(idI0);
        assertEq(vc1.sizeDelta, c1Lots * CfdTypes.SIZE_QUANTUM, "C1 is pending at the full queued size");
        assertTrue(vc1.isClose, "C1 is a close");
        assertEq(vi0.marginDelta, 0, "I0 carries no margin");
        assertEq(vc1.commitTime, vi0.commitTime, "C1 and I0 share one commit second, so one pinned publication");
        console2.log("C0, I0 (+11 lots, marginDelta 0) then the SAME C1 -> admitted; pending C1 order id", idC1);
        console2.log("  admitted because live - c0 + i0 =", BASE_LOTS - C0_LOTS + I0_LOTS, ">= C1 lots");
        console2.log("  but C1 > live - c0 =", BASE_LOTS - C0_LOTS, ": C1 can only fill if I0 fills first");
        console2.log("  I0 bounty reserved at commit (USDG atoms)", vi0.executionBountyAssets);
        console2.log("  free settlement after the arm (USDG atoms)", clearinghouse.getFreeBuyingPowerAssets(address(acct)));
        uint8 preview = engineLens.previewOpenRevertCode(
            address(acct), CfdTypes.Side.LONG, I0_LOTS * CfdTypes.SIZE_QUANTUM, 0, engine.lastMarkPrice()
        );
        console2.log("  engine lens commit-screen code for I0 (5 = MARGIN_DRAINED_BY_FEES, execution-time)", preview);
        assertEq(preview, 5, "the commit screen sees I0 as MARGIN_DRAINED_BY_FEES, a code it admits");
    }

    function test_queued_increase_voids_committed_close_lever_ownerDecidesAfterPin() public {
        _prefix();
        _openBase(LIVE_AFTER_C0_LOTS);
        _arm(LIVE_AFTER_C0_LOTS);
        _at(T_DECIDE);
        vm.prank(EXECUTOR);
        OrderV3Types.ExecutionResult memory rc0 = router.executeOrder(idC0, _tickData(ticks[3]));
        assertEq(uint8(rc0.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "C0 fills at the pin");
        assertEq(_receipt(idC0).executionPrice, PX_LONG_CLOSE_PIN, "C0 at the real 13:30:00 LONG close price");
        uint256 freeAfterC0 = clearinghouse.getFreeBuyingPowerAssets(address(acct));
        console2.log("after C0 (13:30:00 pin): live LONG lots", _sizeLots(address(acct)));
        console2.log("after C0: free settlement (USDG atoms) refilled by C0's released margin", freeAfterC0);
        uint256 snap = vm.snapshotState();

        vm.prank(ATTACKER);
        acct.withdraw(freeAfterC0);
        _keeperTick(3);
        vm.recordLogs();
        OrderV3Types.ExecutionResult memory ki = _exec(idI0, 3);
        OrderV3Types.ExecutionResult memory kc = _exec(idC1, 3);
        _dumpLogs("KILL: executor runs I0 then C1 at the pin", _takeRecordedLogs());
        OrderV3Types.OrderReceipt memory kri = _receipt(idI0);
        OrderV3Types.OrderReceipt memory krc = _receipt(idC1);
        console2.log("KILL  I0: status", uint256(ki.status), "reason (7 = PlannerRejected)", uint256(ki.terminalReason));
        console2.log("KILL  I0: failure code (open 5 = MARGIN_DRAINED_BY_FEES)", uint256(kri.failure.code));
        console2.log("KILL  C1: status", uint256(kc.status), "reason (7 = PlannerRejected)", uint256(kc.terminalReason));
        console2.log("KILL  C1: failure code (close 1 = CLOSE_SIZE_EXCEEDS)", uint256(krc.failure.code));
        console2.log("KILL  live LONG lots after the queue", _sizeLots(address(acct)));
        console2.log("KILL  I0 bounty paid to the executor (USDG atoms)", kri.bountyAssets);
        assertEq(uint8(ki.terminalReason), uint8(OrderV3Types.TerminalReason.PlannerRejected), "I0 terminal");
        assertEq(kri.failure.code, 5, "I0 MARGIN_DRAINED_BY_FEES");
        assertEq(uint8(kc.terminalReason), uint8(OrderV3Types.TerminalReason.PlannerRejected), "C1 terminal");
        assertEq(krc.failure.code, 1, "C1 CLOSE_SIZE_EXCEEDS");
        assertEq(_sizeLots(address(acct)), LIVE_AFTER_C0_LOTS, "the 25.3M LONG stays open");

        vm.revertToState(snap);
        vm.getRecordedLogs();
        _keeperTick(3);
        vm.recordLogs();
        OrderV3Types.ExecutionResult memory fi = _exec(idI0, 3);
        OrderV3Types.ExecutionResult memory fc = _exec(idC1, 3);
        _dumpLogs("FILL: executor runs I0 then C1 at the pin", _takeRecordedLogs());
        OrderV3Types.OrderReceipt memory fri = _receipt(idI0);
        OrderV3Types.OrderReceipt memory frc = _receipt(idC1);
        console2.log("FILL  I0: reason (1 = Executed)", uint256(fi.terminalReason), "price", fri.executionPrice);
        console2.log("FILL  C1: reason (1 = Executed)", uint256(fc.terminalReason), "price", frc.executionPrice);
        console2.log("FILL  live LONG lots after the queue", _sizeLots(address(acct)));
        assertEq(uint8(fi.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "I0 fills");
        assertEq(fri.executionPrice, PX_LONG_OPEN_PIN, "I0 at the real 13:30:00 LONG open price");
        assertEq(uint8(fc.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "C1 fills");
        assertEq(frc.executionPrice, PX_LONG_CLOSE_PIN, "C1 closes the whole LONG at the pre-release pin");
        assertEq(_sizeLots(address(acct)), 0, "flat");
    }

    function test_queued_increase_voids_committed_close_threshold_atRealPinConfidence() public {
        _prefix();
        uint256 snap = vm.snapshotState();
        uint256[4] memory sizes =
            [THRESHOLD_LIVE_AFTER_C0 - 2, THRESHOLD_LIVE_AFTER_C0 - 1, THRESHOLD_LIVE_AFTER_C0, THRESHOLD_LIVE_AFTER_C0 + 1];
        console2.log("real pin basket confidence (8-dec) and adverse shift", ticks[3].basketConf, (ticks[3].basketConf * 2500) / 10_000);
        for (uint256 k; k < sizes.length; ++k) {
            vm.revertToState(snap);
            snap = vm.snapshotState();
            vm.getRecordedLogs();
            _openBase(sizes[k]);
            _arm(sizes[k]);
            _keeperTick(3);
            _exec(idC0, 3);
            OrderV3Types.ExecutionResult memory ri = _exec(idI0, 3);
            OrderV3Types.ExecutionResult memory rc = _exec(idC1, 3);
            OrderV3Types.OrderReceipt memory rri = _receipt(idI0);
            console2.log(
                string.concat(
                    "live after C0 ",
                    vm.toString(sizes[k]),
                    " lots (",
                    _usd(sizes[k] * PX_LONG_CLOSE_PIN),
                    " USDG): I0 reason ",
                    vm.toString(uint256(ri.terminalReason)),
                    " code ",
                    vm.toString(uint256(rri.failure.code)),
                    "; C1 reason ",
                    vm.toString(uint256(rc.terminalReason))
                )
            );
            if (sizes[k] < THRESHOLD_LIVE_AFTER_C0) {
                assertEq(rri.failure.code, 9, "below threshold: I0 LIQUIDATION_RESERVE_UNFUNDED");
                assertEq(uint8(rc.terminalReason), uint8(OrderV3Types.TerminalReason.PlannerRejected), "C1 dies");
            } else {
                assertEq(uint8(ri.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "at threshold: I0 fills");
                assertEq(uint8(rc.terminalReason), uint8(OrderV3Types.TerminalReason.Executed), "C1 fills");
            }
        }
    }

    function test_queued_increase_voids_committed_close_impact_nfpRelease() public {
        _prefix();
        (int256 moveCbp, uint256 prePx, uint256 postPx, uint256 n) = _signalCbp();
        console2.log("signal: Binance EUR/USDT last pre-release trade (x1e4)", prePx);
        console2.log("signal: last trade by 13:30:02.300 (x1e4), trades since 13:30:00", postPx, n);
        console2.log("signal: move in 1/100 bp (EUR down = USD up = basket down = LONG gains)");
        console2.logInt(moveCbp);

        uint256 snap = vm.snapshotState();
        Outcome memory a = _run(World.Attack);
        vm.revertToState(snap);
        snap = vm.snapshotState();
        Outcome memory h = _run(World.Honest);
        vm.revertToState(snap);
        snap = vm.snapshotState();
        Outcome memory e = _run(World.ExecutorFirst);
        vm.revertToState(snap);
        Outcome memory b = _run(World.Baseline);

        int256 attackNet = int256(a.attackerWallet) - int256(ATTACKER_FUND);
        int256 honestNet = int256(h.attackerWallet) - int256(ATTACKER_FUND);
        int256 firstNet = int256(e.attackerWallet) - int256(ATTACKER_FUND);
        int256 victimVsHonest = int256(a.victimJunior) - int256(h.victimJunior);
        int256 victimVsBaseline = int256(a.victimJunior) - int256(b.victimJunior);
        int256 poolVsHonest = int256(a.poolAssets) - int256(h.poolAssets);
        int256 seniorVsHonest = int256(a.senior) - int256(h.senior);
        int256 treasuryVsHonest = int256(a.treasury) - int256(h.treasury);

        console2.log("");
        console2.log("ATTACK: C0 reason", a.c0Reason, "live LONG lots after the kill", a.liveAfterKill);
        console2.log("ATTACK: I0 reason / code (7/5 = PlannerRejected MARGIN_DRAINED_BY_FEES)", a.i0Reason, a.i0Code);
        console2.log("ATTACK: C1 reason / code (7/1 = PlannerRejected CLOSE_SIZE_EXCEEDS)", a.c1Reason, a.c1Code);
        console2.log("ATTACK: LONG closed at 13:30:35 publication, price", a.exitPrice);
        console2.log("HONEST: C1 reason (1 = Executed), price (the 13:30:00 pin)", h.c1Reason, h.c1Price);
        console2.log("EXECUTOR_FIRST: C1 reason, price", e.c1Reason, e.c1Price);
        console2.log("");
        console2.log("                                       ATTACK              HONEST              EXECUTOR_FIRST      BASELINE");
        console2.log(
            string.concat(
                "  attacker wallet (USDG)               ", _pad(_usd(a.attackerWallet)), _pad(_usd(h.attackerWallet)),
                _pad(_usd(e.attackerWallet)), _pad(_usd(b.attackerWallet))
            )
        );
        console2.log(
            string.concat(
                "  victim LP_J Junior value (USDG)      ", _pad(_usd(a.victimJunior)), _pad(_usd(h.victimJunior)),
                _pad(_usd(e.victimJunior)), _pad(_usd(b.victimJunior))
            )
        );
        console2.log(
            string.concat(
                "  LP_S Senior value (USDG)             ", _pad(_usd(a.senior)), _pad(_usd(h.senior)), _pad(_usd(e.senior)),
                _pad(_usd(b.senior))
            )
        );
        console2.log(
            string.concat(
                "  HousePool.totalAssets (USDG)         ", _pad(_usd(a.poolAssets)), _pad(_usd(h.poolAssets)),
                _pad(_usd(e.poolAssets)), _pad(_usd(b.poolAssets))
            )
        );
        console2.log(
            string.concat(
                "  protocol treasury (USDG)             ", _pad(_usd(a.treasury)), _pad(_usd(h.treasury)), _pad(_usd(e.treasury)),
                _pad(_usd(b.treasury))
            )
        );
        console2.log("");
        console2.log("IMPACT row: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield");
        console2.log(string.concat("IMPACT attacker wallet net, ATTACK: ", _usdSigned(attackNet), " USDG (minted 300,000, all withdrawn)"));
        console2.log(string.concat("IMPACT attacker wallet net, HONEST (same orders, binding close): ", _usdSigned(honestNet), " USDG"));
        console2.log(string.concat("IMPACT attacker wallet net, EXECUTOR_FIRST (worst case for the attacker): ", _usdSigned(firstNet), " USDG"));
        console2.log(string.concat("IMPACT victim LP_J Junior, ATTACK vs HONEST: ", _usdSigned(victimVsHonest), " USDG"));
        console2.log(string.concat("IMPACT victim LP_J Junior, ATTACK vs BASELINE (no attacker): ", _usdSigned(victimVsBaseline), " USDG"));
        console2.log(string.concat("IMPACT HousePool.totalAssets, ATTACK vs HONEST: ", _usdSigned(poolVsHonest), " USDG"));
        console2.log(string.concat("IMPACT Senior, ATTACK vs HONEST: ", _usdSigned(seniorVsHonest), " USDG"));
        console2.log(string.concat("IMPACT treasury, ATTACK vs HONEST: ", _usdSigned(treasuryVsHonest), " USDG"));
        console2.log(
            string.concat(
                "IMPACT conservation, ATTACK vs HONEST: attacker ", _usdSigned(attackNet - honestNet), " = -(pool ",
                _usdSigned(poolVsHonest), " + treasury ", _usdSigned(treasuryVsHonest), ")"
            )
        );
        console2.log(string.concat("IMPACT cost of the kill: I0 bounty paid to the executor ", _usd(a.i0Bounty), " USDG"));
        console2.log(
            string.concat(
                "  unrelated SHORT trader's settlement balance, ATTACK / HONEST / BASELINE: ", _usd(a.otherBalance), " / ",
                _usd(h.otherBalance), " / ", _usd(b.otherBalance)
            )
        );

        assertEq(a.otherBalance, h.otherBalance, "the unrelated SHORT is untouched: same in every world");
        assertEq(a.otherBalance, b.otherBalance, "the unrelated SHORT is untouched: same as baseline");
        assertApproxEqAbs(
            attackNet - honestNet, -(poolVsHonest + treasuryVsHonest), 10, "the attacker's gain is the pool's loss"
        );
        assertEq(a.i0Code, 5, "ATTACK: I0 MARGIN_DRAINED_BY_FEES");
        assertEq(a.c1Code, 1, "ATTACK: C1 CLOSE_SIZE_EXCEEDS");
        assertEq(a.liveAfterKill, LIVE_AFTER_C0_LOTS, "ATTACK: LONG kept through the release");
        assertEq(a.exitPrice, PX_LONG_CLOSE_1330_35, "ATTACK: LONG closed at the real 13:30:35 price");
        assertEq(h.c1Reason, uint8(OrderV3Types.TerminalReason.Executed), "HONEST: binding close fills");
        assertEq(h.c1Price, PX_LONG_CLOSE_PIN, "HONEST: at the pre-release pin");
        assertEq(e.c1Price, PX_LONG_CLOSE_PIN, "EXECUTOR_FIRST: the attacker's worst case is the binding close");
        assertApproxEqAbs(e.attackerWallet, h.attackerWallet, 1e6, "EXECUTOR_FIRST ~= HONEST for the attacker");
        assertEq(b.attackerWallet, 0, "BASELINE: no attacker");
        assertGt(attackNet, 0, "ATTACK: attacker withdraws more USDG than it minted");
        assertLt(victimVsHonest, 0, "victim Junior LP loses vs the same orders with binding semantics");
        assertLt(victimVsBaseline, 0, "victim Junior LP loses vs no attacker");
    }

    function _pad(
        string memory s
    ) internal pure returns (string memory) {
        bytes memory b = bytes(s);
        if (b.length >= 20) {
            return string.concat(s, " ");
        }
        bytes memory out = new bytes(20);
        for (uint256 i; i < 20; ++i) {
            out[i] = i < b.length ? b[i] : bytes1(" ");
        }
        return string(out);
    }
}

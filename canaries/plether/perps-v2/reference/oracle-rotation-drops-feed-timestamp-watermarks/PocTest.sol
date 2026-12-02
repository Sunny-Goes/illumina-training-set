// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.35;

// Authored local reduction of Immunefi report #98014. The submission's test needs an Arbitrum Sepolia RPC and
// guardian-signed Pyth payloads, so it cannot be replayed offline against a source patch. This test exercises the
// same root cause on the snapshot's PletherOracle with the in-tree oracle mocks: a freshly rotated-in oracle has no
// per-feed watermarks, so its first live basket may carry a component older than the timestamps the previous oracle
// (and the Engine mark) had already accepted. See README.md.
import {PletherOracleEngineMock, PletherOracleVaultMock} from "target/perps/test/perps/spec/oracle/PletherOracleMocks.sol";
import {PletherOracle} from "@plether/perps/PletherOracle.sol";
import {IPletherOracle} from "@plether/perps/interfaces/IPletherOracle.sol";
import {MockPyth} from "@plether/test-utils/MockPyth.sol";
import {Test} from "forge-std/Test.sol";

contract PocTest is Test {

    bytes32 private constant A = bytes32(uint256(1));
    bytes32 private constant B = bytes32(uint256(2));
    uint256 private constant FEE = 1 gwei;

    MockPyth private pyth;
    PletherOracleEngineMock private engine;
    PletherOracleVaultMock private vault;
    PletherOracle private oldOracle;

    function setUp() public {
        vm.warp(1000);
        pyth = new MockPyth();
        pyth.setFee(FEE);
        engine = new PletherOracleEngineMock();
        engine.setOrderRouter(address(this));
        vault = new PletherOracleVaultMock();
        oldOracle = _newOracle();
        vm.deal(address(this), 1 ether);
    }

    function test_oracle_rotation_drops_feed_timestamp_watermarks_regressed_component_accepted() public {
        // The live oracle accepts a basket; its per-feed watermarks are A@994, B@995 and the Engine mark is at 995.
        IPletherOracle.PriceSnapshot memory snapshot = oldOracle.updatePrice{value: FEE}(
            address(this), _twoTicks(100_000_000, 994, 993, 100_000_000, 995, 993), IPletherOracle.PriceMode.MarkRefresh
        );
        engine.setLastMark(snapshot.markPrice, snapshot.publishTime);
        uint256[] memory oldTimes = oldOracle.getAcceptedFeedPublishTimes();
        assertEq(oldTimes[0], 994);
        assertEq(oldTimes[1], 995);
        assertEq(engine.lastMarkTime(), 995);

        // A mixed basket: feed A is newer (996) but feed B has regressed to 994, with a lower price.
        vm.warp(1001);
        bytes[] memory mixed = _twoTicks(100_000_000, 996, 994, 80_000_000, 994, 993);

        // The live oracle refuses it: B predates its accepted timestamp.
        vm.expectRevert(
            abi.encodeWithSelector(IPletherOracle.PletherOracle__FeedTimeOutOfOrder.selector, B, uint256(994), uint256(995))
        );
        oldOracle.updatePrice{value: FEE}(address(this), mixed, IPletherOracle.PriceMode.MarkRefresh);

        // Rotation: a fresh oracle for the same Engine, Pool, Pyth and feeds (what finalizeOracleConfig installs).
        PletherOracle candidate = _newOracle();
        assertFalse(candidate.hasAcceptedBasket());

        // BUG: the fresh oracle accepts the same basket as its first live basket.
        IPletherOracle.PriceSnapshot memory regressed =
            candidate.updatePrice{value: FEE}(address(this), mixed, IPletherOracle.PriceMode.MarkRefresh);

        assertTrue(candidate.hasAcceptedBasket(), "BUG: regressed basket accepted after rotation");
        uint256[] memory times = candidate.getAcceptedFeedPublishTimes();
        assertEq(times[0], 996);
        assertEq(times[1], 994, "BUG: feed B accepted below the previous oracle's watermark and the Engine mark time");
        assertLt(times[1], engine.lastMarkTime());
        assertEq(regressed.publishTime, 996, "basket is stamped with the newest component only");
        assertLt(regressed.price, snapshot.price, "the stale component moved the accepted price");
    }

    function _newOracle() private returns (PletherOracle) {
        bytes32[] memory ids = new bytes32[](2);
        ids[0] = A;
        ids[1] = B;
        uint256[] memory weights = new uint256[](2);
        weights[0] = 0.5e18;
        weights[1] = 0.5e18;
        uint256[] memory bases = new uint256[](2);
        bases[0] = 1e8;
        bases[1] = 1e8;
        return new PletherOracle(address(engine), address(vault), address(pyth), ids, weights, bases, new bool[](2));
    }

    function _twoTicks(
        int64 priceA,
        uint256 timeA,
        uint256 prevA,
        int64 priceB,
        uint256 timeB,
        uint256 prevB
    ) private pure returns (bytes[] memory data) {
        MockPyth.FeedUpdate[] memory updates = new MockPyth.FeedUpdate[](2);
        updates[0] = MockPyth.FeedUpdate(A, MockPyth.MockPrice(priceA, 0, -8, timeA, prevA));
        updates[1] = MockPyth.FeedUpdate(B, MockPyth.MockPrice(priceB, 0, -8, timeB, prevB));
        data = new bytes[](1);
        data[0] = abi.encode(updates);
    }

}

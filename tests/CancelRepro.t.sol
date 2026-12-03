// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test, console} from "forge-std/Test.sol";
import {PrecompileLib} from "../../src/PrecompileLib.sol";
import {HLConstants} from "../../src/common/HLConstants.sol";
import {CoreWriterLib} from "../../src/CoreWriterLib.sol";
import {HyperCore} from "../simulation/HyperCore.sol";
import {CoreSimulatorLib} from "../simulation/CoreSimulatorLib.sol";

contract Trader {
    function gtc(uint32 asset, bool isBuy, uint64 px, uint64 sz, uint128 cloid) external {
        CoreWriterLib.placeLimitOrder(asset, isBuy, px, sz, false, HLConstants.LIMIT_ORDER_TIF_GTC, cloid);
    }
    function cancelCloid(uint32 asset, uint128 cloid) external { CoreWriterLib.cancelOrderByCloid(asset, cloid); }
    function cancelOid(uint32 asset, uint64 oid) external { CoreWriterLib.cancelOrderByOrderId(asset, oid); }
}

contract CancelRepro is Test {
    HyperCore hc;
    Trader t;
    uint32 constant MKT = 107;
    uint32 constant ASSET = 10000 + 107;
    uint64 limitPx;

    function setUp() public {
        hc = CoreSimulatorLib.init();
        hc.setUseRealL1Read(false);
        t = new Trader();
        CoreSimulatorLib.forceAccountActivation(address(t));
        CoreSimulatorLib.forceSpotBalance(address(t), 0, 1e18);
        CoreSimulatorLib.forceSpotBalance(address(t), 150, 1e18);
        CoreSimulatorLib.setSpotPx(MKT, 40e6);
        limitPx = uint64(PrecompileLib.normalizedSpotPx(MKT)) / 2;
    }

    function _base() internal view returns (uint64) { return PrecompileLib.spotBalance(address(t), 150).total; }

    function _rest(uint128 cloid) internal {
        t.gtc(ASSET, true, limitPx, 1e8, cloid);
        CoreSimulatorLib.nextBlock();
        assertEq(_base(), 1e18, "order must be resting, not filled");
    }
    function _makeMarketable() internal {
        CoreSimulatorLib.setSpotPx(MKT, limitPx / 100);
        CoreSimulatorLib.nextBlock();
    }

    // CONTROL: supported action. Resting spot order fills when price crosses.
    function test_control_restingOrderFills() public {
        _rest(777);
        _makeMarketable();
        console.log("control: base after cross =", _base());
        assertGt(_base(), 1e18, "control: resting order should fill");
    }

    // Cancel by cloid, with revertOnFailure on, then cross price.
    function test_cancelByCloid_hasNoEffect() public {
        CoreSimulatorLib.setRevertOnFailure(true);
        _rest(777);
        t.cancelCloid(ASSET, 777);
        CoreSimulatorLib.nextBlock(); // would revert here if cancel were treated as failure
        _makeMarketable();
        console.log("cancel-by-cloid: base after cross =", _base());
        assertGt(_base(), 1e18, "cancelled-by-cloid order STILL filled");
    }

    function test_cancelByOid_hasNoEffect() public {
        CoreSimulatorLib.setRevertOnFailure(true);
        _rest(777);
        t.cancelOid(ASSET, 1);
        CoreSimulatorLib.nextBlock();
        _makeMarketable();
        console.log("cancel-by-oid: base after cross =", _base());
        assertGt(_base(), 1e18, "cancelled-by-oid order STILL filled");
    }

    // Does the simulator report the cancel as a failed action? expectRevert=true demands >=1 failure.
    function test_cancel_reportedAsSuccess() public {
        _rest(777);
        t.cancelCloid(ASSET, 777);
        vm.expectRevert(bytes("Expected revert, but action succeeded"));
        this.nextBlockExpectRevert();
    }
    function nextBlockExpectRevert() external { CoreSimulatorLib.nextBlock(true); }
}

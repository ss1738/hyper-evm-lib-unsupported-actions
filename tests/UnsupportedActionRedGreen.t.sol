// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
// Compile-agnostic: uses only low-level calls so the SAME file compiles on the unmodified baseline and on the
// prototype. Evidence only; not part of the proposed upstream diff.
import {Test} from "forge-std/Test.sol";
import {HLConstants} from "../../src/common/HLConstants.sol";
import {CoreWriterLib} from "../../src/CoreWriterLib.sol";
import {HyperCore} from "../simulation/HyperCore.sol";
import {CoreSimulatorLib} from "../simulation/CoreSimulatorLib.sol";

contract CancelSender {
    function cancelByCloid(uint32 asset, uint128 cloid) external { CoreWriterLib.cancelOrderByCloid(asset, cloid); }
}

contract UnsupportedActionRedGreen is Test {
    address constant WRITER = 0x3333333333333333333333333333333333333333;
    CancelSender s;

    function setUp() public {
        HyperCore hc = CoreSimulatorLib.init();
        hc.setUseRealL1Read(false);
        s = new CancelSender();
        CoreSimulatorLib.forceAccountActivation(address(s));
    }

    function test_strictModeSetterExists() public {
        (bool ok,) = WRITER.call(abi.encodeWithSignature("setStrictUnsupportedActions(bool)", true));
        assertTrue(ok, "strict-mode setter not present on CoreWriterSim");
    }

    // Behavioural assertion, independent of the setter result: on the baseline the cancel is accepted.
    function test_strictCancelRevertsAtSendWithKind() public {
        WRITER.call(abi.encodeWithSignature("setStrictUnsupportedActions(bool)", true));
        (bool sent, bytes memory ret) = address(s).call(abi.encodeCall(CancelSender.cancelByCloid, (10107, 777)));
        assertFalse(sent, "cancel was accepted in strict mode");
        assertEq(bytes4(ret), bytes4(keccak256("ActionNotSimulated(uint24)")), "wrong or missing error");
        assertEq(abi.decode(_tail(ret), (uint24)), uint24(11), "error does not identify action 11");
    }

    function test_legacyCancelStillAccepted() public {
        (bool sent,) = address(s).call(abi.encodeCall(CancelSender.cancelByCloid, (10107, 777)));
        assertTrue(sent, "legacy (default) mode must still accept the cancel");
    }

    function _tail(bytes memory b) internal pure returns (bytes memory out) {
        out = new bytes(b.length - 4);
        for (uint256 i = 4; i < b.length; i++) out[i - 4] = b[i];
    }
}

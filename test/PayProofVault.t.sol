// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {PayProofVault} from "../src/PayProofVault.sol";
import {MockUSD8} from "../src/MockUSD8.sol";

contract PayProofVaultTest is Test {
    MockUSD8 internal token;
    PayProofVault internal vault;

    address internal owner = makeAddr("owner");
    address internal agent = makeAddr("agent");
    address internal payee = makeAddr("payee");
    address internal stranger = makeAddr("stranger");

    uint256 internal constant PER_PAYMENT_CAP = 10_000_000; // 10 tUSD8
    uint256 internal constant DAILY_CAP = 25_000_000; // 25 tUSD8
    uint256 internal constant VAULT_FUNDS = 100_000_000; // 100 tUSD8

    bytes32 internal invoice1 = keccak256("INV-2026-001");
    bytes32 internal invoice2 = keccak256("INV-2026-002");
    bytes32 internal evidence1 = sha256("bundle-1");
    bytes32 internal evidence2 = sha256("bundle-2");

    event PaymentExecuted(
        bytes32 indexed invoiceId, address indexed payee, uint256 amount, bytes32 evidenceHash, uint64 timestamp
    );
    event EvidenceAnchored(bytes32 indexed evidenceHash, bytes32 indexed invoiceId);

    function setUp() public {
        token = new MockUSD8();
        vm.prank(owner);
        vault = new PayProofVault(address(token), agent, PER_PAYMENT_CAP, DAILY_CAP);
        token.mint(address(vault), VAULT_FUNDS);
        vm.prank(owner);
        vault.setPayeeAllowed(payee, true);
    }

    function test_PayHappyPath() public {
        vm.expectEmit(true, true, false, true, address(vault));
        emit PaymentExecuted(invoice1, payee, 5_000_000, evidence1, uint64(block.timestamp));
        vm.expectEmit(true, true, false, false, address(vault));
        emit EvidenceAnchored(evidence1, invoice1);

        vm.prank(agent);
        vault.payWithProof(invoice1, payee, 5_000_000, evidence1);

        assertEq(token.balanceOf(payee), 5_000_000);
        assertEq(token.balanceOf(address(vault)), VAULT_FUNDS - 5_000_000);

        (address p, uint256 amt, bytes32 ev, , bool paid) = vault.verifyPayment(invoice1);
        assertEq(p, payee);
        assertEq(amt, 5_000_000);
        assertEq(ev, evidence1);
        assertTrue(paid);

        (bytes32 inv, bool anchored) = vault.verifyEvidence(evidence1);
        assertEq(inv, invoice1);
        assertTrue(anchored);
    }

    function test_OnlyAgentCanPay() public {
        vm.prank(stranger);
        vm.expectRevert(PayProofVault.NotAgent.selector);
        vault.payWithProof(invoice1, payee, 1_000_000, evidence1);
    }

    function test_PayeeMustBeAllowlisted() public {
        vm.prank(agent);
        vm.expectRevert(PayProofVault.PayeeNotAllowed.selector);
        vault.payWithProof(invoice1, stranger, 1_000_000, evidence1);
    }

    function test_PerPaymentCap() public {
        vm.prank(agent);
        vm.expectRevert(PayProofVault.OverPerPaymentCap.selector);
        vault.payWithProof(invoice1, payee, PER_PAYMENT_CAP + 1, evidence1);
    }

    function test_DailyCapAndRollover() public {
        vm.startPrank(agent);
        vault.payWithProof(invoice1, payee, 10_000_000, evidence1);
        vault.payWithProof(invoice2, payee, 10_000_000, evidence2);
        bytes32 invoice3 = keccak256("INV-2026-003");
        bytes32 evidence3 = sha256("bundle-3");
        vm.expectRevert(PayProofVault.OverDailyCap.selector);
        vault.payWithProof(invoice3, payee, 6_000_000, evidence3);
        vm.stopPrank();

        assertEq(vault.remainingToday(), 5_000_000);

        // Next UTC day: budget resets.
        vm.warp(block.timestamp + 1 days);
        assertEq(vault.remainingToday(), DAILY_CAP);
        vm.prank(agent);
        vault.payWithProof(invoice3, payee, 6_000_000, evidence3);
        assertEq(token.balanceOf(payee), 26_000_000);
    }

    function test_InvoiceReplayBlocked() public {
        vm.startPrank(agent);
        vault.payWithProof(invoice1, payee, 1_000_000, evidence1);
        vm.expectRevert(PayProofVault.InvoiceAlreadyPaid.selector);
        vault.payWithProof(invoice1, payee, 1_000_000, evidence2);
        vm.stopPrank();
    }

    function test_PauseBlocksPayments() public {
        vm.prank(owner);
        vault.setPaused(true);
        vm.prank(agent);
        vm.expectRevert(PayProofVault.VaultPaused.selector);
        vault.payWithProof(invoice1, payee, 1_000_000, evidence1);
    }

    function test_ZeroAmountAndEmptyEvidenceRevert() public {
        vm.startPrank(agent);
        vm.expectRevert(PayProofVault.ZeroAmount.selector);
        vault.payWithProof(invoice1, payee, 0, evidence1);
        vm.expectRevert(PayProofVault.EmptyEvidenceHash.selector);
        vault.payWithProof(invoice1, payee, 1_000_000, bytes32(0));
        vm.stopPrank();
    }

    function test_InsufficientVaultBalance() public {
        vm.prank(owner);
        vault.setCaps(1_000_000_000, 1_000_000_000);
        vm.prank(agent);
        vm.expectRevert(PayProofVault.InsufficientVaultBalance.selector);
        vault.payWithProof(invoice1, payee, VAULT_FUNDS + 1, evidence1);
    }

    function test_OwnerControlsAreOwnerOnly() public {
        vm.startPrank(stranger);
        vm.expectRevert(PayProofVault.NotOwner.selector);
        vault.setPayeeAllowed(stranger, true);
        vm.expectRevert(PayProofVault.NotOwner.selector);
        vault.setCaps(1, 1);
        vm.expectRevert(PayProofVault.NotOwner.selector);
        vault.setPaused(true);
        vm.expectRevert(PayProofVault.NotOwner.selector);
        vault.withdraw(stranger, 1);
        vm.stopPrank();
    }

    function test_OwnerWithdrawAndAgentRotation() public {
        vm.prank(owner);
        vault.withdraw(owner, 40_000_000);
        assertEq(token.balanceOf(owner), 40_000_000);

        address newAgent = makeAddr("newAgent");
        vm.prank(owner);
        vault.setAgent(newAgent);

        vm.prank(agent);
        vm.expectRevert(PayProofVault.NotAgent.selector);
        vault.payWithProof(invoice1, payee, 1_000_000, evidence1);

        vm.prank(newAgent);
        vault.payWithProof(invoice1, payee, 1_000_000, evidence1);
        assertEq(token.balanceOf(payee), 1_000_000);
    }

    function test_UnanchoredEvidenceReportsFalse() public view {
        (bytes32 inv, bool anchored) = vault.verifyEvidence(sha256("never-anchored"));
        assertEq(inv, bytes32(0));
        assertFalse(anchored);
        (, , , , bool paid) = vault.verifyPayment(keccak256("never-paid"));
        assertFalse(paid);
    }
}

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IERC20 minimal interface (only what PayProofVault needs)
interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @title PayProofVault — an AI payment agent's vault with verifiable evidence
/// @notice The vault holds tUSD8 (Aevum testnet stablecoin). A designated agent
///         key executes invoice payments, but only inside hard controls set by
///         the owner: a payee allowlist, a per-payment cap, a rolling daily
///         cap, one payment per invoice id, and a pause switch.
/// @notice Every payment anchors the SHA-256 hash of its off-chain evidence
///         bundle (invoice + verification checks) on-chain, so anyone can
///         later recompute the bundle hash and prove exactly what was paid,
///         to whom, and on the basis of which evidence.
/// @dev Written for the Aevum Builder Challenge #1 (QDay). Testnet only.
contract PayProofVault {
    IERC20 public immutable token;
    address public owner;
    address public agent;

    uint256 public perPaymentCap;
    uint256 public dailyCap;
    bool public paused;

    mapping(address => bool) public payeeAllowed;

    struct PaymentRecord {
        address payee;
        uint256 amount;
        bytes32 evidenceHash;
        uint64 timestamp;
        bool paid;
    }

    /// invoiceId => record
    mapping(bytes32 => PaymentRecord) public payments;
    /// evidenceHash => invoiceId (reverse lookup for verifiers)
    mapping(bytes32 => bytes32) public invoiceOfEvidence;

    // Rolling daily-cap accounting (UTC day bucket)
    uint256 public currentDay;
    uint256 public spentToday;

    event PaymentExecuted(
        bytes32 indexed invoiceId,
        address indexed payee,
        uint256 amount,
        bytes32 evidenceHash,
        uint64 timestamp
    );
    event EvidenceAnchored(bytes32 indexed evidenceHash, bytes32 indexed invoiceId);
    event PayeeAllowlistUpdated(address indexed payee, bool allowed);
    event CapsUpdated(uint256 perPaymentCap, uint256 dailyCap);
    event AgentUpdated(address indexed agent);
    event PausedUpdated(bool paused);
    event OwnerUpdated(address indexed owner);
    event Withdrawn(address indexed to, uint256 amount);

    error NotOwner();
    error NotAgent();
    error VaultPaused();
    error PayeeNotAllowed();
    error ZeroAmount();
    error OverPerPaymentCap();
    error OverDailyCap();
    error InvoiceAlreadyPaid();
    error EmptyEvidenceHash();
    error InsufficientVaultBalance();
    error TransferFailed();
    error ZeroAddress();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyAgent() {
        if (msg.sender != agent) revert NotAgent();
        _;
    }

    constructor(address token_, address agent_, uint256 perPaymentCap_, uint256 dailyCap_) {
        if (token_ == address(0) || agent_ == address(0)) revert ZeroAddress();
        token = IERC20(token_);
        owner = msg.sender;
        agent = agent_;
        perPaymentCap = perPaymentCap_;
        dailyCap = dailyCap_;
        currentDay = block.timestamp / 1 days;
    }

    // ---------------- Owner controls ----------------

    function setPayeeAllowed(address payee, bool allowed) external onlyOwner {
        if (payee == address(0)) revert ZeroAddress();
        payeeAllowed[payee] = allowed;
        emit PayeeAllowlistUpdated(payee, allowed);
    }

    function setCaps(uint256 perPaymentCap_, uint256 dailyCap_) external onlyOwner {
        perPaymentCap = perPaymentCap_;
        dailyCap = dailyCap_;
        emit CapsUpdated(perPaymentCap_, dailyCap_);
    }

    function setAgent(address agent_) external onlyOwner {
        if (agent_ == address(0)) revert ZeroAddress();
        agent = agent_;
        emit AgentUpdated(agent_);
    }

    function setPaused(bool paused_) external onlyOwner {
        paused = paused_;
        emit PausedUpdated(paused_);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        owner = newOwner;
        emit OwnerUpdated(newOwner);
    }

    /// @notice Owner rescue: move vault funds out (e.g. end of demo / incident).
    function withdraw(address to, uint256 amount) external onlyOwner {
        if (to == address(0)) revert ZeroAddress();
        if (!token.transfer(to, amount)) revert TransferFailed();
        emit Withdrawn(to, amount);
    }

    // ---------------- Agent payment flow ----------------

    /// @notice Pay an invoice in tUSD8 and anchor its evidence-bundle hash.
    /// @param invoiceId   Unique id for the invoice (e.g. sha256 of the invoice number). One payment per id, ever.
    /// @param payee       Recipient; must be on the owner-managed allowlist.
    /// @param amount      Amount in tUSD8 base units (6 decimals).
    /// @param evidenceHash SHA-256 of the canonical evidence bundle verified off-chain by the agent.
    function payWithProof(bytes32 invoiceId, address payee, uint256 amount, bytes32 evidenceHash)
        external
        onlyAgent
    {
        if (paused) revert VaultPaused();
        if (amount == 0) revert ZeroAmount();
        if (evidenceHash == bytes32(0)) revert EmptyEvidenceHash();
        if (!payeeAllowed[payee]) revert PayeeNotAllowed();
        if (payments[invoiceId].paid) revert InvoiceAlreadyPaid();
        if (amount > perPaymentCap) revert OverPerPaymentCap();

        uint256 day = block.timestamp / 1 days;
        if (day != currentDay) {
            currentDay = day;
            spentToday = 0;
        }
        if (spentToday + amount > dailyCap) revert OverDailyCap();
        if (token.balanceOf(address(this)) < amount) revert InsufficientVaultBalance();

        spentToday += amount;
        payments[invoiceId] = PaymentRecord({
            payee: payee,
            amount: amount,
            evidenceHash: evidenceHash,
            timestamp: uint64(block.timestamp),
            paid: true
        });
        invoiceOfEvidence[evidenceHash] = invoiceId;

        if (!token.transfer(payee, amount)) revert TransferFailed();

        emit PaymentExecuted(invoiceId, payee, amount, evidenceHash, uint64(block.timestamp));
        emit EvidenceAnchored(evidenceHash, invoiceId);
    }

    // ---------------- Verifier views ----------------

    /// @notice Full on-chain record for an invoice id.
    function verifyPayment(bytes32 invoiceId)
        external
        view
        returns (address payee, uint256 amount, bytes32 evidenceHash, uint64 timestamp, bool paid)
    {
        PaymentRecord memory r = payments[invoiceId];
        return (r.payee, r.amount, r.evidenceHash, r.timestamp, r.paid);
    }

    /// @notice Look up which invoice an evidence hash was anchored for.
    /// @return invoiceId The invoice id, or bytes32(0) if never anchored.
    /// @return anchored True if this exact evidence hash is on-chain.
    function verifyEvidence(bytes32 evidenceHash) external view returns (bytes32 invoiceId, bool anchored) {
        invoiceId = invoiceOfEvidence[evidenceHash];
        anchored = invoiceId != bytes32(0);
    }

    /// @notice Remaining spendable amount under today's daily cap.
    function remainingToday() external view returns (uint256) {
        uint256 day = block.timestamp / 1 days;
        uint256 spent = day == currentDay ? spentToday : 0;
        return dailyCap > spent ? dailyCap - spent : 0;
    }
}

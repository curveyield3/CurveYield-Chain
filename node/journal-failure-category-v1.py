"""Safe journal failure categories: never return exception text or transaction data."""
PREFIXES = (
    ("Journal git ", "journal_git_operation_failed"),
    ("Journal chain/genesis/baseline mismatch", "chain_genesis_baseline_mismatch"),
    ("Journal sequence or chain mismatch", "journal_sequence_chain_mismatch"),
    ("Invalid signed journal record", "invalid_signed_record"),
    ("Native writer authority unavailable", "native_writer_authority_unavailable"),
    ("Journal recovery exceeded", "recovery_deadline"),
    ("Heavy RPC capacity busy", "rpc_capacity_busy"),
    ("Another writer changed", "concurrent_journal_change"),
    ("Cannot establish durable journal commit", "durable_commit_failed"),
    ("Journal sequence changed during commit", "sequence_changed_during_commit"),
    ("Replayed execution outcome differs", "replay_outcome_mismatch"),
    ("Unrecognized transaction submission result", "submission_result_unrecognized"),
    ("Previously submitted transaction not yet included", "prior_receipt_pending"),
    ("Nonce consumed without journal transaction receipt", "receipt_missing_for_consumed_nonce"),
    ("Accepted journal transaction replay rejected", "accepted_replay_rejected"),
    ("Journal transaction not included", "journal_receipt_pending"),
    ("Invalid receipt batch response", "invalid_receipt_batch"),
    ("Journal receipt batch failed", "receipt_batch_rpc_error"),
    ("Incomplete receipt batch response", "incomplete_receipt_batch"),
    ("Snapshot has non-accepted journal intent", "snapshot_unaccepted_intent"),
    ("Snapshot does not reconcile accepted receipt", "snapshot_receipt_mismatch"),
)
def journal_category(exc):
    if isinstance(exc, TimeoutError): return "recovery_deadline"
    if isinstance(exc, OSError): return "local_io_error"
    message=str(exc)
    for prefix, category in PREFIXES:
        if message.startswith(prefix): return category
    if " failed (RPC " in message: return "rpc_method_error"
    return "unclassified_journal_error"

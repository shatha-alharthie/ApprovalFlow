# ApprovalFlowDB v2 — Change report

Based on the provided v1 SQL baseline, not a new design.

| Change | Affected elements | Reason |
|---|---|---|
| Deleted-stage audit lookup | `api.SP_WorkflowSteps_Remove`, `api.SP_AuditLogs_List` | Persist parent workflow ID before delete; resolve via live parent, OldValues, then original operation result for legacy rows. |
| Nine-digit user IDs | `dbo.Users.PublicID`, `Seq_Users`, actor/user/approver parameters and refresh-rotation result | Align external identity format; preserve internal IDs and all relationships. |
| Six-digit business IDs | `RequestTypes`, `Workflows`, `Requests`, sequences unchanged; add explicit numeric format checks | Enforce agreed format. |
| Migration-safe retries | `internal.SP_Idempotency_Check`, `api.SP_WorkflowSteps_Add`, `api.SP_WorkflowSteps_Update` | Preserve legacy idempotency hashes after mapping existing approver IDs; no history rewrites. |
| Migration | `ApprovalFlowDB_Migration_v1_to_v2.sql` | Transactional upgrade of the original v1 baseline, preserving data; output old/new user IDs. |
| Additional tests | smoke, final checks, concurrent SSMS script | Cover new fields, rollback, RBAC, duplicate decisions, audit protection, and concurrent publication/submission and approval/rejection. |
| Documentation | README and this report | Explain the unchanged global lock, migration trade-offs and verification limits. |

## Unchanged scope

10 tables, 40 stored procedures (35 API, 4 internal, 1 DBA), 15 explicit indexes, 4 sequences, 2 production triggers, 4 roles. No new business entities, workflows, permission model, or lifecycle. The global lock and transaction strategy are unchanged. The failure-injection trigger exists only during the test.

## Decisions and limitations

Existing user IDs are mapped using prefix `100`; the upgrade sequence starts at `101000000`. Historic JSON is preserved verbatim for audit integrity. API audit `EntityPublicID` uses a bounded VARCHAR(9) result, allowing both business and user IDs without padding. Legacy deleted-stage records are recovered from OperationResult when available. No production data was accessed or modified. Migration assumes the supplied v1 baseline; custom schemas must be reviewed before upgrade. No SQL Server runtime is available here: checks performed are static (source comparison, counts, parameter widths, and archive integrity), not SQL compilation or execution. All tests, including migration and concurrent tests, remain unverified on the user's server.

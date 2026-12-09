# ApprovalFlowDB — v2 design baseline

SQL Server 2022 database for the ApprovalFlow portfolio backend. English-only schema and error messages. No ORM, frontend, or multi-tenancy.

## Install (SSMS)

1. Connect as a database administrator to a **local development SQL Server 2022** instance. Run the entire `ApprovalFlowDB.sql` file in one query window, not individual selected batches. It is a fresh-install script; do not use it against an existing or partially installed database. The script attempts to skip an existing database using `NOEXEC`. Check the Messages pane for **all** errors; SSMS may continue after a failing batch. If the install fails, diagnose before rerunning in a new empty development environment. No automatic database drop is included.
2. The script seeds four roles and creates the limited database role `ApprovalFlowApp`, but does not create a login, real user, password, or token. Generate a BCrypt hash locally (work factor 12 recommended) using your trusted .NET BCrypt utility. Run the following as DBA, substituting your real local hash; never commit it or your password:
   ```sql
   USE ApprovalFlowDB;
   EXEC dbo.SP_BootstrapAdmin
        @FullName=N'Local administrator',
        @Username=N'admin',
        @PasswordHash='<LOCAL_BCRYPT_HASH>';
   ```
   Bootstrap works only when Users is empty. Do not use a dummy password hash for an interactive account.
3. Run `ApprovalFlowDB_SmokeTests.sql` as DBA. It uses the existing admin and creates uniquely named test-only users, workflows and requests. Test users have a BCrypt hash of a discarded random password and cannot be used for normal login. Test fixtures are left in the development database. Expected final message: `PASS: ApprovalFlow single-session smoke tests`.
4. Run `ApprovalFlowDB_FinalChecks.sql` as DBA. It creates/removes a temporary database user with no login, checks application-role permissions and history triggers, then reconciles requests with snapshots and decisions. Expected final message: `PASS: ApprovalFlow pre-DAL security and reconciliation checks`.
5. Before wiring DAL, provision a separate database login/user (credentials are deployment-specific). Grant only membership in `ApprovalFlowApp`, not db_owner or sysadmin. Example, assuming the login already exists:
   ```sql
   USE ApprovalFlowDB;
   CREATE USER [ApprovalFlowLocalApp] FOR LOGIN [ApprovalFlowLocalApp];
   ALTER ROLE ApprovalFlowApp ADD MEMBER [ApprovalFlowLocalApp];
   ```

## Database inventory

10 tables, 40 stored procedures (35 API, 4 internal, 1 DBA), 15 explicit indexes (plus PK/UQ indexes), 4 sequences, 2 append-only triggers. Roles: Admin, Requester, Approver, Auditor. Internal integer keys; external nine-digit user IDs (900,000,000 possible values on fresh install), six-digit IDs for request types, workflows and requests (900,000 values per sequence); all use noncycling sequences and may have gaps. Step identity in external contracts is parent PublicID + StepOrder. No internal keys are returned by API procedures. Auth lookup returns a BCrypt hash to the trusted DAL only, never to HTTP.

## Core design

- One active workflow per request type. Published versions are immutable through application procedures; new versions are built as drafts, published transactionally, and replace the previous active version. Old drafts cannot be published after a newer version has already been published. Gaps in positive step order are allowed; progression follows the next smallest order.
- Requests start as Draft. Submission fixes the active workflow version and copies all steps; only one Pending step is permitted. Approval advances to the next step or ends as Approved; rejection requires a reason and marks remaining stages Skipped. Cancellation is allowed by the owner before any decision, from Draft or Pending. No terminal state can be edited.
- One decision per stage; must match expected step order, assigned active approver, current request state. No self-approval. Admin changes cannot remove an unfinished approver or pending requester; administrators cannot remove their own admin access. No reassignment/escalation in this MVP. Disabled request types block new requests/submissions but leave already submitted requests intact.
- All business writes use a conservative **database-scoped transaction-owned application lock** (`ApprovalFlow:business-write`, Exclusive), including workflow changes, authorization-sensitive user changes and token writes. Authenticated multi-statement reads take a Shared lock. This deliberately prioritizes correctness and clear lock ordering for the portfolio MVP; it serializes unrelated writes and is not a high-throughput per-request locking design. Measure and refine only after integration tests.
- Business mutation procedures for types, workflows, stages, requests and decisions take a UUID OperationKey. The server hashes canonical JSON parameters, checks the audit ledger for matching actor/action/key, returns original ResultJson plus Replayed=1 for an exact retry, and rejects different payloads with the same scoped key. User management/session procedures are not covered by that idempotency contract. The application must supply a new key for each intended operation and preserve it on retries.
- API callers pass the actor's PublicID from a trusted JWT context, never from an untrusted body. SQL checks current user activity and role. Database application identity is trusted to supply the authenticated actor and to verify BCrypt before creating refresh sessions. The database cannot independently authenticate an HTTP client. Access-token issue/validation, BCrypt verification, cryptographically random token generation, hash generation and HTTP validation are implemented later in C#.
- Refresh tokens use SHA-256 hashes supplied by the trusted backend, independent session families, rotation, and family revocation on reuse. `Replay` outcome must be treated as an authentication failure by BLL after revocation commits. Sliding replacement expiry is at most seven days from rotation; no absolute family lifetime in this version. Access tokens can remain valid until expiration if endpoints do not revalidate actor; API must validate activity/role through SQL. Serialize client refresh attempts per session.
- Audit and decision history are append-only via triggers and permissions. DBA can still bypass protections by changing schema/permissions; this is not tamper-proof archival. Old/new JSON never includes password hashes or tokens. Workflow-step identity after deletion is captured in OldValues.WorkflowPublicID. The audit list falls back to that value, then to OperationResult.WorkflowPublicID for legacy records (including older add/update events for a deleted step). Internal keys remain in the audit table, not API output.
- Public access to requests: requester owns them; approver has a current or previously decided stage; auditor reads all. Admin is configuration-only. An approver can read the full snapshot for an authorized request. No user registration endpoint is assumed; Admin provisions users.

## DAL contracts

All procedures in `api` are trusted application entry points; `internal` and `dbo.SP_BootstrapAdmin` are not. Business mutation result shape: `ResultJson` (nvarchar(max)), `Replayed` (bit). List procedures support offset/page size (1–100). Request details returns 3 result sets: header, steps, decisions. Workflow details returns 2. Auth lookup returns only authentication fields; rotation returns `Outcome`, `PublicID`, `Role`. Refresh create/revoke operations have no result set. Explicit parameter definitions are in the SQL baseline. Validate lengths and required values in BLL/API before binding; SQL parameters can truncate oversized caller input.

| SQL error | Meaning |
|---|---|
| 51001 | Authentication or inactive actor |
| 51002 | Forbidden |
| 51003 | Invalid input |
| 51004 | Idempotency payload conflict |
| 51005 | Not found / not visible |
| 51006 | Business state conflict |
| 51009 | Immutable history |
| 51010 | Lock failure or unsupported caller transaction |
| 2601 / 2627 | Unique conflict |
| 547 | Constraint violation |

Use safe HTTP mappings; never return raw SQL exception text indiscriminately. Procedures own their transactions and do not support ambient transactions. A deadlock or lock timeout requires a controlled retry with the same operation key where applicable.

## Verification status

Generated and statically inspected only; no SQL Server runtime is available in the authoring environment. Smoke and final-check scripts have not been executed here. Run both locally before DAL approval. The new scripts cover concurrent approval/rejection, publish/submit races, failure-injection rollback and additional RBAC cases. They are not yet executed. Comprehensive API RBAC, live process identity, performance and HTTP E2E remain for the final test phase. No claim of production security or performance is made.

## v2 upgrade (existing v1 database only)

- Stop all applications, take a verified backup and test the migration against a restored development copy first. The script is for the original provided v1 baseline only; it is not a general migration for customized schemas or partially installed databases. Run `ApprovalFlowDB_Migration_v1_to_v2.sql` as DBA in a single SSMS connection; do not run the fresh-install file on an existing database. Migration takes the same transaction-owned global lock and performs DDL/data changes and 36 procedure alterations in a transaction. Existing internal keys, foreign keys, request histories, and business states are not changed. The Users sequence is recreated under its existing name after dropping its default dependency. The script rejects a database already using nine-digit user IDs.
- Existing six-digit user IDs are mapped to `100` + old ID (e.g., `123456` becomes `100123456`); new IDs after migration start at `101000000`. The reserved mapping band prevents collisions, even if a legacy ID had gaps. The mapping is printed after commit. On a fresh installation user IDs start at `100000000`. All other IDs are unchanged.
- Refresh token hashes, password hashes and audit rows remain unchanged. Old JWT subjects/client references using six-digit user IDs must be discarded or remapped; sign in again before testing. Historical JSON in audit records retains the identifiers as recorded, including old six-digit user IDs. Live user references and new records use nine digits. Do not edit historical JSON. Old audit entries that lack WorkflowPublicID in both OldValues and OperationResult cannot be reconstructed reliably and may still return NULL.
- Add/update-stage idempotency hashes previously included the six-digit approver ID. The v2 routines accept the original payload hash for the corresponding mapped user only, preserving safe exact replay with the nine-digit ID; a changed payload still conflicts. All other operation-key hashes are unchanged. Old six-digit IDs are not supported as new live inputs. No audit rows are rewritten to alter hashes.
- Execute the v2 smoke and final checks after migration. For an additional migration-specific check, before migrating capture a v1 draft-stage Add/Update operation's key and exact payload (including untrimmed stage name); after migration retry the exact operation with the same key and mapped actor/approver IDs. Expect Replayed=1, identical result, and no new audit row. Repeat with a different name and expect 51004. Also check historical deleted-stage audit rows via the Auditor API; EntityPublicID should match the original WorkflowPublicID from OperationResult where available. These are manual upgrade checks, not claimed as executed.

## Extended SQL checks

Smoke tests now include a draft step deletion and retry, persisted OldValues assertion, unrelated requester/approver access denial, configuration-only admin access denial, auditor mutation denial, and failure-injection rollback. The test creates a temporary uniquely named AFTER INSERT trigger on AuditLogs scoped to a single random operation key; it removes the trigger on completion/error. If the session is interrupted, inspect `sys.triggers` for `TR_AF_TestFault_` before running again. Run exclusively in a disposable development database. Inspect the emitted audit-list result for the removed step: `EntityPublicID` must equal `ExpectedDeletedStepWorkflowPublicID` and the audit OldValues must carry it. This result-set check is manual; the persisted audit assertion is automated. The other smoke assertions throw on failure. The final script additionally checks numeric ID formats, sequence bounds, parameter widths, and both UPDATE/DELETE history trigger operations. Its success message does not certify the concurrent scenarios or migration-specific replay check.

## Concurrent SQL tests (separate phase)

`ApprovalFlowDB_ConcurrencyTests.sql` is a single reusable SSMS batch with modes. Run on a dedicated local development DB as DBA with permission to read `sys.dm_tran_locks` (on SQL Server 2022, use an appropriately privileged identity). No other writers/readers should use the application-lock resource during this test.

1. Set `@RunTag` to a new alphanumeric tag (up to 12 characters), `@CaseName='Decision'`, `@Mode='Setup'`; run the whole script. It creates independent test users, type, workflow and request. Fixtures remain in the development DB.
2. Open three new query windows, paste the script into all three, keep the tag and case identical. Set `@Mode='Gate'` in the first, `@Mode='A'` and `@Mode='B'` in the others. Run Gate first, then both workers immediately. Alternatively set the same near-future server-local `@StartAt` for both workers (start Gate within 45 seconds before that time; avoid midnight). The gate releases as soon as it observes two blocked sessions; the first worker's production timeout is 10 seconds. If gate does not observe two waiting workers, repeat from Setup with a fresh tag. Closing the gate connection releases its session-owned lock if interrupted.
3. Require all three results: Gate reports two simultaneous waiters; one worker returns Accepted and the other Expected conflict (51006); then run `@Mode='Verify'` to assert exactly one decision, matching terminal state and exactly one decision audit row. A final-state PASS without Gate PASS does not establish concurrency.
4. Repeat for `@CaseName='Publish'` using a new tag. Gate must see two waiters, both workers must succeed, and Verify must show the request snapshot matches one complete version (v1 or v2 according to lock order); v2 must be the sole active workflow. Never reuse a completed tag.

The application lock still uses `ApprovalFlow:business-write` at database scope, transaction ownership and 10-second timeout, without changing any lock strategy. Concurrent tests deliberately queue both calls to verify serialization. They are not load benchmarks; unrelated writes serialize and shared authenticated reads can block writes. Evaluate throughput and latency separately later.

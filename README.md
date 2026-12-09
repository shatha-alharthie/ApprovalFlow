# ApprovalFlow

Sequential enterprise approval workflows, backed by the immutable ApprovalFlowDB V2 contract. .NET 8, ASP.NET Core Web API, SQL Server 2022, ADO.NET, stored procedures, BCrypt, JWT and Swagger. No ORM.

## Key Features

- Multi-stage sequential approval workflows with versioning and immutable request snapshots.
- Four roles: Admin, Requester, Approver and Auditor; SQL-enforced resource access.
- Draft, submission, approval, rejection and cancellation state transitions.
- Transactional idempotency, concurrency control and append-only audit/decision history.
- JWT access tokens, BCrypt passwords and refresh-token rotation with replay detection.

## Architecture

![ApprovalFlow architecture](docs/architecture.svg)

`API → BLL → DAL → SQL Server`

- API: HTTP contracts, authorization, JWT issuance and validation, rate limits and safe error responses.
- BLL: input validation, session orchestration, BCrypt and token hashing; no SQL connections.
- DAL: eight repository interfaces/implementations, typed ADO.NET calls and result mapping; no direct table queries or caller transactions.
- SQL: authoritative role/ownership checks, workflow snapshots, transitions, global transaction-owned application lock, idempotency and audit history.

API references DAL only to compose dependencies and map SQL error numbers; controllers call services exclusively. Read results use typed records; procedure mutation JSON is parsed into an object instead of escaped text. See [API contracts and procedure mapping](docs/API.md).

## Database Design

![ApprovalFlow database ERD](docs/erd.svg)

10 tables, 40 stored procedures (35 API, 4 internal, 1 bootstrap), 15 explicit indexes, 4 sequences and 2 triggers. The diagram shows foreign keys from referencing columns to referenced columns; dashed links are nullable, composite keys are annotated. See [database documentation](Database/README.md).

## Security Model

Admin configures users and workflows; Requester accesses own requests; Approver accesses authorized current or previously decided stages; Auditor reads requests and audit history. SQL checks current roles and ownership. Admin does not automatically gain access to request contents.

## Audit Logging

Business changes and their audit records commit together. Approval decisions and audit records are append-only under the restricted application role. Removed workflow steps retain their parent workflow ID in audit history.

## Technologies

C#, ASP.NET Core 8, SQL Server 2022, ADO.NET, Stored Procedures, JWT, BCrypt, Swagger / OpenAPI, xUnit and Python.

## Project Structure

```text
ApprovalFlow
├── ApprovalFlow.API
├── ApprovalFlow.BLL
├── ApprovalFlow.DAL
├── ApprovalFlow.UnitTests
├── ApprovalFlow.IntegrationTests
├── Database
├── test-assets
└── docs
```

## Setup (Windows / Visual Studio)

1. Install .NET 8 runtime, a .NET SDK supporting the solution format (.slnx requires 9.0.200 or later), and SQL Server 2022. Use [Database/ApprovalFlowDB.sql](Database/ApprovalFlowDB.sql) for a fresh development database only. Do not modify or recreate an existing database. Run its smoke/final checks when ready for the database validation phase.
2. Provision a restricted database login/user in `ApprovalFlowApp` using DBA permissions. Do not use a sysadmin or db_owner application identity. Integrated authentication uses the OS identity of the API process; it must itself have restricted permissions. The role alone does not restrict an administrator.
3. In PowerShell at the solution directory (choose the real local server and restricted identity):

```powershell
$env:ConnectionStrings__ApprovalFlow = 'Server=YOUR_SERVER;Database=ApprovalFlowDB;Integrated Security=True;Encrypt=True;TrustServerCertificate=True;'
$bytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
$env:Jwt__SigningKey = [Convert]::ToBase64String($bytes)
dotnet restore
dotnet build
dotnet dev-certs https --trust
```

TrustServerCertificate=True is local-development only. Production must validate the server certificate and use separately provisioned credentials. Use stable keys from a protected store; a changed signing key invalidates existing access tokens. For Visual Studio, set equivalent user environment variables and restart the IDE; select ApprovalFlow.API as startup project.

4. If Users is empty, generate a BCrypt hash interactively (password is hidden, hash printed to terminal):

```powershell
dotnet run --project ApprovalFlow.API -- --hash-password
```

Use the hash with `dbo.SP_BootstrapAdmin` as DBA, outside the application, following the database README. Never commit a password or hash. If an administrator already exists, skip bootstrap. There is no registration or bootstrap HTTP endpoint.

5. Run `dotnet run --project ApprovalFlow.API --launch-profile https` and open `the HTTPS Swagger URL printed at startup (local verification used https://localhost:7149/swagger)`. Log in, then use the Bearer access token in Swagger Authorize. Admin creates Requester, Approver and Auditor accounts. The example `.http` file uses process environment variables; use Swagger if your HTTP client does not support that syntax. Supply IDs from real responses, and a fresh UUID for each intended idempotent mutation; reuse it only for an exact retry. Database scripts are included for reproducibility.

## Security and trade-offs

- Access tokens: HS256, 10 minutes, validated issuer/audience/expiry/algorithm. All protected operations use the subject from the JWT and SQL checks the current account and role. Role attributes can conservatively deny stale JWT roles; sign in or refresh after changes. Authorization-sensitive SQL is still authoritative. Access tokens may remain usable after logout until expiration, subject to SQL checks.
- Refresh tokens: 32 random bytes encoded as base64, stored as SHA-256 BINARY(32), independently rotated per session family. Expiry is seven days minus a ten-second clock margin; synchronize API and SQL clocks. Replay revokes the family in SQL before API returns 401. No automatic retry or concurrent refresh per client session. SQL uses sliding expiry, not an absolute family lifetime.
- BCrypt work factor 12, minimum 12 characters, maximum 72 UTF-8 bytes. No password hash or token hash in HTTP responses. Auth responses are marked no-store; avoid logging request bodies and Authorization headers in proxy or observability configuration.
- IDs are strings: user 9 digits; types, workflows and requests 6 digits. Stage identity is parent ID plus step order. Historical audit JSON is preserved, including older user IDs. Audit old/new values and mutation results are real JSON values.
- Database writes serialize using the existing global application lock. No changes to SQL or business rules. This prioritizes correctness rather than high write throughput. No automatic retries; after uncertain outcomes retry only idempotent operations with their original key and payload. Never retry rotation blindly.
- Login/refresh rate limit: 10 requests per minute per IP on a single process. Behind a trusted proxy configure forwarded headers safely before using IP-based limits; multi-instance rate limits and deployment hardening are out of scope.
- `/health` is a process liveness check, not a database readiness check.

## Verification

Reported local results, December 2026: 34/34 xUnit unit tests and 10/10 SQL integration tests passed (including two concurrent race cases and failure-injection rollback). SQL smoke tests passed; 11/11 SQL permission checks passed and four state consistency counts were zero. HTTP E2E: 127 checks passed in the supplied intermediate log; the final result has not yet been recorded. No known vulnerable packages were reported by the configured NuGet sources. The original build reported two xUnit analyzer warnings; the test-only cleanup is included and awaits a fresh build.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Run-ApprovalFlowTests.ps1 -Server YOUR_LOCAL_SERVER
py -3 .\ApprovalFlow.IntegrationTests\Http\e2e.py
```

The HTTP runner requires a running local API and leaves test data in the development DB. Integration tests create/drop only their own randomly named test database. See [testing instructions](TESTING.md). The restricted database-role tests do not verify the actual API process identity. This is a portfolio backend, not a production security certification.

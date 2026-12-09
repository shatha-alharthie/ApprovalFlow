# ApprovalFlow V2 — automated test pack

Additive pack for the existing three-project solution. Do not replace the API/BLL/DAL or existing database. The pack contains two xUnit test projects, a Python standard-library HTTP runner, and the exact original fresh V2 schema as a test-only asset (SHA-256 verified). No production secrets included.

## 1. Add the tests and execute

Extract this ZIP into the directory containing the `.sln` or `.slnx` solution, `ApprovalFlow.API`, `ApprovalFlow.BLL` and `ApprovalFlow.DAL`. Close Visual Studio before running if the solution is open. From PowerShell:

```powershell
cd 'C:\Users\miran\Desktop\ApprovalFlow project\ApprovalFlow.API'
powershell -NoProfile -ExecutionPolicy Bypass -File .\Run-ApprovalFlowTests.ps1 -Server MIRANJO
```

The script adds the projects to the solution, restores, builds, runs both xUnit suites, and checks NuGet advisories. A nonzero exit stops the script. The SQL test identity must be a **local development DBA** able to create/drop databases, create test users and inspect `sys.dm_tran_locks`. The test fixture creates `ApprovalFlowTest_<random GUID>`, applies only the schema batches, bootstraps an isolated admin, then drops only that generated database. The original `ApprovalFlowDB` is not recreated, changed, or dropped by the xUnit suite. In case of a terminated process, a temporary DB might remain; inspect it before removing it. Do not use production. The test-only trigger is created in the temporary database and removed in a finally block. SQL concurrency tests require both lock waiters observed; no assumed passes.

## 2. HTTP end-to-end

Start the existing API with F5 (HTTPS profile), then in another PowerShell:

```powershell
cd 'C:\Users\miran\Desktop\ApprovalFlow project\ApprovalFlow.API'
py -3 .\ApprovalFlow.IntegrationTests\Http\e2e.py
```

Accept the default `https://localhost:7149`, confirm `YES` for dedicated development data, enter the local admin password at the hidden prompt. The runner generates random passwords for uniquely named test users. It leaves its test records in the development database, does not clean up immutable history, and does not log token bodies or passwords. It accepts only loopback HTTPS, rejects redirects, and bypasses certificate checking only for this local development test. The authentication policy is 10 requests/minute; the runner deliberately paces requests and may pause. If a 429 occurs from other recent auth activity, allow the window to reset and rerun. It does not retry refresh tokens automatically. Stop on first failure and inspect the reported test label. Do not run against production.

## Coverage

- Unit: input validation, IDs, roles, pagination, keys, UTF-8 BCrypt limits, BCrypt hashing, typed SQL parameters.
- SQL integration: actual DAL calls against isolated V2, ordered decisions, historical workflow snapshots, idempotency conflict/replay, reject/cancel, access isolation, audit deletion fix, refresh families, rollback, database-role permissions, concurrent decision and publish/submit.
- HTTP: all controller modules and route types, auth/session operations, role changes, deactivation, negative paths, status codes, JSON mapping, multi-result reads, idempotency and workflow versioning.

## Limits

The pack was authored and statically checked against the supplied C# and SQL files. Python syntax was compiled; no .NET SDK, SQL Server or running API was available in the authoring environment. The project owner subsequently reported 34/34 unit tests and 10/10 SQL integration tests passed; final HTTP total is pending. The permissions tests impersonate a restricted database user; they do not certify the actual API process identity. Configure a dedicated restricted login and repeat the HTTP checks under that identity before making production-readiness claims. The manual V2 SQL concurrency script remains a separate optional verification using SSMS; the two xUnit concurrency tests provide automated equivalents, not execution of that script itself. NuGet advisories must be reviewed from the live output.

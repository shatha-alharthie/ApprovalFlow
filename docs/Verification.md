# Static verification

- Reference database: ApprovalFlowDB V2, SHA-256 `572bb44a1d88f4858f7f8774e55a0435e5ae479ca2718ca7cee3b953839be638`.
- 35/35 API procedure names matched to repository calls.
- All 120 SQL parameters matched by name, order, type, width and datetime2 scale (static comparison).
- 35 controller routes plus `/health`.
- Local build and runtime results were supplied by the project owner: 34 unit and 10 SQL integration tests passed, 11 SQL permission checks passed, SQL smoke checks passed. HTTP E2E partial log: 127 passed, final total pending. The xUnit warning cleanup has not yet been rebuilt. No known vulnerable packages were reported by the configured NuGet sources.
- Actual API process least-privilege identity and final HTTP result remain unverified.

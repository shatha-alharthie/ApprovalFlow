-- Run ONLY on a development ApprovalFlowDB. Requires an active Admin created by DBA.
-- Adds uniquely named fixtures; does not delete or modify existing business records.
USE ApprovalFlowDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT OFF;
DECLARE @Admin CHAR(9),@Requester CHAR(9),@Approver CHAR(9),@Approver2 CHAR(9),@Auditor CHAR(9),@Type CHAR(6),@W1 CHAR(6),@W2 CHAR(6),@R1 CHAR(6),@R2 CHAR(6),@R3 CHAR(6),@R4 CHAR(6),@R5 CHAR(6),@K UNIQUEIDENTIFIER,@Suffix VARCHAR(20)=LEFT(REPLACE(CONVERT(VARCHAR(36),NEWID()),'-',''),20);
-- Test-only BCrypt hash of a discarded random password. No account passwords are supplied or tested by this SQL suite.
DECLARE @Hash VARCHAR(255)='$2y$12$uCVsrBnGWMYNy5Ec0SiCQuqQ5un.zQdsLZHQ8PumknoJt0lZsuTf.';
SELECT TOP(1) @Admin=u.PublicID FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE r.Name='Admin' AND u.IsActive=1 ORDER BY u.UserID;
IF @Admin IS NULL THROW 51999,'Bootstrap an active admin before running smoke tests.',1;
DECLARE @U NVARCHAR(100)=N'AF_R_'+@Suffix;
EXEC api.SP_Users_Create @Admin,N'Test requester',@U,@Hash,'Requester'; SELECT @Requester=PublicID FROM dbo.Users WHERE Username=@U;
SET @U=N'AF_A_'+@Suffix; EXEC api.SP_Users_Create @Admin,N'Test approver 1',@U,@Hash,'Approver'; SELECT @Approver=PublicID FROM dbo.Users WHERE Username=@U;
SET @U=N'AF_B_'+@Suffix; EXEC api.SP_Users_Create @Admin,N'Test approver 2',@U,@Hash,'Approver'; SELECT @Approver2=PublicID FROM dbo.Users WHERE Username=@U;
SET @U=N'AF_D_'+@Suffix; EXEC api.SP_Users_Create @Admin,N'Test auditor',@U,@Hash,'Auditor'; SELECT @Auditor=PublicID FROM dbo.Users WHERE Username=@U;
DECLARE @Code VARCHAR(30)='AF_'+@Suffix;
SET @K=NEWID(); EXEC api.SP_RequestTypes_Create @Admin,@Code,N'Test purchase',@K;
SELECT @Type=PublicID FROM dbo.RequestTypes WHERE Code=@Code;
SET @K=NEWID(); EXEC api.SP_Workflows_CreateVersion @Admin,@Type,N'Workflow v1',@K;
SELECT @W1=w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=1;
SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W1,1,N'Manager',@Approver,@K;
SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W1,2,N'Finance',@Approver2,@K;
SET @K=NEWID(); EXEC api.SP_Workflows_Publish @Admin,@W1,@K;
DECLARE @Title NVARCHAR(200)=N'AF1_'+@Suffix;
SET @K=NEWID(); EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Original',@K;
EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Original',@K;
IF (SELECT COUNT(*) FROM dbo.Requests WHERE Title=@Title)<>1 THROW 51999,'Create replay failed.',1;
BEGIN TRY EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Changed',@K; THROW 51999,'Expected key conflict.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51004 THROW; END CATCH;
SELECT @R1=PublicID FROM dbo.Requests WHERE Title=@Title;
SET @K=NEWID(); EXEC api.SP_Requests_UpdateDraft @Requester,@R1,@Title,N'Edited draft',@K;
SET @K=NEWID(); EXEC api.SP_Requests_Submit @Requester,@R1,@K;
EXEC api.SP_Requests_Submit @Requester,@R1,@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R1 AND Status='Pending' AND CurrentStepOrder=1 AND Description=N'Edited draft') THROW 51999,'Submit failed.',1;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_Requests_UpdateDraft @Requester,@R1,@Title,N'Illegal',@K; THROW 51999,'Expected draft-only restriction.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51006 THROW; END CATCH;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_ApprovalDecisions_Approve @Approver2,@R1,2,NULL,@K; THROW 51999,'Expected out-of-order rejection.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51006 THROW; END CATCH;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_ApprovalDecisions_Approve @Requester,@R1,1,NULL,@K; THROW 51999,'Expected role denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
-- Publish second version while request 1 is in progress. Old snapshot remains unchanged.
SET @K=NEWID(); EXEC api.SP_Workflows_CreateVersion @Admin,@Type,N'Workflow v2',@K;
SELECT @W2=w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=2;
SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W2,1,N'New manager',@Approver2,@K;
SET @K=NEWID(); EXEC api.SP_Workflows_Publish @Admin,@W2,@K;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_WorkflowSteps_Remove @Admin,@W1,1,@K; THROW 51999,'Expected published immutability.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51006 THROW; END CATCH;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests r JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.PublicID=@R1 AND w.PublicID=@W1 AND w.IsActive=0) THROW 51999,'Version isolation failed.',1;
BEGIN TRY EXEC api.SP_Users_SetActive @Admin,@Approver,0; THROW 51999,'Expected assigned approver protection.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51006 THROW; END CATCH;
SET @K=NEWID(); EXEC api.SP_ApprovalDecisions_Approve @Approver,@R1,1,NULL,@K;
EXEC api.SP_ApprovalDecisions_Approve @Approver,@R1,1,NULL,@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R1 AND Status='Pending' AND CurrentStepOrder=2) THROW 51999,'Sequential approval failed.',1;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_Requests_Cancel @Requester,@R1,@K; THROW 51999,'Expected cancellation denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51006 THROW; END CATCH;
SET @K=NEWID(); EXEC api.SP_ApprovalDecisions_Approve @Approver2,@R1,2,NULL,@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R1 AND Status='Approved' AND CurrentStepOrder IS NULL) THROW 51999,'Final approval failed.',1;
-- Create a request against v2 and reject it.
SET @Title=N'AF2_'+@Suffix; SET @K=NEWID(); EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Reject case',@K;
SELECT @R2=PublicID FROM dbo.Requests WHERE Title=@Title;
SET @K=NEWID(); EXEC api.SP_Requests_Submit @Requester,@R2,@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests r JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.PublicID=@R2 AND w.PublicID=@W2) THROW 51999,'New version not selected.',1;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_ApprovalDecisions_Reject @Approver2,@R2,1,N' ',@K; THROW 51999,'Expected rejection reason validation.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51003 THROW; END CATCH;
SET @K=NEWID(); EXEC api.SP_ApprovalDecisions_Reject @Approver2,@R2,1,N'Insufficient justification',@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R2 AND Status='Rejected') THROW 51999,'Rejection failed.',1;
SET @Title=N'AF3_'+@Suffix; SET @K=NEWID(); EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Cancel pending case',@K;
SELECT @R3=PublicID FROM dbo.Requests WHERE Title=@Title;
SET @K=NEWID(); EXEC api.SP_Requests_Submit @Requester,@R3,@K;
SET @K=NEWID(); EXEC api.SP_Requests_Cancel @Requester,@R3,@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R3 AND Status='Cancelled') THROW 51999,'Cancel pending failed.',1;
SET @Title=N'AF4_'+@Suffix; SET @K=NEWID(); EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Cancel draft case',@K;
SELECT @R4=PublicID FROM dbo.Requests WHERE Title=@Title;
SET @K=NEWID(); EXEC api.SP_Requests_Cancel @Requester,@R4,@K;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R4 AND Status='Cancelled' AND WorkflowID IS NULL) THROW 51999,'Cancel draft failed.',1;
-- Deleted draft step audit: verify stored old values and exercise public audit read.
SET @K=NEWID(); EXEC api.SP_Workflows_CreateVersion @Admin,@Type,N'Audit deletion draft',@K;
DECLARE @W3 CHAR(6)=(SELECT w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=3);
SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W3,1,N'Temporary step',@Approver,@K;
DECLARE @DeletedStep INT=(SELECT s.WorkflowStepID FROM dbo.WorkflowSteps s JOIN dbo.Workflows w ON w.WorkflowID=s.WorkflowID WHERE w.PublicID=@W3 AND s.StepOrder=1);
SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Remove @Admin,@W3,1,@K;
EXEC api.SP_WorkflowSteps_Remove @Admin,@W3,1,@K;
IF EXISTS(SELECT 1 FROM dbo.WorkflowSteps WHERE WorkflowStepID=@DeletedStep) OR (SELECT COUNT(*) FROM dbo.AuditLogs WHERE OperationKey=@K AND Action='WorkflowSteps_Remove' AND EntityID=@DeletedStep AND JSON_VALUE(OldValues,'$.WorkflowPublicID')=@W3 AND NewValues IS NULL)<>1 THROW 51999,'Deleted step audit failed.',1;
-- Result set: latest WorkflowSteps_Remove must show EntityPublicID=@W3; verify in SSMS.
SELECT @W3 AS ExpectedDeletedStepWorkflowPublicID;
EXEC api.SP_AuditLogs_List @Auditor,0,10;
PRINT 'PASS: deleted step persisted audit metadata (inspect API result above)';
-- Additional RBAC cases (future stage, unrelated owner, administrator, auditor mutation).
DECLARE @Other CHAR(9); SET @U=N'AF_X_'+@Suffix;
EXEC api.SP_Users_Create @Admin,N'Unrelated requester',@U,@Hash,'Requester'; SELECT @Other=PublicID FROM dbo.Users WHERE Username=@U;
BEGIN TRY EXEC api.SP_Requests_GetDetails @Other,@R1; THROW 51999,'Expected unrelated requester read denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51005 THROW; END CATCH;
BEGIN TRY EXEC api.SP_ApprovalDecisions_GetHistory @Other,@R1; THROW 51999,'Expected unrelated history denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51005 THROW; END CATCH;
BEGIN TRY EXEC api.SP_Requests_GetDetails @Admin,@R1; THROW 51999,'Expected configuration-only admin denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51005 THROW; END CATCH;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_Requests_Cancel @Other,@R1,@K; THROW 51999,'Expected unrelated owner mutation denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51005 THROW; END CATCH;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_ApprovalDecisions_Approve @Auditor,@R1,1,NULL,@K; THROW 51999,'Expected auditor mutation denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
SET @Title=N'AF5_'+@Suffix; SET @K=NEWID(); EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Rollback case',@K;
SELECT @R5=PublicID FROM dbo.Requests WHERE Title=@Title;
SET @K=NEWID(); EXEC api.SP_Requests_Submit @Requester,@R5,@K;
BEGIN TRY EXEC api.SP_Requests_GetDetails @Approver,@R5; THROW 51999,'Expected unassigned approver denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51005 THROW; END CATCH;
SET @K=NEWID(); BEGIN TRY EXEC api.SP_ApprovalDecisions_Approve @Approver,@R5,1,NULL,@K; THROW 51999,'Expected unassigned decision denial.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51006 THROW; END CATCH;
-- Failure injection: audit INSERT fails after the decision and request updates.
-- Dedicated development DB only; trigger is scoped to a random operation key.
DECLARE @FaultKey UNIQUEIDENTIFIER=NEWID(),@Trigger SYSNAME=N'TR_AF_TestFault_'+@Suffix,@SQL NVARCHAR(MAX),@Created BIT=0;
BEGIN TRY
 SET @SQL=N'CREATE TRIGGER dbo.'+QUOTENAME(@Trigger)+N' ON dbo.AuditLogs AFTER INSERT AS BEGIN SET NOCOUNT ON; IF EXISTS(SELECT 1 FROM inserted WHERE OperationKey=CONVERT(uniqueidentifier,'''+CONVERT(VARCHAR(36),@FaultKey)+N''')) THROW 51998,''Injected audit failure'',1; END;';
 EXEC sys.sp_executesql @SQL; SET @Created=1;
 BEGIN TRY EXEC api.SP_ApprovalDecisions_Approve @Approver2,@R5,1,NULL,@FaultKey; THROW 51999,'Expected injected failure.',1; END TRY BEGIN CATCH IF ERROR_NUMBER()<>51998 THROW; END CATCH;
 IF @@TRANCOUNT<>0 OR NOT EXISTS(SELECT 1 FROM dbo.Requests r JOIN dbo.RequestSteps s ON s.RequestID=r.RequestID WHERE r.PublicID=@R5 AND r.Status='Pending' AND r.CurrentStepOrder=1 AND s.StepOrder=1 AND s.Status='Pending') OR EXISTS(SELECT 1 FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID JOIN dbo.Requests r ON r.RequestID=s.RequestID WHERE r.PublicID=@R5) OR EXISTS(SELECT 1 FROM dbo.AuditLogs WHERE OperationKey=@FaultKey) THROW 51999,'Rollback left partial effects.',1;
 SET @SQL=N'DROP TRIGGER dbo.'+QUOTENAME(@Trigger); EXEC sys.sp_executesql @SQL; SET @Created=0;
END TRY BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 IF @Created=1 AND OBJECT_ID(N'dbo.'+@Trigger,'TR') IS NOT NULL BEGIN SET @SQL=N'DROP TRIGGER dbo.'+QUOTENAME(@Trigger); EXEC sys.sp_executesql @SQL; END;
 THROW;
END CATCH;
-- Retry the exact failed key after the fault is removed; then repeat and check no duplicate decision.
EXEC api.SP_ApprovalDecisions_Approve @Approver2,@R5,1,NULL,@FaultKey;
EXEC api.SP_ApprovalDecisions_Approve @Approver2,@R5,1,NULL,@FaultKey;
IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE PublicID=@R5 AND Status='Approved') OR (SELECT COUNT(*) FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID JOIN dbo.Requests r ON r.RequestID=s.RequestID WHERE r.PublicID=@R5)<>1 OR (SELECT COUNT(*) FROM dbo.AuditLogs WHERE OperationKey=@FaultKey)<>1 THROW 51999,'Rollback retry/idempotency failed.',1;
PRINT 'PASS: failure-injection rollback, retry and RBAC';

-- Refresh tokens: independent sessions, reuse revokes only one family.
DECLARE @T1 BINARY(32)=HASHBYTES('SHA2_256',CONVERT(VARCHAR(36),NEWID())),@T2 BINARY(32)=HASHBYTES('SHA2_256',CONVERT(VARCHAR(36),NEWID())),@T3 BINARY(32)=HASHBYTES('SHA2_256',CONVERT(VARCHAR(36),NEWID())),@F1 UNIQUEIDENTIFIER=NEWID(),@F2 UNIQUEIDENTIFIER=NEWID(),@Expiry DATETIME2(3)=DATEADD(DAY,1,SYSUTCDATETIME());
EXEC api.SP_RefreshTokens_Create @Requester,@T1,@F1,@Expiry;
EXEC api.SP_RefreshTokens_Create @Requester,@T3,@F2,@Expiry;
EXEC api.SP_RefreshTokens_Rotate @T1,@T2,@Expiry;
EXEC api.SP_RefreshTokens_Rotate @T1,@T2,@Expiry;
IF EXISTS(SELECT 1 FROM dbo.RefreshTokens WHERE FamilyID=@F1 AND RevokedAt IS NULL) OR NOT EXISTS(SELECT 1 FROM dbo.RefreshTokens WHERE FamilyID=@F2 AND RevokedAt IS NULL) THROW 51999,'Refresh reuse isolation failed.',1;
EXEC api.SP_RefreshTokens_Revoke @Requester,@T3;
-- All generated requests ended correctly and no pending stage survives a terminal request.
IF EXISTS(SELECT 1 FROM dbo.Requests r JOIN dbo.RequestSteps s ON s.RequestID=r.RequestID WHERE r.PublicID IN (@R1,@R2,@R3,@R4,@R5) AND r.Status IN ('Approved','Rejected','Cancelled') AND s.Status IN ('Waiting','Pending')) THROW 51999,'Terminal stage mismatch.',1;
SELECT PublicID,Status,CurrentStepOrder FROM dbo.Requests WHERE PublicID IN (@R1,@R2,@R3,@R4,@R5) ORDER BY PublicID;
PRINT 'PASS: ApprovalFlow single-session smoke tests';
GO

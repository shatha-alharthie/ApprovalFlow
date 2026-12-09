-- SQL Server 2022; dedicated DEVELOPMENT database only; requires active Admin.
-- See README for exact SSMS instructions. Repeat the whole batch in separate windows,
-- with identical RunTag and CaseName; change Mode to Setup, Gate, A, B, Verify.
-- Gate waits for two actual blocked application-lock requests before releasing them.
USE ApprovalFlowDB;
GO
SET NOCOUNT ON; SET XACT_ABORT OFF;
DECLARE @RunTag VARCHAR(12)='run001', @CaseName VARCHAR(12)='Decision', @Mode VARCHAR(12)='Setup';
-- For workers, optionally set a shared future SERVER-LOCAL time (e.g. '15:20:00').
DECLARE @StartAt TIME(0)=NULL;
IF @RunTag IS NULL OR LEN(@RunTag)=0 OR @RunTag COLLATE Latin1_General_100_BIN2 LIKE '%[^a-zA-Z0-9]%' OR @CaseName NOT IN ('Decision','Publish') OR @Mode NOT IN ('Setup','Gate','A','B','Verify') THROW 51999,'Invalid test configuration.',1;
IF @@TRANCOUNT<>0 THROW 51999,'Use a separate connection with no open transaction.',1;
DECLARE @Tag VARCHAR(24)='C_'+@RunTag+'_'+@CaseName,@Code VARCHAR(30),@Title NVARCHAR(200),@Admin CHAR(9),@Requester CHAR(9),@Approver CHAR(9),@Approver2 CHAR(9),@Type CHAR(6),@W1 CHAR(6),@W2 CHAR(6),@Req CHAR(6),@K UNIQUEIDENTIFIER=NEWID();
SET @Code=@Tag; SET @Title=N'Concurrency '+@Tag;
SELECT TOP(1) @Admin=u.PublicID FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE r.Name='Admin' AND u.IsActive=1 ORDER BY u.UserID;
IF @Admin IS NULL THROW 51999,'Bootstrap an active administrator first.',1;
IF @Mode='Setup'
BEGIN
 IF EXISTS(SELECT 1 FROM dbo.RequestTypes WHERE Code=@Code) THROW 51999,'RunTag already used for this case; select a new tag.',1;
 DECLARE @Hash VARCHAR(255)='$2y$12$uCVsrBnGWMYNy5Ec0SiCQuqQ5un.zQdsLZHQ8PumknoJt0lZsuTf.',@Username NVARCHAR(100);
 SET @Username=@Tag+'_R'; EXEC api.SP_Users_Create @Admin,N'Concurrency requester',@Username,@Hash,'Requester';
 SET @Username=@Tag+'_A'; EXEC api.SP_Users_Create @Admin,N'Concurrency approver',@Username,@Hash,'Approver';
 SET @Username=@Tag+'_B'; EXEC api.SP_Users_Create @Admin,N'Concurrency approver 2',@Username,@Hash,'Approver';
 SELECT @Requester=PublicID FROM dbo.Users WHERE Username=@Tag+'_R'; SELECT @Approver=PublicID FROM dbo.Users WHERE Username=@Tag+'_A'; SELECT @Approver2=PublicID FROM dbo.Users WHERE Username=@Tag+'_B';
 EXEC api.SP_RequestTypes_Create @Admin,@Code,N'Concurrency test type',@K; SELECT @Type=PublicID FROM dbo.RequestTypes WHERE Code=@Code;
 SET @K=NEWID(); EXEC api.SP_Workflows_CreateVersion @Admin,@Type,N'Race v1',@K;
 SELECT @W1=w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=1;
 SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W1,1,N'First version step',@Approver,@K;
 SET @K=NEWID(); EXEC api.SP_Workflows_Publish @Admin,@W1,@K;
 SET @K=NEWID(); EXEC api.SP_Requests_Create @Requester,@Type,@Title,N'Concurrent test',@K; SELECT @Req=PublicID FROM dbo.Requests WHERE Title=@Title;
 IF @CaseName='Decision' BEGIN SET @K=NEWID(); EXEC api.SP_Requests_Submit @Requester,@Req,@K; END;
 ELSE BEGIN
  SET @K=NEWID(); EXEC api.SP_Workflows_CreateVersion @Admin,@Type,N'Race v2',@K;
  SELECT @W2=w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=2;
  SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W2,1,N'Second version step',@Approver2,@K;
  SET @K=NEWID(); EXEC api.SP_WorkflowSteps_Add @Admin,@W2,2,N'Second version extra step',@Approver,@K;
 END;
 SELECT @Req AS RequestPublicID,@W1 AS WorkflowV1,@W2 AS WorkflowV2;
 PRINT 'Setup complete. Start Gate, then workers A and B.';
 RETURN;
END;
SELECT @Requester=PublicID FROM dbo.Users WHERE Username=@Tag+'_R'; SELECT @Approver=PublicID FROM dbo.Users WHERE Username=@Tag+'_A';
SELECT @Type=PublicID FROM dbo.RequestTypes WHERE Code=@Code;
SELECT @Req=PublicID FROM dbo.Requests WHERE Title=@Title;
SELECT @W1=w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=1;
SELECT @W2=w.PublicID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@Type AND w.Version=2;
IF @Req IS NULL OR @Requester IS NULL OR @Approver IS NULL OR @W1 IS NULL OR (@CaseName='Publish' AND @W2 IS NULL) THROW 51999,'Run Setup first with matching RunTag/CaseName.',1;
IF @Mode='Gate'
BEGIN
 DECLARE @rc INT,@release INT,@waiters INT=0,@deadline DATETIME2(3)=DATEADD(SECOND,45,SYSUTCDATETIME()),@firstWait DATETIME2(3)=NULL;
 -- Separate session-owned lock, same resource/principal as production transaction-owned lock.
 EXEC @rc=sys.sp_getapplock @Resource=N'ApprovalFlow:business-write',@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=1000;
 IF @rc<0 THROW 51999,'Could not acquire test gate.',1;
 BEGIN TRY
  RAISERROR('Gate acquired: start both workers now (or schedule a shared StartAt).',10,1) WITH NOWAIT;
  WHILE SYSUTCDATETIME()<@deadline
  BEGIN
   SELECT @waiters=COUNT(DISTINCT request_session_id) FROM sys.dm_tran_locks WHERE resource_database_id=DB_ID() AND resource_type='APPLICATION' AND resource_description LIKE '%ApprovalFlow:business-write%' AND request_status IN ('WAIT','CONVERT') AND request_session_id<>@@SPID;
   IF @waiters>=2 BREAK;
   IF @waiters=1 AND @firstWait IS NULL SET @firstWait=SYSUTCDATETIME();
   IF @firstWait IS NOT NULL AND DATEDIFF(MILLISECOND,@firstWait,SYSUTCDATETIME())>=7000 BREAK;
   WAITFOR DELAY '00:00:00.100';
  END;
  EXEC @release=sys.sp_releaseapplock @Resource=N'ApprovalFlow:business-write',@LockOwner='Session';
  IF @release<0 THROW 51999,'Gate release failed; close this connection.',1;
 END TRY BEGIN CATCH
  IF APPLOCK_MODE('public','ApprovalFlow:business-write','Session')<>'NoLock' EXEC sys.sp_releaseapplock @Resource=N'ApprovalFlow:business-write',@LockOwner='Session';
  THROW;
 END CATCH;
 SELECT @waiters AS ConcurrentBlockedWorkers;
 IF @waiters<2 THROW 51999,'Overlap not observed; use new RunTag and repeat with synchronized workers.',1;
 PRINT 'PASS: two simultaneous lock waiters observed';
 RETURN;
END;
IF @Mode IN ('A','B')
BEGIN
 IF @StartAt IS NOT NULL WAITFOR TIME @StartAt;
 BEGIN TRY
  IF @CaseName='Decision'
  BEGIN
   IF @Mode='A' EXEC api.SP_ApprovalDecisions_Approve @Approver,@Req,1,NULL,@K;
   ELSE EXEC api.SP_ApprovalDecisions_Reject @Approver,@Req,1,N'Concurrent rejection',@K;
  END
  ELSE BEGIN
   IF @Mode='A' EXEC api.SP_Workflows_Publish @Admin,@W2,@K;
   ELSE EXEC api.SP_Requests_Submit @Requester,@Req,@K;
  END;
  SELECT @Mode AS Worker,'Accepted' AS Outcome,@K AS OperationKey;
 END TRY BEGIN CATCH
  IF @CaseName='Decision' AND ERROR_NUMBER()=51006 SELECT @Mode AS Worker,'Expected conflict' AS Outcome,ERROR_NUMBER() AS ErrorNumber,@K AS OperationKey;
  ELSE THROW;
 END CATCH;
 RETURN;
END;
-- Verify only after both workers finish; Gate PASS is required separately to claim overlap.
DECLARE @RequestID BIGINT=(SELECT RequestID FROM dbo.Requests WHERE PublicID=@Req),@Status VARCHAR(20),@WorkflowID INT,@TypeID INT;
SELECT @Status=Status,@WorkflowID=WorkflowID,@TypeID=RequestTypeID FROM dbo.Requests WHERE RequestID=@RequestID;
IF @CaseName='Decision'
BEGIN
 IF @Status NOT IN ('Approved','Rejected') OR (SELECT COUNT(*) FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID WHERE s.RequestID=@RequestID)<>1 OR NOT EXISTS(SELECT 1 FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID WHERE s.RequestID=@RequestID AND d.Decision=@Status AND s.Status=@Status) OR (SELECT COUNT(*) FROM dbo.AuditLogs WHERE EntityType='Request' AND EntityID=@RequestID AND Action IN ('ApprovalDecisions_Approve','ApprovalDecisions_Reject'))<>1 THROW 51999,'Concurrent decision invariant failed.',1;
END
ELSE BEGIN
 IF @Status<>'Pending' OR (SELECT COUNT(*) FROM dbo.Workflows WHERE RequestTypeID=@TypeID AND IsActive=1)<>1 OR NOT EXISTS(SELECT 1 FROM dbo.Workflows WHERE RequestTypeID=@TypeID AND PublicID=@W2 AND IsActive=1) OR NOT EXISTS(SELECT 1 FROM dbo.Workflows WHERE WorkflowID=@WorkflowID AND RequestTypeID=@TypeID AND PublicID IN (@W1,@W2)) OR NOT EXISTS(SELECT 1 FROM dbo.RequestSteps WHERE RequestID=@RequestID AND Status='Pending' AND StepOrder=1) OR EXISTS(SELECT StepOrder,Name,ApproverID FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID EXCEPT SELECT StepOrder,Name,ApproverID FROM dbo.RequestSteps WHERE RequestID=@RequestID) OR EXISTS(SELECT StepOrder,Name,ApproverID FROM dbo.RequestSteps WHERE RequestID=@RequestID EXCEPT SELECT StepOrder,Name,ApproverID FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID) THROW 51999,'Publish/submit snapshot invariant failed.',1;
END;
SELECT r.PublicID,r.Status,w.Version AS SnapshotVersion,r.CurrentStepOrder FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@RequestID;
PRINT 'PASS: concurrency final-state invariants (require separate Gate PASS and worker results)';
GO

-- Run as DBA on the development database after smoke tests.
USE ApprovalFlowDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT OFF;
IF USER_ID('ApprovalFlowPermissionProbe') IS NOT NULL THROW 51999,'Probe user already exists; inspect before running.',1;
DECLARE @Admin CHAR(9);
SELECT TOP (1) @Admin=u.PublicID FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE r.Name='Admin' AND u.IsActive=1 ORDER BY u.UserID;
IF @Admin IS NULL THROW 51999,'An active admin is required.',1;
CREATE TABLE #Results (CheckName NVARCHAR(100) NOT NULL, Result VARCHAR(4) NOT NULL, ErrorNumber INT NULL);
DECLARE @Checks TABLE (ID INT IDENTITY PRIMARY KEY, CheckName NVARCHAR(100), Statement NVARCHAR(MAX), ExpectedError INT NULL);
INSERT @Checks(CheckName,Statement,ExpectedError) VALUES
(N'Direct SELECT denied',N'SELECT TOP(1) * FROM dbo.Users;',229),
(N'Direct INSERT denied',N'INSERT dbo.Roles(Name) VALUES (''Admin'');',229),
(N'Direct UPDATE denied',N'UPDATE dbo.Requests SET Title=Title WHERE 1=0;',229),
(N'Direct DELETE denied',N'DELETE dbo.Requests WHERE 1=0;',229),
(N'Audit UPDATE denied',N'UPDATE dbo.AuditLogs SET Action=Action WHERE 1=0;',229),
(N'Audit DELETE denied',N'DELETE dbo.AuditLogs WHERE 1=0;',229),
(N'Decision UPDATE denied',N'UPDATE dbo.ApprovalDecisions SET Decision=Decision WHERE 1=0;',229),
(N'Decision DELETE denied',N'DELETE dbo.ApprovalDecisions WHERE 1=0;',229),
(N'Internal procedure denied',N'EXEC internal.SP_WriteLock;',229),
(N'DBA procedure denied',N'EXEC dbo.SP_BootstrapAdmin NULL,NULL,NULL;',229),
(N'API procedure allowed',N'EXEC api.SP_RequestTypes_List @ActorPublicID=@Admin;',NULL);
DECLARE @ID INT=1,@Name NVARCHAR(100),@Statement NVARCHAR(MAX),@Expected INT,@Actual INT,@Impersonated BIT=0;
BEGIN TRY
 CREATE USER ApprovalFlowPermissionProbe WITHOUT LOGIN;
 ALTER ROLE ApprovalFlowApp ADD MEMBER ApprovalFlowPermissionProbe;
 WHILE @ID<=(SELECT MAX(ID) FROM @Checks)
 BEGIN
  SELECT @Name=CheckName,@Statement=Statement,@Expected=ExpectedError FROM @Checks WHERE ID=@ID;
  SET @Actual=NULL;
  EXECUTE AS USER='ApprovalFlowPermissionProbe'; SET @Impersonated=1;
  BEGIN TRY EXEC sys.sp_executesql @Statement,N'@Admin CHAR(9)',@Admin; END TRY BEGIN CATCH SET @Actual=ERROR_NUMBER(); END CATCH;
  REVERT; SET @Impersonated=0;
  INSERT #Results VALUES(@Name,CASE WHEN @Expected=@Actual OR (@Expected IS NULL AND @Actual IS NULL) THEN 'PASS' ELSE 'FAIL' END,@Actual);
  SET @ID+=1;
 END;
 DROP USER ApprovalFlowPermissionProbe;
END TRY BEGIN CATCH
 IF @Impersonated=1 REVERT;
 IF USER_ID('ApprovalFlowPermissionProbe') IS NOT NULL DROP USER ApprovalFlowPermissionProbe;
 THROW;
END CATCH;
SELECT * FROM #Results ORDER BY CheckName;
IF EXISTS(SELECT 1 FROM #Results WHERE Result='FAIL') THROW 51999,'Permission checks failed.',1;
DROP TABLE #Results;
-- Public ID storage, sequence ranges, and public parameter widths.
IF EXISTS (SELECT 1 FROM (VALUES ('Users',9),('RequestTypes',6),('Workflows',6),('Requests',6)) x(TableName,Width) WHERE ISNULL(COL_LENGTH('dbo.'+x.TableName,'PublicID'),0)<>x.Width) THROW 51999,'Public ID column width mismatch.',1;
IF EXISTS(SELECT 1 FROM dbo.Users WHERE LEN(PublicID)<>9 OR PublicID COLLATE Latin1_General_100_BIN2 LIKE '%[^0-9]%' OR LEFT(PublicID,1)='0') OR EXISTS(SELECT 1 FROM (SELECT PublicID FROM dbo.RequestTypes UNION ALL SELECT PublicID FROM dbo.Workflows UNION ALL SELECT PublicID FROM dbo.Requests) p WHERE LEN(PublicID)<>6 OR PublicID COLLATE Latin1_General_100_BIN2 LIKE '%[^0-9]%' OR LEFT(PublicID,1)='0') THROW 51999,'Public ID values invalid.',1;
IF (SELECT COUNT(*) FROM sys.sequences WHERE schema_id=SCHEMA_ID('dbo') AND is_cycling=0 AND ((name='Seq_Users' AND CONVERT(BIGINT,minimum_value)=100000000 AND CONVERT(BIGINT,maximum_value)=999999999) OR (name IN ('Seq_RequestTypes','Seq_Workflows','Seq_Requests') AND CONVERT(BIGINT,minimum_value)=100000 AND CONVERT(BIGINT,maximum_value)=999999)))<>4 THROW 51999,'Public ID sequence bounds invalid.',1;
IF EXISTS(SELECT 1 FROM sys.parameters p JOIN sys.procedures o ON o.object_id=p.object_id WHERE o.schema_id IN (SCHEMA_ID('api'),SCHEMA_ID('internal')) AND ((p.name IN ('@ActorPublicID','@UserPublicID','@ApproverPublicID') AND (p.max_length<>9 OR TYPE_NAME(p.user_type_id)<>'char')) OR (p.name IN ('@TypePublicID','@WorkflowPublicID','@RequestPublicID') AND (p.max_length<>6 OR TYPE_NAME(p.user_type_id)<>'char')))) THROW 51999,'Procedure Public ID parameter width mismatch.',1;
PRINT 'PASS: Public ID columns, values, sequence bounds and parameter widths';
-- Verify immutable-history triggers independently using a DBA identity.
IF EXISTS(SELECT 1 FROM dbo.AuditLogs)
BEGIN TRY BEGIN TRANSACTION; UPDATE dbo.AuditLogs SET Action=Action WHERE AuditLogID=(SELECT MIN(AuditLogID) FROM dbo.AuditLogs); ROLLBACK; THROW 51999,'Audit trigger failed.',1; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; IF ERROR_NUMBER()<>51009 THROW; END CATCH;
IF EXISTS(SELECT 1 FROM dbo.ApprovalDecisions)
BEGIN TRY BEGIN TRANSACTION; DELETE dbo.ApprovalDecisions WHERE DecisionID=(SELECT MIN(DecisionID) FROM dbo.ApprovalDecisions); ROLLBACK; THROW 51999,'Decision trigger failed.',1; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; IF ERROR_NUMBER()<>51009 THROW; END CATCH;
-- Independently exercise the other history operations using a DBA identity.
IF EXISTS(SELECT 1 FROM dbo.AuditLogs)
BEGIN TRY BEGIN TRANSACTION; DELETE dbo.AuditLogs WHERE AuditLogID=(SELECT MIN(AuditLogID) FROM dbo.AuditLogs); ROLLBACK; THROW 51999,'Audit DELETE trigger failed.',1; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; IF ERROR_NUMBER()<>51009 THROW; END CATCH;
IF EXISTS(SELECT 1 FROM dbo.ApprovalDecisions)
BEGIN TRY BEGIN TRANSACTION; UPDATE dbo.ApprovalDecisions SET Decision=Decision WHERE DecisionID=(SELECT MIN(DecisionID) FROM dbo.ApprovalDecisions); ROLLBACK; THROW 51999,'Decision UPDATE trigger failed.',1; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; IF ERROR_NUMBER()<>51009 THROW; END CATCH;
-- Reconcile persisted request state against snapshot, decisions and stage order.
DECLARE @StateMismatches INT,@DecisionMismatches INT,@SnapshotMismatches INT,@OrderMismatches INT;
SELECT @StateMismatches=COUNT(*) FROM dbo.Requests r OUTER APPLY (
 SELECT COUNT(*) AS Total,COUNT(CASE WHEN Status='Pending' THEN 1 END) AS PendingCount,COUNT(CASE WHEN Status='Waiting' THEN 1 END) AS WaitingCount,
 COUNT(CASE WHEN Status='Approved' THEN 1 END) AS ApprovedCount,COUNT(CASE WHEN Status='Rejected' THEN 1 END) AS RejectedCount,
 COUNT(CASE WHEN Status='Skipped' THEN 1 END) AS SkippedCount, MIN(CASE WHEN Status='Pending' THEN StepOrder END) AS PendingOrder
 FROM dbo.RequestSteps s WHERE s.RequestID=r.RequestID) x
WHERE (r.WorkflowID IS NULL AND x.Total<>0) OR (r.WorkflowID IS NOT NULL AND x.Total=0)
 OR (r.Status='Pending' AND (x.PendingCount<>1 OR x.PendingOrder<>r.CurrentStepOrder OR x.RejectedCount<>0 OR x.SkippedCount<>0))
 OR (r.Status='Approved' AND (x.Total=0 OR x.ApprovedCount<>x.Total))
 OR (r.Status='Rejected' AND (x.RejectedCount<>1 OR x.PendingCount<>0 OR x.WaitingCount<>0))
 OR (r.Status='Cancelled' AND (x.ApprovedCount<>0 OR x.RejectedCount<>0 OR x.PendingCount<>0 OR x.WaitingCount<>0));
SELECT @DecisionMismatches=COUNT(*) FROM dbo.RequestSteps s JOIN dbo.Requests r ON r.RequestID=s.RequestID LEFT JOIN dbo.ApprovalDecisions d ON d.RequestStepID=s.RequestStepID
WHERE (s.Status IN ('Approved','Rejected') AND (d.DecisionID IS NULL OR d.Decision<>s.Status OR d.ActorID<>s.ApproverID OR d.ActorID=r.RequesterID))
 OR (s.Status NOT IN ('Approved','Rejected') AND d.DecisionID IS NOT NULL);
SELECT @SnapshotMismatches=COUNT(*) FROM dbo.Requests r WHERE r.WorkflowID IS NOT NULL AND (
 EXISTS(SELECT StepOrder,Name,ApproverID FROM dbo.WorkflowSteps WHERE WorkflowID=r.WorkflowID EXCEPT SELECT StepOrder,Name,ApproverID FROM dbo.RequestSteps WHERE RequestID=r.RequestID)
 OR EXISTS(SELECT StepOrder,Name,ApproverID FROM dbo.RequestSteps WHERE RequestID=r.RequestID EXCEPT SELECT StepOrder,Name,ApproverID FROM dbo.WorkflowSteps WHERE WorkflowID=r.WorkflowID));
SELECT @OrderMismatches=COUNT(*) FROM dbo.RequestSteps s WHERE s.Status IN ('Pending','Approved','Rejected') AND EXISTS(SELECT 1 FROM dbo.RequestSteps b WHERE b.RequestID=s.RequestID AND b.StepOrder<s.StepOrder AND b.Status<>'Approved');
SELECT @StateMismatches AS StateMismatches,@DecisionMismatches AS DecisionMismatches,@SnapshotMismatches AS SnapshotMismatches,@OrderMismatches AS OrderMismatches;
IF @StateMismatches+@DecisionMismatches+@SnapshotMismatches+@OrderMismatches<>0 THROW 51999,'Reconciliation failed.',1;
PRINT 'PASS: ApprovalFlow pre-DAL security and reconciliation checks';
GO

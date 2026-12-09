-- ApprovalFlowDB v1 -> v2. Run as DBA, in a maintenance window, after backup.
-- Stops if the original six-digit schema is not present. Does not rewrite history.
USE ApprovalFlowDB;
GO
SET NOCOUNT ON; SET XACT_ABORT ON;
SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON; SET ANSI_PADDING ON; SET ANSI_WARNINGS ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ARITHABORT ON; SET NUMERIC_ROUNDABORT OFF;
IF @@TRANCOUNT<>0 THROW 51999,'Run without an ambient transaction.',1;
IF COL_LENGTH('dbo.Users','PublicID')<>6 OR COL_LENGTH('dbo.Users','PublicID') IS NULL OR OBJECT_ID('internal.SP_WriteLock','P') IS NULL OR OBJECT_ID('api.SP_AuditLogs_List','P') IS NULL
 THROW 51999,'Expected ApprovalFlowDB v1 schema; migration not applicable.',1;
BEGIN TRY
 BEGIN TRANSACTION;
 EXEC internal.SP_WriteLock;
 IF COL_LENGTH('dbo.Users','PublicID')<>6 THROW 51999,'Schema already changed.',1;
 IF EXISTS(SELECT 1 FROM dbo.Users WHERE LEN(PublicID)<>6 OR PublicID COLLATE Latin1_General_100_BIN2 LIKE '%[^0-9]%' OR PublicID<'100000') THROW 51999,'Unexpected legacy user ID.',1;
 DECLARE @UQ SYSNAME,@DF SYSNAME,@DDL NVARCHAR(MAX);
 SELECT @UQ=k.name FROM sys.key_constraints k JOIN sys.index_columns i ON i.object_id=k.parent_object_id AND i.index_id=k.unique_index_id JOIN sys.columns c ON c.object_id=i.object_id AND c.column_id=i.column_id WHERE k.parent_object_id=OBJECT_ID('dbo.Users') AND k.type='UQ' AND c.name='PublicID' AND i.key_ordinal=1 AND NOT EXISTS(SELECT 1 FROM sys.index_columns j WHERE j.object_id=i.object_id AND j.index_id=i.index_id AND j.key_ordinal>1);
 SELECT @DF=d.name FROM sys.default_constraints d JOIN sys.columns c ON c.object_id=d.parent_object_id AND c.column_id=d.parent_column_id WHERE d.parent_object_id=OBJECT_ID('dbo.Users') AND c.name='PublicID';
 IF @UQ IS NULL OR @DF IS NULL THROW 51999,'Unexpected user ID constraints.',1;
 SET @DDL=N'ALTER TABLE dbo.Users DROP CONSTRAINT '+QUOTENAME(@UQ)+N', '+QUOTENAME(@DF)+N';'; EXEC sys.sp_executesql @DDL;
 ALTER TABLE dbo.Users ALTER COLUMN PublicID CHAR(9) NOT NULL;
 -- Injective mapping: six-digit ID 123456 becomes 100123456.
 EXEC sys.sp_executesql N'UPDATE dbo.Users SET PublicID=''100''+RTRIM(PublicID);';
 ALTER TABLE dbo.Users ADD CONSTRAINT UQ_Users_PublicID UNIQUE(PublicID);
 DROP SEQUENCE dbo.Seq_Users;
 EXEC sys.sp_executesql N'CREATE SEQUENCE dbo.Seq_Users AS INT START WITH 101000000 INCREMENT BY 1 MINVALUE 100000000 MAXVALUE 999999999 NO CYCLE;';
 EXEC sys.sp_executesql N'ALTER TABLE dbo.Users ADD CONSTRAINT DF_Users_PublicID DEFAULT (NEXT VALUE FOR dbo.Seq_Users) FOR PublicID;';
 ALTER TABLE dbo.Users ADD CONSTRAINT CK_Users_PublicID CHECK (LEN(PublicID)=9 AND PublicID COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%' AND LEFT(PublicID,1)<>'0');
 ALTER TABLE dbo.RequestTypes ADD CONSTRAINT CK_RequestTypes_PublicID CHECK (LEN(PublicID)=6 AND PublicID COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%' AND LEFT(PublicID,1)<>'0');
 ALTER TABLE dbo.Workflows ADD CONSTRAINT CK_Workflows_PublicID CHECK (LEN(PublicID)=6 AND PublicID COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%' AND LEFT(PublicID,1)<>'0');
 ALTER TABLE dbo.Requests ADD CONSTRAINT CK_Requests_PublicID CHECK (LEN(PublicID)=6 AND PublicID COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%' AND LEFT(PublicID,1)<>'0');
 EXEC sys.sp_executesql N'ALTER PROCEDURE internal.SP_Authorization_Validate
 @ActorPublicID CHAR(9), @RequiredRole VARCHAR(30)=NULL, @ActorID INT OUTPUT, @ActorRole VARCHAR(30) OUTPUT
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 SET @ActorID=NULL; SET @ActorRole=NULL;
 SELECT @ActorID=u.UserID,@ActorRole=r.Name FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.PublicID=@ActorPublicID AND u.IsActive=1;
 IF @ActorID IS NULL THROW 51001, ''Inactive or unknown actor.'', 1;
 IF @RequiredRole IS NOT NULL AND @ActorRole<>@RequiredRole THROW 51002, ''Forbidden.'', 1;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE internal.SP_Idempotency_Check
 @ActorID INT, @Action VARCHAR(50), @OperationKey UNIQUEIDENTIFIER, @PayloadHash BINARY(32), @Result NVARCHAR(MAX) OUTPUT, @LegacyPayloadHash BINARY(32)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @OperationKey IS NULL THROW 51003, ''Idempotency key required.'', 1;
 SET @Result=NULL; DECLARE @PreviousHash BINARY(32);
 SELECT @PreviousHash=PayloadHash,@Result=OperationResult FROM dbo.AuditLogs WHERE ActorID=@ActorID AND Action=@Action AND OperationKey=@OperationKey;
 IF @PreviousHash IS NOT NULL AND @PreviousHash<>@PayloadHash AND (@LegacyPayloadHash IS NULL OR @PreviousHash<>@LegacyPayloadHash) THROW 51004, ''Idempotency key payload conflict.'', 1;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Users_Create
 @ActorPublicID CHAR(9), @FullName NVARCHAR(150), @Username NVARCHAR(100), @PasswordHash VARCHAR(255), @Role VARCHAR(30)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  IF @PasswordHash IS NULL OR LEN(@PasswordHash)<>60 OR LEFT(@PasswordHash,4) NOT IN (''$2a$'',''$2b$'',''$2y$'') THROW 51003,''BCrypt hash required.'',1;
  DECLARE @RoleID INT=(SELECT RoleID FROM dbo.Roles WHERE Name=@Role);
  IF @RoleID IS NULL THROW 51003,''Invalid role.'',1;
  INSERT dbo.Users(FullName,Username,PasswordHash,RoleID) VALUES(TRIM(@FullName),TRIM(@Username),@PasswordHash,@RoleID);
  SET @EntityID=SCOPE_IDENTITY(); SET @Result=(SELECT PublicID,FullName,Username,IsActive FROM dbo.Users WHERE UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@EntityID,''Users_Create'',@Old,@New;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Users_Update
 @ActorPublicID CHAR(9), @UserPublicID CHAR(9), @FullName NVARCHAR(150), @Username NVARCHAR(100)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  SELECT @EntityID=UserID FROM dbo.Users WHERE PublicID=@UserPublicID;
 SET @Old=(SELECT PublicID,FullName,Username FROM dbo.Users WHERE UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @EntityID IS NULL THROW 51005,''User not found.'',1;
  UPDATE dbo.Users SET FullName=TRIM(@FullName),Username=TRIM(@Username) WHERE UserID=@EntityID;
  SET @Result=(SELECT PublicID,FullName,Username,IsActive FROM dbo.Users WHERE UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@EntityID,''Users_Update'',@Old,@New;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Users_SetActive
 @ActorPublicID CHAR(9), @UserPublicID CHAR(9), @IsActive BIT
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @OldRole VARCHAR(30),@OldActive BIT;
  SELECT @EntityID=u.UserID,@OldRole=r.Name,@OldActive=u.IsActive FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.PublicID=@UserPublicID;
  IF @EntityID IS NULL THROW 51005,''User not found.'',1;
  SET @Old=(SELECT @OldRole AS Role,@OldActive AS IsActive FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @EntityID=@ActorID AND @IsActive=0 THROW 51006,''Cannot remove own administrative access.'',1;
  IF @IsActive=0 AND EXISTS(SELECT 1 FROM dbo.RequestSteps WHERE ApproverID=@EntityID AND Status IN (''Waiting'',''Pending'')) THROW 51006,''Approver has unfinished stages.'',1;
  IF @IsActive=0 AND EXISTS(SELECT 1 FROM dbo.Requests WHERE RequesterID=@EntityID AND Status=''Pending'') THROW 51006,''Requester has pending requests.'',1;
  UPDATE dbo.Users SET IsActive=@IsActive WHERE UserID=@EntityID;
  UPDATE dbo.RefreshTokens SET RevokedAt=SYSUTCDATETIME() WHERE UserID=@EntityID AND RevokedAt IS NULL;
  SET @Result=(SELECT PublicID,FullName,Username,IsActive FROM dbo.Users WHERE UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=(SELECT u.PublicID,u.IsActive,r.Name AS Role FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@EntityID,''Users_SetActive'',@Old,@New;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Users_ChangeRole
 @ActorPublicID CHAR(9), @UserPublicID CHAR(9), @Role VARCHAR(30)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @OldRole VARCHAR(30),@OldActive BIT;
  SELECT @EntityID=u.UserID,@OldRole=r.Name,@OldActive=u.IsActive FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.PublicID=@UserPublicID;
  IF @EntityID IS NULL THROW 51005,''User not found.'',1;
  SET @Old=(SELECT @OldRole AS Role,@OldActive AS IsActive FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @EntityID=@ActorID AND @Role<>''Admin'' THROW 51006,''Cannot remove own administrative access.'',1;
  IF @Role<>''Approver'' AND EXISTS(SELECT 1 FROM dbo.RequestSteps WHERE ApproverID=@EntityID AND Status IN (''Waiting'',''Pending'')) THROW 51006,''Approver has unfinished stages.'',1;
  IF @Role<>''Requester'' AND EXISTS(SELECT 1 FROM dbo.Requests WHERE RequesterID=@EntityID AND Status=''Pending'') THROW 51006,''Requester has pending requests.'',1;
  DECLARE @RoleID INT=(SELECT RoleID FROM dbo.Roles WHERE Name=@Role); IF @RoleID IS NULL THROW 51003,''Invalid role.'',1; UPDATE dbo.Users SET RoleID=@RoleID WHERE UserID=@EntityID;
  UPDATE dbo.RefreshTokens SET RevokedAt=SYSUTCDATETIME() WHERE UserID=@EntityID AND RevokedAt IS NULL;
  SET @Result=(SELECT PublicID,FullName,Username,IsActive FROM dbo.Users WHERE UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=(SELECT u.PublicID,u.IsActive,r.Name AS Role FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.UserID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@EntityID,''Users_ChangeRole'',@Old,@New;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Users_GetByPublicID
 @ActorPublicID CHAR(9), @UserPublicID CHAR(9)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorPublicID<>@UserPublicID AND @ActorRole<>''Admin'' THROW 51002,''Forbidden.'',1;
 SELECT u.PublicID,u.FullName,u.Username,u.IsActive,r.Name AS Role FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.PublicID=@UserPublicID;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Users_List
 @ActorPublicID CHAR(9), @Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Admin'' THROW 51002,''Forbidden.'',1;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT u.PublicID,u.FullName,u.Username,u.IsActive,r.Name AS Role FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID ORDER BY u.UserID OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RefreshTokens_Create
 @UserPublicID CHAR(9), @TokenHash BINARY(32), @FamilyID UNIQUEIDENTIFIER, @ExpiresAt DATETIME2(3)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock;
 DECLARE @ActorID INT,@Role VARCHAR(30); EXEC internal.SP_Authorization_Validate @UserPublicID,NULL,@ActorID OUTPUT,@Role OUTPUT;
 IF @ExpiresAt<=SYSUTCDATETIME() OR @ExpiresAt>DATEADD(DAY,7,SYSUTCDATETIME()) THROW 51003,''Invalid refresh expiry.'',1;
 INSERT dbo.RefreshTokens(UserID,TokenHash,FamilyID,ExpiresAt) VALUES(@ActorID,@TokenHash,@FamilyID,@ExpiresAt);
 EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@ActorID,''SessionCreated'';
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RefreshTokens_Rotate
 @OldHash BINARY(32), @NewHash BINARY(32), @ExpiresAt DATETIME2(3)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock;
 DECLARE @TokenID BIGINT,@UserID INT,@FamilyID UNIQUEIDENTIFIER,@OldExpiry DATETIME2(3),@Revoked DATETIME2(3),@PublicID CHAR(9),@Role VARCHAR(30),@Active BIT;
 SELECT @TokenID=t.TokenID,@UserID=t.UserID,@FamilyID=t.FamilyID,@OldExpiry=t.ExpiresAt,@Revoked=t.RevokedAt,@PublicID=u.PublicID,@Role=r.Name,@Active=u.IsActive FROM dbo.RefreshTokens t JOIN dbo.Users u ON u.UserID=t.UserID JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE t.TokenHash=@OldHash;
 IF @TokenID IS NULL THROW 51001,''Invalid refresh token.'',1;
 IF @Revoked IS NOT NULL BEGIN
  UPDATE dbo.RefreshTokens SET RevokedAt=SYSUTCDATETIME() WHERE FamilyID=@FamilyID AND RevokedAt IS NULL;
  EXEC internal.SP_AuditLogs_Insert @UserID,''User'',@UserID,''RefreshReplay'';
  COMMIT; SELECT ''Replay'' AS Outcome,CAST(NULL AS CHAR(9)) AS PublicID,CAST(NULL AS VARCHAR(30)) AS Role; RETURN;
 END;
 IF @OldExpiry<=SYSUTCDATETIME() OR @Active=0 THROW 51001,''Invalid refresh token.'',1;
 IF @ExpiresAt<=SYSUTCDATETIME() OR @ExpiresAt>DATEADD(DAY,7,SYSUTCDATETIME()) OR @NewHash=@OldHash THROW 51003,''Invalid replacement token.'',1;
 UPDATE dbo.RefreshTokens SET RevokedAt=SYSUTCDATETIME() WHERE TokenID=@TokenID;
 INSERT dbo.RefreshTokens(UserID,TokenHash,FamilyID,ParentTokenID,ExpiresAt) VALUES(@UserID,@NewHash,@FamilyID,@TokenID,@ExpiresAt);
 EXEC internal.SP_AuditLogs_Insert @UserID,''User'',@UserID,''SessionRotated'';
 COMMIT; SELECT ''Rotated'' AS Outcome,@PublicID AS PublicID,@Role AS Role; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RefreshTokens_Revoke
 @ActorPublicID CHAR(9), @TokenHash BINARY(32)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock;
 DECLARE @ActorID INT,@Role VARCHAR(30),@Family UNIQUEIDENTIFIER; EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@Role OUTPUT;
 SELECT @Family=FamilyID FROM dbo.RefreshTokens WHERE UserID=@ActorID AND TokenHash=@TokenHash;
 IF @Family IS NOT NULL BEGIN UPDATE dbo.RefreshTokens SET RevokedAt=SYSUTCDATETIME() WHERE FamilyID=@Family AND RevokedAt IS NULL;
 EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@ActorID,''SessionRevoked''; END;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RefreshTokens_RevokeAll
 @ActorPublicID CHAR(9)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock;
 DECLARE @ActorID INT,@Role VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@Role OUTPUT;
 UPDATE dbo.RefreshTokens SET RevokedAt=SYSUTCDATETIME() WHERE UserID=@ActorID AND RevokedAt IS NULL;
 EXEC internal.SP_AuditLogs_Insert @ActorID,''User'',@ActorID,''AllSessionsRevoked'';
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RequestTypes_Create
 @ActorPublicID CHAR(9), @Code VARCHAR(30),@Name NVARCHAR(150), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @Code AS Code,@Name AS Name FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''RequestTypes_Create'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 INSERT dbo.RequestTypes(Code,Name) VALUES(TRIM(@Code),TRIM(@Name)); SET @EntityID=SCOPE_IDENTITY(); SET @Result=(SELECT PublicID,Code,Name,IsActive FROM dbo.RequestTypes WHERE RequestTypeID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''RequestType'',@EntityID,''RequestTypes_Create'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RequestTypes_Update
 @ActorPublicID CHAR(9), @TypePublicID CHAR(6),@Name NVARCHAR(150), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @TypePublicID AS TypePublicID,@Name AS Name FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''RequestTypes_Update'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 SELECT @EntityID=RequestTypeID FROM dbo.RequestTypes WHERE PublicID=@TypePublicID;
 IF @EntityID IS NULL THROW 51005,''Type not found.'',1;
 SET @Old=(SELECT PublicID,Code,Name,IsActive FROM dbo.RequestTypes WHERE RequestTypeID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 UPDATE dbo.RequestTypes SET Name=TRIM(@Name) WHERE RequestTypeID=@EntityID; SET @Result=(SELECT PublicID,Code,Name,IsActive FROM dbo.RequestTypes WHERE RequestTypeID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''RequestType'',@EntityID,''RequestTypes_Update'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RequestTypes_SetActive
 @ActorPublicID CHAR(9), @TypePublicID CHAR(6),@IsActive BIT, @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @TypePublicID AS TypePublicID,@IsActive AS IsActive FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''RequestTypes_SetActive'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 SELECT @EntityID=RequestTypeID FROM dbo.RequestTypes WHERE PublicID=@TypePublicID;
 IF @EntityID IS NULL THROW 51005,''Type not found.'',1;
 SET @Old=(SELECT PublicID,Code,Name,IsActive FROM dbo.RequestTypes WHERE RequestTypeID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 UPDATE dbo.RequestTypes SET IsActive=@IsActive WHERE RequestTypeID=@EntityID; SET @Result=(SELECT PublicID,Code,Name,IsActive FROM dbo.RequestTypes WHERE RequestTypeID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''RequestType'',@EntityID,''RequestTypes_SetActive'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_RequestTypes_List
 @ActorPublicID CHAR(9), @Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT PublicID,Code,Name,IsActive FROM dbo.RequestTypes WHERE IsActive=1 OR @ActorRole=''Admin'' ORDER BY RequestTypeID OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Workflows_CreateVersion
 @ActorPublicID CHAR(9), @TypePublicID CHAR(6),@Name NVARCHAR(150), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @TypePublicID AS TypePublicID,@Name AS Name FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Workflows_CreateVersion'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @TypeID INT=(SELECT RequestTypeID FROM dbo.RequestTypes WHERE PublicID=@TypePublicID AND IsActive=1);
 IF @TypeID IS NULL THROW 51005,''Active type not found.'',1;
 DECLARE @Version INT=ISNULL((SELECT MAX(Version) FROM dbo.Workflows WHERE RequestTypeID=@TypeID),0)+1;
 INSERT dbo.Workflows(RequestTypeID,Name,Version) VALUES(@TypeID,TRIM(@Name),@Version); SET @EntityID=SCOPE_IDENTITY(); SET @Result=(SELECT w.PublicID,t.PublicID AS RequestTypePublicID,w.Name,w.Version,w.IsActive,w.CreatedAt,w.PublishedAt FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE w.WorkflowID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Workflow'',@EntityID,''Workflows_CreateVersion'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Workflows_Publish
 @ActorPublicID CHAR(9), @WorkflowPublicID CHAR(6), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Workflows_Publish'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @TypeID INT,@Published DATETIME2(3),@PreviousPublicID CHAR(6);
 SELECT @EntityID=w.WorkflowID,@TypeID=w.RequestTypeID,@Published=w.PublishedAt FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE w.PublicID=@WorkflowPublicID AND t.IsActive=1;
 IF @EntityID IS NULL THROW 51005,''Workflow or active type not found.'',1;
 IF @Published IS NOT NULL THROW 51006,''Published workflow cannot be republished.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.WorkflowSteps WHERE WorkflowID=@EntityID) THROW 51006,''Workflow requires at least one stage.'',1;
 IF EXISTS(SELECT 1 FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE s.WorkflowID=@EntityID AND (u.IsActive=0 OR r.Name<>''Approver'')) THROW 51006,''Invalid approver.'',1;
 IF EXISTS(SELECT 1 FROM dbo.Workflows WHERE RequestTypeID=@TypeID AND PublishedAt IS NOT NULL AND Version>(SELECT Version FROM dbo.Workflows WHERE WorkflowID=@EntityID)) THROW 51006,''Cannot publish an older draft after a newer version.'',1;
 SELECT @PreviousPublicID=PublicID FROM dbo.Workflows WHERE RequestTypeID=@TypeID AND IsActive=1;
 SET @Old=(SELECT @PreviousPublicID AS PreviousActivePublicID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES);
 UPDATE dbo.Workflows SET IsActive=0 WHERE RequestTypeID=@TypeID AND IsActive=1;
 UPDATE dbo.Workflows SET IsActive=1,PublishedAt=SYSUTCDATETIME() WHERE WorkflowID=@EntityID; SET @Result=(SELECT w.PublicID,t.PublicID AS RequestTypePublicID,w.Name,w.Version,w.IsActive,w.CreatedAt,w.PublishedAt FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE w.WorkflowID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Workflow'',@EntityID,''Workflows_Publish'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Workflows_Deactivate
 @ActorPublicID CHAR(9), @WorkflowPublicID CHAR(6), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Workflows_Deactivate'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 SELECT @EntityID=WorkflowID FROM dbo.Workflows WHERE PublicID=@WorkflowPublicID AND IsActive=1;
 IF @EntityID IS NULL THROW 51006,''Workflow is not active.'',1;
 SET @Old=(SELECT @WorkflowPublicID AS PublicID,CAST(1 AS BIT) AS IsActive FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 UPDATE dbo.Workflows SET IsActive=0 WHERE WorkflowID=@EntityID; SET @Result=(SELECT w.PublicID,t.PublicID AS RequestTypePublicID,w.Name,w.Version,w.IsActive,w.CreatedAt,w.PublishedAt FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE w.WorkflowID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Workflow'',@EntityID,''Workflows_Deactivate'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Workflows_ListVersions
 @ActorPublicID CHAR(9),@TypePublicID CHAR(6),@Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Admin'' THROW 51002,''Forbidden.'',1;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT w.PublicID,w.Name,w.Version,w.IsActive,w.CreatedAt,w.PublishedAt FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE t.PublicID=@TypePublicID ORDER BY w.Version DESC OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Workflows_GetDetails
 @ActorPublicID CHAR(9),@WorkflowPublicID CHAR(6)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Admin'' THROW 51002,''Forbidden.'',1;
 SELECT w.PublicID,t.PublicID AS RequestTypePublicID,w.Name,w.Version,w.IsActive,w.CreatedAt,w.PublishedAt FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE w.PublicID=@WorkflowPublicID;
 SELECT s.StepOrder,s.Name,u.PublicID AS ApproverPublicID FROM dbo.WorkflowSteps s JOIN dbo.Workflows w ON w.WorkflowID=s.WorkflowID JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE w.PublicID=@WorkflowPublicID ORDER BY s.StepOrder;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_WorkflowSteps_Add
 @ActorPublicID CHAR(9), @WorkflowPublicID CHAR(6),@StepOrder INT,@Name NVARCHAR(150),@ApproverPublicID CHAR(9), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder,@Name AS Name,@ApproverPublicID AS ApproverPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  -- v1 user IDs are mapped into 100100000..100999999 during migration.
  DECLARE @LegacyHash BINARY(32)=NULL;
  IF @ApproverPublicID BETWEEN ''100100000'' AND ''100999999'' AND EXISTS(SELECT 1 FROM dbo.Users WHERE PublicID=@ApproverPublicID)
  BEGIN
   DECLARE @LegacyApprover CHAR(6)=RIGHT(@ApproverPublicID,6);
   DECLARE @LegacyPayload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder,@Name AS Name,@LegacyApprover AS ApproverPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
   SET @LegacyHash=HASHBYTES(''SHA2_256'',@LegacyPayload);
  END;
  EXEC internal.SP_Idempotency_Check @ActorID,''WorkflowSteps_Add'',@OperationKey,@Hash,@Result OUTPUT,@LegacyHash;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @WorkflowID INT=(SELECT WorkflowID FROM dbo.Workflows WHERE PublicID=@WorkflowPublicID AND PublishedAt IS NULL);
 IF @WorkflowID IS NULL THROW 51006,''Only unpublished drafts may be edited.'',1;
 IF @StepOrder IS NULL OR @StepOrder<1 THROW 51003,''Invalid stage order.'',1;
 SELECT @EntityID=WorkflowStepID FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID AND StepOrder=@StepOrder;
 SET @Old=(SELECT s.StepOrder,s.Name,u.PublicID AS ApproverPublicID FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE s.WorkflowStepID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 DECLARE @ApproverID INT=(SELECT u.UserID FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.PublicID=@ApproverPublicID AND u.IsActive=1 AND r.Name=''Approver'');
 IF @ApproverID IS NULL THROW 51006,''Invalid approver.'',1;
 IF @EntityID IS NOT NULL THROW 51006,''Stage order already exists.'',1;
 INSERT dbo.WorkflowSteps(WorkflowID,StepOrder,Name,ApproverID) VALUES(@WorkflowID,@StepOrder,TRIM(@Name),@ApproverID); SET @EntityID=SCOPE_IDENTITY();
 SET @Result=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 SET @New=(SELECT s.StepOrder,s.Name,u.PublicID AS ApproverPublicID FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE s.WorkflowStepID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''WorkflowStep'',@EntityID,''WorkflowSteps_Add'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_WorkflowSteps_Update
 @ActorPublicID CHAR(9), @WorkflowPublicID CHAR(6),@StepOrder INT,@Name NVARCHAR(150),@ApproverPublicID CHAR(9), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder,@Name AS Name,@ApproverPublicID AS ApproverPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  -- v1 user IDs are mapped into 100100000..100999999 during migration.
  DECLARE @LegacyHash BINARY(32)=NULL;
  IF @ApproverPublicID BETWEEN ''100100000'' AND ''100999999'' AND EXISTS(SELECT 1 FROM dbo.Users WHERE PublicID=@ApproverPublicID)
  BEGIN
   DECLARE @LegacyApprover CHAR(6)=RIGHT(@ApproverPublicID,6);
   DECLARE @LegacyPayload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder,@Name AS Name,@LegacyApprover AS ApproverPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
   SET @LegacyHash=HASHBYTES(''SHA2_256'',@LegacyPayload);
  END;
  EXEC internal.SP_Idempotency_Check @ActorID,''WorkflowSteps_Update'',@OperationKey,@Hash,@Result OUTPUT,@LegacyHash;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @WorkflowID INT=(SELECT WorkflowID FROM dbo.Workflows WHERE PublicID=@WorkflowPublicID AND PublishedAt IS NULL);
 IF @WorkflowID IS NULL THROW 51006,''Only unpublished drafts may be edited.'',1;
 IF @StepOrder IS NULL OR @StepOrder<1 THROW 51003,''Invalid stage order.'',1;
 SELECT @EntityID=WorkflowStepID FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID AND StepOrder=@StepOrder;
 SET @Old=(SELECT s.StepOrder,s.Name,u.PublicID AS ApproverPublicID FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE s.WorkflowStepID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 DECLARE @ApproverID INT=(SELECT u.UserID FROM dbo.Users u JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE u.PublicID=@ApproverPublicID AND u.IsActive=1 AND r.Name=''Approver'');
 IF @ApproverID IS NULL THROW 51006,''Invalid approver.'',1;
 IF @EntityID IS NULL THROW 51005,''Stage not found.'',1;
 UPDATE dbo.WorkflowSteps SET Name=TRIM(@Name),ApproverID=@ApproverID WHERE WorkflowStepID=@EntityID;
 SET @Result=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 SET @New=(SELECT s.StepOrder,s.Name,u.PublicID AS ApproverPublicID FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE s.WorkflowStepID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''WorkflowStep'',@EntityID,''WorkflowSteps_Update'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_WorkflowSteps_Remove
 @ActorPublicID CHAR(9), @WorkflowPublicID CHAR(6),@StepOrder INT, @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Admin'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''WorkflowSteps_Remove'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @WorkflowID INT=(SELECT WorkflowID FROM dbo.Workflows WHERE PublicID=@WorkflowPublicID AND PublishedAt IS NULL);
 IF @WorkflowID IS NULL THROW 51006,''Only unpublished drafts may be edited.'',1;
 IF @StepOrder IS NULL OR @StepOrder<1 THROW 51003,''Invalid stage order.'',1;
 SELECT @EntityID=WorkflowStepID FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID AND StepOrder=@StepOrder;
 SET @Old=(SELECT @WorkflowPublicID AS WorkflowPublicID,s.StepOrder,s.Name,u.PublicID AS ApproverPublicID FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE s.WorkflowStepID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 IF @EntityID IS NULL THROW 51005,''Stage not found.'',1;
 DELETE dbo.WorkflowSteps WHERE WorkflowStepID=@EntityID;
 SET @Result=(SELECT @WorkflowPublicID AS WorkflowPublicID,@StepOrder AS StepOrder FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 SET @New=NULL;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''WorkflowStep'',@EntityID,''WorkflowSteps_Remove'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_Create
 @ActorPublicID CHAR(9), @TypePublicID CHAR(6),@Title NVARCHAR(200),@Description NVARCHAR(2000), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Requester'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @TypePublicID AS TypePublicID,@Title AS Title,@Description AS Description FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Requests_Create'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @TypeID INT=(SELECT RequestTypeID FROM dbo.RequestTypes WHERE PublicID=@TypePublicID AND IsActive=1);
 IF @TypeID IS NULL THROW 51005,''Active request type not found.'',1;
 INSERT dbo.Requests(RequestTypeID,RequesterID,Title,Description) VALUES(@TypeID,@ActorID,TRIM(@Title),@Description); SET @EntityID=SCOPE_IDENTITY(); SET @Result=(SELECT r.PublicID,r.Status,r.CurrentStepOrder,w.PublicID AS WorkflowPublicID,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES); SET @New=@Result;
 SET @New=(SELECT PublicID,Title,Description,Status FROM dbo.Requests WHERE RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Request'',@EntityID,''Requests_Create'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_UpdateDraft
 @ActorPublicID CHAR(9), @RequestPublicID CHAR(6),@Title NVARCHAR(200),@Description NVARCHAR(2000), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Requester'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @RequestPublicID AS RequestPublicID,@Title AS Title,@Description AS Description FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Requests_UpdateDraft'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 SELECT @EntityID=RequestID FROM dbo.Requests WHERE PublicID=@RequestPublicID AND RequesterID=@ActorID;
 IF @EntityID IS NULL THROW 51005,''Request not found.'',1;
 SET @Old=(SELECT PublicID,Title,Description,Status,CurrentStepOrder FROM dbo.Requests WHERE RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES);
 IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE RequestID=@EntityID AND Status=''Draft'') THROW 51006,''Only drafts may be edited.'',1;
 UPDATE dbo.Requests SET Title=TRIM(@Title),Description=@Description WHERE RequestID=@EntityID; SET @Result=(SELECT r.PublicID,r.Status,r.CurrentStepOrder,w.PublicID AS WorkflowPublicID,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES); SET @New=@Result;
 SET @New=(SELECT PublicID,Title,Description,Status FROM dbo.Requests WHERE RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Request'',@EntityID,''Requests_UpdateDraft'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_Submit
 @ActorPublicID CHAR(9), @RequestPublicID CHAR(6), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Requester'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @RequestPublicID AS RequestPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Requests_Submit'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 SELECT @EntityID=RequestID FROM dbo.Requests WHERE PublicID=@RequestPublicID AND RequesterID=@ActorID;
 IF @EntityID IS NULL THROW 51005,''Request not found.'',1;
 SET @Old=(SELECT PublicID,Title,Description,Status,CurrentStepOrder FROM dbo.Requests WHERE RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES);
 DECLARE @TypeID INT,@WorkflowID INT,@First INT;
 SELECT @TypeID=RequestTypeID FROM dbo.Requests WHERE RequestID=@EntityID AND Status=''Draft'';
 IF @TypeID IS NULL THROW 51006,''Only drafts may be submitted.'',1;
 SELECT @WorkflowID=w.WorkflowID FROM dbo.Workflows w JOIN dbo.RequestTypes t ON t.RequestTypeID=w.RequestTypeID WHERE w.RequestTypeID=@TypeID AND w.IsActive=1 AND t.IsActive=1;
 IF @WorkflowID IS NULL THROW 51006,''No active workflow.'',1;
 SELECT @First=MIN(StepOrder) FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID;
 IF @First IS NULL THROW 51006,''Workflow requires stages.'',1;
 IF EXISTS(SELECT 1 FROM dbo.WorkflowSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID JOIN dbo.Roles r ON r.RoleID=u.RoleID WHERE s.WorkflowID=@WorkflowID AND (u.IsActive=0 OR r.Name<>''Approver'' OR u.UserID=@ActorID)) THROW 51006,''Invalid or self approver.'',1;
 INSERT dbo.RequestSteps(RequestID,StepOrder,Name,ApproverID,Status) SELECT @EntityID,StepOrder,Name,ApproverID,CASE WHEN StepOrder=@First THEN ''Pending'' ELSE ''Waiting'' END FROM dbo.WorkflowSteps WHERE WorkflowID=@WorkflowID;
 UPDATE dbo.Requests SET WorkflowID=@WorkflowID,Status=''Pending'',CurrentStepOrder=@First,SubmittedAt=SYSUTCDATETIME() WHERE RequestID=@EntityID; SET @Result=(SELECT r.PublicID,r.Status,r.CurrentStepOrder,w.PublicID AS WorkflowPublicID,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Request'',@EntityID,''Requests_Submit'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_Cancel
 @ActorPublicID CHAR(9), @RequestPublicID CHAR(6), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Requester'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @RequestPublicID AS RequestPublicID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''Requests_Cancel'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 SELECT @EntityID=RequestID FROM dbo.Requests WHERE PublicID=@RequestPublicID AND RequesterID=@ActorID;
 IF @EntityID IS NULL THROW 51005,''Request not found.'',1;
 SET @Old=(SELECT PublicID,Title,Description,Status,CurrentStepOrder FROM dbo.Requests WHERE RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES);
 IF NOT EXISTS(SELECT 1 FROM dbo.Requests WHERE RequestID=@EntityID AND Status IN (''Draft'',''Pending'')) OR EXISTS(SELECT 1 FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID WHERE s.RequestID=@EntityID) THROW 51006,''Cannot cancel after a decision or terminal state.'',1;
 UPDATE dbo.RequestSteps SET Status=''Skipped'' WHERE RequestID=@EntityID AND Status IN (''Pending'',''Waiting'');
 UPDATE dbo.Requests SET Status=''Cancelled'',CurrentStepOrder=NULL,CompletedAt=SYSUTCDATETIME() WHERE RequestID=@EntityID; SET @Result=(SELECT r.PublicID,r.Status,r.CurrentStepOrder,w.PublicID AS WorkflowPublicID,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Request'',@EntityID,''Requests_Cancel'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_ApprovalDecisions_Approve
 @ActorPublicID CHAR(9), @RequestPublicID CHAR(6),@ExpectedStepOrder INT,@Comment NVARCHAR(1000), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Approver'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @RequestPublicID AS RequestPublicID,@ExpectedStepOrder AS ExpectedStepOrder,@Comment AS Comment FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''ApprovalDecisions_Approve'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @StepID BIGINT,@Next INT;
 SELECT @EntityID=r.RequestID,@StepID=s.RequestStepID FROM dbo.Requests r JOIN dbo.RequestSteps s ON s.RequestID=r.RequestID AND s.StepOrder=r.CurrentStepOrder WHERE r.PublicID=@RequestPublicID AND r.Status=''Pending'' AND s.Status=''Pending'' AND s.StepOrder=@ExpectedStepOrder AND s.ApproverID=@ActorID AND r.RequesterID<>@ActorID;
 IF @StepID IS NULL THROW 51006,''Stage is not current or not assigned to actor.'',1;
 SET @Old=(SELECT @RequestPublicID AS PublicID,''Pending'' AS Status,@ExpectedStepOrder AS CurrentStepOrder FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 INSERT dbo.ApprovalDecisions(RequestStepID,ActorID,Decision,Comment) VALUES(@StepID,@ActorID,''Approved'',@Comment);
 UPDATE dbo.RequestSteps SET Status=''Approved'' WHERE RequestStepID=@StepID;
 SELECT @Next=MIN(StepOrder) FROM dbo.RequestSteps WHERE RequestID=@EntityID AND Status=''Waiting'';
 IF @Next IS NULL UPDATE dbo.Requests SET Status=''Approved'',CurrentStepOrder=NULL,CompletedAt=SYSUTCDATETIME() WHERE RequestID=@EntityID;
 ELSE BEGIN UPDATE dbo.RequestSteps SET Status=''Pending'' WHERE RequestID=@EntityID AND StepOrder=@Next; UPDATE dbo.Requests SET CurrentStepOrder=@Next WHERE RequestID=@EntityID; END;
 SET @Result=(SELECT r.PublicID,r.Status,r.CurrentStepOrder,w.PublicID AS WorkflowPublicID,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Request'',@EntityID,''ApprovalDecisions_Approve'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_ApprovalDecisions_Reject
 @ActorPublicID CHAR(9), @RequestPublicID CHAR(6),@ExpectedStepOrder INT,@Comment NVARCHAR(1000), @OperationKey UNIQUEIDENTIFIER
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010, ''External transaction not supported.'', 1;
 BEGIN TRY
  BEGIN TRANSACTION;
  EXEC internal.SP_WriteLock;
  DECLARE @ActorID INT,@ActorRole VARCHAR(30),@EntityID BIGINT,@Old NVARCHAR(MAX),@New NVARCHAR(MAX),@Result NVARCHAR(MAX);
  EXEC internal.SP_Authorization_Validate @ActorPublicID, ''Approver'', @ActorID OUTPUT,@ActorRole OUTPUT;
  DECLARE @Payload NVARCHAR(MAX)=(SELECT @RequestPublicID AS RequestPublicID,@ExpectedStepOrder AS ExpectedStepOrder,@Comment AS Comment FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
  DECLARE @Hash BINARY(32)=HASHBYTES(''SHA2_256'',@Payload);
  EXEC internal.SP_Idempotency_Check @ActorID,''ApprovalDecisions_Reject'',@OperationKey,@Hash,@Result OUTPUT;
  IF @Result IS NOT NULL BEGIN COMMIT; SELECT @Result AS ResultJson,CAST(1 AS BIT) AS Replayed; RETURN; END;
 DECLARE @StepID BIGINT,@Next INT;
 SELECT @EntityID=r.RequestID,@StepID=s.RequestStepID FROM dbo.Requests r JOIN dbo.RequestSteps s ON s.RequestID=r.RequestID AND s.StepOrder=r.CurrentStepOrder WHERE r.PublicID=@RequestPublicID AND r.Status=''Pending'' AND s.Status=''Pending'' AND s.StepOrder=@ExpectedStepOrder AND s.ApproverID=@ActorID AND r.RequesterID<>@ActorID;
 IF @StepID IS NULL THROW 51006,''Stage is not current or not assigned to actor.'',1;
 SET @Old=(SELECT @RequestPublicID AS PublicID,''Pending'' AS Status,@ExpectedStepOrder AS CurrentStepOrder FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
 IF @Comment IS NULL OR LEN(TRIM(@Comment))=0 THROW 51003,''Rejection reason required.'',1;
 INSERT dbo.ApprovalDecisions(RequestStepID,ActorID,Decision,Comment) VALUES(@StepID,@ActorID,''Rejected'',@Comment);
 UPDATE dbo.RequestSteps SET Status=''Rejected'' WHERE RequestStepID=@StepID;
 UPDATE dbo.RequestSteps SET Status=''Skipped'' WHERE RequestID=@EntityID AND Status=''Waiting'';
 UPDATE dbo.Requests SET Status=''Rejected'',CurrentStepOrder=NULL,CompletedAt=SYSUTCDATETIME() WHERE RequestID=@EntityID;
 SET @Result=(SELECT r.PublicID,r.Status,r.CurrentStepOrder,w.PublicID AS WorkflowPublicID,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@EntityID FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES); SET @New=@Result;
  IF @Result IS NULL THROW 51010, ''Missing operation result.'', 1;
  EXEC internal.SP_AuditLogs_Insert @ActorID,''Request'',@EntityID,''ApprovalDecisions_Reject'',@Old,@New,@OperationKey,@Hash,@Result;
  COMMIT;
  SELECT @Result AS ResultJson,CAST(0 AS BIT) AS Replayed;
 END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_GetDetails
 @ActorPublicID CHAR(9),@RequestPublicID CHAR(6)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 DECLARE @RequestID BIGINT;
 SELECT @RequestID=r.RequestID FROM dbo.Requests r WHERE r.PublicID=@RequestPublicID AND ((@ActorRole=''Requester'' AND r.RequesterID=@ActorID) OR @ActorRole=''Auditor'' OR (@ActorRole=''Approver'' AND EXISTS(SELECT 1 FROM dbo.RequestSteps s WHERE s.RequestID=r.RequestID AND s.ApproverID=@ActorID AND s.Status IN (''Pending'',''Approved'',''Rejected''))));
 IF @RequestID IS NULL THROW 51005,''Request not found.'',1;
 SELECT r.PublicID,t.PublicID AS RequestTypePublicID,t.Name AS RequestTypeName,w.PublicID AS WorkflowPublicID,w.Version AS WorkflowVersion,u.PublicID AS RequesterPublicID,r.Title,r.Description,r.Status,r.CurrentStepOrder,r.CreatedAt,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r JOIN dbo.RequestTypes t ON t.RequestTypeID=r.RequestTypeID JOIN dbo.Users u ON u.UserID=r.RequesterID LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequestID=@RequestID;
 SELECT s.StepOrder,s.Name,u.PublicID AS ApproverPublicID,s.Status FROM dbo.RequestSteps s JOIN dbo.Users u ON u.UserID=s.ApproverID WHERE s.RequestID=@RequestID ORDER BY s.StepOrder;
 SELECT s.StepOrder,s.Name,u.PublicID AS ActorPublicID,d.Decision,d.Comment,d.CreatedAt FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID JOIN dbo.Users u ON u.UserID=d.ActorID WHERE s.RequestID=@RequestID ORDER BY s.StepOrder;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_ApprovalDecisions_GetHistory
 @ActorPublicID CHAR(9),@RequestPublicID CHAR(6)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 DECLARE @RequestID BIGINT;
 SELECT @RequestID=r.RequestID FROM dbo.Requests r WHERE r.PublicID=@RequestPublicID AND ((@ActorRole=''Requester'' AND r.RequesterID=@ActorID) OR @ActorRole=''Auditor'' OR (@ActorRole=''Approver'' AND EXISTS(SELECT 1 FROM dbo.RequestSteps s WHERE s.RequestID=r.RequestID AND s.ApproverID=@ActorID AND s.Status IN (''Pending'',''Approved'',''Rejected''))));
 IF @RequestID IS NULL THROW 51005,''Request not found.'',1;
 SELECT s.StepOrder,s.Name,u.PublicID AS ActorPublicID,d.Decision,d.Comment,d.CreatedAt FROM dbo.ApprovalDecisions d JOIN dbo.RequestSteps s ON s.RequestStepID=d.RequestStepID JOIN dbo.Users u ON u.UserID=d.ActorID WHERE s.RequestID=@RequestID ORDER BY s.StepOrder;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_ListMine
 @ActorPublicID CHAR(9),@Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Requester'' THROW 51002,''Forbidden.'',1;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT r.PublicID,t.PublicID AS RequestTypePublicID,t.Name AS RequestTypeName,w.PublicID AS WorkflowPublicID,w.Version AS WorkflowVersion,u.PublicID AS RequesterPublicID,r.Title,r.Description,r.Status,r.CurrentStepOrder,r.CreatedAt,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r JOIN dbo.RequestTypes t ON t.RequestTypeID=r.RequestTypeID JOIN dbo.Users u ON u.UserID=r.RequesterID LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.RequesterID=@ActorID ORDER BY r.CreatedAt DESC,r.RequestID DESC OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_ListAssigned
 @ActorPublicID CHAR(9),@Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Approver'' THROW 51002,''Forbidden.'',1;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT r.PublicID,t.PublicID AS RequestTypePublicID,t.Name AS RequestTypeName,w.PublicID AS WorkflowPublicID,w.Version AS WorkflowVersion,u.PublicID AS RequesterPublicID,r.Title,r.Description,r.Status,r.CurrentStepOrder,r.CreatedAt,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r JOIN dbo.RequestTypes t ON t.RequestTypeID=r.RequestTypeID JOIN dbo.Users u ON u.UserID=r.RequesterID LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE r.Status=''Pending'' AND EXISTS(SELECT 1 FROM dbo.RequestSteps s WHERE s.RequestID=r.RequestID AND s.StepOrder=r.CurrentStepOrder AND s.ApproverID=@ActorID AND s.Status=''Pending'') ORDER BY r.CreatedAt DESC,r.RequestID DESC OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_Requests_ListForAudit
 @ActorPublicID CHAR(9),@Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Auditor'' THROW 51002,''Forbidden.'',1;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT r.PublicID,t.PublicID AS RequestTypePublicID,t.Name AS RequestTypeName,w.PublicID AS WorkflowPublicID,w.Version AS WorkflowVersion,u.PublicID AS RequesterPublicID,r.Title,r.Description,r.Status,r.CurrentStepOrder,r.CreatedAt,r.SubmittedAt,r.CompletedAt FROM dbo.Requests r JOIN dbo.RequestTypes t ON t.RequestTypeID=r.RequestTypeID JOIN dbo.Users u ON u.UserID=r.RequesterID LEFT JOIN dbo.Workflows w ON w.WorkflowID=r.WorkflowID WHERE 1=1 ORDER BY r.CreatedAt DESC,r.RequestID DESC OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 EXEC sys.sp_executesql N'ALTER PROCEDURE api.SP_AuditLogs_List
 @ActorPublicID CHAR(9),@Offset INT=0,@PageSize INT=50
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET ANSI_PADDING ON; SET NUMERIC_ROUNDABORT OFF;
 IF @@TRANCOUNT<>0 THROW 51010,''External transaction not supported.'',1;
 BEGIN TRY BEGIN TRANSACTION; EXEC internal.SP_WriteLock @Mode=''Shared'';
 DECLARE @ActorID INT,@ActorRole VARCHAR(30); EXEC internal.SP_Authorization_Validate @ActorPublicID,NULL,@ActorID OUTPUT,@ActorRole OUTPUT;
 IF @ActorRole<>''Auditor'' THROW 51002,''Forbidden.'',1;
 IF @Offset<0 OR @PageSize NOT BETWEEN 1 AND 100 OR @Offset IS NULL OR @PageSize IS NULL THROW 51003,''Invalid pagination.'',1;
 SELECT u.PublicID AS ActorPublicID,a.EntityType,a.Action,a.OldValues,a.NewValues,a.CreatedAt,
 CAST(CASE a.EntityType WHEN ''User'' THEN eu.PublicID WHEN ''RequestType'' THEN t.PublicID WHEN ''Workflow'' THEN w.PublicID WHEN ''Request'' THEN r.PublicID WHEN ''WorkflowStep'' THEN COALESCE(sw.PublicID,JSON_VALUE(a.OldValues,''$.WorkflowPublicID''),JSON_VALUE(a.OperationResult,''$.WorkflowPublicID'')) ELSE NULL END AS VARCHAR(9)) AS EntityPublicID
 FROM dbo.AuditLogs a LEFT JOIN dbo.Users u ON u.UserID=a.ActorID LEFT JOIN dbo.Users eu ON a.EntityType=''User'' AND eu.UserID=a.EntityID LEFT JOIN dbo.RequestTypes t ON a.EntityType=''RequestType'' AND t.RequestTypeID=a.EntityID LEFT JOIN dbo.Workflows w ON a.EntityType=''Workflow'' AND w.WorkflowID=a.EntityID LEFT JOIN dbo.Requests r ON a.EntityType=''Request'' AND r.RequestID=a.EntityID LEFT JOIN dbo.WorkflowSteps s ON a.EntityType=''WorkflowStep'' AND s.WorkflowStepID=a.EntityID LEFT JOIN dbo.Workflows sw ON sw.WorkflowID=s.WorkflowID
 ORDER BY a.CreatedAt DESC,a.AuditLogID DESC OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
 COMMIT; END TRY BEGIN CATCH IF XACT_STATE()<>0 ROLLBACK; THROW; END CATCH;
END;';
 IF EXISTS(SELECT 1 FROM dbo.Users WHERE LEN(PublicID)<>9) THROW 51999,'Migration validation failed.',1;
 COMMIT;
 PRINT 'ApprovalFlowDB v2 migration committed.';
 SELECT PublicID AS NewPublicID,RIGHT(PublicID,6) AS PreviousPublicID FROM dbo.Users WHERE PublicID BETWEEN '100100000' AND '100999999' ORDER BY PublicID;
END TRY BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
GO

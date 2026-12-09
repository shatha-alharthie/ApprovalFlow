using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IAuthRepository
{
    Task<LoginUser?> GetByUsernameAsync(string username, CancellationToken ct);
    Task CreateAsync(string userPublicID, byte[] tokenHash, Guid familyID, DateTime expiresAt, CancellationToken ct);
    Task<RotationResult> RotateAsync(byte[] oldHash, byte[] newHash, DateTime expiresAt, CancellationToken ct);
    Task RevokeAsync(string actorPublicID, byte[] tokenHash, CancellationToken ct);
    Task RevokeAllAsync(string actorPublicID, CancellationToken ct);
}
public sealed class AuthRepository(SqlExecutor db) : IAuthRepository
{
    public Task<LoginUser?> GetByUsernameAsync(string username, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_GetByUsername",new[]
        {
            Param("@Username",SqlDbType.NVarChar,100,username)
        }, (r,c)=>Optional(r,ResultMapper.LoginUser,c),ct);
    public Task CreateAsync(string userPublicID, byte[] tokenHash, Guid familyID, DateTime expiresAt, CancellationToken ct)
        => db.ExecuteAsync("api.SP_RefreshTokens_Create",new[]
        {
            Param("@UserPublicID",SqlDbType.Char,9,userPublicID),
            Param("@TokenHash",SqlDbType.Binary,32,tokenHash),
            Param("@FamilyID",SqlDbType.UniqueIdentifier,0,familyID),
            Param("@ExpiresAt",SqlDbType.DateTime2,0,expiresAt)
        }, ct);
    public Task<RotationResult> RotateAsync(byte[] oldHash, byte[] newHash, DateTime expiresAt, CancellationToken ct)
        => db.QueryAsync("api.SP_RefreshTokens_Rotate",new[]
        {
            Param("@OldHash",SqlDbType.Binary,32,oldHash),
            Param("@NewHash",SqlDbType.Binary,32,newHash),
            Param("@ExpiresAt",SqlDbType.DateTime2,0,expiresAt)
        }, (r,c)=>Required(r,ResultMapper.RotationResult,c),ct);
    public Task RevokeAsync(string actorPublicID, byte[] tokenHash, CancellationToken ct)
        => db.ExecuteAsync("api.SP_RefreshTokens_Revoke",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@TokenHash",SqlDbType.Binary,32,tokenHash)
        }, ct);
    public Task RevokeAllAsync(string actorPublicID, CancellationToken ct)
        => db.ExecuteAsync("api.SP_RefreshTokens_RevokeAll",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID)
        }, ct);
}

using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IUsersRepository
{
    Task<MutationResult> CreateAsync(string actorPublicID, string fullName, string username, string passwordHash, string role, CancellationToken ct);
    Task<MutationResult> UpdateAsync(string actorPublicID, string userPublicID, string fullName, string username, CancellationToken ct);
    Task<MutationResult> SetActiveAsync(string actorPublicID, string userPublicID, bool isActive, CancellationToken ct);
    Task<MutationResult> ChangeRoleAsync(string actorPublicID, string userPublicID, string role, CancellationToken ct);
    Task<UserInfo?> GetByPublicIDAsync(string actorPublicID, string userPublicID, CancellationToken ct);
    Task<IReadOnlyList<UserInfo>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct);
}
public sealed class UsersRepository(SqlExecutor db) : IUsersRepository
{
    public Task<MutationResult> CreateAsync(string actorPublicID, string fullName, string username, string passwordHash, string role, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_Create",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@FullName",SqlDbType.NVarChar,150,fullName),
            Param("@Username",SqlDbType.NVarChar,100,username),
            Param("@PasswordHash",SqlDbType.VarChar,255,passwordHash),
            Param("@Role",SqlDbType.VarChar,30,role)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> UpdateAsync(string actorPublicID, string userPublicID, string fullName, string username, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_Update",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@UserPublicID",SqlDbType.Char,9,userPublicID),
            Param("@FullName",SqlDbType.NVarChar,150,fullName),
            Param("@Username",SqlDbType.NVarChar,100,username)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> SetActiveAsync(string actorPublicID, string userPublicID, bool isActive, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_SetActive",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@UserPublicID",SqlDbType.Char,9,userPublicID),
            Param("@IsActive",SqlDbType.Bit,0,isActive)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> ChangeRoleAsync(string actorPublicID, string userPublicID, string role, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_ChangeRole",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@UserPublicID",SqlDbType.Char,9,userPublicID),
            Param("@Role",SqlDbType.VarChar,30,role)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<UserInfo?> GetByPublicIDAsync(string actorPublicID, string userPublicID, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_GetByPublicID",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@UserPublicID",SqlDbType.Char,9,userPublicID)
        }, (r,c)=>Optional(r,ResultMapper.UserInfo,c),ct);
    public Task<IReadOnlyList<UserInfo>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_Users_List",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.UserInfo,c),ct);
}

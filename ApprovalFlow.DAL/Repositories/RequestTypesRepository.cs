using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IRequestTypesRepository
{
    Task<MutationResult> CreateAsync(string actorPublicID, string code, string name, Guid operationKey, CancellationToken ct);
    Task<MutationResult> UpdateAsync(string actorPublicID, string typePublicID, string name, Guid operationKey, CancellationToken ct);
    Task<MutationResult> SetActiveAsync(string actorPublicID, string typePublicID, bool isActive, Guid operationKey, CancellationToken ct);
    Task<IReadOnlyList<RequestTypeInfo>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct);
}
public sealed class RequestTypesRepository(SqlExecutor db) : IRequestTypesRepository
{
    public Task<MutationResult> CreateAsync(string actorPublicID, string code, string name, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_RequestTypes_Create",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Code",SqlDbType.VarChar,30,code),
            Param("@Name",SqlDbType.NVarChar,150,name),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> UpdateAsync(string actorPublicID, string typePublicID, string name, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_RequestTypes_Update",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@TypePublicID",SqlDbType.Char,6,typePublicID),
            Param("@Name",SqlDbType.NVarChar,150,name),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> SetActiveAsync(string actorPublicID, string typePublicID, bool isActive, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_RequestTypes_SetActive",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@TypePublicID",SqlDbType.Char,6,typePublicID),
            Param("@IsActive",SqlDbType.Bit,0,isActive),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<IReadOnlyList<RequestTypeInfo>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_RequestTypes_List",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.RequestTypeInfo,c),ct);
}

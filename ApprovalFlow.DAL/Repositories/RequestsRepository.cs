using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IRequestsRepository
{
    Task<MutationResult> CreateAsync(string actorPublicID, string typePublicID, string title, string description, Guid operationKey, CancellationToken ct);
    Task<MutationResult> UpdateDraftAsync(string actorPublicID, string requestPublicID, string title, string description, Guid operationKey, CancellationToken ct);
    Task<MutationResult> SubmitAsync(string actorPublicID, string requestPublicID, Guid operationKey, CancellationToken ct);
    Task<MutationResult> CancelAsync(string actorPublicID, string requestPublicID, Guid operationKey, CancellationToken ct);
    Task<RequestDetails> GetDetailsAsync(string actorPublicID, string requestPublicID, CancellationToken ct);
    Task<IReadOnlyList<RequestInfo>> ListMineAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct);
    Task<IReadOnlyList<RequestInfo>> ListAssignedAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct);
    Task<IReadOnlyList<RequestInfo>> ListForAuditAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct);
}
public sealed class RequestsRepository(SqlExecutor db) : IRequestsRepository
{
    public Task<MutationResult> CreateAsync(string actorPublicID, string typePublicID, string title, string description, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_Create",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@TypePublicID",SqlDbType.Char,6,typePublicID),
            Param("@Title",SqlDbType.NVarChar,200,title),
            Param("@Description",SqlDbType.NVarChar,2000,description),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> UpdateDraftAsync(string actorPublicID, string requestPublicID, string title, string description, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_UpdateDraft",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID),
            Param("@Title",SqlDbType.NVarChar,200,title),
            Param("@Description",SqlDbType.NVarChar,2000,description),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> SubmitAsync(string actorPublicID, string requestPublicID, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_Submit",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> CancelAsync(string actorPublicID, string requestPublicID, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_Cancel",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<RequestDetails> GetDetailsAsync(string actorPublicID, string requestPublicID, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_GetDetails",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID)
        }, async (r,c)=> {var request=await Required(r,ResultMapper.RequestInfo,c); await Next(r,c); var steps=await Rows(r,ResultMapper.RequestStep,c); await Next(r,c); var decisions=await Rows(r,ResultMapper.DecisionInfo,c); return new RequestDetails(request,steps,decisions);},ct);
    public Task<IReadOnlyList<RequestInfo>> ListMineAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_ListMine",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.RequestInfo,c),ct);
    public Task<IReadOnlyList<RequestInfo>> ListAssignedAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_ListAssigned",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.RequestInfo,c),ct);
    public Task<IReadOnlyList<RequestInfo>> ListForAuditAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_Requests_ListForAudit",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.RequestInfo,c),ct);
}

using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IApprovalDecisionsRepository
{
    Task<MutationResult> ApproveAsync(string actorPublicID, string requestPublicID, int expectedStepOrder, string? comment, Guid operationKey, CancellationToken ct);
    Task<MutationResult> RejectAsync(string actorPublicID, string requestPublicID, int expectedStepOrder, string? comment, Guid operationKey, CancellationToken ct);
    Task<IReadOnlyList<DecisionInfo>> GetHistoryAsync(string actorPublicID, string requestPublicID, CancellationToken ct);
}
public sealed class ApprovalDecisionsRepository(SqlExecutor db) : IApprovalDecisionsRepository
{
    public Task<MutationResult> ApproveAsync(string actorPublicID, string requestPublicID, int expectedStepOrder, string? comment, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_ApprovalDecisions_Approve",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID),
            Param("@ExpectedStepOrder",SqlDbType.Int,0,expectedStepOrder),
            Param("@Comment",SqlDbType.NVarChar,1000,comment),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> RejectAsync(string actorPublicID, string requestPublicID, int expectedStepOrder, string? comment, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_ApprovalDecisions_Reject",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID),
            Param("@ExpectedStepOrder",SqlDbType.Int,0,expectedStepOrder),
            Param("@Comment",SqlDbType.NVarChar,1000,comment),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<IReadOnlyList<DecisionInfo>> GetHistoryAsync(string actorPublicID, string requestPublicID, CancellationToken ct)
        => db.QueryAsync("api.SP_ApprovalDecisions_GetHistory",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@RequestPublicID",SqlDbType.Char,6,requestPublicID)
        }, (r,c)=>Rows(r,ResultMapper.DecisionInfo,c),ct);
}

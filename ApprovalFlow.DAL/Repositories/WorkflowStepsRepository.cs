using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IWorkflowStepsRepository
{
    Task<MutationResult> AddAsync(string actorPublicID, string workflowPublicID, int stepOrder, string name, string approverPublicID, Guid operationKey, CancellationToken ct);
    Task<MutationResult> UpdateAsync(string actorPublicID, string workflowPublicID, int stepOrder, string name, string approverPublicID, Guid operationKey, CancellationToken ct);
    Task<MutationResult> RemoveAsync(string actorPublicID, string workflowPublicID, int stepOrder, Guid operationKey, CancellationToken ct);
}
public sealed class WorkflowStepsRepository(SqlExecutor db) : IWorkflowStepsRepository
{
    public Task<MutationResult> AddAsync(string actorPublicID, string workflowPublicID, int stepOrder, string name, string approverPublicID, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_WorkflowSteps_Add",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@WorkflowPublicID",SqlDbType.Char,6,workflowPublicID),
            Param("@StepOrder",SqlDbType.Int,0,stepOrder),
            Param("@Name",SqlDbType.NVarChar,150,name),
            Param("@ApproverPublicID",SqlDbType.Char,9,approverPublicID),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> UpdateAsync(string actorPublicID, string workflowPublicID, int stepOrder, string name, string approverPublicID, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_WorkflowSteps_Update",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@WorkflowPublicID",SqlDbType.Char,6,workflowPublicID),
            Param("@StepOrder",SqlDbType.Int,0,stepOrder),
            Param("@Name",SqlDbType.NVarChar,150,name),
            Param("@ApproverPublicID",SqlDbType.Char,9,approverPublicID),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> RemoveAsync(string actorPublicID, string workflowPublicID, int stepOrder, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_WorkflowSteps_Remove",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@WorkflowPublicID",SqlDbType.Char,6,workflowPublicID),
            Param("@StepOrder",SqlDbType.Int,0,stepOrder),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
}

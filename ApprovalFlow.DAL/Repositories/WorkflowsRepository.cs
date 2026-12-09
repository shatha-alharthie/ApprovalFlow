using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IWorkflowsRepository
{
    Task<MutationResult> CreateVersionAsync(string actorPublicID, string typePublicID, string name, Guid operationKey, CancellationToken ct);
    Task<MutationResult> PublishAsync(string actorPublicID, string workflowPublicID, Guid operationKey, CancellationToken ct);
    Task<MutationResult> DeactivateAsync(string actorPublicID, string workflowPublicID, Guid operationKey, CancellationToken ct);
    Task<IReadOnlyList<WorkflowVersion>> ListVersionsAsync(string actorPublicID, string typePublicID, int offset, int pageSize, CancellationToken ct);
    Task<WorkflowDetails?> GetDetailsAsync(string actorPublicID, string workflowPublicID, CancellationToken ct);
}
public sealed class WorkflowsRepository(SqlExecutor db) : IWorkflowsRepository
{
    public Task<MutationResult> CreateVersionAsync(string actorPublicID, string typePublicID, string name, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Workflows_CreateVersion",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@TypePublicID",SqlDbType.Char,6,typePublicID),
            Param("@Name",SqlDbType.NVarChar,150,name),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> PublishAsync(string actorPublicID, string workflowPublicID, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Workflows_Publish",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@WorkflowPublicID",SqlDbType.Char,6,workflowPublicID),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<MutationResult> DeactivateAsync(string actorPublicID, string workflowPublicID, Guid operationKey, CancellationToken ct)
        => db.QueryAsync("api.SP_Workflows_Deactivate",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@WorkflowPublicID",SqlDbType.Char,6,workflowPublicID),
            Param("@OperationKey",SqlDbType.UniqueIdentifier,0,operationKey)
        }, (r,c)=>Required(r,ResultMapper.MutationResult,c),ct);
    public Task<IReadOnlyList<WorkflowVersion>> ListVersionsAsync(string actorPublicID, string typePublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_Workflows_ListVersions",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@TypePublicID",SqlDbType.Char,6,typePublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.WorkflowVersion,c),ct);
    public Task<WorkflowDetails?> GetDetailsAsync(string actorPublicID, string workflowPublicID, CancellationToken ct)
        => db.QueryAsync<WorkflowDetails?>("api.SP_Workflows_GetDetails",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@WorkflowPublicID",SqlDbType.Char,6,workflowPublicID)
        }, async (r,c)=> {var workflow=await Optional(r,ResultMapper.WorkflowInfo,c); await Next(r,c); var steps=await Rows(r,ResultMapper.WorkflowStep,c); return workflow is null ? null : new WorkflowDetails(workflow,steps);},ct);
}

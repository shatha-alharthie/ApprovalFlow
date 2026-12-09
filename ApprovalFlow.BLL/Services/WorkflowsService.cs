using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class WorkflowsService(IWorkflowsRepository repository)
{
    public Task<MutationResult> CreateVersionAsync(string actorPublicID, string typePublicID, string name, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(typePublicID,6,"TypePublicID");
        Validation.Text(name,150,"Name");
        Validation.OperationKey(operationKey);
        return repository.CreateVersionAsync(actorPublicID, typePublicID, name, operationKey, ct);
    }
    public Task<MutationResult> PublishAsync(string actorPublicID, string workflowPublicID, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(workflowPublicID,6,"WorkflowPublicID");
        Validation.OperationKey(operationKey);
        return repository.PublishAsync(actorPublicID, workflowPublicID, operationKey, ct);
    }
    public Task<MutationResult> DeactivateAsync(string actorPublicID, string workflowPublicID, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(workflowPublicID,6,"WorkflowPublicID");
        Validation.OperationKey(operationKey);
        return repository.DeactivateAsync(actorPublicID, workflowPublicID, operationKey, ct);
    }
    public Task<IReadOnlyList<WorkflowVersion>> ListVersionsAsync(string actorPublicID, string typePublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(typePublicID,6,"TypePublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListVersionsAsync(actorPublicID, typePublicID, offset, pageSize, ct);
    }
    public Task<WorkflowDetails?> GetDetailsAsync(string actorPublicID, string workflowPublicID, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(workflowPublicID,6,"WorkflowPublicID");
        return repository.GetDetailsAsync(actorPublicID, workflowPublicID, ct);
    }
}

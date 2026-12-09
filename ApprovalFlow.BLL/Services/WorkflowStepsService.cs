using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class WorkflowStepsService(IWorkflowStepsRepository repository)
{
    public Task<MutationResult> AddAsync(string actorPublicID, string workflowPublicID, int stepOrder, string name, string approverPublicID, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(workflowPublicID,6,"WorkflowPublicID");
        Validation.Positive(stepOrder,"StepOrder");
        Validation.Text(name,150,"Name");
        Validation.Id(approverPublicID,9,"ApproverPublicID");
        Validation.OperationKey(operationKey);
        return repository.AddAsync(actorPublicID, workflowPublicID, stepOrder, name, approverPublicID, operationKey, ct);
    }
    public Task<MutationResult> UpdateAsync(string actorPublicID, string workflowPublicID, int stepOrder, string name, string approverPublicID, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(workflowPublicID,6,"WorkflowPublicID");
        Validation.Positive(stepOrder,"StepOrder");
        Validation.Text(name,150,"Name");
        Validation.Id(approverPublicID,9,"ApproverPublicID");
        Validation.OperationKey(operationKey);
        return repository.UpdateAsync(actorPublicID, workflowPublicID, stepOrder, name, approverPublicID, operationKey, ct);
    }
    public Task<MutationResult> RemoveAsync(string actorPublicID, string workflowPublicID, int stepOrder, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(workflowPublicID,6,"WorkflowPublicID");
        Validation.Positive(stepOrder,"StepOrder");
        Validation.OperationKey(operationKey);
        return repository.RemoveAsync(actorPublicID, workflowPublicID, stepOrder, operationKey, ct);
    }
}

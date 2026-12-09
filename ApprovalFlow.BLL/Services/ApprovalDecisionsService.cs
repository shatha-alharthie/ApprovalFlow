using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class ApprovalDecisionsService(IApprovalDecisionsRepository repository)
{
    public Task<MutationResult> ApproveAsync(string actorPublicID, string requestPublicID, int expectedStepOrder, string? comment, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        Validation.Positive(expectedStepOrder,"ExpectedStepOrder");
        Validation.Text(comment,1000,"Comment",false);
        Validation.OperationKey(operationKey);
        return repository.ApproveAsync(actorPublicID, requestPublicID, expectedStepOrder, comment, operationKey, ct);
    }
    public Task<MutationResult> RejectAsync(string actorPublicID, string requestPublicID, int expectedStepOrder, string? comment, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        Validation.Positive(expectedStepOrder,"ExpectedStepOrder");
        Validation.Text(comment,1000,"Comment");
        Validation.OperationKey(operationKey);
        return repository.RejectAsync(actorPublicID, requestPublicID, expectedStepOrder, comment, operationKey, ct);
    }
    public Task<IReadOnlyList<DecisionInfo>> GetHistoryAsync(string actorPublicID, string requestPublicID, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        return repository.GetHistoryAsync(actorPublicID, requestPublicID, ct);
    }
}

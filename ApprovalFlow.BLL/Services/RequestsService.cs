using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class RequestsService(IRequestsRepository repository)
{
    public Task<MutationResult> CreateAsync(string actorPublicID, string typePublicID, string title, string description, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(typePublicID,6,"TypePublicID");
        Validation.Text(title,200,"Title");
        Validation.Text(description,2000,"Description",false); if(description is null) throw new InputException("Description cannot be null.");
        Validation.OperationKey(operationKey);
        return repository.CreateAsync(actorPublicID, typePublicID, title, description, operationKey, ct);
    }
    public Task<MutationResult> UpdateDraftAsync(string actorPublicID, string requestPublicID, string title, string description, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        Validation.Text(title,200,"Title");
        Validation.Text(description,2000,"Description",false); if(description is null) throw new InputException("Description cannot be null.");
        Validation.OperationKey(operationKey);
        return repository.UpdateDraftAsync(actorPublicID, requestPublicID, title, description, operationKey, ct);
    }
    public Task<MutationResult> SubmitAsync(string actorPublicID, string requestPublicID, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        Validation.OperationKey(operationKey);
        return repository.SubmitAsync(actorPublicID, requestPublicID, operationKey, ct);
    }
    public Task<MutationResult> CancelAsync(string actorPublicID, string requestPublicID, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        Validation.OperationKey(operationKey);
        return repository.CancelAsync(actorPublicID, requestPublicID, operationKey, ct);
    }
    public Task<RequestDetails> GetDetailsAsync(string actorPublicID, string requestPublicID, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(requestPublicID,6,"RequestPublicID");
        return repository.GetDetailsAsync(actorPublicID, requestPublicID, ct);
    }
    public Task<IReadOnlyList<RequestInfo>> ListMineAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListMineAsync(actorPublicID, offset, pageSize, ct);
    }
    public Task<IReadOnlyList<RequestInfo>> ListAssignedAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListAssignedAsync(actorPublicID, offset, pageSize, ct);
    }
    public Task<IReadOnlyList<RequestInfo>> ListForAuditAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListForAuditAsync(actorPublicID, offset, pageSize, ct);
    }
}

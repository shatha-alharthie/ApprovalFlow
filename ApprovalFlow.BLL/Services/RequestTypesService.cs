using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class RequestTypesService(IRequestTypesRepository repository)
{
    public Task<MutationResult> CreateAsync(string actorPublicID, string code, string name, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Code(code);
        Validation.Text(name,150,"Name");
        Validation.OperationKey(operationKey);
        return repository.CreateAsync(actorPublicID, code, name, operationKey, ct);
    }
    public Task<MutationResult> UpdateAsync(string actorPublicID, string typePublicID, string name, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(typePublicID,6,"TypePublicID");
        Validation.Text(name,150,"Name");
        Validation.OperationKey(operationKey);
        return repository.UpdateAsync(actorPublicID, typePublicID, name, operationKey, ct);
    }
    public Task<MutationResult> SetActiveAsync(string actorPublicID, string typePublicID, bool isActive, Guid operationKey, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(typePublicID,6,"TypePublicID");
        Validation.OperationKey(operationKey);
        return repository.SetActiveAsync(actorPublicID, typePublicID, isActive, operationKey, ct);
    }
    public Task<IReadOnlyList<RequestTypeInfo>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListAsync(actorPublicID, offset, pageSize, ct);
    }
}

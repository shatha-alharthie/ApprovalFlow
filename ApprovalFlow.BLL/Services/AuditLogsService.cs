using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class AuditLogsService(IAuditLogsRepository repository)
{
    public Task<IReadOnlyList<AuditEntry>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListAsync(actorPublicID, offset, pageSize, ct);
    }
}

using ApprovalFlow.DAL.Models;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed class UsersService(IUsersRepository repository)
{
    public Task<MutationResult> CreateAsync(string actorPublicID, string fullName, string username, string password, string role, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Text(fullName,150,"FullName");
        Validation.Text(username,100,"Username");
        Validation.Password(password);
        Validation.Role(role);
        var passwordHash=AuthService.GeneratePasswordHash(password);
        return repository.CreateAsync(actorPublicID, fullName, username, passwordHash, role, ct);
    }
    public Task<MutationResult> UpdateAsync(string actorPublicID, string userPublicID, string fullName, string username, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(userPublicID,9,"UserPublicID");
        Validation.Text(fullName,150,"FullName");
        Validation.Text(username,100,"Username");
        return repository.UpdateAsync(actorPublicID, userPublicID, fullName, username, ct);
    }
    public Task<MutationResult> SetActiveAsync(string actorPublicID, string userPublicID, bool isActive, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(userPublicID,9,"UserPublicID");
        return repository.SetActiveAsync(actorPublicID, userPublicID, isActive, ct);
    }
    public Task<MutationResult> ChangeRoleAsync(string actorPublicID, string userPublicID, string role, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(userPublicID,9,"UserPublicID");
        Validation.Role(role);
        return repository.ChangeRoleAsync(actorPublicID, userPublicID, role, ct);
    }
    public Task<UserInfo?> GetByPublicIDAsync(string actorPublicID, string userPublicID, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Id(userPublicID,9,"UserPublicID");
        return repository.GetByPublicIDAsync(actorPublicID, userPublicID, ct);
    }
    public Task<IReadOnlyList<UserInfo>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
    {
        Validation.Id(actorPublicID,9,"ActorPublicID");
        Validation.Pagination(offset,pageSize);
        return repository.ListAsync(actorPublicID, offset, pageSize, ct);
    }
}

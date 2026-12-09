using System.Data;
using ApprovalFlow.DAL.Models;
using static ApprovalFlow.DAL.SqlExecutor;
namespace ApprovalFlow.DAL.Repositories;
public interface IAuditLogsRepository
{
    Task<IReadOnlyList<AuditEntry>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct);
}
public sealed class AuditLogsRepository(SqlExecutor db) : IAuditLogsRepository
{
    public Task<IReadOnlyList<AuditEntry>> ListAsync(string actorPublicID, int offset, int pageSize, CancellationToken ct)
        => db.QueryAsync("api.SP_AuditLogs_List",new[]
        {
            Param("@ActorPublicID",SqlDbType.Char,9,actorPublicID),
            Param("@Offset",SqlDbType.Int,0,offset),
            Param("@PageSize",SqlDbType.Int,0,pageSize)
        }, (r,c)=>Rows(r,ResultMapper.AuditEntry,c),ct);
}

using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class AuditLogsController(AuditLogsService service):ApiControllerBase
{
    [HttpGet("/api/audit-logs")]
    [Authorize(Roles="Auditor")]
    public async Task<IActionResult> List(CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListAsync(Actor, offset, pageSize, ct);
        return Ok(result);
    }
}
